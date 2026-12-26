import AppKit
import HexotermKit

struct PaletteItem {
    var title: String
    var subtitle: String
    /// Nil hides the dot (commands); .some(nil) draws the "not started" ring.
    var status: PaneStatus??
    var failed = false
    /// The look of the project it belongs to; nil for commands.
    var identity: ProjectIdentity?
    var run: () -> Void
}

/// The ⌘P switcher: type a few letters of a project, tab or command and press Return.
final class PaletteView: FlippedView, NSTextFieldDelegate {
    private let items: [PaletteItem]
    private var filtered: [PaletteItem] = []
    private var selection = 0
    private var firstVisible = 0
    private let onClose: () -> Void

    private let card = FlippedView()
    private let field = NSTextField()
    private let list = PaletteListView()

    private static let rowHeight: CGFloat = 40
    private static let fieldHeight: CGFloat = 52
    private static let maxRows = 9

    init(items: [PaletteItem], onClose: @escaping () -> Void) {
        self.items = items
        self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.card.cgColor
        card.layer?.cornerRadius = 12
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.border.cgColor
        card.shadow = NSShadow()
        card.layer?.shadowColor = NSColor.black.cgColor
        card.layer?.shadowOpacity = 0.5
        card.layer?.shadowRadius = 24
        card.layer?.shadowOffset = CGSize(width: 0, height: -8)
        addSubview(card)

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = Theme.ui(17)
        field.textColor = Theme.text
        field.placeholderAttributedString = NSAttributedString(string: "Go to project, agent or command", attributes: [.font: Theme.ui(17), .foregroundColor: Theme.textFaint])
        field.delegate = self
        card.addSubview(field)

        list.onPick = { [weak self] row in
            guard let self else { return }
            selection = firstVisible + row
            runSelection()
        }
        card.addSubview(list)
        filter()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func activate() {
        window?.makeFirstResponder(field)
    }

    override func mouseDown(with event: NSEvent) {
        if !card.frame.contains(convert(event.locationInWindow, from: nil)) { onClose() }
    }

    override func layout() {
        super.layout()
        let rows = CGFloat(min(filtered.count, Self.maxRows))
        let width = min(620, max(280, bounds.width - 80))
        let height = Self.fieldHeight + rows * Self.rowHeight + (rows > 0 ? 8 : 0)
        card.frame = NSRect(x: ((bounds.width - width) / 2).rounded(), y: min(96, bounds.height * 0.15).rounded(), width: width, height: height)
        field.frame = NSRect(x: 18, y: 15, width: width - 36, height: 24)
        list.frame = NSRect(x: 0, y: Self.fieldHeight, width: width, height: rows * Self.rowHeight)
    }

    private func filter() {
        let query = field.stringValue.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            filtered = items
        } else {
            filtered = items.enumerated()
                .compactMap { index, item -> (Int, Int, PaletteItem)? in
                    // The title counts for more than the subtitle.
                    let title = Fuzzy.score(query, in: item.title).map { $0 + 500 }
                    let subtitle = Fuzzy.score(query, in: item.subtitle)
                    guard let score = [title, subtitle].compactMap(\.self).max() else { return nil }
                    return (score, index, item)
                }
                .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
                .map(\.2)
        }
        selection = 0
        firstVisible = 0
        refresh()
    }

    private func refresh() {
        if selection < firstVisible { firstVisible = selection }
        if selection >= firstVisible + Self.maxRows { firstVisible = selection - Self.maxRows + 1 }
        list.rows = Array(filtered.dropFirst(firstVisible).prefix(Self.maxRows))
        list.selected = selection - firstVisible
        list.needsDisplay = true
        needsLayout = true
    }

    private func runSelection() {
        guard filtered.indices.contains(selection) else { return }
        let item = filtered[selection]
        onClose()
        item.run()
    }

    func controlTextDidChange(_ notification: Notification) {
        filter()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            if !filtered.isEmpty { selection = (selection + 1) % filtered.count }
            refresh()
        case #selector(NSResponder.moveUp(_:)):
            if !filtered.isEmpty { selection = (selection - 1 + filtered.count) % filtered.count }
            refresh()
        case #selector(NSResponder.insertNewline(_:)):
            runSelection()
        case #selector(NSResponder.cancelOperation(_:)):
            onClose()
        default:
            return false
        }
        return true
    }
}

private final class PaletteListView: FlippedView {
    var rows: [PaletteItem] = []
    var selected = 0
    var onPick: ((Int) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let row = Int(convert(event.locationInWindow, from: nil).y / 40)
        if rows.indices.contains(row) { onPick?(row) }
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.border.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        for (index, item) in rows.enumerated() {
            let frame = NSRect(x: 0, y: CGFloat(index) * 40 + 4, width: bounds.width, height: 40)
            let color = item.identity.map(Theme.color)
            if index == selected {
                (color?.withAlphaComponent(0.18) ?? Theme.selected).setFill()
                NSBezierPath(roundedRect: frame.insetBy(dx: 8, dy: 1), xRadius: 8, yRadius: 8).fill()
            }
            // Everything lines up behind the project marks; commands have none.
            let x: CGFloat = 54
            if let identity = item.identity {
                Draw.projectMark(identity, in: NSRect(x: 20, y: frame.midY - 12, width: 24, height: 24), filled: index == selected)
            }
            let titleFont = Theme.ui(13, .medium)
            let titleWidth = min(Draw.width(of: item.title, font: titleFont), bounds.width * 0.6)
            Draw.text(item.title, in: NSRect(x: x, y: frame.minY + 11, width: titleWidth, height: 18), font: titleFont, color: Theme.text)
            let subtitleFont = Theme.ui(12)
            let dotRoom: CGFloat = item.status == nil ? 0 : 18
            let subtitleWidth = min(Draw.width(of: item.subtitle, font: subtitleFont) + 2, max(0, bounds.width - x - titleWidth - 12 - dotRoom - 22))
            let subtitleX = bounds.width - 22 - subtitleWidth
            Draw.text(item.subtitle, in: NSRect(x: subtitleX, y: frame.minY + 12, width: subtitleWidth, height: 16), font: subtitleFont, color: Theme.textFaint, alignment: .right)
            if let status = item.status { Draw.statusDot(status, failed: item.failed, center: NSPoint(x: subtitleX - 11, y: frame.midY), pulse: false) }
        }
    }
}
