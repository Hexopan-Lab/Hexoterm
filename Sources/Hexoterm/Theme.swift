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

/// The colors of one theme: window chrome plus the terminal palette.
struct Palette {
    var id: String
    var name: String
    var isDark = true
    var background: UInt32
    var foreground: UInt32
    var chrome: UInt32
    var sidebar: UInt32
    var card: UInt32
    var border: UInt32
    var text: UInt32
    var textDim: UInt32
    var textFaint: UInt32
    var accent: UInt32
    var cursor: UInt32
    var selection: UInt32
    /// The 16 ANSI colors.
    var ansi: [UInt32]

    /// The first one is the default; all are dark themes with their own tints.
    static let all: [Palette] = [
        Palette(
            id: SavedState.defaultTheme, name: "Hexo Blue",
            background: 0x040A26, foreground: 0xD6E4FA, chrome: 0x040A26, sidebar: 0x030719, card: 0x0B1638, border: 0x14245A,
            text: 0xE6F0FE, textDim: 0x8CA3CC, textFaint: 0x5A6E9C, accent: 0x5BA4F8, cursor: 0x86C0FF, selection: 0x163A8C,
            ansi: [0x0C1633, 0xFF6B8B, 0x5FE3B0, 0xFFCB6B, 0x5B9DFF, 0xA78BFA, 0x5CD6FF, 0xB9CBEA,
                   0x6076AD, 0xFF8FA8, 0x8BF2CB, 0xFFDD94, 0x8ABBFF, 0xC4B0FF, 0x94E6FF, 0xF0F7FF]
        ),
        Palette(
            id: "black", name: "Black",
            background: 0x000000, foreground: 0xE6E6E6, chrome: 0x000000, sidebar: 0x000000, card: 0x161616, border: 0x1C1C1C,
            text: 0xEDEDED, textDim: 0x9A9A9A, textFaint: 0x636363, accent: 0xD0D0D0, cursor: 0xFFFFFF, selection: 0x3A3A3A,
            ansi: [0x1A1B26, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6,
                   0x414868, 0xFF899D, 0xB9F27C, 0xFFC777, 0x8DB0FF, 0xC7A9FF, 0xA4DAFF, 0xC0CAF5]
        ),
        Palette(
            id: "hologram", name: "Hologram",
            background: 0x05070D, foreground: 0xD6E6F5, chrome: 0x05070D, sidebar: 0x05070D, card: 0x0E1420, border: 0x1A2436,
            text: 0xE4F1FF, textDim: 0x8FA6C0, textFaint: 0x566B85, accent: 0x3DE8FF, cursor: 0x3DE8FF, selection: 0x1C3A55,
            ansi: [0x111827, 0xFF5C8A, 0x4DF0B4, 0xFFC45C, 0x4FA8FF, 0xA77BFF, 0x3DE8FF, 0xB8CCE0,
                   0x3A4A63, 0xFF85A8, 0x85FFD0, 0xFFD98A, 0x85C4FF, 0xC5A6FF, 0x8CF3FF, 0xF0F8FF]
        ),
        Palette(
            id: "midnight-blue", name: "Midnight",
            background: 0x0D0F14, foreground: 0xD5D9E8, chrome: 0x0D0F14, sidebar: 0x0D0F14, card: 0x1A1D25, border: 0x262A35,
            text: 0xE6E8EE, textDim: 0x8F95A6, textFaint: 0x5B6072, accent: 0x7AA2F7, cursor: 0x7AA2F7, selection: 0x2E4A7D,
            ansi: [0x1A1B26, 0xF7768E, 0x9ECE6A, 0xE0AF68, 0x7AA2F7, 0xBB9AF7, 0x7DCFFF, 0xA9B1D6,
                   0x414868, 0xFF899D, 0xB9F27C, 0xFFC777, 0x8DB0FF, 0xC7A9FF, 0xA4DAFF, 0xC0CAF5]
        ),
        Palette(
            id: "mocha", name: "Mocha",
            background: 0x1E1E2E, foreground: 0xCDD6F4, chrome: 0x181825, sidebar: 0x11111B, card: 0x313244, border: 0x313244,
            text: 0xCDD6F4, textDim: 0xA6ADC8, textFaint: 0x6C7086, accent: 0xCBA6F7, cursor: 0xF5E0DC, selection: 0x45475A,
            ansi: [0x45475A, 0xF38BA8, 0xA6E3A1, 0xF9E2AF, 0x89B4FA, 0xF5C2E7, 0x94E2D5, 0xBAC2DE,
                   0x585B70, 0xF38BA8, 0xA6E3A1, 0xF9E2AF, 0x89B4FA, 0xF5C2E7, 0x94E2D5, 0xA6ADC8]
        ),
        Palette(
            id: "dracula", name: "Dracula",
            background: 0x282A36, foreground: 0xF8F8F2, chrome: 0x21222C, sidebar: 0x191A21, card: 0x343746, border: 0x44475A,
            text: 0xF8F8F2, textDim: 0xB4B7C9, textFaint: 0x6272A4, accent: 0xBD93F9, cursor: 0xF8F8F2, selection: 0x44475A,
            ansi: [0x21222C, 0xFF5555, 0x50FA7B, 0xF1FA8C, 0xBD93F9, 0xFF79C6, 0x8BE9FD, 0xF8F8F2,
                   0x6272A4, 0xFF6E6E, 0x69FF94, 0xFFFFA5, 0xD6ACFF, 0xFF92DF, 0xA4FFFF, 0xFFFFFF]
        ),
        Palette(
            id: "nord", name: "Nord",
            background: 0x2E3440, foreground: 0xD8DEE9, chrome: 0x292E39, sidebar: 0x242933, card: 0x3B4252, border: 0x3B4252,
            text: 0xECEFF4, textDim: 0xAEB7C7, textFaint: 0x6B7890, accent: 0x88C0D0, cursor: 0xD8DEE9, selection: 0x434C5E,
            ansi: [0x3B4252, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x88C0D0, 0xE5E9F0,
                   0x4C566A, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x8FBCBB, 0xECEFF4]
        ),
        Palette(
            id: "gruvbox", name: "Gruvbox",
            background: 0x282828, foreground: 0xEBDBB2, chrome: 0x1D2021, sidebar: 0x1D2021, card: 0x3C3836, border: 0x3C3836,
            text: 0xEBDBB2, textDim: 0xA89984, textFaint: 0x7C6F64, accent: 0x83A598, cursor: 0xEBDBB2, selection: 0x504945,
            ansi: [0x282828, 0xCC241D, 0x98971A, 0xD79921, 0x458588, 0xB16286, 0x689D6A, 0xA89984,
                   0x928374, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0xEBDBB2]
        ),
    ]

    static func named(_ id: String) -> Palette { all.first { $0.id == id } ?? all[0] }
}

/// The colors in use. Views read these while drawing, so switching themes is a redraw.
enum Theme {
    static var current = Palette.all[0]
    /// How opaque the window chrome and terminal background are; below 1 the desktop shows through.
    static var opacity: CGFloat = 0.3
    /// Transparency 0 is solid; the tint never goes fully clear so text stays readable.
    static func opacity(forTransparency transparency: Double) -> CGFloat { CGFloat(max(0.04, 1 - transparency)) }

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
    static var border: NSColor { NSColor.white.withAlphaComponent(0.07) }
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

    /// Status colors come from the theme's own ANSI colors so they sit well with it.
    static func color(for status: PaneStatus?) -> NSColor {
        switch status {
        case .attention: NSColor(hex: current.ansi[isDark ? 11 : 3])
        case .working: NSColor(hex: current.ansi[4])
        case .idle: NSColor(hex: current.ansi[2])
        case .running: NSColor(hex: current.ansi[5])
        case .shell, nil: textFaint
        }
    }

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

/// The app icons to choose from; scripts/make-icons.swift draws them.
enum AppIcons {
    static let all: [(id: String, name: String)] = [
        (SavedState.defaultIcon, "Agent Orbit"),
        ("hex-prompt", "Hex Prompt"),
        ("prompt-spark", "Prompt Spark"),
        ("cube", "Hex Cube"),
        ("parallel", "Parallel Sessions"),
    ]

    static func known(_ id: String) -> String { all.contains { $0.id == id } ? id : SavedState.defaultIcon }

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
