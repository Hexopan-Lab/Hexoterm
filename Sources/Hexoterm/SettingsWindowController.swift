import AppKit
import HexotermKit
import SwiftUI

/// The Settings window (⌘,): a page list on the left and the chosen page on the right. The look is in SettingsView.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model: SettingsModel

    init(store: WorkspaceStore) {
        model = SettingsModel(store: store)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        model.onChooseFont = { [weak self] in self?.chooseFont() }
        window.contentView = NSHostingView(rootView: SettingsView().environmentObject(model))
        window.contentMinSize = NSSize(width: 700, height: 440)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(page: SettingsPage? = nil) {
        if let page { model.page = page }
        model.refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// The text size can also change from the menu while this window is open.
    func windowDidBecomeKey(_ notification: Notification) { model.refresh() }

    private func chooseFont() {
        let manager = NSFontManager.shared
        manager.target = self
        manager.action = #selector(fontPanelChanged(_:))
        manager.setSelectedFont(model.store.font, isMultiple: false)
        manager.orderFrontFontPanel(self)
    }

    @objc private func fontPanelChanged(_ sender: NSFontManager) {
        let font = sender.convert(model.store.font)
        model.change { $0.setFont(name: font.fontName, size: Double(font.pointSize)) }
    }
}
