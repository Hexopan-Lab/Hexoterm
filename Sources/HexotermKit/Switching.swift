import Foundation

/// The arithmetic behind moving between projects, tabs and agents with the keyboard.
public enum Switching {
    /// One step forward or back, around the ends. Nil when there is nowhere to go.
    public static func step(from index: Int, by offset: Int, count: Int) -> Int? {
        guard count > 1, (0..<count).contains(index) else { return nil }
        return ((index + offset) % count + count) % count
    }

    /// The first match after an index, going around and looking at the start itself last.
    public static func next(after index: Int?, count: Int, where matches: (Int) -> Bool) -> Int? {
        guard count > 0 else { return nil }
        return (1...count).lazy.map { ((index ?? -1) + $0) % count }.first(where: matches)
    }

    /// The place in a list for a row that is being dragged, given where its middle is now.
    public static func slot(at middle: Double, rowHeight: Double, count: Int) -> Int {
        guard count > 0, rowHeight > 0 else { return 0 }
        return Int(min(max((middle / rowHeight).rounded(.down), 0), Double(count - 1)))
    }

    /// What to show when some are removed: the current one if it stays, else the next that does, else the one before.
    public static func successor(of current: UUID?, in all: [UUID], removing removed: Set<UUID>) -> UUID? {
        if let current, all.contains(current), !removed.contains(current) { return current }
        let index = all.firstIndex { $0 == current } ?? 0
        return all[index...].first { !removed.contains($0) } ?? all[..<index].last { !removed.contains($0) }
    }
}

/// Remembers the order projects were visited in, to jump back to the one before.
public struct RecentVisits: Sendable {
    /// The latest is last.
    private var order: [UUID] = []

    public init() {}

    public mutating func visit(_ id: UUID) {
        order.removeAll { $0 == id }
        order.append(id)
    }

    /// The latest one visited other than the current, among those that still exist.
    public func previous(to current: UUID?, among existing: [UUID]) -> UUID? {
        order.last { $0 != current && existing.contains($0) }
    }
}

/// An app icon to choose from; scripts/make-icons.swift draws them.
public struct AppIcon: Equatable, Sendable {
    public let id: String
    public let name: String

    /// The first one is the default.
    public static let all: [AppIcon] = [
        AppIcon(id: SavedState.defaultIcon, name: "Agent Orbit"),
        AppIcon(id: "hex-prompt", name: "Hex Prompt"),
        AppIcon(id: "prompt-spark", name: "Prompt Spark"),
        AppIcon(id: "cube", name: "Hex Cube"),
        AppIcon(id: "parallel", name: "Parallel Sessions"),
        AppIcon(id: "agent-face", name: "Agent Face"),
        AppIcon(id: "command-spark", name: "Command Spark"),
        AppIcon(id: "hive", name: "Agent Hive"),
        AppIcon(id: "agent-chat", name: "Agent Chat"),
        AppIcon(id: "neural-prompt", name: "Neural Prompt"),
        AppIcon(id: "ember-prompt", name: "Ember Prompt"),
        AppIcon(id: "evergreen-hive", name: "Evergreen Hive"),
        AppIcon(id: "violet-spark", name: "Violet Spark"),
        AppIcon(id: "rose-face", name: "Rose Face"),
        AppIcon(id: "teal-orbit", name: "Teal Orbit"),
    ]

    public static func known(_ id: String) -> String { all.contains { $0.id == id } ? id : SavedState.defaultIcon }
}
