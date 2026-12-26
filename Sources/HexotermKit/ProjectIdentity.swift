import Foundation

/// The color of a project. Each has a light shade for dark themes and a dark one for light themes.
/// None of them is a status color: a green project must not look like a finished agent.
/// New projects take them in this order: first the hues that no status uses, as different from each other as possible.
public enum ProjectColor: String, CaseIterable, Sendable {
    case violet, teal, pink, lime, sky, orange, blue, green, yellow, red

    public var name: String { rawValue.capitalized }

    public func hex(onDark: Bool) -> UInt32 {
        switch self {
        case .blue: onDark ? 0xAFB8FE : 0x5056C5
        case .orange: onDark ? 0xFF9D5C : 0xBA480C
        case .green: onDark ? 0x42CF7B : 0x06633D
        case .pink: onDark ? 0xF585CD : 0xB0266F
        case .teal: onDark ? 0x4FD1C5 : 0x0A706B
        case .yellow: onDark ? 0xE1C913 : 0x755411
        case .violet: onDark ? 0xBB99F9 : 0x6F3CD6
        case .red: onDark ? 0xFE93A6 : 0xB54152
        case .lime: onDark ? 0xAFE25D : 0x677014
        case .sky: onDark ? 0x7FD4FF : 0x0F6F95
        }
    }
}

/// A picture for a project: an SF Symbol that every supported macOS has.
public struct ProjectIcon: Equatable, Sendable {
    public let id: String
    public let symbol: String
    /// Words in a project's name that suggest this icon.
    let hints: Set<String>

    init(_ id: String, _ symbol: String, _ hints: Set<String> = []) {
        self.id = id
        self.symbol = symbol
        self.hints = hints
    }

    public var name: String { id.capitalized }

    /// In the order new projects take them.
    public static let all: [ProjectIcon] = [
        ProjectIcon("terminal", "terminal.fill", ["cli", "term", "terminal", "shell", "dotfiles", "hexoterm"]),
        ProjectIcon("cube", "cube.fill", ["core", "engine", "3d"]),
        ProjectIcon("bolt", "bolt.fill", ["fast", "edge", "worker", "workers"]),
        ProjectIcon("leaf", "leaf.fill", ["green", "eco", "garden"]),
        ProjectIcon("flame", "flame.fill", ["fire", "hot"]),
        ProjectIcon("star", "star.fill"),
        ProjectIcon("puzzle", "puzzlepiece.fill", ["plugin", "plugins", "extension", "addon"]),
        ProjectIcon("plane", "paperplane.fill", ["mail", "email", "message", "bot", "notify"]),
        ProjectIcon("package", "shippingbox.fill", ["lib", "library", "sdk", "package", "packages", "kit"]),
        ProjectIcon("globe", "globe", ["web", "site", "website", "www", "landing", "frontend", "blog"]),
        ProjectIcon("server", "server.rack", ["api", "server", "backend", "service", "db", "database"]),
        ProjectIcon("chip", "cpu", ["firmware", "embedded", "kernel", "driver"]),
        ProjectIcon("hammer", "hammer.fill", ["build", "tools", "tooling", "scripts"]),
        ProjectIcon("phone", "iphone", ["app", "ios", "android", "mobile"]),
        ProjectIcon("cloud", "cloud.fill", ["cloud", "infra", "deploy", "ops", "terraform"]),
        ProjectIcon("chart", "chart.bar.fill", ["data", "analytics", "dashboard", "metrics", "stats"]),
        ProjectIcon("brain", "brain.head.profile", ["ai", "ml", "llm", "agent", "agents", "model"]),
        ProjectIcon("book", "book.fill", ["docs", "doc", "wiki", "notes", "book"]),
        ProjectIcon("brush", "paintbrush.fill", ["design", "ui", "theme", "themes", "art"]),
        ProjectIcon("game", "gamecontroller.fill", ["game", "games", "play"]),
        ProjectIcon("cart", "cart.fill", ["shop", "store", "commerce", "market", "marketplace"]),
        ProjectIcon("card", "creditcard.fill", ["billing", "pay", "payment", "payments", "invoice"]),
        ProjectIcon("lock", "lock.fill", ["auth", "security", "vault", "secrets"]),
        ProjectIcon("music", "music.note", ["music", "audio", "sound"]),
        ProjectIcon("camera", "camera.fill", ["photo", "photos", "camera", "video", "image"]),
        ProjectIcon("school", "graduationcap.fill", ["course", "learn", "thesis", "study", "paper"]),
        ProjectIcon("briefcase", "briefcase.fill", ["work", "client", "business"]),
        ProjectIcon("bug", "ant.fill", ["test", "tests", "qa", "debug"]),
        ProjectIcon("heart", "heart.fill", ["health", "fitness"]),
        ProjectIcon("moon", "moon.fill", ["sandbox", "experiments", "playground"]),
        ProjectIcon("folder", "folder.fill"),
        ProjectIcon("home", "house.fill", ["home"]),
    ]

    public static func named(_ id: String) -> ProjectIcon? { all.first { $0.id == id } }
}

/// What tells one project from another at a glance, everywhere it shows up.
public struct ProjectIdentity: Equatable, Sendable {
    public var color: ProjectColor
    public var icon: ProjectIcon

    public init(color: ProjectColor, icon: ProjectIcon) {
        self.color = color
        self.icon = icon
    }

    /// The color and icon used least so far, the earliest first. An unused icon that suits the name goes before that.
    public static func automatic(name: String, taken: [ProjectIdentity]) -> ProjectIdentity {
        func leastUsed<Value>(_ all: [Value], _ uses: (Value) -> Int) -> Value {
            let counts = all.map(uses)
            return all[counts.firstIndex(of: counts.min() ?? 0) ?? 0]
        }
        func uses(_ icon: ProjectIcon) -> Int { taken.count { $0.icon == icon } }
        let words = Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let fitting = ProjectIcon.all.first { !$0.hints.isDisjoint(with: words) && uses($0) == 0 }
        return ProjectIdentity(
            color: leastUsed(ProjectColor.allCases) { color in taken.count { $0.color == color } },
            icon: fitting ?? leastUsed(ProjectIcon.all, uses)
        )
    }

    /// Reads the saved looks of all projects. Those without one, or with one this version does not know, get one that is
    /// still free; choices that were saved are never changed.
    public static func resolve(_ projects: [SavedProject]) -> [ProjectIdentity] {
        let saved = projects.map { (color: $0.color.flatMap(ProjectColor.init(rawValue:)), icon: $0.icon.flatMap(ProjectIcon.named)) }
        var taken = saved.compactMap { pair in pair.color.flatMap { color in pair.icon.map { ProjectIdentity(color: color, icon: $0) } } }
        return zip(projects, saved).map { project, pair in
            if let color = pair.color, let icon = pair.icon { return ProjectIdentity(color: color, icon: icon) }
            var identity = automatic(name: project.name, taken: taken)
            if let color = pair.color { identity.color = color }
            if let icon = pair.icon { identity.icon = icon }
            taken.append(identity)
            return identity
        }
    }
}
