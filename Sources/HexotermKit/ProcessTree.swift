import Foundation

/// What a terminal and everything started from it is using.
public struct ProcessUsage: Equatable, Sendable {
    /// 1 is one full core, as in top.
    public var cpu: Double
    public var memory: UInt64
    public init(cpu: Double = 0, memory: UInt64 = 0) {
        self.cpu = cpu
        self.memory = memory
    }
}

public enum ProcessTree {
    /// Every process below (and including) each root. Agents start tools and servers in their own process groups,
    /// so parentage is what ties them to a terminal.
    public static func members(of roots: [Int32], parents: [Int32: Int32]) -> [Int32: [Int32]] {
        var children: [Int32: [Int32]] = [:]
        for (pid, parent) in parents where pid != parent { children[parent, default: []].append(pid) }
        var result: [Int32: [Int32]] = [:]
        for root in roots {
            var found: [Int32] = [], seen: Set<Int32> = [root], queue = [root]
            while let pid = queue.popLast() {
                found.append(pid)
                for child in children[pid] ?? [] where seen.insert(child).inserted { queue.append(child) }
            }
            result[root] = found
        }
        return result
    }
}

public enum GitHead {
    /// The branch checked out in a folder (or a short commit when detached), read from .git without running git.
    public static func branch(at path: String) -> String? {
        let dotGit = path + "/.git"
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dotGit, isDirectory: &isDirectory) else { return nil }
        var directory = dotGit
        if !isDirectory.boolValue {
            // Worktrees and submodules have a file that points at the real folder.
            guard let text = try? String(contentsOfFile: dotGit, encoding: .utf8), text.hasPrefix("gitdir: ") else { return nil }
            let target = text.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines)
            directory = target.hasPrefix("/") ? target : path + "/" + target
        }
        guard let head = try? String(contentsOfFile: directory + "/HEAD", encoding: .utf8) else { return nil }
        return parse(head: head)
    }

    static func parse(head: String) -> String? {
        let text = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("ref: refs/heads/") { return String(text.dropFirst(16)) }
        return text.count >= 40 ? String(text.prefix(7)) : nil
    }
}

public enum AgentCommand {
    /// How to pick an agent back up in its folder. "last" continues the latest conversation; a second terminal of the same
    /// agent in the same folder gets the agent's own picker so that two terminals never share one conversation.
    public static func resume(_ agent: String, last: Bool) -> String {
        switch agent {
        case "claude": last ? "claude --continue" : "claude --resume"
        case "codex": last ? "codex resume --last" : "codex resume"
        case "agy": last ? "agy --continue" : "agy"
        default: agent
        }
    }
}
