import Foundation

public struct SavedPane: Codable, Equatable, Sendable {
    public var cwd: String
    /// An agent was running here, and which one (older files only say that there was one).
    public var agent: Bool
    public var agentName: String?

    public init(cwd: String, agentName: String? = nil) {
        self.cwd = cwd
        self.agent = agentName != nil
        self.agentName = agentName
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cwd = try container.decode(String.self, forKey: .cwd)
        agent = try container.decodeIfPresent(Bool.self, forKey: .agent) ?? false
        agentName = try container.decodeIfPresent(String.self, forKey: .agentName)
    }
}

public struct SavedTab: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String?
    public var tree: SplitNode
    public var panes: [String: SavedPane]
    public var activePane: UUID?

    public init(id: UUID = UUID(), name: String? = nil, tree: SplitNode, panes: [UUID: SavedPane], activePane: UUID? = nil) {
        self.id = id
        self.name = name
        self.tree = tree
        self.panes = Dictionary(uniqueKeysWithValues: panes.map { ($0.key.uuidString, $0.value) })
        self.activePane = activePane
    }

    public var panesByID: [UUID: SavedPane] {
        Dictionary(uniqueKeysWithValues: panes.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
    }
}

public struct SavedProject: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var tabs: [SavedTab]
    public var activeTab: Int
    /// A ProjectColor and ProjectIcon. Optional, and plain text, so that files from older and newer versions still load.
    public var color: String?
    public var icon: String?

    public init(id: UUID = UUID(), name: String, path: String, tabs: [SavedTab] = [], activeTab: Int = 0, identity: ProjectIdentity? = nil) {
        self.id = id
        self.name = name
        self.path = path
        self.tabs = tabs
        self.activeTab = activeTab
        color = identity?.color.rawValue
        icon = identity?.icon.id
    }
}

public struct SavedState: Codable, Equatable, Sendable {
    public static let fontSizeRange = 8.0...32.0
    public static let defaultTheme = "hexo-blue"
    public static let defaultIcon = "orbit"

    public var version = 1
    public var projects: [SavedProject] = []
    public var activeProject: UUID?
    public var fontSize = 13.0
    /// PostScript or family name of the terminal font; nil uses the bundled JetBrains Mono.
    public var fontName: String?
    /// False draws thin, crisp strokes (like iTerm on Retina displays); true adds the heavier macOS smoothing.
    public var fontSmoothing = false
    public var sidebarWidth = 250.0
    public var sidebarHidden = false
    /// Option sends Escape-prefixed keys (what agents and readline expect) instead of typing special characters.
    public var optionAsMeta = true
    /// Show CPU, memory and network load at the bottom of the sidebar.
    public var showMonitor = true
    public var theme = Self.defaultTheme
    /// The app icon chosen in Settings.
    public var icon = Self.defaultIcon
    /// A thin line moves along the top of a terminal while something runs in it.
    public var showActivityLine = true
    /// How see-through the window is, like iTerm: 0 is solid, 1 shows only the glass behind it.
    public var transparency = 0.7
    /// How strongly the desktop behind the window is blurred (0 is sharp).
    public var blurRadius = 30.0
    /// Shift+Tab switches to the next tab. Turn off to leave Shift+Tab to the agent in the pane.
    public var shiftTabSwitchesTabs = true
    /// Show how much of each agent's plan is used. Codex and agy are asked through their own command line tools.
    public var showLimits = true
    /// Continue the agents that were running when a restored tab is opened.
    public var resumeAgents = false
    /// The agent to assume for files that only say "an agent was here".
    public var agentCommand = "claude"
    public static let transparencyRange = 0.0...0.95
    public static let blurRange = 0.0...100.0

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        projects = try container.decodeIfPresent([SavedProject].self, forKey: .projects) ?? []
        activeProject = try container.decodeIfPresent(UUID.self, forKey: .activeProject)
        let size = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? 13
        fontSize = min(max(size, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
        fontName = try container.decodeIfPresent(String.self, forKey: .fontName)
        fontSmoothing = try container.decodeIfPresent(Bool.self, forKey: .fontSmoothing) ?? false
        sidebarWidth = try container.decodeIfPresent(Double.self, forKey: .sidebarWidth) ?? 250
        sidebarHidden = try container.decodeIfPresent(Bool.self, forKey: .sidebarHidden) ?? false
        optionAsMeta = try container.decodeIfPresent(Bool.self, forKey: .optionAsMeta) ?? true
        showMonitor = try container.decodeIfPresent(Bool.self, forKey: .showMonitor) ?? true
        theme = try container.decodeIfPresent(String.self, forKey: .theme) ?? Self.defaultTheme
        icon = try container.decodeIfPresent(String.self, forKey: .icon) ?? Self.defaultIcon
        showActivityLine = try container.decodeIfPresent(Bool.self, forKey: .showActivityLine) ?? true
        let clear = try container.decodeIfPresent(Double.self, forKey: .transparency) ?? 0.7
        transparency = min(max(clear, Self.transparencyRange.lowerBound), Self.transparencyRange.upperBound)
        let blur = try container.decodeIfPresent(Double.self, forKey: .blurRadius) ?? 30
        blurRadius = min(max(blur, Self.blurRange.lowerBound), Self.blurRange.upperBound)
        shiftTabSwitchesTabs = try container.decodeIfPresent(Bool.self, forKey: .shiftTabSwitchesTabs) ?? true
        showLimits = try container.decodeIfPresent(Bool.self, forKey: .showLimits) ?? true
        resumeAgents = try container.decodeIfPresent(Bool.self, forKey: .resumeAgents) ?? false
        agentCommand = try container.decodeIfPresent(String.self, forKey: .agentCommand) ?? "claude"
    }

    /// Splits an iTerm2 font setting such as "0xProtoNF-Regular 12" into name and size.
    public static func parseITermFont(_ value: String) -> (name: String, size: Double)? {
        let parts = value.split(separator: " ")
        guard parts.count >= 2, let size = Double(parts[parts.count - 1]), fontSizeRange.contains(size) else { return nil }
        let name = parts.dropLast().joined(separator: " ")
        return name.isEmpty ? nil : (name, size)
    }
}
