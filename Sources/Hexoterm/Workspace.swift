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
    var showsFailure: Bool { orderedPanes.showsFailure }

    var title: String {
        if let name, !name.isEmpty { return name }
        if let active { return active.displayTitle }
        if let pane = saved[activePane] ?? saved.values.first {
            return (pane.cwd as NSString).lastPathComponent
        }
        return "shell"
    }
}

extension [TerminalPane] {
    /// Whether the one dot that stands for all of these should be red. A question or running work is more pressing.
    var showsFailure: Bool {
        switch PaneStatus.aggregate(map(\.status)) {
        case .attention: filter { $0.status == .attention }.allSatisfy(\.hasFailed)
        case .idle: contains(where: \.hasFailed)
        default: false
        }
    }
}

final class Project {
    let id: UUID
    var name: String
    var path: String
    var identity: ProjectIdentity { didSet { livePanes.forEach { $0.identity = identity } } }
    var tabs: [Tab] = []
    var activeTabIndex = 0
    var branch: String?

    init(id: UUID = UUID(), name: String, path: String, identity: ProjectIdentity) {
        self.id = id
        self.name = name
        self.path = path
        self.identity = identity
    }

    var activeTab: Tab? { tabs.indices.contains(activeTabIndex) ? tabs[activeTabIndex] : nil }
    var livePanes: [TerminalPane] { tabs.flatMap(\.orderedPanes) }
    var isLive: Bool { tabs.contains(where: \.isLive) }
    var status: PaneStatus? { PaneStatus.aggregate(livePanes.map(\.status)) }
    var showsFailure: Bool { livePanes.showsFailure }
    func count(_ status: PaneStatus) -> Int { livePanes.count { $0.status == status } }
    var failures: Int { livePanes.count { $0.hasFailed } }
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
    private(set) var activeProjectID: UUID? { didSet { if let activeProjectID { recent.visit(activeProjectID) } } }
    private var recent = RecentVisits()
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
    let limits = LimitsMonitor()
    private let sampler = ProcessSampler()
    private var samplingProcesses = false
    /// The agents installed on this Mac that can be started with one click.
    let installedAgents = LimitsMonitor.agents.filter { CommandLineTool.locate($0) != nil }
    var showLimits = true {
        didSet {
            if !showLimits { limits.clear() }
            scheduleSave()
            onChange?(.structure)
        }
    }
    var resumeAgents = false { didSet { scheduleSave() } }
    private var agentCommand = "claude"
    /// Agents already continued since launch, by folder: only the first may take the folder's latest conversation.
    private var resumed: Set<String> = []
    /// The overview of all agents is shown in place of the terminals.
    private(set) var overviewShown = false
    private(set) var themeID = SavedState.defaultTheme
    private(set) var iconID = SavedState.defaultIcon
    var showActivityLine = true {
        didSet {
            allPanes.forEach { $0.showsActivityLine = showActivityLine }
            scheduleSave()
        }
    }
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
        limits.onChange = { [weak self] in self?.onChange?(.status) }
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
        showLimits = state.showLimits
        resumeAgents = state.resumeAgents
        agentCommand = state.agentCommand
        themeID = Palette.named(state.theme).id
        iconID = AppIcon.known(state.icon)
        showActivityLine = state.showActivityLine
        Theme.current = Palette.named(themeID)
        transparency = state.transparency
        blurRadius = state.blurRadius
        Theme.transparency = transparency
        shiftTabSwitchesTabs = state.shiftTabSwitchesTabs
        projects = zip(state.projects, ProjectIdentity.resolve(state.projects)).map { saved, identity in
            let project = Project(id: saved.id, name: saved.name, path: saved.path, identity: identity)
            project.tabs = saved.tabs.compactMap { tab in
                let leaves = tab.tree.leaves
                guard let first = leaves.first else { return nil }
                let active = tab.activePane.flatMap { leaves.contains($0) ? $0 : nil } ?? first
                return Tab(id: tab.id, name: tab.name, tree: tab.tree, saved: tab.panesByID, activePane: active)
            }
            project.activeTabIndex = min(max(0, saved.activeTab), max(0, project.tabs.count - 1))
            return project
        }
        addHomeIfEmpty()
        activeProjectID = projects.contains { $0.id == state.activeProject } ? state.activeProject : projects.first?.id
        openTerminalIfNone()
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
        state.showLimits = showLimits
        state.resumeAgents = resumeAgents
        state.agentCommand = agentCommand
        state.theme = themeID
        state.icon = iconID
        state.showActivityLine = showActivityLine
        state.transparency = transparency
        state.blurRadius = blurRadius
        state.shiftTabSwitchesTabs = shiftTabSwitchesTabs
        state.activeProject = activeProjectID
        state.projects = projects.map { project in
            let tabs = project.tabs.map { tab in
                var panes = tab.saved
                for (id, pane) in tab.panes { panes[id] = SavedPane(cwd: pane.cwd, agentName: pane.agentName) }
                return SavedTab(id: tab.id, name: tab.name, tree: tab.tree, panes: panes, activePane: tab.activePane)
            }
            return SavedProject(id: project.id, name: project.name, path: project.path, tabs: tabs, activeTab: project.activeTabIndex, identity: project.identity)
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
        sampleProcesses()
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
        let monitoring = (showMonitor || overviewShown) && slow
        if monitoring { monitor.sample() }
        if slow { sampleProcesses() }
        if slow, showLimits { limits.refreshIfDue() }
        if changed || anyWorking || monitoring { onChange?(.status) }
        // Working directories and agent flags drift; keep the saved copy reasonably fresh.
        if sampleCount % 60 == 0 { saveNow() }
    }

    /// Per-terminal CPU and memory every time, git branches every fifth time (10 s).
    private func sampleProcesses() {
        guard !samplingProcesses else { return }
        samplingProcesses = true
        let roots = allPanes.map(\.shellPID).filter { $0 > 0 }
        let paths = sampleCount % 20 == 0 ? projects.map(\.path) : []
        Task {
            let usage = await sampler.sample(roots: roots)
            for pane in allPanes { if let value = usage[pane.shellPID] { pane.usage = value } }
            if !paths.isEmpty {
                let branches = await sampler.branches(at: paths)
                for project in projects { project.branch = branches[project.path] }
            }
            samplingProcesses = false
        }
    }

    // MARK: Overview

    func toggleOverview() { setOverview(!overviewShown) }

    func setOverview(_ shown: Bool) {
        guard overviewShown != shown else { return }
        overviewShown = shown
        if shown, showLimits { limits.refreshIfDue(maxAge: 60) }
        changed()
    }

    // MARK: Panes

    private func makePane(id: UUID, in project: Project, cwd: String, command: String? = nil) -> TerminalPane {
        let pane = TerminalPane(id: id, cwd: cwd, identity: project.identity, font: font, fontSmoothing: fontSmoothing, command: command)
        pane.terminal.optionAsMetaKey = optionAsMeta
        pane.showsActivityLine = showActivityLine
        pane.delegate = self
        return pane
    }

    /// Starts the shells of a restored tab.
    private func bringToLife(_ tab: Tab, in project: Project) {
        guard !tab.isLive else { return }
        for id in tab.tree.leaves {
            let saved = tab.saved[id] ?? SavedPane(cwd: project.path)
            var command: String?
            if resumeAgents, saved.agent {
                let agent = saved.agentName ?? agentCommand
                command = AgentCommand.resume(agent, last: resumed.insert(agent + "\n" + saved.cwd).inserted)
            }
            tab.panes[id] = makePane(id: id, in: project, cwd: saved.cwd, command: command)
        }
        tab.saved = [:]
    }

    /// Makes sure the tab on screen has running panes; called before the window shows it.
    func prepareActiveTab() {
        guard let project = activeProject, let tab = project.activeTab else { return }
        bringToLife(tab, in: project)
    }

    // MARK: Projects

    /// There is always a project: without any, a terminal in your home folder.
    private func addHomeIfEmpty() {
        if projects.isEmpty { projects = [Project(name: "Home", path: NSHomeDirectory(), identity: .automatic(name: "Home", taken: []))] }
    }

    /// Gives the active project a terminal if it has none. Only for launching and switching projects: closing the last
    /// terminal must not start another, or a shell that quits at once would be restarted forever.
    private func openTerminalIfNone() {
        if let project = activeProject, project.tabs.isEmpty { addTab(to: project) }
    }

    func addProject(path: String) {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        if let existing = projects.first(where: { $0.path == standardized }) {
            selectProject(existing)
            return
        }
        let name = (standardized as NSString).lastPathComponent
        let project = Project(name: name, path: standardized, identity: .automatic(name: name, taken: projects.map(\.identity)))
        project.branch = GitHead.branch(at: standardized)
        projects.append(project)
        addTab(to: project)
        overviewShown = false
        activeProjectID = project.id
        changed()
    }

    func selectProject(_ project: Project) {
        guard activeProjectID != project.id || overviewShown || project.tabs.isEmpty else { return }
        overviewShown = false
        activeProjectID = project.id
        openTerminalIfNone()
        changed()
    }

    func selectProject(offset: Int) {
        guard let index = projects.firstIndex(where: { $0.id == activeProjectID }),
              let target = Switching.step(from: index, by: offset, count: projects.count) else { return }
        selectProject(projects[target])
    }

    /// Goes back to the project you were in before this one; again returns here.
    @discardableResult
    func selectLastProject() -> Bool {
        guard let id = recent.previous(to: activeProjectID, among: projects.map(\.id)), let project = projects.first(where: { $0.id == id }) else { return false }
        selectProject(project)
        return true
    }

    func setIdentity(_ identity: ProjectIdentity, of project: Project) {
        guard project.identity != identity else { return }
        project.identity = identity
        changed()
    }

    /// Picks a look for the project that no other one has, as long as there are any left.
    func setAutomaticIdentity(of project: Project) {
        let others = projects.filter { $0 !== project }.map(\.identity)
        setIdentity(.automatic(name: project.name, taken: others), of: project)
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

    /// Puts a project at another place in the list; ⌘1–⌘9 follow the list.
    func moveProject(_ project: Project, to target: Int) {
        guard let index = projects.firstIndex(where: { $0 === project }), projects.indices.contains(target), index != target else { return }
        projects.insert(projects.remove(at: index), at: target)
        changed()
    }

    func removeProjects(_ ids: Set<UUID>) {
        let removed = projects.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        let successor = Switching.successor(of: activeProjectID, in: projects.map(\.id), removing: ids)
        removed.flatMap(\.livePanes).forEach { $0.terminate() }
        projects.removeAll { ids.contains($0.id) }
        addHomeIfEmpty()
        if !projects.contains(where: { $0.id == activeProjectID }) {
            activeProjectID = successor ?? projects.first?.id
            openTerminalIfNone()
        }
        changed()
    }

    // MARK: Tabs

    @discardableResult
    private func addTab(to project: Project, cwd: String? = nil, command: String? = nil) -> Tab {
        let paneID = UUID()
        let tab = Tab(tree: .leaf(paneID), saved: [:], activePane: paneID)
        tab.panes[paneID] = makePane(id: paneID, in: project, cwd: cwd ?? project.path, command: command)
        let index = project.tabs.isEmpty ? 0 : min(project.activeTabIndex + 1, project.tabs.count)
        project.tabs.insert(tab, at: index)
        project.activeTabIndex = index
        return tab
    }

    /// Opens a tab in the active project, starting the given agent in it if there is one.
    func newTab(running command: String? = nil) {
        guard let project = activeProject else { return }
        overviewShown = false
        addTab(to: project, command: command)
        changed()
    }

    func selectTab(_ index: Int) {
        guard let project = activeProject, project.tabs.indices.contains(index), project.activeTabIndex != index || overviewShown else { return }
        overviewShown = false
        project.activeTabIndex = index
        changed()
    }

    func selectTab(offset: Int) {
        guard let project = activeProject, let target = Switching.step(from: project.activeTabIndex, by: offset, count: project.tabs.count) else { return }
        selectTab(target)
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
        overviewShown = false
        let id = UUID()
        tab.tree = tab.tree.inserting(id, beside: current.id, axis: axis)
        tab.panes[id] = makePane(id: id, in: project, cwd: current.cwd)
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
        overviewShown = false
        activeProjectID = project.id
        project.activeTabIndex = index
        if tab.activePane != pane.id { tab.zoomed = false }
        tab.activePane = pane.id
        changed()
    }

    /// Jumps to the next agent waiting for you, searching forward from the current pane.
    @discardableResult
    func revealNextAttention() -> Bool {
        reveal(nextIn: allPanes) { $0.status == .attention }
    }

    /// Walks through the agents of the project you are in, whatever they are doing.
    @discardableResult
    func revealNextAgentInProject() -> Bool {
        reveal(nextIn: activeProject?.livePanes ?? [], where: \.isAgent)
    }

    private func reveal(nextIn panes: [TerminalPane], where matches: (TerminalPane) -> Bool) -> Bool {
        let start = activePane.flatMap { current in panes.firstIndex { $0 === current } }
        guard let index = Switching.next(after: start, count: panes.count, where: { matches(panes[$0]) }) else { return false }
        reveal(panes[index])
        return true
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

    func setIcon(_ id: String) {
        iconID = AppIcon.known(id)
        AppIcons.apply(iconID, chosenNow: true)
        scheduleSave()
    }

    func setTransparency(_ value: Double) {
        transparency = min(max(value, SavedState.transparencyRange.lowerBound), SavedState.transparencyRange.upperBound)
        Theme.transparency = transparency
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

    func requestRemove(_ project: Project) { requestRemove([project]) }

    /// Asks once for all of them. Returns whether they were removed.
    @discardableResult
    func requestRemove(_ removed: [Project]) -> Bool {
        guard let first = removed.first else { return false }
        let panes = removed.flatMap(\.livePanes)
        let busy = panes.count { $0.status != .shell }
        var detail = ""
        if removed.count > 1 {
            detail = removed.prefix(8).map(\.name).joined(separator: ", ") + (removed.count > 8 ? " and \(removed.count - 8) more" : "") + "\n\n"
        }
        if !panes.isEmpty {
            detail += "\(panes.count) open terminal\(panes.count == 1 ? "" : "s") will be closed"
            detail += busy > 0 ? ", \(busy) of them still running something. " : ". "
        }
        let title = removed.count == 1 ? "Remove \(first.name) from Hexoterm?" : "Remove \(removed.count) projects from Hexoterm?"
        guard Prompt.confirm(title: title, message: detail + "Nothing on disk is deleted.", action: "Remove") else { return false }
        removeProjects(Set(removed.map(\.id)))
        return true
    }
}
