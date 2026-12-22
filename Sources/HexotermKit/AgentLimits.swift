import Foundation

/// One quota of an agent's plan, such as Claude's weekly limit.
public struct LimitWindow: Equatable, Sendable {
    public var label: String
    /// Share of the quota that is used up, 0...1. Every source is converted to "used".
    public var used: Double
    public var resetsAt: Date?

    public init(label: String, used: Double, resetsAt: Date? = nil) {
        self.label = label
        self.used = min(max(used, 0), 1)
        self.resetsAt = resetsAt
    }

    /// The reset time has passed since the number was read, so the quota is full again.
    public func hasReset(at now: Date) -> Bool { resetsAt.map { $0 <= now } ?? false }
    public func used(at now: Date) -> Double { hasReset(at: now) ? 0 : used }
}

public struct AgentLimits: Equatable, Sendable {
    public var agent: String
    public var windows: [LimitWindow]
    /// When the agent's service reported these numbers.
    public var asOf: Date

    public init(agent: String, windows: [LimitWindow], asOf: Date) {
        self.agent = agent
        self.windows = windows
        self.asOf = asOf
    }

    /// The quota that will stop you first.
    public func tightest(at now: Date) -> LimitWindow? {
        windows.max { $0.used(at: now) < $1.used(at: now) }
    }
}

/// Reads the limits each agent's own tool reports. All three are other programs' formats, so anything unexpected yields nil.
public enum LimitParser {
    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    /// The usage Claude Code caches in ~/.claude.json.
    public static func claude(_ data: Data) -> AgentLimits? {
        guard let cache = object(data)?["cachedUsageUtilization"] as? [String: Any],
              let fetched = number(cache["fetchedAtMs"]),
              let usage = cache["utilization"] as? [String: Any] else { return nil }
        var windows: [LimitWindow] = []
        for limit in usage["limits"] as? [[String: Any]] ?? [] {
            guard let percent = number(limit["percent_precise"]) ?? number(limit["percent"]) else { continue }
            let kind = limit["kind"] as? String ?? ""
            var label: String
            switch limit["group"] as? String {
            case "weekly": label = "Weekly"
            case "session": label = "5-hour"
            default: label = kind.replacingOccurrences(of: "_", with: " ").capitalized
            }
            let scope = (limit["scope"] as? [String: Any])?["model"] as? [String: Any]
            if let model = scope?["display_name"] as? String { label += " \(model)" }
            windows.append(LimitWindow(label: label, used: percent / 100, resetsAt: date(limit["resets_at"])))
        }
        if windows.isEmpty {
            for (key, label) in [("five_hour", "5-hour"), ("seven_day", "Weekly")] {
                guard let entry = usage[key] as? [String: Any], let percent = number(entry["utilization"]) else { continue }
                windows.append(LimitWindow(label: label, used: percent / 100, resetsAt: date(entry["resets_at"])))
            }
        }
        guard !windows.isEmpty else { return nil }
        return AgentLimits(agent: "claude", windows: windows, asOf: Date(timeIntervalSince1970: fetched / 1000))
    }

    /// The output of "codex app-server" after account/rateLimits/read was sent as request 2: one JSON message per line.
    public static func codex(_ data: Data, now: Date) -> AgentLimits? {
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let message = object(Data(line)), number(message["id"]) == 2,
                  let limits = (message["result"] as? [String: Any])?["rateLimits"] as? [String: Any] else { continue }
            let windows = ["primary", "secondary"].compactMap { key -> LimitWindow? in
                guard let window = limits[key] as? [String: Any], let percent = number(window["usedPercent"]) else { return nil }
                return LimitWindow(
                    label: windowName(minutes: number(window["windowDurationMins"])),
                    used: percent / 100,
                    resetsAt: number(window["resetsAt"]).map(Date.init(timeIntervalSince1970:))
                )
            }
            return windows.isEmpty ? nil : AgentLimits(agent: "codex", windows: windows, asOf: now)
        }
        return nil
    }

    static func windowName(minutes: Double?) -> String {
        guard let minutes, minutes > 0 else { return "Limit" }
        switch Int(minutes) {
        case 10_080: return "Weekly"
        case 43_200: return "30-day"
        case let value where value % 1440 == 0: return "\(value / 1440)-day"
        case let value where value >= 60: return "\(value / 60)-hour"
        case let value: return "\(value)-min"
        }
    }

    /// The output of "agy usage --json", which reports what is left rather than what is used.
    public static func agy(_ data: Data, now: Date) -> AgentLimits? {
        guard let command = object(data)?["command"] as? [String: Any],
              let groups = (command["data"] as? [String: Any])?["groups"] as? [[String: Any]] else { return nil }
        var windows: [LimitWindow] = []
        for group in groups {
            let name = (group["name"] as? String ?? "").replacingOccurrences(of: " models", with: "", options: .caseInsensitive)
            for bucket in group["buckets"] as? [[String: Any]] ?? [] {
                guard let remaining = number(bucket["remaining_fraction"]) else { continue }
                let window = switch bucket["window"] as? String {
                case "5h": "5-hour"
                case "weekly": "Weekly"
                case let other: other ?? "Limit"
                }
                windows.append(LimitWindow(label: "\(window) \(name)", used: 1 - remaining, resetsAt: date(bucket["reset_time"])))
            }
        }
        return windows.isEmpty ? nil : AgentLimits(agent: "agy", windows: windows, asOf: now)
    }
}

public enum TimeFormat {
    /// A short duration: "45s", "12m", "3h 5m", "2d 4h".
    public static func short(_ interval: TimeInterval) -> String {
        let seconds = Int(max(0, interval))
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return minutes % 60 == 0 ? "\(hours)h" : "\(hours)h \(minutes % 60)m" }
        return hours % 24 == 0 ? "\(hours / 24)d" : "\(hours / 24)d \(hours % 24)h"
    }
}
