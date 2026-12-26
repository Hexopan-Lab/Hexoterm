import AppKit
import HexotermKit

/// The one window: sidebar on the left, tab bar across the top, the active tab's panes below.
final class MainWindowController: NSWindowController, NSWindowDelegate {
    let store: WorkspaceStore
    private let root = RootView()
    let sidebar: SidebarView
    private let tabBar: TabBarView
    private let content = FlippedView()
    private let emptyState = EmptyStateView()
    private let overview: OverviewView
    private let resizeHandle = SidebarResizeHandle()
    private var palette: PaletteView?
    private(set) var stylePopover: NSPopover?
    private weak var shownContainer: NSView?

    init(store: WorkspaceStore) {
        self.store = store
        sidebar = SidebarView(store: store)
        tabBar = TabBarView(store: store)
        overview = OverviewView(store: store)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1360, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 640, height: 360)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.center()
        window.setFrameAutosaveName("HexotermMainWindow")
        super.init(window: window)
        window.delegate = self

        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.clear.cgColor
        root.owner = self
        root.addSubview(content)
        root.addSubview(tabBar)
        root.addSubview(sidebar)
        root.addSubview(resizeHandle)
        window.contentView = root

        emptyState.onNewTab = { [weak store] in store?.newTab() }
        emptyState.onAddProject = { [weak self] in self?.addProject() }
        sidebar.onGoTo = { [weak self] in self?.showPalette() }
        sidebar.onOverview = { [weak store] in store?.toggleOverview() }
        sidebar.onAddProject = { [weak self] in self?.addProject() }
        sidebar.onStyle = { [weak self] in self?.showStyle(of: $0) }
        tabBar.projectChip.onClick = { [weak self] in self?.showActiveProjectStyle() }
        resizeHandle.onDrag = { [weak self] x in
            guard let self else { return }
            self.store.sidebarWidth = Double(min(max(x, 170), 460))
            root.needsLayout = true
        }

        store.onChange = { [weak self] change in
            switch change {
            case .structure: self?.reload()
            case .status: self?.refreshStatus()
            case .theme:
                self?.reload()
                self?.redrawEverything()
            }
        }
        store.prepareActiveTab()
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Layout

    fileprivate func layoutRoot() {
        let bounds = root.bounds
        let sidebarWidth: CGFloat = store.sidebarHidden ? 0 : CGFloat(store.sidebarWidth)
        sidebar.isHidden = store.sidebarHidden
        resizeHandle.isHidden = store.sidebarHidden
        sidebar.frame = NSRect(x: 0, y: 0, width: sidebarWidth, height: bounds.height)
        resizeHandle.frame = NSRect(x: sidebarWidth - 3, y: 0, width: 6, height: bounds.height)
        let left = store.sidebarHidden ? 0 : sidebarWidth
        let fullScreen = window?.styleMask.contains(.fullScreen) == true
        tabBar.leadingInset = store.sidebarHidden && !fullScreen ? 74 : 0
        tabBar.frame = NSRect(x: left, y: 0, width: max(0, bounds.width - left), height: Theme.barHeight)
        content.frame = NSRect(x: left, y: Theme.barHeight, width: max(0, bounds.width - left), height: max(0, bounds.height - Theme.barHeight))
        content.subviews.first?.frame = content.bounds
        palette?.frame = bounds
        positionWindowButtons()
    }

    /// Centers the traffic lights on the tab bar, which is taller than a standard title bar.
    private func positionWindowButtons() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let minimize = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let titlebar = close.superview, let container = titlebar.superview, let frameView = container.superview
        else { return }
        let height = Theme.barHeight
        let target = NSRect(x: 0, y: frameView.bounds.height - height, width: frameView.bounds.width, height: height)
        if container.frame != target { container.frame = target }
        var x: CGFloat = 14
        for button in [close, minimize, zoom] {
            let origin = NSPoint(x: x, y: ((titlebar.bounds.height - button.frame.height) / 2).rounded())
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
            x += 20
        }
    }

    func windowDidResize(_ notification: Notification) { positionWindowButtons() }
    func windowDidExitFullScreen(_ notification: Notification) { root.needsLayout = true }
    func windowDidEnterFullScreen(_ notification: Notification) { root.needsLayout = true }
    func windowDidBecomeKey(_ notification: Notification) {
        positionWindowButtons()
        WindowBlur.apply(Int(store.blurRadius), to: window)
    }

    // MARK: Reloading

    private func redrawEverything() {
        func mark(_ view: NSView) {
            view.needsDisplay = true
            view.subviews.forEach(mark)
        }
        mark(root)
    }

    private func reload() {
        window?.appearance = Theme.appearance
        window?.backgroundColor = .clear
        WindowBlur.apply(Int(store.blurRadius), to: window)
        sidebar.reload()
        tabBar.reload()
        let wanted: NSView
        if store.overviewShown {
            overview.reload()
            wanted = overview
        } else if let tab = store.activeTab {
            tab.container.store = store
            tab.container.reload()
            wanted = tab.container
        } else {
            emptyState.hasProject = store.activeProject != nil
            wanted = emptyState
        }
        if shownContainer !== wanted || wanted.superview !== content {
            content.subviews.forEach { $0.removeFromSuperview() }
            wanted.frame = content.bounds
            content.addSubview(wanted)
            shownContainer = wanted
        }
        window?.title = store.activeProject.map { "\($0.name) — Hexoterm" } ?? "Hexoterm"
        root.needsLayout = true
        focusActivePane()
    }

    private func refreshStatus() {
        // Nobody sees a covered or minimized window; it catches up when it comes back.
        guard isVisible else { return }
        sidebar.refreshStatus()
        tabBar.refreshStatus()
        if store.overviewShown { overview.refresh() }
    }

    private var isVisible: Bool {
        window?.occlusionState.contains(.visible) == true || ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] != nil
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { refreshStatus() }

    func focusActivePane() {
        guard palette == nil, let window else { return }
        if store.overviewShown {
            window.makeFirstResponder(overview.focusTarget)
        } else if let pane = store.activePane {
            if window.firstResponder !== pane.terminal { window.makeFirstResponder(pane.terminal) }
        } else {
            window.makeFirstResponder(nil)
        }
    }

    // MARK: Commands

    func toggleSidebar() {
        store.sidebarHidden.toggle()
        root.needsLayout = true
    }

    func addProject() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add Project"
        panel.message = "Choose one or more project folders"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            panel.urls.forEach { self?.store.addProject(path: $0.path) }
        }
    }

    func showPalette() {
        if palette != nil {
            closePalette()
            return
        }
        let view = PaletteView(items: paletteItems()) { [weak self] in self?.closePalette() }
        view.frame = root.bounds
        root.addSubview(view)
        palette = view
        view.activate()
    }

    func showActiveProjectStyle() { store.activeProject.map(showStyle) }

    /// Opens the color and icon picker next to the project.
    private func showStyle(of project: Project) {
        stylePopover?.close()
        let active = project === store.activeProject
        guard let anchor = store.sidebarHidden ? (active ? tabBar.projectChip : nil) : sidebar.row(of: project) else { return }
        let picker = ProjectStyleView(project: project, store: store)
        let content = NSViewController()
        content.view = picker
        let popover = NSPopover()
        popover.contentViewController = content
        popover.contentSize = picker.frame.size
        popover.behavior = .transient
        popover.appearance = Theme.appearance
        picker.onClose = { [weak popover] in popover?.close() }
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: store.sidebarHidden ? .minY : .maxX)
        picker.window?.makeFirstResponder(picker)
        stylePopover = popover
    }

    /// Also called before a shortcut goes somewhere else while the switcher is open.
    func closePalette() {
        guard palette != nil else { return }
        palette?.removeFromSuperview()
        palette = nil
        focusActivePane()
    }

    /// Agents that need you come first, then working ones, then every project, then commands.
    private func paletteItems() -> [PaletteItem] {
        var panes: [(priority: Int, item: PaletteItem)] = []
        for project in store.projects {
            for pane in project.livePanes where pane.isAgent || pane.status != .shell {
                let item = PaletteItem(title: "\(project.name) › \(pane.displayTitle)", subtitle: [pane.agentName, pane.hasFailed ? "error" : pane.status.label].compactMap(\.self).joined(separator: " · "), status: .some(pane.status), failed: pane.hasFailed, identity: project.identity) { [weak self, weak pane] in
                    if let pane { self?.store.reveal(pane) }
                }
                panes.append((pane.status.priority, item))
            }
        }
        var items = panes.sorted { $0.priority > $1.priority }.map(\.item)
        for (index, project) in store.projects.enumerated() {
            let status: PaneStatus? = project.isLive ? project.status ?? .shell : nil
            let subtitle = PathDisplay.abbreviate(project.path) + (index < 9 ? "   ⌘\(index + 1)" : "")
            items.append(PaletteItem(title: project.name, subtitle: subtitle, status: .some(status), failed: project.showsFailure, identity: project.identity) { [weak self] in
                self?.store.selectProject(project)
            })
        }
        items.append(PaletteItem(title: "Overview", subtitle: "⌘O", status: nil) { [weak self] in self?.store.setOverview(true) })
        for (index, agent) in store.installedAgents.enumerated() {
            items.append(PaletteItem(title: "New Tab with \(agent)", subtitle: "⌥⌘\(index + 1)", status: nil) { [weak self] in self?.store.newTab(running: agent) })
        }
        items.append(PaletteItem(title: "New Tab", subtitle: "⌘T", status: nil) { [weak self] in self?.store.newTab() })
        items.append(PaletteItem(title: "Last Project", subtitle: "⌘L", status: nil) { [weak self] in self?.store.selectLastProject() })
        items.append(PaletteItem(title: "Project Color and Icon…", subtitle: "", status: nil) { [weak self] in self?.showActiveProjectStyle() })
        items.append(PaletteItem(title: "Add Project…", subtitle: "⌘N", status: nil) { [weak self] in self?.addProject() })
        return items
    }

    /// Renders the window contents to a PNG; used to check the layout without screen recording rights.
    func writeSnapshot(to path: String) { Self.writeSnapshot(of: window, to: path) }

    static func writeSnapshot(of window: NSWindow?, to path: String) {
        // An app may capture its own window without screen recording permission; this also shows Metal content.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        if ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_OFFSCREEN"] == nil, let window, let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") {
            let capture = unsafeBitCast(symbol, to: Capture.self)
            if let image = capture(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue(), image.width > 1 {
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                return
            }
        }
        guard let view = window?.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Clicks the view at a point given in top-left window coordinates; used by the diagnostics.
    func click(x: CGFloat, y: CGFloat, modifiers: NSEvent.ModifierFlags = []) {
        guard let window, let frameView = window.contentView?.superview else { return }
        let point = NSPoint(x: x, y: frameView.bounds.height - y)
        guard let view = frameView.hitTest(point) else { return }
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }
        if let down = event(.leftMouseDown) { view.mouseDown(with: down) }
        if let up = event(.leftMouseUp) { view.mouseUp(with: up) }
    }

    /// Drags with the mouse between two points given like in `click`, and lets go unless told to hold; used by the diagnostics.
    func drag(from start: NSPoint, to end: NSPoint, hold: Bool) async {
        guard let window, let frameView = window.contentView?.superview else { return }
        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x, y: frameView.bounds.height - point.y), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }
        guard let view = frameView.hitTest(NSPoint(x: start.x, y: frameView.bounds.height - start.y)) else { return }
        if let down = event(.leftMouseDown, start) { view.mouseDown(with: down) }
        for step in 1...20 {
            let part = CGFloat(step) / 20
            if let move = event(.leftMouseDragged, NSPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)) { view.mouseDragged(with: move) }
            try? await Task.sleep(for: .milliseconds(15))
        }
        if !hold, let up = event(.leftMouseUp, end) { view.mouseUp(with: up) }
    }

    /// Names the view that would receive a click at a point given in top-left window coordinates.
    func hitDescription(x: CGFloat, y: CGFloat) -> String {
        guard let window, let frameView = window.contentView?.superview else { return "none" }
        let point = NSPoint(x: x, y: frameView.bounds.height - y)
        return frameView.hitTest(point).map { String(describing: type(of: $0)) } ?? "none"
    }
}

/// The same behind-window blur iTerm2 uses: the window server blurs whatever is behind a see-through window
/// by a chosen radius. It is a private call, so it is looked up at run time and skipped if it is missing.
enum WindowBlur {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetBlur = @convention(c) (Int32, Int32, Int32) -> Int32

    static func apply(_ radius: Int, to window: NSWindow?) {
        guard let window, window.windowNumber > 0 else { return }
        let handle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(handle, "CGSMainConnectionID"), let setBlur = dlsym(handle, "CGSSetWindowBackgroundBlurRadius") else { return }
        _ = unsafeBitCast(setBlur, to: SetBlur.self)(unsafeBitCast(connection, to: Connection.self)(), Int32(window.windowNumber), Int32(radius))
    }
}

private final class RootView: FlippedView {
    weak var owner: MainWindowController?

    override func layout() {
        super.layout()
        owner?.layoutRoot()
    }
}

private final class SidebarResizeHandle: NSView {
    var onDrag: ((CGFloat) -> Void)?

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        onDrag?(event.locationInWindow.x)
    }
}

/// Shown when the active project has no tabs, or there are no projects at all.
private final class EmptyStateView: FlippedView {
    var onNewTab: (() -> Void)?
    var onAddProject: (() -> Void)?
    var hasProject = true { didSet { rebuild() } }

    private let primary = HoverButton(title: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        primary.filled = true
        addSubview(primary)
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private func rebuild() {
        if hasProject {
            primary.title = "New Tab  ⌘T"
            primary.onClick = { [weak self] in self?.onNewTab?() }
        } else {
            primary.title = "Add Project  ⌘N"
            primary.onClick = { [weak self] in self?.onAddProject?() }
        }
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let y = (bounds.height / 2).rounded() + 6
        primary.frame = NSRect(x: (bounds.width - 160) / 2, y: y, width: 160, height: 32)
    }

    override func draw(_ dirtyRect: NSRect) {
        // The window itself is clear, so without this the desktop would show through at full strength.
        Theme.terminalFill.setFill()
        bounds.fill()
        let message = hasProject ? "No terminals open in this project" : "Add a project folder to get started"
        Draw.text(message, in: NSRect(x: 0, y: bounds.height / 2 - 30, width: bounds.width, height: 20), font: Theme.ui(14), color: Theme.textDim, alignment: .center)
    }
}
