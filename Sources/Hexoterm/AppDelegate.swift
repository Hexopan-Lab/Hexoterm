import AppKit
import HexotermKit
import Quartz
import SwiftTerm

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var store: WorkspaceStore!
    private var controller: MainWindowController!
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = WorkspaceStore()
        controller = MainWindowController(store: store)
        AppIcons.apply(store.iconID)
        NSApp.mainMenu = buildMenu()
        if ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] != nil {
            // Diagnostics: come forward briefly, then hand the keyboard straight back.
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            Task {
                try? await Task.sleep(for: .milliseconds(250))
                NSApp.deactivate()
            }
        } else {
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        controller.focusActivePane()
        store.startSampling()
        // Shift+Tab walks through the tabs of the project. It is only taken when there is another tab to go to and a terminal
        // has the keyboard, so with a single tab Shift+Tab still reaches the agent (Claude Code uses it to change mode).
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 48, store.shiftTabSwitchesTabs,
                  event.modifierFlags.intersection([.command, .shift, .option, .control]) == .shift,
                  event.window === controller.window,
                  (store.activeProject?.tabs.count ?? 0) > 1,
                  controller.window?.firstResponder === store.activePane?.terminal else { return event }
            store.selectTab(offset: 1)
            return nil
        }
        runDiagnosticsIfRequested()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        controller?.window?.isVisible != true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller.showWindow(nil)
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.focusActivePane()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let busy = store.allPanes.count { $0.status != .shell }
        if busy > 0, ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] == nil {
            let message = "\(busy) terminal\(busy == 1 ? " is" : "s are") still running something." + (store.resumeAgents ? " Agents continue where they left off when you open their tab again." : "")
            guard Prompt.confirm(title: "Quit Hexoterm?", message: message, action: "Quit") else { return .terminateCancel }
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.shutDown()
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        for path in filenames {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue {
                store.addProject(path: path)
            }
        }
        sender.reply(toOpenOrPrint: .success)
    }

    /// HEXOTERM_SNAPSHOT=/path.png renders the window and prints hit-test results, then quits.
    private func runDiagnosticsIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] else { return }
        Task {
            let delay = ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_DELAY"].flatMap(Double.init) ?? 3
            try? await Task.sleep(for: .seconds(delay))
            for step in (ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_SCRIPT"] ?? "").split(separator: ",") {
                switch step {
                case "split-right": store.split(.horizontal)
                case "split-down": store.split(.vertical)
                case "new-tab": store.newTab()
                case "close-pane": store.activePane.map(store.closePane)
                case "zoom": store.toggleZoom()
                case "left": store.focusNeighbor(.left)
                case "up": store.focusNeighbor(.up)
                case "next-project": store.selectProject(offset: 1)
                case "prev-project": store.selectProject(offset: -1)
                case "prev-tab": store.selectTab(offset: -1)
                case "last-project": store.selectLastProject()
                case "next-agent": store.revealNextAgentInProject()
                case "next-attention": store.revealNextAttention()
                case "style": controller.showActiveProjectStyle()
                case _ where step.hasPrefix("look-"):
                    // Diagnostics: look-violet-flame gives the active project that color and icon.
                    let parts = step.split(separator: "-").map(String.init)
                    if let project = store.activeProject, parts.count == 3, let color = ProjectColor(rawValue: parts[1]), let icon = ProjectIcon.named(parts[2]) {
                        store.setIdentity(ProjectIdentity(color: color, icon: icon), of: project)
                    }
                case _ where step.hasPrefix("key-"):
                    // Diagnostics: key-l and key-J press ⌘L and ⇧⌘J through the menu.
                    let key = String(step.dropFirst(4)), shifted = key != key.lowercased()
                    let codes: [String: UInt16] = ["d": 2, "1": 18, "2": 19, "3": 20, "4": 21, "p": 35, "l": 37, "j": 38]
                    // Made from the key code, so that it carries the characters a real key press would.
                    let press = CGEvent(keyboardEventSource: nil, virtualKey: codes[key.lowercased()] ?? 0, keyDown: true)
                    press?.flags = shifted ? [.maskCommand, .maskShift] : .maskCommand
                    let event = press.flatMap(NSEvent.init(cgEvent:))
                    let start = ProcessInfo.processInfo.systemUptime
                    // The views of the window get a key before the menu does.
                    if let event, controller.window?.performKeyEquivalent(with: event) != true, NSApp.mainMenu?.performKeyEquivalent(with: event) != true { print("no menu item for", key) }
                    controller.window?.displayIfNeeded()
                    print("key", key, "took", String(format: "%.1f ms", (ProcessInfo.processInfo.systemUptime - start) * 1000))
                case "overview": store.toggleOverview()
                case "wait": try? await Task.sleep(for: .seconds(10))
                case "hide-sidebar": controller.toggleSidebar()
                case "add-projects":
                    // Diagnostics: add the folders listed in HEXOTERM_SNAPSHOT_PROJECTS (colon separated).
                    (ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_PROJECTS"] ?? "").split(separator: ":").forEach { store.addProject(path: String($0)) }
                case _ where step.hasPrefix("project-"):
                    if let number = Int(step.dropFirst(8)) { store.selectProject(at: number - 1) }
                case _ where step.hasPrefix("click-"):
                    // Diagnostics: click-120x300 clicks at that point, measured from the top left of the window.
                    let point = step.dropFirst(6).split(separator: "x").compactMap { Double($0) }
                    if point.count == 2 { controller.click(x: point[0], y: point[1]) }
                case "return": store.activePane?.terminal.send(txt: "\r")
                case _ where step.hasPrefix("cmdclick-") || step.hasPrefix("plainclick-"):
                    // Diagnostics: like click-, and says whether a picture opened.
                    let point = step.drop { $0 != "-" }.dropFirst().split(separator: "x").compactMap { Double($0) }
                    if point.count == 2 { controller.click(x: point[0], y: point[1], modifiers: step.hasPrefix("cmd") ? .command : []) }
                    try? await Task.sleep(for: .seconds(1))
                    print("preview:", PicturePreview.shared.path ?? "none", "on:", controller.hitDescription(x: point.first ?? 0, y: point.last ?? 0), "visible:", QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible)
                case _ where step.hasPrefix("file-") || step.hasPrefix("picture-"):
                    // Diagnostics: file-<path> pastes a copied file, picture-<path> a copied picture, without using the clipboard.
                    let path = String(step.drop { $0 != "-" }.dropFirst())
                    let board = NSPasteboard.withUniqueName()
                    if step.hasPrefix("file-") { board.writeObjects([NSURL(fileURLWithPath: path)]) }
                    else if let data = FileManager.default.contents(atPath: path) { board.setData(data, forType: .png) }
                    print("attached:", store.activePane?.terminal.attach(from: board) ?? false)
                    board.releaseGlobally()
                case _ where step.hasPrefix("drag-") || step.hasPrefix("hold-"):
                    // Diagnostics: drag-120x200-120x400 drags from one point to the other; hold- does not let go.
                    let points = step.dropFirst(5).split(separator: "-").map { $0.split(separator: "x").compactMap { Double($0) } }.filter { $0.count == 2 }
                    if points.count == 2 { await controller.drag(from: NSPoint(x: points[0][0], y: points[0][1]), to: NSPoint(x: points[1][0], y: points[1][1]), hold: step.hasPrefix("hold-")) }
                    print("order:", store.projects.map(\.name), "active:", store.activeProject?.name ?? "")
                case "opacity-solid": store.setTransparency(0)
                case _ where step.hasPrefix("theme-"): store.setTheme(String(step.dropFirst(6)))
                case _ where step.hasPrefix("icon-"): store.setIcon(String(step.dropFirst(5)))
                case _ where step.hasPrefix("run-"):
                    // Diagnostics: start a stand-in agent from HEXOTERM_SNAPSHOT_BIN in the active pane.
                    let bin = ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_BIN"] ?? "."
                    store.activePane?.terminal.send(txt: "clear; " + bin + "/" + step.dropFirst(4) + "\r")
                case "exit": store.activePane?.terminal.send(txt: "exit\r")
                default: print("unknown step:", step)
                }
                try? await Task.sleep(for: .milliseconds(700))
                print(step, "->", "tabs:", store.activeProject?.tabs.count ?? 0, "panes:", store.activeTab?.panes.count ?? 0, "active:", store.activeTab.flatMap { tab in tab.tree.leaves.firstIndex(of: tab.activePane) } ?? -1, "firstResponderIsActive:", controller.window?.firstResponder === store.activePane?.terminal, "metal:", store.activePane?.terminal.isUsingMetalRenderer ?? false, "renders:", store.activePane?.terminal.diagnostics.renders ?? 0, "rows:", store.activePane?.terminal.diagnostics.metalRowsRebuilt ?? 0, "glyphs:", store.activePane?.terminal.diagnostics.glyphAtlasLookups ?? 0)
            }
            if let settingsPath = ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_SETTINGS"] {
                showSettings()
                // Diagnostics: HEXOTERM_SNAPSHOT_SETTINGS_PAGE picks the page (appearance, text, keyboard or agents).
                settings?.show(page: ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_SETTINGS_PAGE"].flatMap(SettingsPage.init))
                // Diagnostics: a height that shows the whole page.
                if let height = ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_SETTINGS_HEIGHT"].flatMap(Double.init) {
                    settings?.window?.setContentSize(NSSize(width: 780, height: height))
                }
                try? await Task.sleep(for: .milliseconds(1200))
                MainWindowController.writeSnapshot(of: settings?.window, to: settingsPath)
                settings?.close()
            }
            if ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT_PALETTE"] != nil {
                controller.showPalette()
                try? await Task.sleep(for: .milliseconds(300))
            }
            controller.writeSnapshot(to: path)
            if let picker = controller.stylePopover?.contentViewController?.view.window { MainWindowController.writeSnapshot(of: picker, to: path + ".style.png") }
            let sidebar = store.sidebarHidden ? 0 : CGFloat(store.sidebarWidth)
            print("hit tab:", controller.hitDescription(x: sidebar + 90, y: 19))
            print("hit add:", controller.hitDescription(x: sidebar + 9 + 224 * CGFloat(store.activeProject?.tabs.count ?? 0) + 46, y: 19))
            print("hit row:", controller.hitDescription(x: 60, y: 130))
            print("hit terminal:", controller.hitDescription(x: sidebar + 200, y: 300))
            print("status:", store.allPanes.map { "\($0.foregroundName ?? "-"):\($0.status.rawValue)" }, "badge:", NSApp.dockTile.badgeLabel ?? "none")
            print("usage:", store.allPanes.map { "\($0.foregroundName ?? "-"):\(Int(($0.usage.cpu * 100).rounded()))%:\(ByteFormat.memory($0.usage.memory))" })
            print("limits:", store.limits.shown.map { limits in "\(limits.agent) " + limits.windows.map { "\($0.label)=\(Int(($0.used * 100).rounded()))%" }.joined(separator: ",") })
            print("font:", store.font.fontName, store.font.pointSize, "smoothing:", store.fontSmoothing)
            print("looks:", store.projects.map { "\($0.name)=\($0.identity.color.rawValue)/\($0.identity.icon.id)" })
            print("projects:", store.projects.map(\.name), "ticked:", controller.sidebar.ticked?.count ?? -1, "active:", store.activeProject?.name ?? "none", "cwd:", store.activePane?.cwd ?? "none")
            print("panes:", store.allPanes.count, "metal:", store.allPanes.map(\.terminal.isUsingMetalRenderer))
            NSApp.terminate(nil)
        }
    }

    // MARK: Menu

    private func buildMenu() -> NSMenu {
        let main = NSMenu()

        func submenu(_ title: String, _ build: (NSMenu) -> Void) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            build(menu)
            item.submenu = menu
            main.addItem(item)
        }

        @discardableResult
        func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.tag = tag
            menu.addItem(item)
            return item
        }

        func arrow(_ key: Int) -> String { String(UnicodeScalar(UInt16(key)).map(Character.init) ?? " ") }
        let left = arrow(NSLeftArrowFunctionKey), right = arrow(NSRightArrowFunctionKey)
        let up = arrow(NSUpArrowFunctionKey), down = arrow(NSDownArrowFunctionKey)

        submenu("Hexoterm") { menu in
            add(menu, "About Hexoterm", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
            menu.addItem(.separator())
            add(menu, "Settings…", #selector(showSettings), ",")
            menu.addItem(.separator())
            add(menu, "Hide Hexoterm", #selector(NSApplication.hide(_:)), "h")
            add(menu, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            menu.addItem(.separator())
            add(menu, "Quit Hexoterm", #selector(NSApplication.terminate(_:)), "q")
        }
        submenu("Shell") { menu in
            add(menu, "New Tab", #selector(newTab), "t")
            for (index, agent) in store.installedAgents.enumerated() {
                add(menu, "New Tab with \(agent)", #selector(newAgentTab(_:)), "\(index + 1)", [.command, .option], tag: index)
            }
            menu.addItem(.separator())
            add(menu, "Split Right", #selector(splitRight), "d")
            add(menu, "Split Down", #selector(splitDown), "d", [.command, .shift])
            menu.addItem(.separator())
            add(menu, "New Project…", #selector(addProject), "n")
            add(menu, "Project Color and Icon…", #selector(styleProject))
            add(menu, "Remove Project…", #selector(removeProject))
            menu.addItem(.separator())
            add(menu, "Close Pane", #selector(closePane), "w")
            add(menu, "Close Tab", #selector(closeTab), "w", [.command, .shift])
        }
        submenu("Edit") { menu in
            add(menu, "Copy", #selector(NSText.copy(_:)), "c")
            add(menu, "Paste", #selector(NSText.paste(_:)), "v")
            add(menu, "Select All", #selector(NSText.selectAll(_:)), "a")
            menu.addItem(.separator())
            let find = #selector(TerminalView.performFindPanelAction(_:))
            add(menu, "Find…", find, "f", tag: 1)
            add(menu, "Find Next", find, "g", tag: 2)
            add(menu, "Find Previous", find, "g", [.command, .shift], tag: 3)
            menu.addItem(.separator())
            add(menu, "Clear Buffer", #selector(clearBuffer), "k")
        }
        submenu("View") { menu in
            add(menu, "Toggle Sidebar", #selector(toggleSidebar), "b")
            add(menu, "Zoom Pane", #selector(toggleZoom), "\r", [.command, .shift])
            menu.addItem(.separator())
            add(menu, "Bigger Text", #selector(biggerText), "=")
            add(menu, "Smaller Text", #selector(smallerText), "-")
            add(menu, "Default Text Size", #selector(resetText), "0")
            menu.addItem(.separator())
            add(menu, "Toggle Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "\r")
        }
        submenu("Go") { menu in
            add(menu, "Go to…", #selector(showPalette), "p")
            add(menu, "Overview", #selector(toggleOverview), "o")
            add(menu, "Next Agent That Needs You", #selector(nextAttention), "j")
            add(menu, "Next Agent in This Project", #selector(nextAgentInProject), "j", [.command, .shift])
            menu.addItem(.separator())
            add(menu, "Last Project", #selector(lastProject), "l")
            add(menu, "Previous Project", #selector(previousProject), up, [.command, .shift])
            add(menu, "Next Project", #selector(nextProject), down, [.command, .shift])
            menu.addItem(.separator())
            // Shift+Tab also goes to the next tab; the local key monitor above handles it.
            add(menu, "Previous Tab", #selector(previousTab), "\t", [.control, .shift])
            add(menu, "Next Tab", #selector(nextTab), "\t", .control)
            menu.addItem(.separator())
            for number in 1...9 {
                add(menu, "Project \(number)", #selector(selectProjectByNumber(_:)), "\(number)", tag: number)
            }
            menu.addItem(.separator())
            add(menu, "Previous Pane", #selector(previousPane), "[")
            add(menu, "Next Pane", #selector(nextPane), "]")
            add(menu, "Pane on the Left", #selector(paneLeft), left, [.command, .option])
            add(menu, "Pane on the Right", #selector(paneRight), right, [.command, .option])
            add(menu, "Pane Above", #selector(paneUp), up, [.command, .option])
            add(menu, "Pane Below", #selector(paneDown), down, [.command, .option])
        }
        submenu("Window") { menu in
            add(menu, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
            add(menu, "Zoom", #selector(NSWindow.performZoom(_:)))
            NSApp.windowsMenu = menu
        }
        return main
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(removeProject), #selector(styleProject), #selector(newTab), #selector(newAgentTab(_:)):
            return store.activeProject != nil
        case #selector(closePane):
            return store.activePane != nil || store.overviewShown || settings?.window?.isKeyWindow == true
        case #selector(splitRight), #selector(splitDown):
            return store.activePane != nil
        case #selector(closeTab), #selector(clearBuffer), #selector(toggleZoom), #selector(previousPane), #selector(nextPane),
             #selector(paneLeft), #selector(paneRight), #selector(paneUp), #selector(paneDown):
            return store.activePane != nil && !store.overviewShown
        default:
            return true
        }
    }

    // MARK: Actions

    @objc private func newTab() { store.newTab() }
    @objc private func newAgentTab(_ sender: NSMenuItem) { store.newTab(running: store.installedAgents[sender.tag]) }
    @objc private func toggleOverview() { store.toggleOverview() }
    @objc private func splitRight() { store.split(.horizontal) }
    @objc private func splitDown() { store.split(.vertical) }
    @objc private func addProject() { controller.addProject() }
    @objc private func removeProject() { store.activeProject.map(store.requestRemove) }
    @objc private func closePane() {
        // ⌘W in the Settings window closes that window.
        if let window = settings?.window, window.isKeyWindow { return window.close() }
        // With the overview in front, ⌘W closes that and never a terminal you cannot see.
        if store.overviewShown { store.setOverview(false) } else { store.activePane.map(store.requestClose) }
    }
    @objc private func closeTab() { store.activeTab.map(store.requestClose) }
    @objc private func clearBuffer() { store.activePane?.clearBuffer() }
    @objc private func toggleSidebar() { controller.toggleSidebar() }
    @objc private func toggleZoom() { store.toggleZoom() }
    @objc private func biggerText() { store.changeFontSize(by: 1) }
    @objc private func smallerText() { store.changeFontSize(by: -1) }
    @objc private func resetText() { store.changeFontSize(by: nil) }
    @objc private func showPalette() { controller.showPalette() }
    @objc private func styleProject() { controller.showActiveProjectStyle() }
    @objc private func nextAttention() { go { store.revealNextAttention() } }
    @objc private func nextAgentInProject() { go { store.revealNextAgentInProject() } }
    @objc private func lastProject() { go { store.selectLastProject() } }
    @objc private func previousProject() { go { store.selectProject(offset: -1); return true } }
    @objc private func nextProject() { go { store.selectProject(offset: 1); return true } }

    /// Goes somewhere, out of the switcher if that is open, and beeps when there is nowhere to go.
    private func go(_ action: () -> Bool) {
        controller.closePalette()
        if !action() { NSSound.beep() }
    }

    @objc private func previousTab() { store.selectTab(offset: -1) }
    @objc private func nextTab() { store.selectTab(offset: 1) }
    @objc private func selectProjectByNumber(_ sender: NSMenuItem) { go { store.selectProject(at: sender.tag - 1); return true } }
    @objc private func previousPane() { store.cyclePane(offset: -1) }
    @objc private func nextPane() { store.cyclePane(offset: 1) }
    @objc private func paneLeft() { store.focusNeighbor(.left) }
    @objc private func paneRight() { store.focusNeighbor(.right) }
    @objc private func paneUp() { store.focusNeighbor(.up) }
    @objc private func paneDown() { store.focusNeighbor(.down) }

    @objc private func showSettings() {
        if settings == nil { settings = SettingsWindowController(store: store) }
        settings?.show()
    }
}
