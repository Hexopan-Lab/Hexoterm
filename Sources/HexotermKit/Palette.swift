import Foundation

/// One color for each thing an agent can be doing.
public struct StateColors: Equatable, Sendable {
    public var working: UInt32
    public var needsYou: UInt32
    public var sleeping: UInt32
    public var stopped: UInt32
    public var error: UInt32

    public var all: [UInt32] { [working, needsYou, sleeping, stopped, error] }
}

/// The colors of one theme: window chrome plus the terminal palette.
public struct Palette: Sendable {
    public var id: String
    public var name: String
    public var isDark = true
    public var background: UInt32
    public var foreground: UInt32
    public var chrome: UInt32
    public var sidebar: UInt32
    public var card: UInt32
    public var border: UInt32
    public var text: UInt32
    public var textDim: UInt32
    public var textFaint: UInt32
    public var accent: UInt32
    public var cursor: UInt32
    public var selection: UInt32
    /// The 16 ANSI colors.
    public var ansi: [UInt32]
    /// Colors for what agents do. Themes without their own take them from the ANSI colors.
    var states: StateColors?

    /// The first one is the default.
    public static let all: [Palette] = [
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
        Palette(
            id: "ember", name: "Ember",
            background: 0x17100C, foreground: 0xF2E3D5, chrome: 0x17100C, sidebar: 0x100A07, card: 0x2A1E17, border: 0x3A2A20,
            text: 0xFBEFE4, textDim: 0xC4A994, textFaint: 0x94796A, accent: 0xFF8A4C, cursor: 0xFFA872, selection: 0x5A3420,
            ansi: [0x2A1E17, 0xFF7A6B, 0xA9CF7A, 0xFFC861, 0x7FB4F0, 0xE79BC8, 0x74D0C0, 0xE0CDBB,
                   0x94796A, 0xFF9C8F, 0xC2E396, 0xFFDA8F, 0xA5CCFA, 0xF3B8DA, 0x9BE4D7, 0xFFF6EC],
            states: StateColors(working: 0x7FB4F0, needsYou: 0xFFC861, sleeping: 0xA9CF7A, stopped: 0x94796A, error: 0xFF6A5C)
        ),
        Palette(
            id: "evergreen", name: "Evergreen",
            background: 0x0B1712, foreground: 0xDCEBE1, chrome: 0x0B1712, sidebar: 0x07100C, card: 0x162820, border: 0x20392D,
            text: 0xEAF6EE, textDim: 0xA0BFAD, textFaint: 0x6F8F7E, accent: 0x4FD69C, cursor: 0x7CE8B8, selection: 0x1F4D3A,
            ansi: [0x162820, 0xFF8080, 0x6FDB9A, 0xF2CE6B, 0x6DB5F5, 0xC9A2F2, 0x5FD9D0, 0xC9DDD0,
                   0x6F8F7E, 0xFFA3A3, 0x98EBB8, 0xFBE08F, 0x9ACDFB, 0xDDC0FA, 0x8FEAE3, 0xF4FCF7],
            states: StateColors(working: 0x6DB5F5, needsYou: 0xF2CE6B, sleeping: 0x6FDB9A, stopped: 0x6F8F7E, error: 0xFF7070)
        ),
        Palette(
            id: "abyss", name: "Abyss",
            background: 0x04181F, foreground: 0xD5EAF0, chrome: 0x04181F, sidebar: 0x031116, card: 0x0D2A34, border: 0x153B48,
            text: 0xE6F6FA, textDim: 0x93B8C4, textFaint: 0x658B98, accent: 0x2ED3E0, cursor: 0x6BE6EF, selection: 0x12495A,
            ansi: [0x0D2A34, 0xFF7B7B, 0x6ADFA6, 0xFFD166, 0x62B0FF, 0xBFA0FF, 0x3FDCE8, 0xC3DCE4,
                   0x658B98, 0xFF9F9F, 0x94EFC3, 0xFFE094, 0x93C9FF, 0xD5BFFF, 0x84ECF4, 0xF1FBFD],
            states: StateColors(working: 0x62B0FF, needsYou: 0xFFD166, sleeping: 0x6ADFA6, stopped: 0x658B98, error: 0xFF6E6E)
        ),
        Palette(
            id: "aubergine", name: "Aubergine",
            background: 0x1C1022, foreground: 0xEFE0F2, chrome: 0x1C1022, sidebar: 0x140A19, card: 0x301D39, border: 0x432A4E,
            text: 0xFAEFFC, textDim: 0xC3A6CB, textFaint: 0x957AA0, accent: 0xFF7AC6, cursor: 0xFFA3D8, selection: 0x5A2D66,
            ansi: [0x301D39, 0xFF7A90, 0x8FD98A, 0xFFCB6B, 0x82AEFF, 0xD69BFF, 0x74DAE0, 0xDCC8E1,
                   0x957AA0, 0xFF9FB0, 0xB0EAAC, 0xFFDD98, 0xA9C8FF, 0xE6BFFF, 0xA0EAEE, 0xFFF6FF],
            states: StateColors(working: 0x82AEFF, needsYou: 0xFFCB6B, sleeping: 0x8FD98A, stopped: 0x957AA0, error: 0xFF6B78)
        ),
        Palette(
            id: "signal", name: "Signal",
            background: 0x0C0C0C, foreground: 0xFFFFFF, chrome: 0x0C0C0C, sidebar: 0x000000, card: 0x1A1A1A, border: 0x333333,
            text: 0xFFFFFF, textDim: 0xC8C8C8, textFaint: 0x8C8C8C, accent: 0xFFE600, cursor: 0xFFE600, selection: 0x004A99,
            ansi: [0x262626, 0xFF6464, 0x4DFF6A, 0xFFE600, 0x5CB0FF, 0xFF80FF, 0x2BF5FF, 0xE6E6E6,
                   0x8C8C8C, 0xFF9090, 0x90FFA2, 0xFFF27A, 0x94CBFF, 0xFFB0FF, 0x90FAFF, 0xFFFFFF],
            states: StateColors(working: 0x5CB0FF, needsYou: 0xFFE600, sleeping: 0x4DFF6A, stopped: 0x8C8C8C, error: 0xFF5A5A)
        ),
        Palette(
            id: "graphite", name: "Graphite",
            background: 0x24272B, foreground: 0xD9DCE0, chrome: 0x1F2225, sidebar: 0x1A1C1F, card: 0x33373D, border: 0x3E434A,
            text: 0xECEEF0, textDim: 0xB4B9C0, textFaint: 0x8B919A, accent: 0xC4D36A, cursor: 0xD6E38A, selection: 0x465064,
            ansi: [0x33373D, 0xE58A84, 0xA3C48A, 0xDDBE7C, 0x8DB3DB, 0xC0A3D3, 0x86C2C0, 0xC3C7CD,
                   0x8B919A, 0xF0A7A2, 0xBAD6A5, 0xEBD29B, 0xABC8E8, 0xD2BBE1, 0xA6D6D4, 0xF0F2F4],
            states: StateColors(working: 0x8DB3DB, needsYou: 0xE9C46A, sleeping: 0xA3C48A, stopped: 0x8B919A, error: 0xF07F78)
        ),
        Palette(
            id: "fjord", name: "Fjord",
            background: 0x20303A, foreground: 0xDCE6EA, chrome: 0x1C2A33, sidebar: 0x17232A, card: 0x2D414D, border: 0x395160,
            text: 0xEDF4F6, textDim: 0xB3C5CE, textFaint: 0x869DA9, accent: 0xE5B08A, cursor: 0xF0C6A6, selection: 0x3F5D6E,
            ansi: [0x2D414D, 0xE8918C, 0xA2CBA0, 0xE4C88A, 0x8CBBE3, 0xC5ABDB, 0x8BCBCB, 0xC5D3DA,
                   0x869DA9, 0xF2ADA8, 0xBADCB8, 0xF0D8A6, 0xACD0EE, 0xD8C3E9, 0xABDDDD, 0xF1F7F9],
            states: StateColors(working: 0x8CBBE3, needsYou: 0xF0CB7A, sleeping: 0xA2CBA0, stopped: 0x869DA9, error: 0xF2837C)
        ),
        Palette(
            id: "rosewood", name: "Rosewood",
            background: 0x2B1D22, foreground: 0xEEDFE2, chrome: 0x25181D, sidebar: 0x1E1317, card: 0x3E2B32, border: 0x4F3841,
            text: 0xF8EDEF, textDim: 0xD0B4BB, textFaint: 0xA3868E, accent: 0xF0A0B0, cursor: 0xF7BDC9, selection: 0x66404D,
            ansi: [0x3E2B32, 0xF08C8C, 0xADC892, 0xE6C384, 0x93B4DC, 0xD0A4D0, 0x92C4BE, 0xDACACD,
                   0xA3868E, 0xF7ABAB, 0xC5DBAD, 0xF1D6A2, 0xB2CBEA, 0xE2BFE2, 0xB1D9D4, 0xFBF3F4],
            states: StateColors(working: 0x93B4DC, needsYou: 0xEFC676, sleeping: 0xADC892, stopped: 0xA3868E, error: 0xF47C7C)
        ),
        Palette(
            id: "daylight", name: "Daylight", isDark: false,
            background: 0xFFFFFF, foreground: 0x1F2328, chrome: 0xF6F8FA, sidebar: 0xEEF1F5, card: 0xFFFFFF, border: 0xD5DAE1,
            text: 0x14181D, textDim: 0x4A5260, textFaint: 0x667080, accent: 0x0A5FD8, cursor: 0x0A5FD8, selection: 0xBBD6FB,
            ansi: [0x24292F, 0xC4242B, 0x1A7434, 0x855800, 0x0A5FD8, 0x8035C9, 0x0B7285, 0x57606A,
                   0x667080, 0xB01E25, 0x15692D, 0x7A5000, 0x0B55BF, 0x7229B8, 0x096577, 0x32383F],
            states: StateColors(working: 0x0A5FD8, needsYou: 0x935C00, sleeping: 0x1A7434, stopped: 0x667080, error: 0xC81E28)
        ),
        Palette(
            id: "paper", name: "Paper", isDark: false,
            background: 0xFAF5EA, foreground: 0x33302A, chrome: 0xF4EDDD, sidebar: 0xEDE5D2, card: 0xFFFCF4, border: 0xD9CFB8,
            text: 0x26231E, textDim: 0x5C5546, textFaint: 0x6F6756, accent: 0xA93D19, cursor: 0xA93D19, selection: 0xE8D5A8,
            ansi: [0x33302A, 0xB3261E, 0x456511, 0x7C5100, 0x1D5FA8, 0x8A3B8F, 0x0F6B68, 0x635C4D,
                   0x6F6756, 0xA01F18, 0x3C590D, 0x6E4700, 0x174F8E, 0x7A317F, 0x0B5B58, 0x3E3A32],
            states: StateColors(working: 0x1D5FA8, needsYou: 0x985000, sleeping: 0x456511, stopped: 0x6F6756, error: 0xB8201A)
        ),
    ]

    public static func named(_ id: String) -> Palette { all.first { $0.id == id } ?? all[0] }
}

extension Palette {
    public var stateColors: StateColors {
        states ?? StateColors(working: ansi[4], needsYou: ansi[isDark ? 11 : 3], sleeping: ansi[2], stopped: textFaint, error: ansi[1])
    }

    /// How solid the window is for a transparency setting. Never fully clear, so that text stays readable; dark text needs
    /// a light background behind it whatever the desktop looks like, so light themes stay almost solid.
    public func opacity(forTransparency transparency: Double) -> Double {
        max(isDark ? 0.04 : 0.88, 1 - transparency)
    }
}

/// The WCAG contrast ratio of two colors, from 1 (the same) to 21 (black on white).
public enum Contrast {
    public static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first), b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
