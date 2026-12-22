import AppKit
import HexotermKit

/// Tabs of the active project, drawn into the title bar area.
final class TabBarView: FlippedView {
    unowned let store: WorkspaceStore
    /// Room for the window buttons when the sidebar is hidden.
    var leadingInset: CGFloat = 0 { didSet { needsLayout = true } }

    private var items: [TabItemView] = []
    private let addButton = HoverButton(title: "+")
    /// One button per installed agent: a new tab in this project with the agent running.
    private let agentButtons: [HoverButton]
    private static let agentWidth: CGFloat = 58

    init(store: WorkspaceStore) {
        self.store = store
        agentButtons = store.installedAgents.enumerated().map { index, agent in
            let button = HoverButton(title: agent)
            button.font = Theme.ui(11, .medium)
            button.filled = true
            button.toolTip = "New tab with \(agent) (⌥⌘\(index + 1))"
            button.onClick = { [weak store] in store?.newTab(running: agent) }
            return button
        }
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.chromeFill.cgColor
        agentButtons.forEach(addSubview)
        addButton.font = Theme.ui(16, .regular)
        addButton.toolTip = "New tab (⌘T)"
        addButton.onClick = { [weak self] in self?.store.newTab() }
        addSubview(addButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2 { window?.performZoom(nil) }
    }

    func reload() {
        layer?.backgroundColor = Theme.chromeFill.cgColor
        needsDisplay = true
        // Views are reused so a click that triggers a reload never destroys the view handling it.
        let tabs = store.activeProject?.tabs ?? []
        while items.count > tabs.count { items.removeLast().removeFromSuperview() }
        for (index, tab) in tabs.enumerated() {
            if index < items.count {
                items[index].tab = tab
            } else {
                let item = TabItemView(tab: tab, index: index, store: store)
                addSubview(item)
                items.append(item)
            }
            items[index].needsDisplay = true
        }
        addButton.isHidden = store.activeProject == nil
        agentButtons.forEach { $0.needsDisplay = true }
        needsLayout = true
    }

    func refreshStatus() {
        items.forEach { $0.refresh() }
    }

    override func layout() {
        super.layout()
        let start = leadingInset + 8
        let agentsWidth = CGFloat(agentButtons.count) * (Self.agentWidth + 6) + 8
        let showsAgents = store.activeProject != nil && bounds.width - start - agentsWidth > 260
        for (index, button) in agentButtons.enumerated() {
            button.isHidden = !showsAgents
            button.frame = NSRect(x: bounds.width - agentsWidth + CGFloat(index) * (Self.agentWidth + 6), y: 8, width: Self.agentWidth, height: bounds.height - 16)
        }
        let available = max(0, bounds.width - start - 44 - (showsAgents ? agentsWidth : 0))
        let count = CGFloat(max(1, items.count))
        let width = min(220, max(48, (available - (count - 1) * 4) / count))
        var x = start
        for item in items {
            item.frame = NSRect(x: x, y: 5, width: width, height: bounds.height - 10)
            x += width + 4
        }
        addButton.frame = NSRect(x: x + 2, y: 6, width: 28, height: bounds.height - 12)
    }

}

final class TabItemView: FlippedView {
    var tab: Tab
    let index: Int
    unowned let store: WorkspaceStore
    private var hovered = false { didSet { needsDisplay = true } }

    init(tab: Tab, index: Int, store: WorkspaceStore) {
        self.tab = tab
        self.index = index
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

    private var drawn = ""

    /// Redraws only if what it shows has changed since last time.
    func refresh() {
        let status = tab.status
        let now = "\(tab.title)|\(status?.rawValue ?? "")|\(status == .working && store.pulse)"
        if now != drawn {
            drawn = now
            needsDisplay = true
        }
    }

    private var closeRect: NSRect { NSRect(x: bounds.width - 24, y: (bounds.height - 18) / 2, width: 18, height: 18) }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if closeRect.contains(point) {
            store.requestClose(tab)
        } else if event.clickCount == 2 {
            rename()
        } else {
            store.selectTab(index)
        }
    }

    override func otherMouseDown(with event: NSEvent) {
        store.requestClose(tab)
    }

    private func rename() {
        if let name = Prompt.text(title: "Rename tab", message: "Leave empty to follow the terminal title.", value: tab.name ?? "") {
            store.renameTab(tab, to: name)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(actionItem("Rename…") { [weak self] in self?.rename() })
        menu.addItem(actionItem("Close Tab") { [weak self] in
            guard let self else { return }
            store.requestClose(tab)
        })
        return menu
    }

    override func draw(_ dirtyRect: NSRect) {
        let selected = store.activeProject?.activeTabIndex == index && !store.overviewShown
        if selected || hovered {
            (selected ? Theme.selected : Theme.hover).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }
        Draw.statusDot(tab.isLive ? tab.status ?? .shell : nil, center: NSPoint(x: 14, y: bounds.height / 2), pulse: store.pulse)
        let font = Theme.ui(12, selected ? .medium : .regular)
        let lineHeight = ceil(font.ascender - font.descender)
        let trailing: CGFloat = hovered ? 28 : 10
        Draw.text(tab.title, in: NSRect(x: 26, y: ((bounds.height - lineHeight) / 2).rounded(), width: max(0, bounds.width - 26 - trailing), height: lineHeight + 2), font: font, color: selected ? Theme.text : Theme.textDim)
        if hovered {
            Draw.closeGlyph(in: closeRect, color: Theme.textDim)
        }
    }
}
