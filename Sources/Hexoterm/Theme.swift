import AppKit
import CoreText
import HexotermKit
import SwiftTerm

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// The colors in use. Views read these while drawing, so switching themes is a redraw.
enum Theme {
    static var current = Palette.all[0]
    /// The Transparency setting: 0 is solid.
    static var transparency = 0.7
    /// How opaque the window chrome and terminal background are; below 1 the desktop shows through.
    static var opacity: CGFloat { CGFloat(current.opacity(forTransparency: transparency)) }

    static var isDark: Bool { current.isDark }
    static var terminalBackground: NSColor { NSColor(hex: current.background) }
    static var terminalForeground: NSColor { NSColor(hex: current.foreground) }
    static var chrome: NSColor { NSColor(hex: current.chrome) }
    /// Fills that let the window show through. Text and glyphs keep using the solid colors above.
    static var terminalFill: NSColor { terminalBackground.withAlphaComponent(opacity) }
    static var chromeFill: NSColor { chrome.withAlphaComponent(opacity) }
    static var sidebarFill: NSColor { sidebar.withAlphaComponent(opacity) }
    static var sidebar: NSColor { NSColor(hex: current.sidebar) }
    static var card: NSColor { NSColor(hex: current.card) }
    /// Hairlines are barely there: just enough to tell split panes apart.
    static var border: NSColor { (isDark ? NSColor.white : NSColor.black).withAlphaComponent(isDark ? 0.07 : 0.12) }
    static var text: NSColor { NSColor(hex: current.text) }
    static var textDim: NSColor { NSColor(hex: current.textDim) }
    static var textFaint: NSColor { NSColor(hex: current.textFaint) }
    static var accent: NSColor { NSColor(hex: current.accent) }
    static var destructive: NSColor { NSColor(hex: current.ansi[1]) }
    static var cursor: NSColor { NSColor(hex: current.cursor) }
    static var selection: NSColor { NSColor(hex: current.selection) }
    static var hover: NSColor { (isDark ? NSColor.white : NSColor.black).withAlphaComponent(isDark ? 0.05 : 0.04) }
    static var selected: NSColor { (isDark ? NSColor.white : NSColor.black).withAlphaComponent(isDark ? 0.10 : 0.08) }
    static var appearance: NSAppearance? { NSAppearance(named: isDark ? .darkAqua : .aqua) }

    static let barHeight: CGFloat = 38

    static var terminalPalette: [SwiftTerm.Color] {
        current.ansi.map { hex in
            SwiftTerm.Color(
                red: UInt16((hex >> 16) & 0xFF) * 257,
                green: UInt16((hex >> 8) & 0xFF) * 257,
                blue: UInt16(hex & 0xFF) * 257
            )
        }
    }

    static func color(for status: PaneStatus?) -> NSColor {
        let states = current.stateColors
        return switch status {
        case .attention: NSColor(hex: states.needsYou)
        case .working: NSColor(hex: states.working)
        case .idle: NSColor(hex: states.sleeping)
        case .running: NSColor(hex: current.ansi[5])
        case .shell, nil: NSColor(hex: states.stopped)
        }
    }

    /// An agent that says it failed.
    static var error: NSColor { NSColor(hex: current.stateColors.error) }

    static func color(of project: ProjectIdentity) -> NSColor { NSColor(hex: project.color.hex(onDark: isDark)) }

    /// Meters turn amber and then red as they fill up.
    static func meter(_ fraction: Double) -> NSColor {
        fraction >= 0.9 ? NSColor(hex: current.ansi[1]) : fraction >= 0.75 ? color(for: .attention) : NSColor(hex: current.ansi[6])
    }

    static func digits(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func ui(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }
}

enum AppIcons {
    static func image(_ id: String) -> NSImage? {
        Resources.directory("Icons/\(id).png").flatMap(NSImage.init(contentsOf:))
    }

    /// Shows the icon in the Dock now, and on the app itself so that it stays after quitting.
    static func apply(_ id: String, chosenNow: Bool = false) {
        guard let image = image(id) else { return }
        NSApp.applicationIconImage = image
        let bundle = Bundle.main.bundlePath
        guard bundle.hasSuffix(".app") else { return }
        // macOS keeps a custom icon in a file named "Icon\r". An update of the app removes it, so put it back at launch.
        let stamped = FileManager.default.fileExists(atPath: bundle + "/Icon\r")
        let custom = id != SavedState.defaultIcon
        if chosenNow || stamped != custom {
            NSWorkspace.shared.setIcon(custom ? image : nil, forFile: bundle)
        }
    }
}

enum Resources {
    /// Finds a resource folder in the app bundle, or in the repository when run with swift run.
    static func directory(_ name: String) -> URL? {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL { candidates.append(resources.appendingPathComponent(name)) }
        var directory = Bundle.main.executableURL?.deletingLastPathComponent()
        for _ in 0..<6 {
            guard let current = directory else { break }
            candidates.append(current.appendingPathComponent("Resources/" + name))
            candidates.append(current.appendingPathComponent("Assets/" + name))
            directory = current.deletingLastPathComponent()
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }
}

enum Fonts {
    /// The font of iTerm2's default profile, if iTerm2 is set up on this Mac.
    static func iTermDefault() -> (name: String, size: Double)? {
        guard let profiles = UserDefaults(suiteName: "com.googlecode.iterm2")?.array(forKey: "New Bookmarks") as? [[String: Any]],
              let value = profiles.first?["Normal Font"] as? String,
              let parsed = SavedState.parseITermFont(value),
              NSFont(name: parsed.name, size: CGFloat(parsed.size)) != nil
        else { return nil }
        return parsed
    }

    static let bundledFamily = "JetBrainsMono Nerd Font Mono"
    private static var registered = false

    /// Registers the fonts shipped in the app bundle, or next to the package when run with swift run.
    private static func registerBundled() {
        guard !registered else { return }
        registered = true
        guard let fonts = Resources.directory("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil)
        else { return }
        for file in files where file.pathExtension.lowercased() == "ttf" {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }

    static func terminal(name: String?, size: Double) -> NSFont {
        registerBundled()
        let pointSize = CGFloat(size)
        if let name, !name.isEmpty {
            if let font = NSFont(name: name, size: pointSize) { return font }
            if let font = NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: pointSize) { return font }
        }
        return NSFontManager.shared.font(withFamily: bundledFamily, traits: [], weight: 5, size: pointSize)
            ?? NSFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
    }
}
