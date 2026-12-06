import AppKit
import HexotermKit

/// One tab: a tree of panes. Tabs restored from disk stay cold (no shells) until first shown.
final class Tab {
    let id: UUID
    var name: String?
    var tree: SplitNode
    var panes: [UUID: TerminalPane] = [:]
    /// What to start when the tab is first shown.
    var saved: [UUID: SavedPane]
    var activePane: UUID
    var zoomed = false
    lazy var container = SplitContainerView(tab: self)

    init(id: UUID = UUID(), name: String? = nil, tree: SplitNode, saved: [UUID: SavedPane], activePane: UUID) {
        self.id = id
        self.name = name
        self.tree = tree
        self.saved = saved
        self.activePane = activePane
    }

    var isLive: Bool { !panes.isEmpty }
    var active: TerminalPane? { panes[activePane] }
    var orderedPanes: [TerminalPane] { tree.leaves.compactMap { panes[$0] } }
    var status: PaneStatus? { PaneStatus.aggregate(panes.values.map(\.status)) }

    var title: String {
        if let name, !name.isEmpty { return name }
        if let active { return active.displayTitle }
        if let pane = saved[activePane] ?? saved.values.first {
            return (pane.cwd as NSString).lastPathComponent
        }
        return "shell"
    }
}

final class Project {
    let id: UUID
    var name: String
    var path: String
    var tabs: [Tab] = []
    var activeTabIndex = 0

    init(id: UUID = UUID(), name: String, path: String) {
        self.id = id
        self.name = name
        self.path = path
    }

    var activeTab: Tab? { tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex] : nil }
    var livePanes: [TerminalPane] { tabs.flatMap(\.orderedPanes) }
    var isLive: Bool { tabs.contains(where: \.isLive) }
    var status: PaneStatus? { PaneStatus.aggregate(livePanes.map(\.status)) }
    func count(_ status: PaneStatus) -> Int { livePanes.count { $0.status == status } }
}

enum WorkspaceChange {
    /// Projects, tabs or panes were added, removed or selected.
    case structure
    /// Only dots, titles and counts need redrawing.
    case status
    /// Every color changed.
    case theme
}

/// The single source of truth: every project, tab and pane, plus the actions on them.
final class WorkspaceStore: TerminalPaneDelegate {
    private(set) var projects: [Project] = []
    private(set) var activeProjectID: UUID?
    private(set) var fontSize = 13.0
    private(set) var fontName: String?
    private(set) var fontSmoothing = false
    var font: NSFont { Fonts.terminal(name: fontName, size: fontSize) }
    var sidebarWidth = 250.0 { didSet { scheduleSave() } }
    var sidebarHidden = false { didSet { scheduleSave() } }
    var optionAsMeta = true {
        didSet {
            allPanes.forEach { $0.terminal.optionAsMetaKey = optionAsMeta }
            scheduleSave()
        }
    }
    private(set) var pulse = false
    var showMonitor = true {
        didSet {
            scheduleSave()
            onChange?(.structure)
        }
    }
    let monitor = SystemMonitor()
    private(set) var themeID = "black"
    private(set) var transparency = 0.7
    private(set) var blurRadius = 30.0
    var shiftTabSwitchesTabs = true { didSet { scheduleSave() } }

    var onChange: ((WorkspaceChange) -> Void)?

    private var sampleCount = 0
    private var metadataDirty = false
    private var saveTask: Task<Void, Never>?
    private var samplingTask: Task<Void, Never>?
    private let stateURL: URL

    init() {
        let directory: URL
        if let override = ProcessInfo.processInfo.environment["HEXOTERM_STATE_DIR"], !override.isEmpty {
            directory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hexoterm", isDirectory: true)
        }
        stateURL = directory.appendingPathComponent("state.json")
        Self.migrateOldState(to: stateURL)
        load()
    }

    /// The app was briefly called Hexopan; bring its projects along the first time Hexoterm runs.
    private static func migrateOldState(to stateURL: URL) {
        let files = FileManager.default
        guard ProcessInfo.processInfo.environment["HEXOTERM_STATE_DIR"] == nil, !files.fileExists(atPath: stateURL.path) else { return }
        let old = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hexopan/state.json")
        guard files.fileExists(atPath: old.path) else { return }
        try? files.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.copyItem(at: old, to: stateURL)
    }

    // MARK: Lookup

    var activeProject: Project? { projects.first { $0.id == activeProjectID } }
    var activeTab: Tab? { activeProject?.activeTab }
    var activePane: TerminalPane? { activeTab?.active }
    var allPanes: [TerminalPane] { projects.flatMap(\.livePanes) }
    var attentionCount: Int { allPanes.count { $0.status == .attention } }

    func location(of pane: TerminalPane) -> (project: Project, tab: Tab)? {
        for project in projects {
            if let tab = project.tabs.first(where: { $0.panes[pane.id] === pane }) { return (project, tab) }
        }
        return nil
    }

    // MARK: Persistence

    private func load() {
        var state = SavedState()
        if let data = try? Data(contentsOf: stateURL), let decoded = try? JSONDecoder().decode(SavedState.self, from: data) {
            state = decoded
        } else if let iTerm = Fonts.iTermDefault() {
            // First launch: start with the font you already use in iTerm2.
            state.fontName = iTerm.name
            state.fontSize = iTerm.size
        }
        fontSize = state.fontSize
        fontName = state.fontName
        fontSmoothing = state.fontSmoothing
        sidebarWidth = state.sidebarWidth
        sidebarHidden = state.sidebarHidden
        optionAsMeta = state.optionAsMeta
        showMonitor = state.showMonitor
        themeID = Palette.named(state.theme).id
        Theme.current = Palette.named(themeID)
        transparency = state.transparency
        blurRadius = state.blurRadius
        Theme.opacity = Theme.opacity(forTransparency: transparency)
        shiftTabSwitchesTabs = state.shiftTabSwitchesTabs
        projects = state.projects.map { saved in
            let project = Project(id: saved.id, name: saved.name, path: saved.path)
            project.tabs = saved.tabs.compactMap { tab in
                let leaves = tab.tree.leaves
                guard let first = leaves.first else { return nil }
                let active = tab.activePane.flatMap { leaves.contains($0) ? $0 : nil } ?? first
                return Tab(id: tab.id, name: tab.name, tree: tab.tree, saved: tab.panesByID, activePane: active)
            }
            project.activeTabIndex = min(max(0, saved.activeTab), max(0, project.tabs.count - 1))
            return project
        }
        if projects.isEmpty {
            let home = Project(name: "Home", path: NSHomeDirectory())
            projects = [home]
            addTab(to: home)
        }
        activeProjectID = projects.contains { $0.id == state.activeProject } ? state.activeProject : projects.first?.id
        saveTask?.cancel()
    }

    private func snapshot() -> SavedState {
        var state = SavedState()
        state.fontSize = fontSize
        state.fontName = fontName
        state.fontSmoothing = fontSmoothing
        state.sidebarWidth = sidebarWidth
        state.sidebarHidden = sidebarHidden
        state.optionAsMeta = optionAsMeta
        state.showMonitor = showMonitor
        state.theme = themeID
        state.transparency = transparency
        state.blurRadius = blurRadius
        state.shiftTabSwitchesTabs = shiftTabSwitchesTabs
        state.activeProject = activeProjectID
        state.projects = projects.map { project in
            let tabs = project.tabs.map { tab in
                var panes = tab.saved
                for (id, pane) in tab.panes { panes[id] = SavedPane(cwd: pane.cwd) }
                return SavedTab(id: tab.id, name: tab.name, tree: tab.tree, panes: panes, activePane: tab.activePane)
            }
            return SavedProject(id: project.id, name: project.name, path: project.path, tabs: tabs, activeTab: project.activeTabIndex)
        }
        return state
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(snapshot()) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: .atomic)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    // MARK: Sampling

    func startSampling() {
        monitor.sample()
        samplingTask?.cancel()
        samplingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.sample()
            }
        }
    }

    private func sample() {
        sampleCount += 1
        pulse.toggle()
        let slow = sampleCount % 4 == 0
        let appActive = NSApp.isActive
        var changed = metadataDirty
        metadataDirty = false
        var newAttention = false
        var anyWorking = false
        for pane in allPanes {
            let seen = appActive && pane.window != nil && !pane.isHiddenOrHasHiddenAncestor
            let before = pane.status
            if pane.sample(seen: seen, slow: slow, pulse: pulse) {
                changed = true
                if pane.status == .attention, before != .attention { newAttention = true }
            }
            if pane.status == .working { anyWorking = true }
        }
        if changed {
            NSApp.dockTile.badgeLabel = attentionCount > 0 ? "\(attentionCount)" : nil
            if newAttention, !appActive { NSApp.requestUserAttention(.informationalRequest) }
        }
        let monitoring = showMonitor && slow
        if monitoring { monitor.sample() }
        if changed || anyWorking || monitoring { onChange?(.status) }
        // Working directories and agent flags drift; keep the saved copy reasonably fresh.
        if sampleCount % 60 == 0 { saveNow() }
    }

    // MARK: Panes

    private func makePane(id: UUID, cwd: String) -> TerminalPane {
        let pane = TerminalPane(id: id, cwd: cwd, font: font, fontSmoothing: fontSmoothing)
        pane.terminal.optionAsMetaKey = optionAsMeta
        pane.delegate = self
        return pane
    }

    /// Starts the shells of a restored tab.
    private func bringToLife(_ tab: Tab, in project: Project) {
        guard !tab.isLive else { return }
        for id in tab.tree.leaves {
            let saved = tab.saved[id] ?? SavedPane(cwd: project.path)
            tab.panes[id] = makePane(id: id, cwd: saved.cwd)
        }
        tab.saved = [:]
    }

    /// Makes sure the tab on screen has running panes; called before the window shows it.
    func prepareActiveTab() {
        guard let project = activeProject, let tab = project.activeTab else { return }
        bringToLife(tab, in: project)
    }

    // MARK: Projects

    func addProject(path: String) {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        if let existing = projects.first(where: { $0.path == standardized }) {
            selectProject(existing)
            return
        }
        let project = Project(name: (standardized as NSString).lastPathComponent, path: standardized)
        projects.append(project)
        addTab(to: project)
        activeProjectID = project.id
        changed()
    }

    func selectProject(_ project: Project) {
        guard activeProjectID != project.id else { return }
        activeProjectID = project.id
        changed()
    }

    func selectProject(offset: Int) {
        guard let index = projects.firstIndex(where: { $0.id == activeProjectID }), projects.count > 1 else { return }
        selectProject(projects[(index + offset + projects.count) % projects.count])
    }

    func renameProject(_ project: Project, to name: String) {
        guard !name.isEmpty else { return }
        project.name = name
        changed()
    }

    func moveProject(_ project: Project, by offset: Int) {
        guard let index = projects.firstIndex(where: { $0 === project }) else { return }
        let target = index + offset
        guard projects.indices.contains(target) else { return }
        projects.swapAt(index, target)
        changed()
    }

    func removeProject(_ project: Project) {
        guard let index = projects.firstIndex(where: { $0 === project }) else { return }
        project.livePanes.forEach { $0.terminate() }
        projects.remove(at: index)
        if activeProjectID == project.id {
            activeProjectID = projects.isEmpty ? nil : projects[min(index, projects.count - 1)].id
        }
        changed()
    }

    // MARK: Tabs

    @discardableResult
    private func addTab(to project: Project, cwd: String? = nil) -> Tab {
        let paneID = UUID()
        let tab = Tab(tree: .leaf(paneID), saved: [:], activePane: paneID)
        tab.panes[paneID] = makePane(id: paneID, cwd: cwd ?? project.path)
        let index = project.tabs.isEmpty ? 0 : min(project.activeTabIndex + 1, project.tabs.count)
        project.tabs.insert(tab, at: index)
        project.activeTabIndex = index
        return tab
    }

    func newTab() {
        guard let project = activeProject else { return }
        addTab(to: project)
        changed()
    }

    func selectTab(_ index: Int) {
        guard let project = activeProject, project.tabs.indices.contains(index), project.activeTabIndex != index else { return }
        project.activeTabIndex = index
        changed()
    }

    func selectTab(offset: Int) {
        guard let project = activeProject, project.tabs.count > 1 else { return }
        selectTab((project.activeTabIndex + offset + project.tabs.count) % project.tabs.count)
    }

    func renameTab(_ tab: Tab, to name: String) {
        tab.name = name.isEmpty ? nil : name
        changed()
    }

    func closeTab(_ tab: Tab) {
        guard let project = projects.first(where: { $0.tabs.contains { $0 === tab } }),
              let index = project.tabs.firstIndex(where: { $0 === tab }) else { return }
        tab.panes.values.forEach { $0.terminate() }
        tab.panes = [:]
        tab.container.removeFromSuperview()
        project.tabs.remove(at: index)
        if project.activeTabIndex > index || project.activeTabIndex >= project.tabs.count {
            project.activeTabIndex = max(0, project.activeTabIndex - 1)
        }
        changed()
    }

    // MARK: Splits

    func split(_ axis: SplitAxis) {
        guard let project = activeProject, let tab = project.activeTab, let current = tab.active else {
            newTab()
            return
        }
        let id = UUID()
        tab.tree = tab.tree.inserting(id, beside: current.id, axis: axis)
        tab.panes[id] = makePane(id: id, cwd: current.cwd)
        tab.activePane = id
        tab.zoomed = false
        changed()
    }

    func closePane(_ pane: TerminalPane) {
        guard let (_, tab) = location(of: pane) else { return }
        if tab.panes.count <= 1 {
            closeTab(tab)
            return
        }
        let leaves = tab.tree.leaves
        let index = leaves.firstIndex(of: pane.id) ?? 0
        pane.terminate()
        pane.removeFromSuperview()
        tab.panes[pane.id] = nil
        if let tree = tab.tree.removing(pane.id) { tab.tree = tree }
        if tab.activePane == pane.id {
            let remaining = tab.tree.leaves
            tab.activePane = remaining[min(max(0, index - 1), remaining.count - 1)]
        }
        tab.zoomed = false
        changed()
    }

    func focusNeighbor(_ direction: Direction) {
        guard let tab = activeTab, let target = tab.tree.neighbor(of: tab.activePane, toward: direction) else { return }
        tab.activePane = target
        tab.zoomed = false
        changed()
    }

    func cyclePane(offset: Int) {
        guard let tab = activeTab else { return }
        let leaves = tab.tree.leaves
        guard leaves.count > 1, let index = leaves.firstIndex(of: tab.activePane) else { return }
        tab.activePane = leaves[(index + offset + leaves.count) % leaves.count]
        tab.zoomed = false
        changed()
    }

    func toggleZoom() {
        guard let tab = activeTab, tab.panes.count > 1 else { return }
        tab.zoomed.toggle()
        changed()
    }

    func setRatio(_ ratio: Double, at path: [Int], in tab: Tab) {
        tab.tree = tab.tree.settingRatio(ratio, at: path[...])
        tab.container.needsLayout = true
        scheduleSave()
    }

    // MARK: Navigation

    func reveal(_ pane: TerminalPane) {
        guard let (project, tab) = location(of: pane), let index = project.tabs.firstIndex(where: { $0 === tab }) else { return }
        activeProjectID = project.id
        project.activeTabIndex = index
        if tab.activePane != pane.id { tab.zoomed = false }
        tab.activePane = pane.id
        changed()
    }

    /// Jumps to the next agent waiting for you, searching forward from the current pane.
    @discardableResult
    func revealNextAttention() -> Bool {
        let panes = allPanes
        guard !panes.isEmpty else { return false }
        let start = activePane.flatMap { current in panes.firstIndex { $0 === current } } ?? -1
        for step in 1...panes.count {
            let pane = panes[(start + step + panes.count) % panes.count]
            if pane.status == .attention {
                reveal(pane)
                return true
            }
        }
        return false
    }

    func changeFontSize(by delta: Double?) {
        let target = delta.map { fontSize + $0 } ?? 13
        fontSize = min(max(target, SavedState.fontSizeRange.lowerBound), SavedState.fontSizeRange.upperBound)
        applyFont()
    }

    func setFont(name: String?, size: Double) {
        fontName = name
        fontSize = min(max(size, SavedState.fontSizeRange.lowerBound), SavedState.fontSizeRange.upperBound)
        applyFont()
    }

    func setTheme(_ id: String) {
        let palette = Palette.named(id)
        themeID = palette.id
        Theme.current = palette
        allPanes.forEach { $0.applyTheme() }
        onChange?(.theme)
        scheduleSave()
    }

    func setTransparency(_ value: Double) {
        transparency = min(max(value, SavedState.transparencyRange.lowerBound), SavedState.transparencyRange.upperBound)
        Theme.opacity = Theme.opacity(forTransparency: transparency)
        allPanes.forEach { $0.applyTheme() }
        onChange?(.theme)
        scheduleSave()
    }

    func setBlurRadius(_ value: Double) {
        blurRadius = min(max(value, SavedState.blurRange.lowerBound), SavedState.blurRange.upperBound)
        onChange?(.structure)
        scheduleSave()
    }

    func selectProject(at index: Int) {
        if projects.indices.contains(index) { selectProject(projects[index]) }
    }

    func toggleFontSmoothing() {
        fontSmoothing.toggle()
        applyFont()
    }

    private func applyFont() {
        let font = font
        allPanes.forEach { $0.setFont(font, smoothing: fontSmoothing) }
        scheduleSave()
    }

    func shutDown() {
        samplingTask?.cancel()
        saveNow()
        allPanes.forEach { $0.terminate() }
    }

    private func changed() {
        prepareActiveTab()
        onChange?(.structure)
        scheduleSave()
    }

    // MARK: TerminalPaneDelegate

    func paneDidFocus(_ pane: TerminalPane) {
        guard let (_, tab) = location(of: pane), tab.activePane != pane.id else { return }
        tab.activePane = pane.id
        onChange?(.structure)
    }

    func paneDidExit(_ pane: TerminalPane) {
        // Let SwiftTerm finish its termination callback before the view goes away.
        Task { self.closePane(pane) }
    }

    func paneRequestsClose(_ pane: TerminalPane) {
        requestClose(pane)
    }

    func paneMetadataChanged(_ pane: TerminalPane) {
        // Agents retitle the terminal several times a second; the next sample picks it up.
        metadataDirty = true
        pane.refreshHeader()
    }

    /// Closes a pane, asking first when something is still running in it.
    func requestClose(_ pane: TerminalPane) {
        if pane.status != .shell {
            let name = pane.foregroundName ?? "A program"
            guard Prompt.confirm(title: "Close this terminal?", message: "\(name) is still running in it and will be stopped.", action: "Close") else { return }
        }
        closePane(pane)
    }

    func requestClose(_ tab: Tab) {
        let busy = tab.panes.values.count { $0.status != .shell }
        if busy > 0 {
            guard Prompt.confirm(title: "Close this tab?", message: "\(busy) running program\(busy == 1 ? "" : "s") in it will be stopped.", action: "Close") else { return }
        }
        closeTab(tab)
    }

    func requestRemove(_ project: Project) {
        let live = project.livePanes.count
        let detail = live > 0 ? "Its \(live) terminal\(live == 1 ? "" : "s") will be closed. " : ""
        guard Prompt.confirm(title: "Remove \(project.name) from Hexoterm?", message: detail + "Nothing on disk is deleted.", action: "Remove") else { return }
        removeProject(project)
    }
}
