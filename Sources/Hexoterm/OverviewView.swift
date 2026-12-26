import AppKit
import HexotermKit

/// One screen for everything: the Mac's load, each agent's limits, and a card for every agent in every project.
final class OverviewView: FlippedView {
    private let scrollView = NSScrollView()
    private let canvas: OverviewCanvas

    init(store: WorkspaceStore) {
        canvas = OverviewCanvas(store: store)
        super.init(frame: .zero)
        wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = canvas
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    var focusTarget: NSView { canvas }

    func reload() {
        layer?.backgroundColor = Theme.terminalFill.cgColor
        refresh()
    }

    func refresh() {
        canvas.refresh()
        resizeCanvas()
    }

    private func resizeCanvas() {
        let height = max(canvas.arrange(width: bounds.width), bounds.height)
        let size = NSSize(width: bounds.width, height: height)
        if canvas.frame.size != size { canvas.setFrameSize(size) }
    }

    override func layout() {
        super.layout()
        scrollView.frame = bounds
        resizeCanvas()
    }
}

final class OverviewCanvas: FlippedView {
    unowned let store: WorkspaceStore
    private var entries: [AgentEntry] = []
    private var cards: [NSRect] = []
    private var hovered: Int?
    private var selected = 0
    private var limitsTop: CGFloat = 0
    private var agentsTop: CGFloat = 0

    private static let margin: CGFloat = 24
    private static let gap: CGFloat = 12
    private static let tileHeight: CGFloat = 84
    private static let cardHeight: CGFloat = 88

    init(store: WorkspaceStore) {
        self.store = store
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    func refresh() {
        entries = AgentsPanelView.entries(in: store)
        selected = min(selected, max(0, entries.count - 1))
        needsDisplay = true
    }

    private func columns(_ width: CGFloat, minimum: CGFloat, most: Int = .max) -> (count: Int, width: CGFloat) {
        let count = min(most, max(1, Int((width + Self.gap) / (minimum + Self.gap))))
        return (count, floor((width - CGFloat(count - 1) * Self.gap) / CGFloat(count)))
    }

    private var limitsHeight: CGFloat {
        let most = store.limits.shown.map(\.windows.count).max() ?? 0
        return 40 + CGFloat(max(1, most)) * 32
    }

    private func rows(_ count: Int, _ columns: Int) -> CGFloat { CGFloat((count + columns - 1) / columns) }

    /// Places everything for a width and returns the height it needs.
    func arrange(width: CGFloat) -> CGFloat {
        let inner = max(200, width - Self.margin * 2)
        var y: CGFloat = 20
        y += rows(4, columns(inner, minimum: 170, most: 4).count) * (Self.tileHeight + Self.gap) + 8
        limitsTop = y
        if store.showLimits {
            let count = max(1, store.limits.shown.count)
            y += 24 + rows(count, columns(inner, minimum: 240, most: 3).count) * (limitsHeight + Self.gap) + 8
        }
        agentsTop = y
        y += 24
        let grid = columns(inner, minimum: 270)
        cards = entries.indices.map { index in
            NSRect(x: Self.margin + CGFloat(index % grid.count) * (grid.width + Self.gap), y: y + CGFloat(index / grid.count) * (Self.cardHeight + Self.gap), width: grid.width, height: Self.cardHeight)
        }
        return (cards.last?.maxY ?? y + 40) + 24
    }

    // MARK: Mouse and keyboard

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let index = cards.firstIndex { $0.contains(point) }
        if index != hovered {
            hovered = index
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        hovered = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = cards.firstIndex(where: { $0.contains(point) }), entries.indices.contains(index) { store.reveal(entries[index].pane) }
    }

    override func keyDown(with event: NSEvent) {
        let perRow = max(1, cards.prefix { $0.minY == cards.first?.minY }.count)
        switch event.keyCode {
        case 53: store.setOverview(false)
        case 36, 76: if entries.indices.contains(selected) { store.reveal(entries[selected].pane) }
        case 123: move(-1)
        case 124: move(1)
        case 125: move(perRow)
        case 126: move(-perRow)
        default: super.keyDown(with: event)
        }
    }

    private func move(_ offset: Int) {
        guard entries.indices.contains(selected + offset) else { return }
        selected += offset
        if cards.indices.contains(selected) { scrollToVisible(cards[selected].insetBy(dx: 0, dy: -16)) }
        needsDisplay = true
    }

    // MARK: Drawing

    private func panel(_ rect: NSRect, highlighted: Bool = false, outline: NSColor? = nil) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        (highlighted ? Theme.selected : Theme.hover).setFill()
        path.fill()
        (outline ?? Theme.border).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func heading(_ text: String, y: CGFloat) {
        Draw.text(text, in: NSRect(x: Self.margin, y: y, width: bounds.width - Self.margin * 2, height: 14), font: Theme.ui(10.5, .semibold), color: Theme.textFaint)
    }

    override func draw(_ dirtyRect: NSRect) {
        let inner = max(200, bounds.width - Self.margin * 2)
        drawTiles(inner)
        if store.showLimits { drawLimits(inner) }
        heading("AGENTS  \(entries.count)", y: agentsTop)
        if entries.isEmpty {
            Draw.text("No agents running. Start one with the buttons at the top right.", in: NSRect(x: Self.margin, y: agentsTop + 26, width: inner, height: 18), font: Theme.ui(12), color: Theme.textDim)
        }
        for (index, entry) in entries.enumerated() where cards.indices.contains(index) && cards[index].intersects(dirtyRect) { drawCard(entry, index) }
    }

    private func drawTiles(_ inner: CGFloat) {
        let stats = store.monitor.stats, monitor = store.monitor
        let grid = columns(inner, minimum: 170, most: 4)
        let total = Int((Double(stats.memoryTotal) / 1_073_741_824).rounded())
        let tiles: [(String, String, String, [Double], Double)] = [
            ("CPU", "\(Int((stats.cpu * 100).rounded()))%", "all cores", monitor.cpuHistory, stats.cpu),
            ("GPU", stats.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", "whole Mac", monitor.gpuHistory, stats.gpu ?? 0),
            ("MEMORY", String(format: "%.1f GB", Double(stats.memoryUsed) / 1_073_741_824), "of \(total) GB", monitor.memoryHistory, stats.memoryFraction),
            ("NETWORK", "↓ \(ByteFormat.rate(stats.download))", "↑ \(ByteFormat.rate(stats.upload))", [], 0),
        ]
        for (index, tile) in tiles.enumerated() {
            let rect = NSRect(x: Self.margin + CGFloat(index % grid.count) * (grid.width + Self.gap), y: 20 + CGFloat(index / grid.count) * (Self.tileHeight + Self.gap), width: grid.width, height: Self.tileHeight)
            panel(rect)
            if tile.3.count > 1 { graph(tile.3, in: NSRect(x: rect.minX + 1, y: rect.minY + 48, width: rect.width - 2, height: 35), color: Theme.meter(tile.4)) }
            Draw.text(tile.0, in: NSRect(x: rect.minX + 14, y: rect.minY + 11, width: 90, height: 14), font: Theme.ui(10, .semibold), color: Theme.textFaint)
            Draw.text(tile.2, in: NSRect(x: rect.minX + 80, y: rect.minY + 11, width: rect.width - 94, height: 14), font: Theme.digits(10.5), color: Theme.textFaint, alignment: .right)
            Draw.text(tile.1, in: NSRect(x: rect.minX + 14, y: rect.minY + 26, width: rect.width - 28, height: 26), font: Theme.digits(20, .medium), color: Theme.text)
        }
    }

    /// The last two minutes, newest on the right.
    private func graph(_ values: [Double], in rect: NSRect, color: NSColor) {
        let step = rect.width / 59
        let line = NSBezierPath()
        for (index, value) in values.enumerated() {
            let point = NSPoint(x: rect.maxX - CGFloat(values.count - 1 - index) * step, y: rect.maxY - 3 - (rect.height - 6) * min(1, max(0, value)))
            index == 0 ? line.move(to: point) : line.line(to: point)
        }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0, dy: -6).offsetBy(dx: 0, dy: -6), xRadius: 9, yRadius: 9).addClip()
        if let area = line.copy() as? NSBezierPath {
            area.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
            area.line(to: NSPoint(x: rect.maxX - CGFloat(values.count - 1) * step, y: rect.maxY))
            area.close()
            color.withAlphaComponent(0.12).setFill()
            area.fill()
        }
        line.lineWidth = 1.5
        line.lineJoinStyle = .round
        color.withAlphaComponent(0.8).setStroke()
        line.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawLimits(_ inner: CGFloat) {
        heading("LIMITS USED", y: limitsTop)
        let shown = store.limits.shown
        guard !shown.isEmpty else {
            let text = store.limits.refreshing ? "Reading limits…" : "No limits to show. Sign in to claude, codex or agy to see them here."
            Draw.text(text, in: NSRect(x: Self.margin, y: limitsTop + 26, width: inner, height: 18), font: Theme.ui(12), color: Theme.textDim)
            return
        }
        let now = Date()
        let grid = columns(inner, minimum: 240, most: 3)
        for (index, limits) in shown.enumerated() {
            let rect = NSRect(x: Self.margin + CGFloat(index % grid.count) * (grid.width + Self.gap), y: limitsTop + 24 + CGFloat(index / grid.count) * (limitsHeight + Self.gap), width: grid.width, height: limitsHeight)
            panel(rect)
            Draw.text(limits.agent, in: NSRect(x: rect.minX + 14, y: rect.minY + 11, width: 120, height: 17), font: Theme.ui(13, .semibold), color: Theme.text)
            let age = now.timeIntervalSince(limits.asOf)
            Draw.text(age < 90 ? "just now" : TimeFormat.short(age) + " ago", in: NSRect(x: rect.maxX - 134, y: rect.minY + 13, width: 120, height: 14), font: Theme.ui(10.5), color: Theme.textFaint, alignment: .right)
            for (row, window) in limits.windows.enumerated() {
                let y = rect.minY + 36 + CGFloat(row) * 32
                var value = "\(Int((window.used(at: now) * 100).rounded()))%"
                if window.hasReset(at: now) {
                    value += "  has reset"
                } else if let reset = window.resetsAt {
                    value += "  resets in " + TimeFormat.short(reset.timeIntervalSince(now))
                }
                let font = Theme.digits(11)
                let valueWidth = Draw.width(of: value, font: font) + 2
                Draw.text(value, in: NSRect(x: rect.maxX - 14 - valueWidth, y: y, width: valueWidth, height: 15), font: font, color: Theme.text, alignment: .right)
                Draw.text(window.label, in: NSRect(x: rect.minX + 14, y: y, width: max(0, rect.width - 36 - valueWidth), height: 15), font: Theme.ui(11), color: Theme.textDim)
                Draw.bar(window.used(at: now), in: NSRect(x: rect.minX + 14, y: y + 18, width: rect.width - 28, height: 5))
            }
        }
    }

    private func drawCard(_ entry: AgentEntry, _ index: Int) {
        let rect = cards[index]
        let focused = window?.firstResponder === self && index == selected
        panel(rect, highlighted: hovered == index, outline: focused ? Theme.accent.withAlphaComponent(0.7) : entry.state == .needsYou || entry.state == .error ? entry.state.color.withAlphaComponent(0.6) : nil)
        let x = rect.minX + 14, right = rect.maxX - 14
        Draw.projectMark(entry.project.identity, in: NSRect(x: x, y: rect.minY + 9, width: 22, height: 22), filled: entry.project === store.activeProject)
        let stateFont = Theme.digits(11, .medium)
        let state = entry.state == .stopped ? "stopped" : entry.state.label + " " + TimeFormat.short(Date().timeIntervalSince(entry.pane.statusSince))
        let stateWidth = Draw.width(of: state, font: stateFont) + 2
        Draw.text(state, in: NSRect(x: right - stateWidth, y: rect.minY + 13, width: stateWidth, height: 15), font: stateFont, color: entry.state.color, alignment: .right)
        Draw.statusDot(entry.state.paneStatus, failed: entry.state == .error, center: NSPoint(x: right - stateWidth - 9, y: rect.minY + 20), pulse: store.pulse)
        Draw.text(entry.project.name, in: NSRect(x: x + 30, y: rect.minY + 11, width: max(0, right - stateWidth - 22 - x - 30), height: 17), font: Theme.ui(13, .semibold), color: Theme.color(of: entry.project.identity))
        Draw.text(entry.pane.activity, in: NSRect(x: x, y: rect.minY + 36, width: right - x, height: 16), font: Theme.ui(12), color: Theme.textDim)
        let load = entry.load
        let loadWidth = load.isEmpty ? 0 : Draw.width(of: load, font: Theme.digits(11)) + 2
        Draw.text(load, in: NSRect(x: right - loadWidth, y: rect.minY + 61, width: loadWidth, height: 15), font: Theme.digits(11), color: Theme.textDim, alignment: .right)
        let identity = entry.name + (entry.project.branch.map { "  ⎇ " + $0 } ?? "")
        Draw.text(identity, in: NSRect(x: x, y: rect.minY + 61, width: max(0, right - x - loadWidth - 10), height: 15), font: Theme.ui(11), color: Theme.textFaint)
    }
}
