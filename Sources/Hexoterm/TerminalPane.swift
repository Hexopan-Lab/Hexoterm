import AppKit
import HexotermKit
import os
import Quartz
import SwiftTerm

/// Counts output batches on SwiftTerm's parse thread. The UI reads it twice a second,
/// so terminal output never has to hop to the main thread just to be noticed.
nonisolated final class OutputCounter: Sendable {
    private let count = OSAllocatedUnfairLock(initialState: UInt64(0))
    func bump() { count.withLock { $0 &+= 1 } }
    var value: UInt64 { count.withLock { $0 } }
}

/// Sits between SwiftTerm and the view so the pane can see input, bells and links.
final class TerminalDelegateProxy: TerminalViewDelegate {
    weak var view: HexTerminalView?

    init(view: HexTerminalView) { self.view = view }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) { view?.sizeChanged(source: source, newCols: newCols, newRows: newRows) }
    func setTerminalTitle(source: TerminalView, title: String) { view?.setTerminalTitle(source: source, title: title) }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) { view?.hostCurrentDirectoryUpdate(source: source, directory: directory) }
    func scrolled(source: TerminalView, position: Double) { view?.scrolled(source: source, position: position) }
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) { view?.rangeChanged(source: source, startY: startY, endY: endY) }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) { view?.programStatusChanged(source: source, records: records) }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        view?.pane?.noteInput()
        view?.send(source: source, data: data)
    }

    func bell(source: TerminalView) {
        view?.pane?.noteBell()
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        view?.foundLink = true
        if PicturePreview.shared.show(link: link) { return }
        // Other links need ⌘, because a plain click on them belongs to the program.
        if view?.isPlainClick == true { return }
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            NSWorkspace.shared.open(URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath))
        } else if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https", "file", "mailto"].contains(scheme) {
            NSWorkspace.shared.open(url)
        }
    }

    /// OSC 52: programs may put text on the clipboard, but never read it.
    func clipboardCopy(source: TerminalView, content: Data) {
        guard content.count <= 1_048_576, let text = String(data: content, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func clipboardRead(source: TerminalView) -> Data? { nil }
    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities { [] }
    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? { nil }
    func kittyClipboardRead(source: TerminalView, location: KittyClipboardLocation, mimeType: String) -> KittyClipboardReadResult? { nil }
    func kittyClipboardWrite(source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent) -> KittyClipboardWriteResult { .unsupported }
    func kittyClipboardRequestPermission(source: TerminalView, request: KittyClipboardPermissionRequest) -> KittyClipboardPermissionResult { .deny }
}

final class HexTerminalView: LocalProcessTerminalView {
    weak var pane: TerminalPane?
    private var proxy: TerminalDelegateProxy?
    private var pressPoint: NSPoint?
    fileprivate private(set) var isPlainClick = false
    fileprivate var foundLink = false

    override init(frame: CGRect, font: NSFont? = nil, options: TerminalOptions) {
        super.init(frame: frame, font: font, options: options)
        let proxy = TerminalDelegateProxy(view: self)
        self.proxy = proxy
        terminalDelegate = proxy
        registerForDraggedTypes(Attachments.types)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func mouseDown(with event: NSEvent) {
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        pane?.noteClick()
        // ⌘-click is for links, so the program does not hear of it; every other click is the program's if it wants the mouse.
        if event.modifierFlags.contains(.command) { allowMouseReporting = false }
        pressPoint = event.locationInWindow
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        let moved = pressPoint.map { hypot($0.x - event.locationInWindow.x, $0.y - event.locationInWindow.y) > 3 } ?? true
        pressPoint = nil
        guard event.clickCount == 1, !moved, event.modifierFlags.isDisjoint(with: [.command, .shift, .option, .control]) else {
            super.mouseUp(with: event)
            allowMouseReporting = true
            return
        }
        // A plain click opens the pictures that agents link, such as "[Image #1]". SwiftTerm looks for a link only in
        // this mode, and keeps the click to itself if it finds one; the second call then tells the program about the
        // release, which would otherwise think that the button is still down.
        let mode = linkHighlightMode
        isPlainClick = true
        foundLink = false
        linkHighlightMode = .always
        super.mouseUp(with: event)
        linkHighlightMode = mode
        isPlainClick = false
        if foundLink { super.mouseUp(with: event) }
    }

    // MARK: Pictures and files for the agent

    override func paste(_ sender: Any) {
        if !attach(from: .general) { super.paste(sender) }
    }

    /// Pastes the paths of files, or of a picture that has none yet. False if there is neither.
    func attach(from pasteboard: NSPasteboard) -> Bool {
        guard let text = Attachments.text(from: pasteboard) else { return false }
        pasteText(text)
        return true
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.availableType(from: Attachments.types) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard attach(from: sender.draggingPasteboard) else { return false }
        window?.makeFirstResponder(self)
        pane?.noteClick()
        return true
    }

    // MARK: Quick Look

    // AppKit calls these on the main thread, but does not say so in their declarations.
    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { QLPreviewPanel.shared().dataSource = PicturePreview.shared }
    }
    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { QLPreviewPanel.shared().dataSource = nil }
    }
}

protocol TerminalPaneDelegate: AnyObject {
    func paneDidFocus(_ pane: TerminalPane)
    func paneDidExit(_ pane: TerminalPane)
    func paneRequestsClose(_ pane: TerminalPane)
    func paneMetadataChanged(_ pane: TerminalPane)
}

/// One terminal: the SwiftTerm view, its slim header, and the tracking that turns
/// raw activity into a status.
final class TerminalPane: FlippedView, LocalProcessTerminalViewDelegate {
    static let headerHeight: CGFloat = 24

    let id: UUID
    weak var delegate: (any TerminalPaneDelegate)?
    let terminal: HexTerminalView
    private let header = PaneHeaderView()
    private let dimmer = PassthroughView()
    private let activityLine = ActivityLineView()
    private let edge = PaneEdgeView()

    /// The look of the project this terminal belongs to.
    var identity: ProjectIdentity { didSet { if identity != oldValue { applyIdentity() } } }

    private(set) var title = ""
    private(set) var cwd: String
    private(set) var status: PaneStatus = .shell
    /// When the status last changed, for "working for 12m".
    private(set) var statusSince = Date()
    /// CPU and memory of the shell and everything started from it.
    var usage = ProcessUsage()
    var shellPID: pid_t { exited ? 0 : terminal.process?.shellPid ?? 0 }
    private(set) var isAgent = false
    private(set) var foregroundName: String?
    private(set) var exited = false
    /// The name of the agent in the foreground, and the last agent that quit (for the sidebar monitor).
    private(set) var agentName: String?
    private(set) var exitedAgent: String?

    var showsHeader = false {
        didSet {
            guard showsHeader != oldValue else { return }
            header.isHidden = !showsHeader
            refreshChrome()
            needsLayout = true
        }
    }

    var showsActivityLine = true { didSet { refreshActivityLine() } }

    /// The line moves while a program runs or an agent works, and rests while an agent waits for you.
    private func refreshActivityLine() {
        activityLine.isRunning = showsActivityLine && window != nil && (status == .running || status == .working)
    }

    var isActivePane = true {
        didSet {
            guard isActivePane != oldValue else { return }
            refreshChrome()
        }
    }

    private let counter = OutputCounter()
    private var lastCount: UInt64 = 0
    private var tracker = StatusTracker()
    private var inbox = AgentReportInbox()
    private var lastInput: TimeInterval = 0
    private var bellPending = false
    private var samples = 0
    private var lastGroup: pid_t = 0
    private var rendererRelease: Task<Void, Never>?
    private let shellName: String

    /// The command is typed into the shell once it is ready, so quitting the agent leaves you at a prompt.
    init(id: UUID, cwd: String, identity: ProjectIdentity, font: NSFont, fontSmoothing: Bool, command: String? = nil) {
        self.id = id
        self.identity = identity
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: cwd, isDirectory: &isDirectory) && isDirectory.boolValue
        self.cwd = exists ? cwd : NSHomeDirectory()

        var options = TerminalOptions.default
        options.scrollback = 20_000
        options.termName = "xterm-256color"
        options.cursorStyle = .steadyBar
        terminal = HexTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 500), font: font, options: options)

        let shell = Self.loginShell()
        shellName = (shell as NSString).lastPathComponent
        super.init(frame: CGRect(x: 0, y: 0, width: 800, height: 500))

        wantsLayer = true
        dimmer.wantsLayer = true
        terminal.pane = self
        terminal.processDelegate = self
        applyTheme()
        terminal.bellStyle = .sound
        terminal.fontSmoothing = fontSmoothing
        terminal.caretViewTracksFocus = true
        terminal.setAccessibilityLabel("Terminal")
        addSubview(terminal)

        header.pane = self
        header.isHidden = true
        addSubview(header)

        dimmer.isHidden = true
        addSubview(dimmer)
        addSubview(edge)
        addSubview(activityLine)
        refreshChrome()

        let counter = counter
        terminal.setProcessOutputHandler { counter.bump() }
        terminal.startProcess(
            executable: shell,
            args: [],
            environment: Self.environment(paneID: id),
            execName: "-" + shellName,
            currentDirectory: self.cwd
        )
        if let command { type(command, whenQuiet: counter) }
    }

    /// Waits until the shell has printed its prompt and gone quiet (at most 5 s), then enters the command.
    private func type(_ command: String, whenQuiet counter: OutputCounter) {
        Task { [weak self] in
            var last: UInt64 = 0, quiet = 0
            for _ in 0..<50 {
                try? await Task.sleep(for: .milliseconds(100))
                let count = counter.value
                quiet = count > 0 && count == last ? quiet + 1 : 0
                last = count
                if quiet >= 3 { break }
            }
            guard let self, !exited else { return }
            terminal.send(txt: command + "\r")
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    private static func loginShell() -> String {
        if let shell = ProcessInfo.processInfo.environment["SHELL"], FileManager.default.isExecutableFile(atPath: shell) { return shell }
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return "/bin/zsh"
    }

    private static func environment(paneID: UUID) -> [String] {
        var environment = ProcessInfo.processInfo.environment
        // Hexoterm may itself have been started from inside an agent session; do not leak that into new shells.
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT", "TERM_SESSION_ID", "TMUX", "TMUX_PANE"] {
            environment.removeValue(forKey: key)
        }
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        environment["TERM_PROGRAM"] = "Hexoterm"
        environment["HEXOTERM_PANE"] = paneID.uuidString
        // Hexoterm opens links (OSC 8) and draws pictures (Kitty graphics with placeholders), but agents only know a few
        // terminals by name. Without this Claude Code leaves "[Image #1]" as plain text. Your own settings win.
        for key in ["FORCE_HYPERLINK", "CLAUDE_CODE_FORCE_TERMINAL_IMAGES"] where environment[key] == nil { environment[key] = "1" }
        if environment["LANG"] == nil { environment["LANG"] = "en_US.UTF-8" }
        return environment.map { "\($0.key)=\($0.value)" }
    }

    // MARK: Layout and chrome

    override func layout() {
        super.layout()
        let top = showsHeader ? Self.headerHeight : 0
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        terminal.frame = NSRect(x: 8, y: top + 6, width: max(0, bounds.width - 12), height: max(0, bounds.height - top - 10))
        dimmer.frame = bounds
        edge.frame = bounds
        activityLine.frame = NSRect(x: 0, y: 0, width: bounds.width, height: ActivityLineView.height)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshActivityLine()
        rendererRelease?.cancel()
        rendererRelease = nil
        guard window != nil else {
            releaseRendererSoon()
            return
        }
        if ProcessInfo.processInfo.environment["HEXOTERM_NO_METAL"] == nil, !terminal.isUsingMetalRenderer {
            try? terminal.setUseMetal(true)
            terminal.nativeBackgroundColor = Theme.terminalBackground.withAlphaComponent(0)
        }
        if ProcessInfo.processInfo.environment["HEXOTERM_SNAPSHOT"] != nil {
            terminal.suspendsRenderingWhenNotVisible = false
        }
    }

    /// A terminal that is off screen keeps about 40 MB of frame buffers for nothing. Give them back after a while;
    /// the wait keeps quick switching between tabs instant. The text itself is not affected.
    private func releaseRendererSoon() {
        guard !exited, terminal.isUsingMetalRenderer else { return }
        rendererRelease = Task { [weak self] in
            for _ in 0..<5 {
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled, let self, window == nil, !exited else { return }
                // Fails while a frame is being drawn; then try again.
                if (try? terminal.setUseMetal(false)) != nil { return }
            }
        }
    }

    func applyTheme() {
        // The pane paints the tinted background; the terminal on top leaves its default background clear.
        // It keeps the color, with no opacity: programs ask for it (OSC 11) to choose between light and dark colors.
        layer?.backgroundColor = Theme.terminalFill.cgColor
        dimmer.layer?.backgroundColor = Theme.terminalBackground.withAlphaComponent(0.38).cgColor
        terminal.installColors(Theme.terminalPalette)
        terminal.nativeForegroundColor = Theme.terminalForeground
        terminal.nativeBackgroundColor = Theme.terminalBackground.withAlphaComponent(0)
        terminal.caretColor = Theme.cursor
        terminal.selectedTextBackgroundColor = Theme.selection
        terminal.updateColorScheme(Theme.isDark ? .dark : .light)
        applyIdentity()
    }

    private func applyIdentity() {
        activityLine.color = Theme.color(of: identity)
        edge.color = Theme.color(of: identity)
        header.needsDisplay = true
    }

    private func refreshChrome() {
        dimmer.isHidden = isActivePane || !showsHeader
        edge.isHidden = !isActivePane
        edge.surrounds = showsHeader
        header.needsDisplay = true
    }

    func refreshHeader() { refreshChrome() }

    /// The agent here says that it failed, and has not moved on since.
    var hasFailed: Bool { isAgent && inbox.current?.state == .error }

    /// What the sidebar monitor shows for this pane, or nil if no agent has run here.
    var agentState: AgentState? {
        if hasFailed { return .error }
        if isAgent {
            switch status {
            case .attention: return .needsYou
            case .working: return .running
            default: return .sleeping
            }
        }
        return exitedAgent == nil ? nil : .stopped
    }

    /// A short line about what the agent is doing: why it stopped if it said so, or else its terminal title.
    var activity: String {
        if agentState == .stopped { return "exited" }
        if isAgent, let explanation = inbox.current?.explanation { return explanation }
        let trimmed = title.drop { !($0.isLetter || $0.isNumber) }
        if !trimmed.isEmpty { return String(trimmed) }
        if isAgent, let message = inbox.current?.message { return message }
        return status == .working ? "working…" : "waiting for you"
    }

    var displayTitle: String {
        if !title.isEmpty { return title }
        return (foregroundName ?? shellName) + " · " + (cwd as NSString).lastPathComponent
    }

    func setFont(_ font: NSFont, smoothing: Bool) {
        terminal.fontSmoothing = smoothing
        terminal.font = font
    }

    func focus() {
        window?.makeFirstResponder(terminal)
    }

    func clearBuffer() {
        terminal.feed(text: "\u{1b}[3J")
        terminal.send(txt: "\u{0c}")
    }

    func terminate() {
        guard !exited else { return }
        exited = true
        terminal.setProcessOutputHandler(nil)
        terminal.terminate()
    }

    // MARK: Events from the terminal

    func noteInput() { lastInput = ProcessInfo.processInfo.systemUptime }
    func noteBell() { bellPending = true }
    func noteClick() { delegate?.paneDidFocus(self) }
    func requestClose() { delegate?.paneRequestsClose(self) }

    /// Samples the pane; called twice a second. Returns true when something the UI shows has changed.
    func sample(seen: Bool, slow: Bool, pulse: Bool) -> Bool {
        guard !exited else { return false }
        header.pulse = pulse
        samples += 1
        let count = counter.value
        let outputChanged = count != lastCount
        lastCount = count

        var changed = false
        let wasAgent = isAgent
        let shell = terminal.process?.shellPid ?? 0
        let group = ProcInfo.foregroundGroup(pty: terminal.process?.childfd ?? -1, shell: shell)
        if let group {
            if group != lastGroup || slow {
                lastGroup = group
                let described = ProcInfo.describe(group)
                if described.name != foregroundName || described.isAgent != isAgent { changed = true }
                foregroundName = described.name
                isAgent = described.isAgent
            }
        } else if lastGroup != 0 {
            lastGroup = 0
            foregroundName = nil
            isAgent = false
            changed = true
        }

        if inbox.sampled(foreground: group) {
            terminal.clearProgramStatus()
            changed = true
        }

        if isAgent {
            agentName = foregroundName
            exitedAgent = nil
        } else if wasAgent {
            exitedAgent = agentName
            agentName = nil
            changed = true
        }

        let now = ProcessInfo.processInfo.systemUptime
        let next = tracker.update(.init(
            isAgent: isAgent,
            hasForegroundJob: group != nil,
            outputChanged: outputChanged,
            recentInput: now - lastInput < 0.7,
            titleSpinner: Self.startsWithSpinner(title),
            seen: seen,
            bell: bellPending,
            report: inbox.current
        ))
        bellPending = false
        if next != status {
            status = next
            statusSince = Date()
            changed = true
            refreshActivityLine()
        }
        if slow, let live = ProcInfo.currentDirectory(of: shell), live != cwd {
            cwd = live
            changed = true
        }
        if changed || (status == .working && showsHeader) { header.needsDisplay = true }
        return changed
    }

    /// Claude Code animates a braille spinner at the start of the title while it works.
    private static func startsWithSpinner(_ title: String) -> Bool {
        guard let first = title.unicodeScalars.first else { return false }
        return (0x2800...0x28FF).contains(first.value)
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        let cleaned = String(String.UnicodeScalarView(title.unicodeScalars.filter { $0.properties.generalCategory != .control }.prefix(200)))
        guard cleaned != self.title else { return }
        self.title = cleaned
        delegate?.paneMetadataChanged(self)
    }

    /// The agent says what it is doing (OSC 7501). The next sample turns it into a status.
    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        let reports = records.compactMap { record in
            AgentReport.State(rawValue: record.state.rawValue).map { state in
                AgentReport(state: state, reason: record.kind.flatMap { .init(rawValue: $0.rawValue) }, message: record.message ?? record.title)
            }
        }
        if inbox.receive(reports) { delegate?.paneMetadataChanged(self) }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory else { return }
        let path = URL(string: directory).flatMap { $0.scheme == "file" ? $0.path : nil } ?? directory
        guard path.hasPrefix("/"), path != cwd else { return }
        cwd = path
        delegate?.paneMetadataChanged(self)
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard !exited else { return }
        exited = true
        delegate?.paneDidExit(self)
    }
}

/// Marks the terminal that has the keyboard in the color of its project: a frame in a split, a line on top when it is alone.
private final class PaneEdgeView: NSView {
    var color = NSColor.clear { didSet { apply() } }
    var surrounds = false { didSet { if surrounds != oldValue { apply() } } }
    private let line = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        apply()
    }

    private func apply() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.borderColor = color.withAlphaComponent(0.85).cgColor
        layer?.borderWidth = surrounds ? 1.5 : 0
        line.isHidden = surrounds
        line.backgroundColor = color.withAlphaComponent(0.55).cgColor
        line.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        CATransaction.commit()
    }
}

/// The strip above a pane in a split: status, title, working directory, close.
final class PaneHeaderView: FlippedView {
    weak var pane: TerminalPane?
    var pulse = false
    private var hovered = false { didSet { needsDisplay = true } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func mouseDown(with event: NSEvent) {
        guard let pane else { return }
        let point = convert(event.locationInWindow, from: nil)
        if point.x > bounds.width - 26 {
            pane.requestClose()
        } else {
            pane.focus()
            pane.noteClick()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pane else { return }
        Theme.chromeFill.setFill()
        bounds.fill()

        Draw.statusDot(pane.status, failed: pane.hasFailed, center: NSPoint(x: 14, y: bounds.height / 2), pulse: pulse)
        let font = Theme.ui(11, pane.isActivePane ? .medium : .regular)
        let directory = PathDisplay.abbreviate(pane.cwd)
        let directoryWidth = min(Draw.width(of: directory, font: Theme.ui(11)), bounds.width * 0.4)
        let trailing: CGFloat = 28
        Draw.text(pane.displayTitle, in: NSRect(x: 26, y: 5, width: max(0, bounds.width - 26 - directoryWidth - trailing - 12), height: 15), font: font, color: pane.isActivePane ? Theme.text : Theme.textDim)
        Draw.text(directory, in: NSRect(x: bounds.width - trailing - directoryWidth, y: 5, width: directoryWidth, height: 15), font: Theme.ui(11), color: Theme.textFaint, alignment: .right)
        if hovered {
            Draw.closeGlyph(in: NSRect(x: bounds.width - 24, y: 2, width: 20, height: 20), color: Theme.textDim)
        }
    }
}
