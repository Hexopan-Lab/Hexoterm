import AppKit
import HexotermKit

/// The bottom of the sidebar: how much of each agent's plan is used, then the load of the Mac. A click opens the overview.
final class MetersView: FlippedView {
    unowned let store: WorkspaceStore
    var onClick: (() -> Void)?
    private var drawn: [String] = []

    private static let rowHeight: CGFloat = 19

    init(store: WorkspaceStore) {
        self.store = store
        super.init(frame: .zero)
        toolTip = "Show the overview"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { onClick?() }

    private struct Row {
        var label: String
        var fraction: Double?
        var value: String
    }

    var desiredHeight: CGFloat {
        let limits = store.showLimits ? store.limits.shown.count : 0
        let meters = store.showMonitor ? 4 : 0
        guard limits + meters > 0 else { return 0 }
        return CGFloat(limits + meters) * Self.rowHeight + (limits > 0 ? 22 : 0) + (limits > 0 && meters > 0 ? 8 : 0) + 12
    }

    private var limitRows: [Row] {
        guard store.showLimits else { return [] }
        let now = Date()
        return store.limits.shown.compactMap { limits in
            guard let window = limits.tightest(at: now) else { return nil }
            var value = "\(Int((window.used(at: now) * 100).rounded()))%"
            if window.hasReset(at: now) {
                value += " · reset"
            } else if let reset = window.resetsAt {
                value += " · " + TimeFormat.short(reset.timeIntervalSince(now))
            }
            return Row(label: limits.agent, fraction: window.used(at: now), value: value)
        }
    }

    private var meterRows: [Row] {
        guard store.showMonitor else { return [] }
        let stats = store.monitor.stats
        let total = Int((Double(stats.memoryTotal) / 1_073_741_824).rounded())
        return [
            Row(label: "CPU", fraction: stats.cpu, value: "\(Int((stats.cpu * 100).rounded()))%"),
            Row(label: "GPU", fraction: stats.gpu ?? 0, value: stats.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"),
            Row(label: "RAM", fraction: stats.memoryFraction, value: String(format: "%.1f / %d GB", Double(stats.memoryUsed) / 1_073_741_824, total)),
            Row(label: "NET", fraction: nil, value: "↓ \(ByteFormat.rate(stats.download))   ↑ \(ByteFormat.rate(stats.upload))"),
        ]
    }

    func refresh() {
        let now = (limitRows + meterRows).map { $0.label + $0.value }
        if now != drawn {
            drawn = now
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let limits = limitRows, meters = meterRows
        var y: CGFloat = 4
        if !limits.isEmpty {
            Draw.text("LIMITS USED", in: NSRect(x: 16, y: y, width: bounds.width - 32, height: 14), font: Theme.ui(10, .semibold), color: Theme.textFaint)
            y += 22
            for row in limits {
                draw(row, y: y)
                y += Self.rowHeight
            }
            if !meters.isEmpty { y += 8 }
        }
        for row in meters {
            draw(row, y: y)
            y += Self.rowHeight
        }
    }

    private func draw(_ row: Row, y: CGFloat) {
        Draw.text(row.label, in: NSRect(x: 16, y: y, width: 44, height: 14), font: Theme.ui(10.5, .medium), color: Theme.textDim)
        let barX: CGFloat = 60
        let valueWidth: CGFloat = row.fraction == nil ? bounds.width - barX - 16 : 92
        if let fraction = row.fraction {
            let width = bounds.width - barX - valueWidth - 22
            if width > 12 { Draw.bar(fraction, in: NSRect(x: barX, y: y + 5, width: width, height: 4)) }
        }
        Draw.text(row.value, in: NSRect(x: bounds.width - 16 - valueWidth, y: y - 1, width: valueWidth, height: 15), font: Theme.digits(11), color: Theme.textDim, alignment: .right)
    }
}
