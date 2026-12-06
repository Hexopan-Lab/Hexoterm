import Darwin
import Foundation

/// Cheap questions about the processes behind a terminal.
enum ProcInfo {
    static let agentNames: Set<String> = [
        "claude", "codex", "gemini", "aider", "opencode", "amp", "goose", "cursor-agent", "crush", "droid", "qwen",
        "agy", "antigravity", "kimi", "kiro",
    ]
    private static let launchers: Set<String> = ["node", "bun", "deno", "npx", "bunx", "python", "python3", "uv", "uvx", "env", "sh", "bash", "zsh"]

    /// The process group in the foreground of a pty, or nil while the shell itself is.
    static func foregroundGroup(pty: Int32, shell: pid_t) -> pid_t? {
        guard pty >= 0, shell > 0 else { return nil }
        let group = tcgetpgrp(pty)
        return group > 0 && group != shell ? group : nil
    }

    static func name(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXCOMLEN) * 4 + 1)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// The executable path followed by argv.
    static func arguments(of pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return [] }
        let argc = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        var index = 4
        func next() -> String {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            return String(decoding: buffer[start..<index], as: UTF8.self)
        }
        var result = [next()]
        while index < size, buffer[index] == 0 { index += 1 }
        for _ in 0..<max(0, min(argc, 64)) {
            guard index < size else { break }
            result.append(next())
            index += 1
        }
        return result
    }

    /// A display name for a foreground process and whether it is a coding agent.
    /// Claude Code's native binary is named after its version, so argv matters more than the process name.
    static func describe(_ pid: pid_t) -> (name: String, isAgent: Bool) {
        let arguments = arguments(of: pid)
        let fallback = name(of: pid) ?? "process"
        let known = agentNames
        func agentName(_ argument: String) -> String? {
            let base = (argument as NSString).lastPathComponent.lowercased()
            if known.contains(base) { return base }
            if argument.contains("/claude/versions/") || argument.contains("claude-code") { return "claude" }
            return nil
        }
        // arguments[0] is the executable path, arguments[1] is argv[0].
        for argument in arguments.prefix(2) {
            if let agent = agentName(argument) { return (agent, true) }
        }
        let argv0 = arguments.count > 1 ? (arguments[1] as NSString).lastPathComponent.lowercased() : ""
        if launchers.contains(argv0) || launchers.contains(fallback.lowercased()) {
            for argument in arguments.dropFirst(2).prefix(3) where !argument.hasPrefix("-") {
                if let agent = agentName(argument) { return (agent, true) }
            }
        }
        return (argv0.isEmpty || argv0.hasPrefix("-") ? fallback : argv0, false)
    }

    static func currentDirectory(of pid: pid_t) -> String? {
        guard pid > 0 else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafePointer(to: &info.pvi_cdir.vip_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
        return path.isEmpty ? nil : path
    }
}
