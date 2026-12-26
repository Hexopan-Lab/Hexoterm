import HexotermKit
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case appearance, text, keyboard, agents

    var id: Self { self }

    var title: String {
        switch self {
        case .appearance: "Appearance"
        case .text: "Text"
        case .keyboard: "Keyboard"
        case .agents: "Agents & Sidebar"
        }
    }

    var symbol: String {
        switch self {
        case .appearance: "paintpalette"
        case .text: "textformat"
        case .keyboard: "keyboard"
        case .agents: "sparkles"
        }
    }
}

/// Connects the views to the store. Every change is written straight to the store, which saves it.
final class SettingsModel: ObservableObject {
    let store: WorkspaceStore
    @Published var page = SettingsPage.appearance
    // Not @State in the view: that is a macro the Command Line Tools cannot expand.
    @Published var hoveredPage: SettingsPage?
    var onChooseFont: (() -> Void)?

    init(store: WorkspaceStore) { self.store = store }

    func refresh() { objectWillChange.send() }

    func change(_ action: (WorkspaceStore) -> Void) {
        objectWillChange.send()
        action(store)
    }

    func binding<Value>(_ get: @escaping (WorkspaceStore) -> Value, _ set: @escaping (WorkspaceStore, Value) -> Void) -> Binding<Value> {
        Binding { get(self.store) } set: { value in self.change { set($0, value) } }
    }

    func binding<Value>(_ path: ReferenceWritableKeyPath<WorkspaceStore, Value>) -> Binding<Value> {
        binding({ $0[keyPath: path] }, { $0[keyPath: path] = $1 })
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color(Theme.border)).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(model.page.title)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color(Theme.text))
                        .accessibilityAddTraits(.isHeader)
                    switch model.page {
                    case .appearance: AppearancePage()
                    case .text: TextPage()
                    case .keyboard: KeyboardPage()
                    case .agents: AgentsPage()
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 34)
                .padding(.bottom, 28)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(model.page)
        }
        .frame(minWidth: 700, minHeight: 440)
        .background(Color(Theme.chrome))
        .ignoresSafeArea()
        .tint(Color(Theme.accent))
        .environment(\.colorScheme, Theme.isDark ? .dark : .light)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(SettingsPage.allCases) { page in
                PageButton(page: page, selected: page == model.page) { model.page = page }
            }
            Spacer()
        }
        .padding(.top, 52)
        .padding(.horizontal, 10)
        .frame(width: 190)
        .background(Color(Theme.sidebar))
    }
}

private struct PageButton: View {
    @EnvironmentObject private var model: SettingsModel
    let page: SettingsPage
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: page.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(selected ? Theme.accent : Theme.textDim))
                    .frame(width: 20)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .foregroundStyle(Color(selected ? Theme.text : Theme.textDim))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(Color(selected ? Theme.selected : page == model.hoveredPage ? Theme.hover : .clear), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { model.hoveredPage = $0 ? page : nil }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Pages

private struct AppearancePage: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsSection("Theme") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 14) {
                ForEach(Palette.all, id: \.id) { palette in
                    ThemeTile(palette: palette, selected: palette.id == model.store.themeID) {
                        model.change { $0.setTheme(palette.id) }
                    }
                }
            }
            .padding(14)
        }
        SettingsSection("App icon", note: "Shown in the Dock, also after you quit.") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 4)], spacing: 12) {
                ForEach(AppIcon.all, id: \.id) { icon in
                    IconTile(id: icon.id, name: icon.name, selected: icon.id == model.store.iconID) {
                        model.change { $0.setIcon(icon.id) }
                    }
                }
            }
            .padding(10)
        }
        SettingsSection("Window") {
            SettingsRow("Transparency", detail: Theme.isDark ? "Shows the desktop behind the window." : "Light themes stay almost solid, so that dark text is easy to read.") {
                ValueSlider(value: model.binding(\.transparency) { $0.setTransparency($1) }, range: SavedState.transparencyRange, text: "\(Int((model.store.transparency * 100).rounded()))%", name: "Transparency")
            }
            RowDivider()
            SettingsRow("Blur", detail: "Softens what shows through.") {
                ValueSlider(value: model.binding(\.blurRadius) { $0.setBlurRadius($1) }, range: SavedState.blurRange, text: "\(Int(model.store.blurRadius.rounded()))", name: "Blur")
            }
            RowDivider()
            SettingsToggle("Activity line", detail: "A thin line moves along the top of a terminal while something runs in it.", isOn: model.binding(\.showActivityLine))
        }
    }
}

private struct TextPage: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsSection("Preview") {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    Text("~/code ").foregroundStyle(ansi(4))
                    Text("main ").foregroundStyle(ansi(5))
                    Text("❯ ").foregroundStyle(ansi(2))
                    Text("claude --continue")
                }
                Text("0O 1lI {} [] => != // the quick brown fox").foregroundStyle(Color(Theme.textDim))
            }
            .font(Font(model.store.font))
            .foregroundStyle(Color(Theme.terminalForeground))
            .lineLimit(1)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(Theme.terminalBackground))
        }
        SettingsSection("Font") {
            SettingsRow("Typeface", detail: model.store.font.displayName ?? model.store.font.fontName) {
                HStack(spacing: 8) {
                    if model.store.fontName != nil {
                        Button("Use Bundled") { model.change { $0.setFont(name: nil, size: $0.fontSize) } }
                    }
                    Button("Choose…") { model.onChooseFont?() }
                }
            }
            RowDivider()
            SettingsRow("Size", detail: "Also ⌘+ and ⌘- in the terminal.") {
                HStack(spacing: 6) {
                    TextField("Size", value: size, format: .number.precision(.fractionLength(0...1)))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 52)
                    Stepper("Size", value: size, in: SavedState.fontSizeRange, step: 1).labelsHidden()
                }
            }
            RowDivider()
            SettingsToggle("Thin strokes", detail: "Sharper text on Retina displays.", isOn: model.binding({ !$0.fontSmoothing }, { store, thin in
                if store.fontSmoothing == thin { store.toggleFontSmoothing() }
            }))
        }
    }

    private var size: Binding<Double> { model.binding(\.fontSize) { $0.setFont(name: $0.fontName, size: $1) } }
    private func ansi(_ index: Int) -> Color { Color(NSColor(hex: Theme.current.ansi[index])) }
}

private struct KeyboardPage: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsSection {
            SettingsToggle("Use Option as Meta key", detail: "Turn off to type characters that need the Option key.", isOn: model.binding(\.optionAsMeta))
            RowDivider()
            SettingsToggle("Shift+Tab switches to the next tab", detail: "Turn off to keep Shift+Tab for the agent, such as Claude Code's mode switch.", isOn: model.binding(\.shiftTabSwitchesTabs))
        }
    }
}

private struct AgentsPage: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsSection("Agents") {
            SettingsToggle("Continue agents when their tab is reopened", detail: "Picks up the last conversation in that folder.", isOn: model.binding(\.resumeAgents))
        }
        SettingsSection("Sidebar") {
            SettingsToggle("System load", detail: "CPU, GPU, memory and network.", isOn: model.binding(\.showMonitor))
            RowDivider()
            SettingsToggle("Plan limits", detail: "Reads Claude Code's local file and asks the codex and agy tools every 5 minutes.", isOn: model.binding(\.showLimits))
        }
    }
}

// MARK: Pieces

private extension SettingsModel {
    /// For values the store exposes read-only next to a setter.
    func binding<Value>(_ path: KeyPath<WorkspaceStore, Value>, _ set: @escaping (WorkspaceStore, Value) -> Void) -> Binding<Value> {
        binding({ $0[keyPath: path] }, set)
    }
}

// The pieces watch the model so that they redraw in the new colors when the theme changes.

private struct SettingsSection<Content: View>: View {
    @EnvironmentObject private var model: SettingsModel
    let title: String?
    let note: String?
    let content: Content

    init(_ title: String? = nil, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(Theme.text))
                    Spacer()
                    if let note { Text(note).font(.system(size: 11)).foregroundStyle(Color(Theme.textDim)) }
                }
                .padding(.horizontal, 2)
            }
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity)
                .background(Color(Theme.card).opacity(0.55))
                .clipShape(.rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(Theme.border)) }
        }
    }
}

private struct SettingsRow<Control: View>: View {
    @EnvironmentObject private var model: SettingsModel
    let title: String
    let detail: String
    let control: Control

    init(_ title: String, detail: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13)).foregroundStyle(Color(Theme.text))
                Text(detail).font(.system(size: 11)).foregroundStyle(Color(Theme.textDim)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct SettingsToggle: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    init(_ title: String, detail: String, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct ValueSlider: View {
    @EnvironmentObject private var model: SettingsModel
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: String
    let name: String

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $value, in: range).controlSize(.small).frame(width: 190).accessibilityLabel(name)
            Text(text).font(.system(size: 12).monospacedDigit()).foregroundStyle(Color(Theme.textDim)).frame(width: 36, alignment: .trailing)
        }
    }
}

private struct RowDivider: View {
    @EnvironmentObject private var model: SettingsModel
    var body: some View { Rectangle().fill(Color(Theme.border)).frame(height: 1).padding(.leading, 14) }
}

/// A miniature terminal in the theme's own colors.
private struct ThemeTile: View {
    @EnvironmentObject private var model: SettingsModel
    let palette: Palette
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text("❯").foregroundStyle(color(palette.accent))
                        Text("claude").foregroundStyle(color(palette.foreground))
                        RoundedRectangle(cornerRadius: 1).fill(color(palette.cursor)).frame(width: 2, height: 11)
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    Spacer(minLength: 0)
                    HStack(spacing: 5) {
                        ForEach(1..<7) { Circle().fill(color(palette.ansi[$0])).frame(width: 7, height: 7) }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 66)
                .background(color(palette.background), in: .rect(cornerRadius: 9))
                .overlay { SelectionOutline(selected: selected, radius: 9) }
                Text(palette.name)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Color(selected ? Theme.text : Theme.textDim))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func color(_ hex: UInt32) -> Color { Color(NSColor(hex: hex)) }
}

private struct IconTile: View {
    @EnvironmentObject private var model: SettingsModel
    let id: String
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(nsImage: AppIcons.image(id) ?? NSImage())
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 76, height: 76)
                    .padding(3)
                    .overlay { if selected { SelectionOutline(selected: true, radius: 16) } }
                Text(name)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Color(selected ? Theme.text : Theme.textDim))
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SelectionOutline: View {
    @EnvironmentObject private var model: SettingsModel
    let selected: Bool
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .strokeBorder(Color(selected ? Theme.accent : Theme.border), lineWidth: selected ? 2 : 1)
    }
}
