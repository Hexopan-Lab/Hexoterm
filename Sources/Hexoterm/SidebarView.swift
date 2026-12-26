import AppKit
import HexotermKit

/// The project list: one row per project with the combined state of its agents.
final class SidebarView: FlippedView {
    unowned let store: WorkspaceStore
    var onGoTo: (() -> Void)?
    var onAddProject: (() -> Void)?

    private let goToButton = HoverButton(title: "Go to…")
    var onOverview: (() -> Void)?
    var onStyle: ((Project) -> Void)?

    private let overviewButton = HoverButton(title: "Overview")
    private let addButton = HoverButton(title: "+")
    private let selectButton = HoverButton(title: "Select")
    private let allButton = HoverButton(title: "All")
    private let removeButton = HoverButton(title: "")
    /// The projects ticked for removal, or nil when the rows have no checkboxes.
    private(set) var ticked: Set<UUID>?
    private let footer: MetersView
    private let scrollView = NSScrollView()
    private let agents: AgentsPanelView
    private let list = FlippedView()
    private var rows: [ProjectRowView] = []
    /// The project last scrolled to, so that reloads never fight your own scrolling.
    private var revealedProject: UUID?
    /// The row being dragged to another place, and how far below its top edge it was grabbed.
    private var drag: (row: ProjectRowView, grab: CGFloat)?
    /// While rows slide into place, layout must not put them there at once.
    private var slides = 0

    /// With many projects the rows shrink to one line so that most of them fit on screen.
    static func isCompact(_ store: WorkspaceStore) -> Bool { store.projects.count > 10 }
    private var rowHeight: CGFloat { Self.isCompact(store) ? 27 : 46 }

    init(store: WorkspaceStore) {
        self.store = store
        agents = AgentsPanelView(store: store)
        footer = MetersView(store: store)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.sidebarFill.cgColor

        goToButton.detail = "⌘P"
        goToButton.alignment = .left
        goToButton.filled = true
        goToButton.onClick = { [weak self] in self?.onGoTo?() }
        addSubview(goToButton)

        overviewButton.detail = "⌘O"
        overviewButton.alignment = .left
        overviewButton.toolTip = "Every agent, its load and its limits on one screen"
        overviewButton.onClick = { [weak self] in self?.onOverview?() }
        addSubview(overviewButton)
        footer.onClick = { [weak self] in self?.onOverview?() }

        addButton.font = Theme.ui(16, .regular)
        addButton.toolTip = "Add a project folder (⌘N)"
        addButton.onClick = { [weak self] in self?.onAddProject?() }
        addSubview(addButton)

        for button in [selectButton, allButton] { button.font = Theme.ui(11, .medium) }
        selectButton.toolTip = "Tick several projects and remove them together"
        selectButton.onClick = { [weak self] in
            guard let self else { return }
            setTicked(ticked == nil ? [] : nil)
        }
        addSubview(selectButton)
        allButton.onClick = { [weak self] in
            guard let self else { return }
            setTicked(ticked?.count == store.projects.count ? [] : Set(store.projects.map(\.id)))
        }
        addSubview(allButton)
        removeButton.filled = true
        removeButton.onClick = { [weak self] in
            guard let self, let ticked, !ticked.isEmpty else { return }
            if store.requestRemove(store.projects.filter { ticked.contains($0.id) }) { setTicked(nil) }
        }
        addSubview(removeButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = list
        addSubview(scrollView)
        addSubview(agents)
        addSubview(footer)

        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { true }

    // MARK: Ticking projects

    /// Shows checkboxes with these projects ticked, or puts the plain list back.
    func setTicked(_ projects: Set<UUID>?) {
        ticked = projects
        updateTicks()
        needsLayout = true
        needsDisplay = true
    }

    private func toggleTick(_ project: Project) {
        setTicked((ticked ?? []).symmetricDifference([project.id]))
    }

    private func updateTicks() {
        // Projects can also go away through the menus while boxes are ticked.
        ticked?.formIntersection(store.projects.map(\.id))
        for row in rows { row.ticked = ticked.map { $0.contains(row.project.id) } }
        let count = ticked?.count ?? 0
        selectButton.title = ticked == nil ? "Select" : "Done"
        allButton.title = count == store.projects.count ? "None" : "All"
        removeButton.title = count == 0 ? "Tick projects to remove" : "Remove \(count) project\(count == 1 ? "" : "s")…"
        removeButton.tint = count == 0 ? Theme.textFaint : Theme.destructive
        addButton.isHidden = ticked != nil
        allButton.isHidden = ticked == nil
        removeButton.isHidden = ticked == nil
    }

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
                row.onTick = { [weak self] in self?.toggleTick($0) }
                row.onStyle = { [weak self] in self?.onStyle?($0) }
                row.onDrag = { [weak self] in self?.dragRow($0, grab: $1, event: $2) }
                row.onDrop = { [weak self] in self?.dropRow() }
                list.addSubview(row)
                rows.append(row)
            }
            rows[index].needsDisplay = true
        }
        updateTicks()
        overviewButton.filled = store.overviewShown
        overviewButton.needsDisplay = true
        agents.refresh()
        footer.needsDisplay = true
        needsLayout = true
        needsDisplay = true
    }

    /// The row of a project, scrolled into view; something to attach a popover to.
    func row(of project: Project) -> NSView? {
        layoutSubtreeIfNeeded()
        guard let row = rows.first(where: { $0.project === project }) else { return nil }
        list.scrollToVisible(row.frame)
        return row
    }

    // MARK: Dragging a project to another place

    /// The row follows the pointer, and the list changes as soon as it is over another place, so the ⌘ numbers are
    /// always the ones you would get by letting go now.
    private func dragRow(_ row: ProjectRowView, grab: CGFloat, event: NSEvent) {
        guard ticked == nil, rows.count > 1, let index = rows.firstIndex(where: { $0 === row }) else { return }
        if drag == nil {
            drag = (row, grab)
            row.isLifted = true
            NSCursor.closedHand.push()
        }
        list.autoscroll(with: event)
        let y = list.convert(event.locationInWindow, from: nil).y - grab
        row.frame.origin.y = min(max(y, 0), CGFloat(rows.count - 1) * rowHeight)
        let target = Switching.slot(at: row.frame.midY, rowHeight: rowHeight, count: rows.count)
        guard target != index else { return }
        rows.insert(rows.remove(at: index), at: target)
        store.moveProject(row.project, to: target)
        rows.forEach { $0.needsDisplay = true }
        slideRows()
    }

    private func dropRow() {
        guard let row = drag?.row else { return }
        drag = nil
        NSCursor.pop()
        slideRows { row.isLifted = false }
    }

    private func slideRows(then finish: (@MainActor () -> Void)? = nil) {
        slides += 1
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (index, row) in rows.enumerated() where row !== drag?.row { row.animator().frame = frame(ofRow: index) }
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                finish?()
                self?.slides -= 1
                self?.needsLayout = true
            }
        }
    }

    private func frame(ofRow index: Int) -> NSRect {
        NSRect(x: 0, y: CGFloat(index) * rowHeight, width: bounds.width, height: rowHeight)
    }

    func refreshStatus() {
        rows.forEach { $0.refresh() }
        let before = agents.entries.count
        agents.refresh()
        if agents.entries.count != before || footer.frame.height != footer.desiredHeight { needsLayout = true }
        footer.refresh()
    }

    override func layout() {
        super.layout()
        let top = Theme.barHeight + 8
        goToButton.frame = NSRect(x: 12, y: top, width: bounds.width - 24, height: 28)
        overviewButton.frame = NSRect(x: 12, y: top + 32, width: bounds.width - 24, height: 28)
        addButton.frame = NSRect(x: bounds.width - 36, y: top + 70, width: 24, height: 22)
        selectButton.frame = NSRect(x: bounds.width - (ticked == nil ? 88 : 60), y: top + 70, width: 48, height: 22)
        allButton.frame = NSRect(x: bounds.width - 104, y: top + 70, width: 42, height: 22)
        removeButton.frame = NSRect(x: 12, y: top + 97, width: bounds.width - 24, height: 28)
        let listTop = top + (ticked == nil ? 96 : 131)
        let footerHeight = footer.desiredHeight
        footer.frame = NSRect(x: 0, y: bounds.height - footerHeight, width: bounds.width, height: footerHeight)
        // The agent monitor sits above the system meters and takes as much room as it needs, up to 60%.
        let available = max(0, bounds.height - listTop - footerHeight)
        var agentsHeight = min(agents.desiredHeight, max(AgentsPanelView.headerHeight, available * (Self.isCompact(store) ? 0.45 : 0.6)))
        if available - agentsHeight < 110 { agentsHeight = max(AgentsPanelView.headerHeight, available - 110) }
        agents.frame = NSRect(x: 0, y: bounds.height - footerHeight - agentsHeight, width: bounds.width, height: agentsHeight)
        let activeRow = rows.first { $0.project.id == store.activeProjectID }
        let wasVisible = activeRow.map { scrollView.documentVisibleRect.contains($0.frame) } ?? false
        scrollView.frame = NSRect(x: 0, y: listTop, width: bounds.width, height: max(0, available - agentsHeight - 8))
        list.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(CGFloat(rows.count) * rowHeight + 8, scrollView.frame.height))
        guard drag == nil, slides == 0 else { return }
        for (index, row) in rows.enumerated() { row.frame = frame(ofRow: index) }
        // Also when the panels below grow over a row that was in view.
        if let activeRow, wasVisible || activeRow.project.id != revealedProject, scrollView.frame.height > 0 {
            revealedProject = activeRow.project.id
            list.scrollToVisible(activeRow.frame)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let top = Theme.barHeight + 8
        let font = Theme.ui(10, .semibold)
        let room = bounds.width - (ticked == nil ? 106 : 122)
        var heading = ticked.map { "\($0.count) TICKED" } ?? "PROJECTS  \(store.projects.count)"
        // In a narrow sidebar the count goes first.
        if ticked == nil, Draw.width(of: heading, font: font) > room { heading = "PROJECTS" }
        Draw.text(heading, in: NSRect(x: 16, y: top + 75, width: room, height: 14), font: font, color: Theme.textFaint)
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
    /// Whether its checkbox is ticked; nil shows the status dot instead of a checkbox.
    var ticked: Bool? { didSet { if ticked != oldValue { needsDisplay = true } } }
    var onTick: ((Project) -> Void)?
    var onStyle: ((Project) -> Void)?
    /// Dragged by more than a few points: the row, where it was grabbed, and the event.
    var onDrag: ((ProjectRowView, CGFloat, NSEvent) -> Void)?
    var onDrop: (() -> Void)?
    /// Drawn above the others while it is dragged.
    var isLifted = false {
        didSet {
            wantsLayer = true
            layer?.zPosition = isLifted ? 1 : 0
            needsDisplay = true
        }
    }
    private var press: NSPoint?
    private var grab: CGFloat = 0
    private var isDragging = false
    private var hovered = false { didSet { needsDisplay = true } }
    private var drawn = ""

    /// Redraws only if what it shows has changed since last time.
    func refresh() {
        let status = project.status
        let counts = [PaneStatus.attention, .working, .idle].map { "\(project.count($0))" }.joined(separator: ",")
        let now = "\(project.name)|\(project.identity)|\(project.showsFailure)|\(project.failures)|\(project.branch ?? "")|\(project.isLive)|\(status?.rawValue ?? "")|\(counts)|\(status == .working && store.pulse)"
        if now != drawn {
            drawn = now
            needsDisplay = true
        }
    }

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
        press = ticked == nil ? event.locationInWindow : nil
        if ticked != nil { onTick?(project) } else { store.selectProject(project) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press else { return }
        if !isDragging, abs(event.locationInWindow.y - press.y) < 4 { return }
        if !isDragging {
            isDragging = true
            grab = convert(press, from: nil).y
        }
        onDrag?(self, grab, event)
    }

    override func mouseUp(with event: NSEvent) {
        press = nil
        guard isDragging else { return }
        isDragging = false
        onDrop?()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let project = project, store = store
        menu.addItem(actionItem("Rename…") {
            if let name = Prompt.text(title: "Rename project", message: project.path, value: project.name) {
                store.renameProject(project, to: name)
            }
        })
        menu.addItem(actionItem("Color and Icon…") { [onStyle] in onStyle?(project) })
        menu.addItem(actionItem("Reveal in Finder") {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: project.path)
        })
        menu.addItem(.separator())
        menu.addItem(actionItem("Move Up", enabled: store.projects.first !== project) { store.moveProject(project, by: -1) })
        menu.addItem(actionItem("Move Down", enabled: store.projects.last !== project) { store.moveProject(project, by: 1) })
        menu.addItem(.separator())
        menu.addItem(actionItem("Remove Project…") { store.requestRemove(project) })
        if ticked == nil { menu.addItem(actionItem("Select Several to Remove…") { [onTick] in onTick?(project) }) }
        return menu
    }

    override func draw(_ dirtyRect: NSRect) {
        let selected = store.activeProjectID == project.id && !store.overviewShown
        let compact = SidebarView.isCompact(store)
        let color = Theme.color(of: project.identity)
        toolTip = PathDisplay.abbreviate(project.path)
        if isLifted {
            // Solid, so that the rows it passes over do not show through.
            let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: compact ? 1 : 2), xRadius: 8, yRadius: 8)
            Theme.card.setFill()
            shape.fill()
            color.withAlphaComponent(0.7).setStroke()
            shape.lineWidth = 1
            shape.stroke()
        }
        if selected {
            color.withAlphaComponent(Theme.isDark ? 0.17 : 0.13).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: compact ? 1 : 2), xRadius: 8, yRadius: 8).fill()
        } else if hovered {
            Theme.hover.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: compact ? 1 : 2), xRadius: 8, yRadius: 8).fill()
        }

        let status = project.status
        let mark = NSPoint(x: 22, y: bounds.height / 2)
        if let ticked {
            Draw.checkbox(ticked, center: mark)
        } else {
            Draw.statusDot(project.isLive ? status ?? .shell : nil, failed: project.showsFailure, center: mark, pulse: store.pulse)
        }
        let side: CGFloat = compact ? 19 : 24
        Draw.projectMark(project.identity, in: NSRect(x: 34, y: (bounds.height - side) / 2, width: side, height: side), filled: selected)
        let textX = 34 + side + 9

        let waiting = project.count(.attention)
        let working = project.count(.working)
        // A failed agent counts as an error, not as waiting or ready.
        let failed = project.failures
        let asking = project.livePanes.count { $0.status == .attention && !$0.hasFailed }
        let ready = project.livePanes.count { $0.status == .idle && !$0.hasFailed }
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
            (project.showsFailure ? Theme.error : Theme.color(for: .attention)).setFill()
            NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
            Draw.text(label, in: NSRect(x: pill.minX, y: pill.minY + 1.5, width: pill.width, height: 13), font: font, color: Theme.sidebar, alignment: .center)
            trailing += width + 8
        }

        var parts: [String] = []
        if working > 0 { parts.append("\(working) working") }
        if asking > 0 { parts.append("\(asking) waiting") }
        if failed > 0 { parts.append("\(failed) error\(failed == 1 ? "" : "s")") }
        if ready > 0 { parts.append("\(ready) ready") }
        let subtitle = parts.isEmpty ? project.branch.map { "⎇ " + $0 } ?? PathDisplay.abbreviate(project.path) : parts.joined(separator: " · ")
        let subtitleColor = asking > 0 ? Theme.color(for: .attention) : failed > 0 ? Theme.error : working > 0 ? Theme.color(for: .working) : Theme.textFaint
        let width = max(0, bounds.width - textX - trailing)
        if compact {
            let nameFont = Theme.ui(12.5, selected ? .semibold : .medium)
            let nameWidth = min(Draw.width(of: project.name, font: nameFont) + 2, width)
            Draw.text(project.name, in: NSRect(x: textX, y: 5, width: nameWidth, height: 17), font: nameFont, color: selected ? Theme.text : Theme.text.withAlphaComponent(0.85))
            let detail = parts.isEmpty ? project.branch ?? "" : working > 0 ? "\(working) working" : waiting > 0 ? "" : failed > 0 ? "\(failed) error\(failed == 1 ? "" : "s")" : "\(ready) ready"
            let detailX = textX + nameWidth + 8
            // Half a word says nothing; leave a status out when it does not fit. Branch names may be cut.
            let room = width - nameWidth - 8
            if room > 34, parts.isEmpty || Draw.width(of: detail, font: Theme.ui(10.5)) <= room {
                Draw.text(detail, in: NSRect(x: detailX, y: 6.5, width: textX + width - detailX, height: 14), font: Theme.ui(10.5), color: parts.isEmpty ? Theme.textFaint : subtitleColor, alignment: .right)
            }
            return
        }
        Draw.text(project.name, in: NSRect(x: textX, y: 7, width: width, height: 17), font: Theme.ui(13, selected ? .semibold : .medium), color: selected ? Theme.text : Theme.text.withAlphaComponent(0.85))
        Draw.text(subtitle, in: NSRect(x: textX, y: 25, width: width, height: 14), font: Theme.ui(11), color: subtitleColor)
    }
}
