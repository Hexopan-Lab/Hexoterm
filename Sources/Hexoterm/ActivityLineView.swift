import AppKit
import QuartzCore

/// The thin line that glides along the top of a terminal while something runs in it.
/// Core Animation moves it, so it costs the app nothing per frame.
final class ActivityLineView: NSView {
    static let height: CGFloat = 2

    private let glint = CAGradientLayer()
    private var animatedWidth: CGFloat = 0

    var color = Theme.accent { didSet { applyColor() } }

    var isRunning = false {
        didSet {
            guard isRunning != oldValue else { return }
            isHidden = !isRunning
            restart()
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        glint.startPoint = CGPoint(x: 0, y: 0.5)
        glint.endPoint = CGPoint(x: 1, y: 0.5)
        glint.locations = [0, 0.55, 0.85, 1]
        layer?.addSublayer(glint)
        isHidden = true
        applyColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func applyColor() {
        let accent = color
        let bright = Theme.isDark ? accent.blended(withFraction: 0.6, of: .white) ?? accent : accent
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = accent.withAlphaComponent(0.10).cgColor
        glint.colors = [accent.withAlphaComponent(0), accent, bright, accent.withAlphaComponent(0)].map(\.cgColor)
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        if bounds.width != animatedWidth { restart() }
    }

    private func restart() {
        glint.removeAllAnimations()
        animatedWidth = bounds.width
        guard isRunning, bounds.width > 0 else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let length = still ? bounds.width : max(120, bounds.width * 0.28)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glint.frame = CGRect(x: still ? 0 : -length, y: 0, width: length, height: Self.height)
        CATransaction.commit()
        guard !still else { return }
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -length / 2
        move.toValue = bounds.width + length / 2
        move.duration = 2.2
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        move.repeatCount = .infinity
        glint.add(move, forKey: "move")
    }
}
