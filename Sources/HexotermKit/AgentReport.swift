import Foundation

/// What an agent says about itself through the terminal (the Program Status Protocol, OSC 7501).
public struct AgentReport: Equatable, Sendable {
    public enum State: String, Sendable {
        case idle, working, done, blocked, error

        var urgency: Int {
            switch self {
            case .idle: 0
            case .done: 1
            case .working: 2
            case .error: 3
            case .blocked: 4
            }
        }
    }

    /// What a blocked agent is waiting for.
    public enum Reason: String, Sendable {
        case permission, question, auth
    }

    public var state: State
    public var reason: Reason?
    public var message: String?

    public init(state: State, reason: Reason? = nil, message: String? = nil) {
        self.state = state
        self.reason = reason
        self.message = message.flatMap(Self.clean)
    }

    /// The report to show when an agent has several, for example one per subagent. The latest wins among equals.
    public static func mostUrgent(_ reports: some Sequence<AgentReport>) -> AgentReport? {
        reports.reduce(nil) { best, next in
            guard let best, best.state.urgency > next.state.urgency else { return next }
            return best
        }
    }

    /// A line that says why the agent stopped, or nil when it does not need explaining.
    public var explanation: String? {
        switch state {
        case .idle, .working, .done:
            return nil
        case .error:
            return message.map { "Failed: \($0)" } ?? "Failed"
        case .blocked:
            switch reason {
            case .permission: return message.map { "Permission: \($0)" } ?? "Needs permission"
            case .question: return message.map { "Question: \($0)" } ?? "Has a question"
            case .auth: return message.map { "Sign-in: \($0)" } ?? "Needs you to sign in"
            case nil: return message ?? "Waiting for you"
            }
        }
    }

    /// Any program can write a report, so its text is reduced to one short plain line: no control characters, and none of
    /// the invisible ones that can reorder or hide text.
    static func clean(_ text: String) -> String? {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars.prefix(1000) {
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: scalars.append(" ")
            case .format: continue
            default: scalars.append(scalar)
            }
        }
        let line = String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.isEmpty ? nil : String(line.prefix(200))
    }
}

/// Holds the latest report of a terminal for as long as the program that wrote it is in the foreground.
///
/// A program that crashes never takes its report back, so without this a dead agent would stay "blocked",
/// and the next one started in the same terminal would inherit that.
public struct AgentReportInbox: Sendable {
    public private(set) var current: AgentReport?
    private var foreground: Int32 = 0
    /// Arrived since the last look at the foreground program, so it may belong to one that has just started.
    private var isFresh = false

    public init() {}

    /// Takes every report the terminal currently holds. Returns whether the one to show changed.
    @discardableResult
    public mutating func receive(_ reports: [AgentReport]) -> Bool {
        let next = AgentReport.mostUrgent(reports)
        isFresh = true
        guard next != current else { return false }
        current = next
        return true
    }

    /// Call on every sample with the process group in the foreground, or nil for the shell itself.
    /// Returns true when the report was dropped because its program is gone.
    @discardableResult
    public mutating func sampled(foreground group: Int32?) -> Bool {
        defer { isFresh = false }
        let group = group ?? 0
        guard group != foreground else { return false }
        foreground = group
        guard current != nil, group == 0 || !isFresh else { return false }
        current = nil
        return true
    }
}
