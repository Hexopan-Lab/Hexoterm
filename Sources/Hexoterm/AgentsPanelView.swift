import AppKit
import HexotermKit

/// What an agent is doing, in the words the sidebar monitor uses.
enum AgentState {
    case needsYou, error, running, sleeping, stopped

    var label: String {
        switch self {
        case .needsYou: "needs you"
        case .error: "error"
        case .running: "running"
        case .sleeping: "sleeping"
        case .stopped: "stopped"
        }
    }

    var priority: Int {
        switch self {
        case .needsYou: 4
        case .error: 3
        case .running: 2
        case .sleeping: 1
        case .stopped: 0
        }
    }

    var paneStatus: PaneStatus? {
        switch self {
        case .needsYou, .error: .attention
        case .running: .working
        case .sleeping: .idle
        case .stopped: nil
        }
    }

    var color: NSColor { self == .error ? Theme.error : paneStatus.map { Theme.color(for: $0) } ?? Theme.textFaint }
}

struct AgentEntry {
    let pane: TerminalPane
    let project: Project
    let state: AgentState

    var name: String { pane.agentName ?? pane.exitedAgent ?? "agent" }

    /// "12% · 640 MB" for the agent and every tool it started.
    var load: String {
        guard state != .stopped, pane.usage.memory > 0 else { return "" }
        return "\(Int((pane.usage.cpu * 100).rounded()))% · \(ByteFormat.memory(pane.usage.memory))"
    }
}

/// A small monitor of every agent in every project: how many run, sleep, wait for you or have stopped,
/// and a one-line note on what each is doing. Click an agent to go to it.
final class AgentsPanelView: FlippedView {
    static let headerHeight: CGFloat = 62
    static let rowHeight: CGFloat = 36

    unowned let store: WorkspaceStore
    private(set) var entries: [AgentEntry] = []
    private let scrollView = NSScrollView()
    private let list = FlippedView()
    private var rows: [AgentRowView] = []
    private var drawnSummary = ""

    init(store: WorkspaceStore) {
        self.store = store
        super.init(frame: .zero)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = list
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { false }

    var desiredHeight: CGFloat { Self.headerHeight + CGFloat(entries.count) * Self.rowHeight + (entries.isEmpty ? 0 : 6) }

    func count(_ state: AgentState) -> Int { entries.count { $0.state == state } }

    /// Every agent, the ones that need you first and otherwise in project order.
    static func entries(in store: WorkspaceStore) -> [AgentEntry] {
        var found: [(entry: AgentEntry, order: Int)] = []
        for project in store.projects {
            for pane in project.livePanes {
                if let state = pane.agentState { found.append((AgentEntry(pane: pane, project: project, state: state), found.count)) }
            }
        }
        return found.sorted { ($0.entry.state.priority, $1.order) > ($1.entry.state.priority, $0.order) }.map(\.entry)
    }

    /// Rebuilds the list from the live panes. Rows are reused so a click never destroys the row handling it.
    func refresh() {
        entries = Self.entries(in: store)
        let countChanged = rows.count != entries.count
        while rows.count > entries.count { rows.removeLast().removeFromSuperview() }
        while rows.count < entries.count {
            let row = AgentRowView(store: store)
            list.addSubview(row)
            rows.append(row)
        }
        for (index, entry) in entries.enumerated() {
            rows[index].entry = entry
            rows[index].refresh()
        }
        if countChanged { needsLayout = true }
        let summary = [AgentState.running, .sleeping, .needsYou, .stopped, .error].map { "\(count($0))" }.joined(separator: ",")
        if summary != drawnSummary {
            drawnSummary = summary
            needsDisplay = true
        }
    }

    override func layout() {
        super.layout()
        let top = Self.headerHeight
        scrollView.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
        list.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(CGFloat(rows.count) * Self.rowHeight, scrollView.frame.height))
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 0, y: CGFloat(index) * Self.rowHeight, width: bounds.width, height: Self.rowHeight)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        Draw.text("AGENTS  \(entries.count)", in: NSRect(x: 16, y: 6, width: bounds.width - 32, height: 14), font: Theme.ui(10, .semibold), color: Theme.textFaint)
        // Rare, so it only takes room when there are any.
        let failed = count(.error)
        if failed > 0 {
            let label = "\(failed) error\(failed == 1 ? "" : "s")", font = Theme.ui(11, .semibold)
            let width = Draw.width(of: label, font: font) + 2
            Draw.text(label, in: NSRect(x: bounds.width - 18 - width, y: 5, width: width, height: 15), font: font, color: Theme.error, alignment: .right)
        }
        guard !entries.isEmpty else {
            Draw.text("No agents running", in: NSRect(x: 16, y: 28, width: bounds.width - 32, height: 16), font: Theme.ui(11), color: Theme.textDim)
            return
        }
        let cells: [AgentState] = [.running, .sleeping, .needsYou, .stopped]
        let columnWidth = (bounds.width - 32) / 2
        for (index, state) in cells.enumerated() {
            let x = 16 + CGFloat(index % 2) * columnWidth
            let y = 26 + CGFloat(index / 2) * 17
            let number = count(state)
            let color = number > 0 ? state.color : Theme.textFaint
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: x, y: y + 4, width: 7, height: 7)).fill()
            Draw.text("\(number) \(state.label)", in: NSRect(x: x + 13, y: y, width: columnWidth - 14, height: 15), font: Theme.ui(11, number > 0 ? .medium : .regular), color: number > 0 ? Theme.text : Theme.textFaint)
        }
    }
}

final class AgentRowView: FlippedView {
    var entry: AgentEntry?
    unowned let store: WorkspaceStore
    private var hovered = false { didSet { needsDisplay = true } }
    private var drawn = ""

    /// Redraws only if what it shows has changed since last time.
    func refresh() {
        guard let entry else { return }
        let now = "\(entry.name)|\(entry.project.name)|\(entry.project.identity)|\(entry.state)|\(entry.pane.activity)|\(entry.load)|\(entry.state == .running && store.pulse)"
        if now != drawn {
            drawn = now
            needsDisplay = true
        }
    }

    init(store: WorkspaceStore) {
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
        if let pane = entry?.pane { store.reveal(pane) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let entry else { return }
        if hovered {
            Theme.hover.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 1), xRadius: 7, yRadius: 7).fill()
        }
        Draw.statusDot(entry.state.paneStatus, failed: entry.state == .error, center: NSPoint(x: 24, y: 13), pulse: store.pulse)
        let stateFont = Theme.ui(10, .medium)
        let stateWidth = Draw.width(of: entry.state.label, font: stateFont)
        Draw.text(entry.state.label, in: NSRect(x: bounds.width - 18 - stateWidth, y: 5, width: stateWidth + 2, height: 14), font: stateFont, color: entry.state.color, alignment: .right)
        let nameFont = Theme.ui(12, .semibold)
        let nameWidth = min(Draw.width(of: entry.name, font: nameFont), max(0, bounds.width - 70 - stateWidth))
        Draw.text(entry.name, in: NSRect(x: 38, y: 4, width: nameWidth + 2, height: 16), font: nameFont, color: Theme.text)
        let color = Theme.color(of: entry.project.identity)
        let projectX = 38 + nameWidth + 8
        let room = bounds.width - projectX - 17 - stateWidth - 24
        if room > 16 {
            Draw.symbol(entry.project.identity.icon.symbol, size: 9, color: color, center: NSPoint(x: projectX + 6, y: 12.5))
            Draw.text(entry.project.name, in: NSRect(x: projectX + 17, y: 5, width: room, height: 15), font: Theme.ui(11), color: color)
        }
        let loadFont = Theme.digits(10)
        let load = bounds.width < 200 ? "" : entry.load
        let loadWidth = load.isEmpty ? 0 : Draw.width(of: load, font: loadFont) + 2
        Draw.text(load, in: NSRect(x: bounds.width - 16 - loadWidth, y: 20, width: loadWidth, height: 14), font: loadFont, color: Theme.textFaint, alignment: .right)
        Draw.text(entry.pane.activity, in: NSRect(x: 38, y: 20, width: max(0, bounds.width - 60 - loadWidth), height: 14), font: Theme.ui(10.5), color: Theme.textDim)
    }
}
