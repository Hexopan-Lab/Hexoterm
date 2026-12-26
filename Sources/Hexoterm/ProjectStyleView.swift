import AppKit
import HexotermKit

/// The popover that gives a project its color and icon. Every click or arrow key shows at once in the window behind it.
final class ProjectStyleView: FlippedView {
    private let project: Project
    private unowned let store: WorkspaceStore
    var onClose: (() -> Void)?
    private let automatic = HoverButton(title: "Pick for Me")

    private static let margin: CGFloat = 16
    private static let columns = 8
    private static let cell: CGFloat = 32
    private static let colorsTop: CGFloat = 44
    private static let iconsTop: CGFloat = 82
    private static let width = margin * 2 + cell * CGFloat(columns)

    init(project: Project, store: WorkspaceStore) {
        self.project = project
        self.store = store
        let rows = (ProjectIcon.all.count + Self.columns - 1) / Self.columns
        let bottom = Self.iconsTop + CGFloat(rows) * Self.cell
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: bottom + 48))
        wantsLayer = true
        layer?.backgroundColor = Theme.card.cgColor
        automatic.filled = true
        automatic.toolTip = "A color and icon no other project has"
        automatic.frame = NSRect(x: Self.margin, y: bottom + 10, width: Self.width - Self.margin * 2, height: 26)
        automatic.onClick = { [weak self] in
            guard let self else { return }
            store.setAutomaticIdentity(of: project)
            needsDisplay = true
        }
        addSubview(automatic)
        setAccessibilityLabel("Color and icon of \(project.name)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }

    private func colorCenter(_ index: Int) -> NSPoint {
        let step = (Self.width - Self.margin * 2) / CGFloat(ProjectColor.allCases.count)
        return NSPoint(x: Self.margin + step * (CGFloat(index) + 0.5), y: Self.colorsTop + 14)
    }

    private func iconRect(_ index: Int) -> NSRect {
        NSRect(x: Self.margin + CGFloat(index % Self.columns) * Self.cell, y: Self.iconsTop + CGFloat(index / Self.columns) * Self.cell, width: Self.cell, height: Self.cell).insetBy(dx: 2, dy: 2)
    }

    private func set(color: ProjectColor? = nil, icon: ProjectIcon? = nil) {
        store.setIdentity(ProjectIdentity(color: color ?? project.identity.color, icon: icon ?? project.identity.icon), of: project)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let colors = ProjectColor.allCases
        if let index = colors.indices.first(where: { hypot(colorCenter($0).x - point.x, colorCenter($0).y - point.y) < 13 }) {
            set(color: colors[index])
        } else if let index = ProjectIcon.all.indices.first(where: { iconRect($0).contains(point) }) {
            set(icon: ProjectIcon.all[index])
        }
    }

    /// Left and right change the color, up and down the icon.
    override func keyDown(with event: NSEvent) {
        let colors = ProjectColor.allCases, icons = ProjectIcon.all
        func step<Value: Equatable>(_ all: [Value], _ current: Value, _ offset: Int) -> Value {
            all.firstIndex(of: current).flatMap { Switching.step(from: $0, by: offset, count: all.count) }.map { all[$0] } ?? current
        }
        switch event.keyCode {
        case 123: set(color: step(colors, project.identity.color, -1))
        case 124: set(color: step(colors, project.identity.color, 1))
        case 125: set(icon: step(icons, project.identity.icon, 1))
        case 126: set(icon: step(icons, project.identity.icon, -1))
        case 36, 53, 76: onClose?()
        default: super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let identity = project.identity
        Draw.projectMark(identity, in: NSRect(x: Self.margin, y: 12, width: 22, height: 22), filled: true)
        Draw.text(project.name, in: NSRect(x: Self.margin + 31, y: 14, width: 120, height: 18), font: Theme.ui(13, .semibold), color: Theme.text)
        Draw.text("←→ color  ↑↓ icon", in: NSRect(x: Self.width - Self.margin - 110, y: 16, width: 110, height: 14), font: Theme.ui(10), color: Theme.textDim, alignment: .right)
        for (index, color) in ProjectColor.allCases.enumerated() {
            let center = colorCenter(index), fill = NSColor(hex: color.hex(onDark: Theme.isDark))
            fill.setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)).fill()
            if color == identity.color {
                let ring = NSBezierPath(ovalIn: NSRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22))
                ring.lineWidth = 1.5
                fill.setStroke()
                ring.stroke()
            }
        }
        for (index, icon) in ProjectIcon.all.enumerated() {
            let rect = iconRect(index), chosen = icon == identity.icon
            if chosen {
                Draw.projectMark(identity, in: rect)
            } else {
                Draw.symbol(icon.symbol, size: 14, color: Theme.textDim, center: NSPoint(x: rect.midX, y: rect.midY))
            }
        }
    }
}
