import Darwin
import Foundation
import HexotermKit

/// Finds and runs command line tools. An app opened from Finder has a bare PATH, so the usual install folders are searched too.
nonisolated enum CommandLineTool {
    static var searchPath: [String] {
        let home = NSHomeDirectory()
        let usual = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin", "\(home)/.npm-global/bin", "\(home)/.volta/bin", "\(home)/.cargo/bin", "\(home)/bin"]
        let inherited = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
        return usual + inherited.filter { !usual.contains($0) }
    }

    static func locate(_ name: String) -> String? {
        searchPath.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Runs a tool and returns what it printed. Stops as soon as the output contains the marker, or at the timeout.
    /// Blocks, so call it from a background queue.
    static func run(_ path: String, _ arguments: [String], input: String? = nil, until marker: String? = nil, timeout: TimeInterval) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = searchPath.joined(separator: ":")
        process.environment = environment
        let output = Pipe(), inputPipe = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = input == nil ? FileHandle.nullDevice : inputPipe
        guard (try? process.run()) != nil else { return nil }
        defer {
            if process.isRunning {
                process.terminate()
                let pid = process.processIdentifier
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
                    if process.isRunning { kill(pid, SIGKILL) }
                }
            }
        }
        if let input {
            let descriptor = inputPipe.fileHandleForWriting.fileDescriptor
            // A tool that already quit must give an error here, not a SIGPIPE that ends the app.
            _ = fcntl(descriptor, F_SETNOSIGPIPE, 1)
            _ = Array(input.utf8).withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        }
        let descriptor = output.fileHandleForReading.fileDescriptor
        let deadline = Date().addingTimeInterval(timeout)
        let markerData = marker.map { Data($0.utf8) }
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while collected.count < 4_000_000 {
            let left = deadline.timeIntervalSinceNow
            guard left > 0 else { return nil }
            var request = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&request, 1, Int32(left * 1000) + 1)
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { return nil }
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else { break }
            collected.append(contentsOf: buffer[0..<count])
            if let markerData, let found = collected.range(of: markerData), collected[found.lowerBound...].contains(UInt8(ascii: "\n")) { break }
        }
        return collected
    }
}

/// How much of each agent's plan is used. Claude Code keeps its numbers in a local file; Codex and agy are asked
/// through their own command line tools, with whatever account you are signed in to there.
final class LimitsMonitor {
    static let agents = ["claude", "codex", "agy"]

    private(set) var limits: [String: AgentLimits] = [:]
    private(set) var refreshing = false
    var onChange: (() -> Void)?

    private var lastAsked: Date?
    private var claudeModified: Date?
    private var readingClaude = false
    private var claudeChecked: TimeInterval = 0

    /// The agents that have something to show, in a fixed order.
    var shown: [AgentLimits] { Self.agents.compactMap { limits[$0] } }

    /// Call often; it only does work when the numbers are due.
    func refreshIfDue(maxAge: TimeInterval = 300) {
        readClaude()
        guard !refreshing, lastAsked.map({ Date().timeIntervalSince($0) >= maxAge }) ?? true else { return }
        refreshing = true
        lastAsked = Date()
        Task {
            async let codex = Self.background(Self.askCodex)
            async let agy = Self.background(Self.askAgy)
            for result in await [codex, agy] {
                // A failed check keeps the last good numbers; their age is shown.
                if let result { limits[result.agent] = result }
            }
            refreshing = false
            onChange?()
        }
    }

    func clear() {
        limits = [:]
        lastAsked = nil
        claudeModified = nil
    }

    private func readClaude() {
        // Busy sessions rewrite the file all the time; its limits change far less often.
        let uptime = ProcessInfo.processInfo.systemUptime
        guard uptime - claudeChecked >= 15 || claudeModified == nil else { return }
        claudeChecked = uptime
        let url = URL(fileURLWithPath: NSHomeDirectory() + "/.claude.json")
        guard !readingClaude, let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              modified != claudeModified else { return }
        claudeModified = modified
        readingClaude = true
        Task {
            let result = await Self.background { (try? Data(contentsOf: url)).flatMap(LimitParser.claude) }
            readingClaude = false
            if let result, result != limits["claude"] {
                limits["claude"] = result
                onChange?()
            }
        }
    }

    private nonisolated static func background(_ work: @escaping @Sendable () -> AgentLimits?) async -> AgentLimits? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { continuation.resume(returning: work()) }
        }
    }

    private nonisolated static func askCodex() -> AgentLimits? {
        // Without a sign-in there is nothing to ask.
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"] ?? NSHomeDirectory() + "/.codex"
        guard FileManager.default.fileExists(atPath: home + "/auth.json"), let path = CommandLineTool.locate("codex") else { return nil }
        let input = """
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"hexoterm","version":"1"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read"}

        """
        return CommandLineTool.run(path, ["app-server"], input: input, until: #""id":2"#, timeout: 20).flatMap { LimitParser.codex($0, now: Date()) }
    }

    private nonisolated static func askAgy() -> AgentLimits? {
        guard let path = CommandLineTool.locate("agy") else { return nil }
        return CommandLineTool.run(path, ["usage", "--json"], timeout: 20).flatMap { LimitParser.agy($0, now: Date()) }
    }
}
