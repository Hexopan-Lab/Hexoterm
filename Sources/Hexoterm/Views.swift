import AppKit
import HexotermKit

class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Lets clicks through to whatever is underneath.
final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

enum Draw {
    static func text(_ string: String, in rect: NSRect, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.alignment = alignment
        (string as NSString).draw(
            with: rect,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        )
    }

    static func width(of string: String, font: NSFont) -> CGFloat {
        ceil((string as NSString).size(withAttributes: [.font: font]).width)
    }

    /// The status dot. Working agents get a halo that alternates with pulse; nil draws a hollow "not started" ring.
    static func statusDot(_ status: PaneStatus?, failed: Bool = false, center: NSPoint, pulse: Bool) {
        let color = failed ? Theme.error : Theme.color(for: status)
        guard let status else {
            let ring = NSBezierPath(ovalIn: NSRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            ring.lineWidth = 1.2
            color.setStroke()
            ring.stroke()
            return
        }
        if status == .working || status == .attention {
            let radius: CGFloat = status == .working && pulse ? 7 : 6
            color.withAlphaComponent(status == .working && pulse ? 0.18 : 0.30).setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)).fill()
        }
        let radius: CGFloat = status == .shell ? 2.5 : 3.5
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)).fill()
    }

    private static var symbols: [String: NSImage] = [:]

    /// A tinted SF Symbol, centered on a point.
    static func symbol(_ name: String, size: CGFloat, color: NSColor, center: NSPoint) {
        let key = "\(name) \(size) \(color)"
        if symbols[key] == nil {
            // Themes and projects use few colors; this only guards against growing forever.
            if symbols.count > 500 { symbols = [:] }
            let found = NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)
            guard let shape = found?.withSymbolConfiguration(.init(pointSize: size, weight: .semibold)) else { return }
            // Colored as one shape: a palette color would also fill the parts that are meant to stay see-through.
            symbols[key] = NSImage(size: shape.size, flipped: false) { rect in
                shape.draw(in: rect)
                color.setFill()
                rect.fill(using: .sourceAtop)
                return true
            }
        }
        guard let image = symbols[key] else { return }
        let rect = NSRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2, width: image.size.width, height: image.size.height)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// The mark of a project: its icon on a square of its color, filled in for the project you are in.
    /// Square, so that it is never mistaken for a status dot.
    static func projectMark(_ project: ProjectIdentity, in rect: NSRect, filled: Bool = false) {
        let color = Theme.color(of: project)
        color.withAlphaComponent(filled ? 1 : Theme.isDark ? 0.20 : 0.14).setFill()
        NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.27, yRadius: rect.width * 0.27).fill()
        let ink = filled ? (Theme.isDark ? NSColor.black.withAlphaComponent(0.8) : .white) : color
        symbol(project.icon.symbol, size: (rect.width * 0.5).rounded(), color: ink, center: NSPoint(x: rect.midX, y: rect.midY))
    }

    static func bar(_ fraction: Double, in track: NSRect, color: NSColor? = nil) {
        let radius = track.height / 2
        Theme.selected.setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()
        let clamped = min(max(fraction, 0), 1)
        guard clamped > 0 else { return }
        (color ?? Theme.meter(clamped)).setFill()
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: max(track.height, track.width * clamped), height: track.height), xRadius: radius, yRadius: radius).fill()
    }

    static func checkbox(_ checked: Bool, center: NSPoint) {
        let box = NSBezierPath(roundedRect: NSRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14), xRadius: 4, yRadius: 4)
        guard checked else {
            Theme.textDim.setStroke()
            box.lineWidth = 1.2
            box.stroke()
            return
        }
        Theme.accent.setFill()
        box.fill()
        let mark = NSBezierPath()
        mark.move(to: NSPoint(x: center.x - 3.5, y: center.y + 0.5))
        mark.line(to: NSPoint(x: center.x - 1, y: center.y + 3))
        mark.line(to: NSPoint(x: center.x + 3.5, y: center.y - 3))
        mark.lineWidth = 1.8
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        Theme.sidebar.setStroke()
        mark.stroke()
    }

    static func closeGlyph(in rect: NSRect, color: NSColor) {
        let path = NSBezierPath()
        let inset = rect.insetBy(dx: rect.width / 2 - 3.5, dy: rect.height / 2 - 3.5)
        path.move(to: NSPoint(x: inset.minX, y: inset.minY))
        path.line(to: NSPoint(x: inset.maxX, y: inset.maxY))
        path.move(to: NSPoint(x: inset.maxX, y: inset.minY))
        path.line(to: NSPoint(x: inset.minX, y: inset.maxY))
        path.lineWidth = 1.3
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }
}

/// A flat text button that lights up under the pointer.
final class HoverButton: FlippedView {
    var title: String { didSet { needsDisplay = true } }
    var detail = "" { didSet { needsDisplay = true } }
    var font = Theme.ui(12, .medium)
    var alignment: NSTextAlignment = .center
    var filled = false
    /// Replaces the usual text color, for a button that removes something.
    var tint: NSColor? { didSet { needsDisplay = true } }
    var onClick: (() -> Void)?
    /// When set, the button shows this menu instead of calling onClick on a right click.
    var menuProvider: (() -> NSMenu)?
    private var hovered = false { didSet { needsDisplay = true } }

    init(title: String) {
        self.title = title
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

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = menuProvider?() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func draw(_ dirtyRect: NSRect) {
        if hovered || filled {
            (hovered ? Theme.selected : Theme.hover).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }
        let lineHeight = ceil(font.ascender - font.descender)
        let y = ((bounds.height - lineHeight) / 2).rounded()
        let inset: CGFloat = alignment == .center ? 2 : 10
        Draw.text(title, in: NSRect(x: inset, y: y, width: bounds.width - inset * 2, height: lineHeight + 2), font: font, color: tint ?? (hovered ? Theme.text : Theme.textDim), alignment: alignment)
        if !detail.isEmpty {
            Draw.text(detail, in: NSRect(x: inset, y: y, width: bounds.width - inset * 2, height: lineHeight + 2), font: font, color: Theme.textFaint, alignment: .right)
        }
    }
}

private final class MenuAction: NSObject {
    let handler: () -> Void
    init(handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }
}

/// A menu item that runs a closure.
func actionItem(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) -> NSMenuItem {
    let action = MenuAction(handler: handler)
    let item = NSMenuItem(title: title, action: enabled ? #selector(MenuAction.run) : nil, keyEquivalent: "")
    item.target = action
    item.representedObject = action
    return item
}

enum Prompt {
    static func text(title: String, message: String, value: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        let field = NSTextField(string: value)
        field.frame = NSRect(x: 0, y: 0, width: 300, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func confirm(title: String, message: String, action: String) -> Bool {
        if ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] != nil {
            // Diagnostics: nobody is there to answer.
            print("confirmed:", title, message.replacingOccurrences(of: "\n", with: " "))
            return true
        }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
