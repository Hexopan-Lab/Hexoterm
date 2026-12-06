import AppKit
import HexotermKit

/// The Settings window (⌘,). Every control writes straight to the store, which saves it.
final class SettingsWindowController: NSWindowController, NSTextFieldDelegate {
    private let store: WorkspaceStore
    private let fontLabel = NSTextField(labelWithString: "")
    private let sizeField = NSTextField()
    private let sizeStepper = NSStepper()
    private let thinStrokes = NSButton(checkboxWithTitle: "Thin strokes (sharper text)", target: nil, action: nil)
    private let optionAsMeta = NSButton(checkboxWithTitle: "Use Option as Meta key", target: nil, action: nil)
    private let themePopup = NSPopUpButton()
    private let transparencySlider = NSSlider()
    private let transparencyLabel = NSTextField(labelWithString: "")
    private let blurSlider = NSSlider()
    private let blurLabel = NSTextField(labelWithString: "")
    private let shiftTab = NSButton(checkboxWithTitle: "Shift+Tab switches to the next tab", target: nil, action: nil)
    private let showMonitor = NSButton(checkboxWithTitle: "Show CPU, memory and network in the sidebar", target: nil, action: nil)

    init(store: WorkspaceStore) {
        self.store = store
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 330), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        super.init(window: window)

        func label(_ text: String) -> NSTextField {
            let field = NSTextField(labelWithString: text)
            field.alignment = .right
            field.textColor = .secondaryLabelColor
            return field
        }
        func note(_ text: String) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: 11)
            field.textColor = .tertiaryLabelColor
            return field
        }
        func button(_ title: String, _ action: Selector) -> NSButton {
            let button = NSButton(title: title, target: self, action: action)
            button.bezelStyle = .rounded
            return button
        }

        sizeField.delegate = self
        sizeField.alignment = .right
        sizeField.widthAnchor.constraint(equalToConstant: 48).isActive = true
        sizeStepper.minValue = SavedState.fontSizeRange.lowerBound
        sizeStepper.maxValue = SavedState.fontSizeRange.upperBound
        sizeStepper.increment = 1
        sizeStepper.target = self
        sizeStepper.action = #selector(sizeStepped)
        for (checkbox, action) in [(thinStrokes, #selector(toggleThinStrokes)), (optionAsMeta, #selector(toggleOption)), (shiftTab, #selector(toggleShiftTab)), (showMonitor, #selector(toggleMonitor))] {
            checkbox.target = self
            checkbox.action = action
        }

        themePopup.addItems(withTitles: Palette.all.map(\.name))
        themePopup.target = self
        themePopup.action = #selector(themeChanged)

        func sliderRow(_ slider: NSSlider, _ value: NSTextField, range: ClosedRange<Double>, action: Selector) -> NSStackView {
            slider.minValue = range.lowerBound
            slider.maxValue = range.upperBound
            slider.target = self
            slider.action = action
            slider.widthAnchor.constraint(equalToConstant: 200).isActive = true
            value.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
            let row = NSStackView(views: [slider, value])
            row.spacing = 8
            return row
        }
        let transparencyRow = sliderRow(transparencySlider, transparencyLabel, range: SavedState.transparencyRange, action: #selector(transparencyChanged))
        let blurRow = sliderRow(blurSlider, blurLabel, range: SavedState.blurRange, action: #selector(blurChanged))

        let fontRow = NSStackView(views: [fontLabel, button("Choose…", #selector(chooseFont)), button("Use Bundled", #selector(useBundledFont))])
        fontRow.spacing = 8
        let sizeRow = NSStackView(views: [sizeField, sizeStepper])
        sizeRow.spacing = 4

        let grid = NSGridView(views: [
            [label("Theme"), themePopup],
            [label("Transparency"), transparencyRow],
            [label("Blur"), blurRow],
            [NSGridCell.emptyContentView, note("Like iTerm: more transparency shows the desktop behind the window; blur softens it.")],
            [label("Font"), fontRow],
            [label("Size"), sizeRow],
            [NSGridCell.emptyContentView, thinStrokes],
            [label("Keyboard"), optionAsMeta],
            [NSGridCell.emptyContentView, note("Turn off to type characters that need the Option key.")],
            [NSGridCell.emptyContentView, shiftTab],
            [NSGridCell.emptyContentView, note("Off keeps Shift+Tab for the agent (Claude Code's mode switch).")],
            [label("Sidebar"), showMonitor],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 12
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show() {
        refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func refresh() {
        window?.appearance = Theme.appearance
        themePopup.selectItem(at: Palette.all.firstIndex { $0.id == store.themeID } ?? 0)
        transparencySlider.doubleValue = store.transparency
        transparencyLabel.stringValue = "\(Int((store.transparency * 100).rounded()))%"
        blurSlider.doubleValue = store.blurRadius
        blurLabel.stringValue = "\(Int(store.blurRadius.rounded()))"
        shiftTab.state = store.shiftTabSwitchesTabs ? .on : .off
        let font = store.font
        fontLabel.stringValue = font.displayName ?? font.fontName
        sizeField.stringValue = Self.sizeText(store.fontSize)
        sizeStepper.doubleValue = store.fontSize
        thinStrokes.state = store.fontSmoothing ? .off : .on
        optionAsMeta.state = store.optionAsMeta ? .on : .off
        showMonitor.state = store.showMonitor ? .on : .off
    }

    private static func sizeText(_ size: Double) -> String {
        size == size.rounded() ? "\(Int(size))" : String(format: "%.1f", size)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        if field === sizeField, let size = Double(field.stringValue.replacingOccurrences(of: ",", with: ".")) {
            store.setFont(name: store.fontName, size: size)
        }
        refresh()
    }

    @objc private func sizeStepped() {
        store.setFont(name: store.fontName, size: sizeStepper.doubleValue)
        refresh()
    }

    @objc private func themeChanged() {
        store.setTheme(Palette.all[max(0, themePopup.indexOfSelectedItem)].id)
        refresh()
    }

    @objc private func transparencyChanged() {
        store.setTransparency(transparencySlider.doubleValue)
        refresh()
    }

    @objc private func blurChanged() {
        store.setBlurRadius(blurSlider.doubleValue)
        refresh()
    }

    @objc private func toggleShiftTab() { store.shiftTabSwitchesTabs = shiftTab.state == .on }

    @objc private func toggleThinStrokes() { store.toggleFontSmoothing() }
    @objc private func toggleOption() { store.optionAsMeta = optionAsMeta.state == .on }
    @objc private func toggleMonitor() { store.showMonitor = showMonitor.state == .on }

    @objc private func useBundledFont() {
        store.setFont(name: nil, size: store.fontSize)
        refresh()
    }

    @objc private func chooseFont() {
        let manager = NSFontManager.shared
        manager.target = self
        manager.action = #selector(fontPanelChanged(_:))
        manager.setSelectedFont(store.font, isMultiple: false)
        manager.orderFrontFontPanel(self)
    }

    @objc private func fontPanelChanged(_ sender: NSFontManager) {
        let font = sender.convert(store.font)
        store.setFont(name: font.fontName, size: Double(font.pointSize))
        refresh()
    }
}
