import AppKit
import HexotermKit

/// The project list: one row per project with the combined state of its agents.
final class SidebarView: FlippedView {
    unowned let store: WorkspaceStore
    var onGoTo: (() -> Void)?
    var onAddProject: (() -> Void)?

    private let goToButton = HoverButton(title: "Go to…")
    private let addButton = HoverButton(title: "+")
    private let scrollView = NSScrollView()
    private let agents: AgentsPanelView
    private let list = FlippedView()
    private var rows: [ProjectRowView] = []

    private static let rowHeight: CGFloat = 46
    private static let monitorHeight: CGFloat = 70
    private var footerHeight: CGFloat { store.showMonitor ? Self.monitorHeight + 12 : 0 }

    init(store: WorkspaceStore) {
        self.store = store
        agents = AgentsPanelView(store: store)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.sidebarFill.cgColor

        goToButton.detail = "⌘P"
        goToButton.alignment = .left
        goToButton.filled = true
        goToButton.onClick = { [weak self] in self?.onGoTo?() }
        addSubview(goToButton)

        addButton.font = Theme.ui(16, .regular)
        addButton.toolTip = "Add a project folder (⌘N)"
        addButton.onClick = { [weak self] in self?.onAddProject?() }
        addSubview(addButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = list
        addSubview(scrollView)
        addSubview(agents)

        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { true }

    func reload() {
        layer?.backgroundColor = Theme.sidebarFill.cgColor
        // Rows are reused so a click that triggers a reload never destroys the row handling it.
        let projects = store.projects
        while rows.count > projects.count { rows.removeLast().removeFromSuperview() }
        for (index, project) in projects.enumerated() {
            if index < rows.count {
                rows[index].project = project
            } else {
                let row = ProjectRowView(project: project, store: store)
                list.addSubview(row)
                rows.append(row)
            }
            rows[index].needsDisplay = true
        }
        agents.refresh()
        needsLayout = true
        needsDisplay = true
    }

    func refreshStatus() {
        rows.forEach { $0.needsDisplay = true }
        let before = agents.entries.count
        agents.refresh()
        if agents.entries.count != before { needsLayout = true }
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let top = Theme.barHeight + 8
        goToButton.frame = NSRect(x: 12, y: top, width: bounds.width - 24, height: 28)
        addButton.frame = NSRect(x: bounds.width - 36, y: top + 40, width: 24, height: 22)
        let listTop = top + 68
        // The agent monitor sits above the system meters and takes as much room as it needs, up to 60%.
        let available = max(0, bounds.height - listTop - footerHeight)
        var agentsHeight = min(agents.desiredHeight, max(AgentsPanelView.headerHeight, available * 0.6))
        if available - agentsHeight < 110 { agentsHeight = max(AgentsPanelView.headerHeight, available - 110) }
        agents.frame = NSRect(x: 0, y: bounds.height - footerHeight - agentsHeight, width: bounds.width, height: agentsHeight)
        scrollView.frame = NSRect(x: 0, y: listTop, width: bounds.width, height: max(0, available - agentsHeight))
        list.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(CGFloat(rows.count) * Self.rowHeight + 8, scrollView.frame.height))
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 0, y: CGFloat(index) * Self.rowHeight, width: bounds.width, height: Self.rowHeight)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let top = Theme.barHeight + 8
        Draw.text("PROJECTS  \(store.projects.count)", in: NSRect(x: 16, y: top + 45, width: bounds.width - 60, height: 14), font: Theme.ui(10, .semibold), color: Theme.textFaint)

        if store.showMonitor { drawMonitor(top: bounds.height - footerHeight + 10) }
    }

    private func drawMonitor(top: CGFloat) {
        let stats = store.monitor.stats
        let labelFont = Theme.ui(10, .semibold)
        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let valueWidth: CGFloat = 92
        let barX: CGFloat = 50
        let barWidth = max(0, bounds.width - barX - valueWidth - 22)

        func meter(_ label: String, fraction: Double, value: String, y: CGFloat) {
            Draw.text(label, in: NSRect(x: 16, y: y, width: 34, height: 14), font: labelFont, color: Theme.textFaint)
            let track = NSRect(x: barX, y: y + 5, width: barWidth, height: 4)
            Theme.selected.setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            let clamped = min(max(fraction, 0), 1)
            (clamped > 0.85 ? Theme.color(for: .attention) : Theme.accent).setFill()
            NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: max(clamped > 0 ? 4 : 0, track.width * clamped), height: 4), xRadius: 2, yRadius: 2).fill()
            Draw.text(value, in: NSRect(x: bounds.width - 16 - valueWidth, y: y - 1, width: valueWidth, height: 15), font: valueFont, color: Theme.textDim, alignment: .right)
        }

        meter("CPU", fraction: stats.cpu, value: "\(Int((stats.cpu * 100).rounded()))%", y: top)
        let total = Int((Double(stats.memoryTotal) / 1_073_741_824).rounded())
        meter("RAM", fraction: stats.memoryFraction, value: String(format: "%.1f / %d GB", Double(stats.memoryUsed) / 1_073_741_824, total), y: top + 19)
        Draw.text("NET", in: NSRect(x: 16, y: top + 38, width: 34, height: 14), font: labelFont, color: Theme.textFaint)
        let network = "↓ \(ByteFormat.rate(stats.download))   ↑ \(ByteFormat.rate(stats.upload))"
        Draw.text(network, in: NSRect(x: barX, y: top + 37, width: bounds.width - barX - 16, height: 15), font: valueFont, color: Theme.textDim, alignment: .right)
    }

    // MARK: Dropping folders

    private func folders(from info: any NSDraggingInfo) -> [URL] {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        folders(from: sender).isEmpty ? [] : .link
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let dropped = folders(from: sender)
        dropped.forEach { store.addProject(path: $0.path) }
        return !dropped.isEmpty
    }
}

final class ProjectRowView: FlippedView {
    var project: Project
    unowned let store: WorkspaceStore
    private var hovered = false { didSet { needsDisplay = true } }

    init(project: Project, store: WorkspaceStore) {
        self.project = project
        self.store = store
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func mouseDown(with event: NSEvent) {
        store.selectProject(project)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let project = project, store = store
        menu.addItem(actionItem("Rename…") {
            if let name = Prompt.text(title: "Rename project", message: project.path, value: project.name) {
                store.renameProject(project, to: name)
            }
        })
        menu.addItem(actionItem("Reveal in Finder") {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: project.path)
        })
        menu.addItem(.separator())
        menu.addItem(actionItem("Move Up", enabled: store.projects.first !== project) { store.moveProject(project, by: -1) })
        menu.addItem(actionItem("Move Down", enabled: store.projects.last !== project) { store.moveProject(project, by: 1) })
        menu.addItem(.separator())
        menu.addItem(actionItem("Remove Project…") { store.requestRemove(project) })
        return menu
    }

    override func draw(_ dirtyRect: NSRect) {
        let selected = store.activeProjectID == project.id
        if selected || hovered {
            (selected ? Theme.selected : Theme.hover).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 2), xRadius: 8, yRadius: 8).fill()
        }

        let status = project.status
        Draw.statusDot(project.isLive ? status ?? .shell : nil, center: NSPoint(x: 26, y: bounds.height / 2), pulse: store.pulse)

        let waiting = project.count(.attention)
        let working = project.count(.working)
        let ready = project.count(.idle)
        var trailing: CGFloat = 18
        if waiting == 0, let index = store.projects.firstIndex(where: { $0 === project }), index < 9 {
            Draw.text("⌘\(index + 1)", in: NSRect(x: bounds.width - 50, y: (bounds.height - 13) / 2, width: 32, height: 14), font: Theme.ui(10, .medium), color: Theme.textFaint, alignment: .right)
            trailing += 28
        }
        if waiting > 0 {
            let label = "\(waiting)"
            let font = Theme.ui(10, .bold)
            let width = max(18, Draw.width(of: label, font: font) + 10)
            let pill = NSRect(x: bounds.width - 18 - width, y: (bounds.height - 16) / 2, width: width, height: 16)
            Theme.color(for: .attention).setFill()
            NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
            Draw.text(label, in: NSRect(x: pill.minX, y: pill.minY + 1.5, width: pill.width, height: 13), font: font, color: Theme.sidebar, alignment: .center)
            trailing += width + 8
        }

        var parts: [String] = []
        if working > 0 { parts.append("\(working) working") }
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if ready > 0 { parts.append("\(ready) ready") }
        let subtitle = parts.isEmpty ? PathDisplay.abbreviate(project.path) : parts.joined(separator: " · ")
        let subtitleColor = waiting > 0 ? Theme.color(for: .attention) : working > 0 ? Theme.color(for: .working) : Theme.textFaint
        let width = max(0, bounds.width - 42 - trailing)
        Draw.text(project.name, in: NSRect(x: 42, y: 7, width: width, height: 17), font: Theme.ui(13, selected ? .semibold : .medium), color: selected ? Theme.text : Theme.text.withAlphaComponent(0.85))
        Draw.text(subtitle, in: NSRect(x: 42, y: 25, width: width, height: 14), font: Theme.ui(11), color: subtitleColor)
    }
}
