import AppKit
import HexotermKit

/// Lays out a tab's panes according to its split tree, with draggable dividers between them.
final class SplitContainerView: FlippedView {
    private(set) weak var tab: Tab?
    weak var store: WorkspaceStore?
    private var dividers: [DividerView] = []

    init(tab: Tab) {
        self.tab = tab
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Syncs subviews with the tab's panes and refreshes their chrome.
    func reload() {
        guard let tab else { return }
        for case let pane as TerminalPane in subviews where tab.panes[pane.id] !== pane {
            pane.removeFromSuperview()
        }
        let split = tab.panes.count > 1
        for pane in tab.panes.values {
            if pane.superview !== self { addSubview(pane, positioned: .below, relativeTo: nil) }
            pane.showsHeader = split
            pane.isActivePane = pane.id == tab.activePane
            pane.refreshHeader()
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let tab else { return }
        if tab.zoomed, let active = tab.active {
            for pane in tab.panes.values { pane.isHidden = pane !== active }
            active.frame = bounds
            dividers.forEach { $0.isHidden = true }
            return
        }
        let result = tab.tree.layout(in: bounds, gap: 1)
        for (id, frame) in result.panes {
            guard let pane = tab.panes[id] else { continue }
            pane.isHidden = false
            pane.frame = frame
        }
        while dividers.count < result.dividers.count {
            let divider = DividerView()
            divider.container = self
            dividers.append(divider)
            addSubview(divider)
        }
        for (index, view) in dividers.enumerated() {
            guard index < result.dividers.count else {
                view.isHidden = true
                continue
            }
            let divider = result.dividers[index]
            view.isHidden = false
            view.divider = divider
            view.needsDisplay = true
            // The line is one point wide; the grab area is wider.
            view.frame = divider.axis == .horizontal ? divider.frame.insetBy(dx: -3, dy: 0) : divider.frame.insetBy(dx: 0, dy: -3)
            window?.invalidateCursorRects(for: view)
        }
    }

    fileprivate func drag(_ divider: SplitLayout.Divider, to point: NSPoint) {
        let box = divider.container
        let ratio = divider.axis == .horizontal
            ? (point.x - box.minX) / max(1, box.width)
            : (point.y - box.minY) / max(1, box.height)
        if let tab { store?.setRatio(Double(ratio), at: divider.path, in: tab) }
    }
}

private final class DividerView: NSView {
    weak var container: SplitContainerView?
    var divider: SplitLayout.Divider?

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: divider?.axis == .vertical ? .resizeUpDown : .resizeLeftRight)
    }

    override func draw(_ dirtyRect: NSRect) {
        // A faint one-point line in the middle of the wider grab area.
        Theme.border.setFill()
        if divider?.axis == .vertical {
            NSRect(x: 0, y: bounds.midY - 0.5, width: bounds.width, height: 1).fill()
        } else {
            NSRect(x: bounds.midX - 0.5, y: 0, width: 1, height: bounds.height).fill()
        }
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        guard let container, let divider else { return }
        container.drag(divider, to: container.convert(event.locationInWindow, from: nil))
    }
}
