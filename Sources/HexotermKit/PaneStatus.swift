import Foundation

/// What a pane is doing, as shown by its status dot.
public enum PaneStatus: String, Sendable, CaseIterable {
    /// A shell sitting at its prompt.
    case shell
    /// A foreground program that is not a coding agent.
    case running
    /// An agent that is waiting for a prompt, and you have seen that.
    case idle
    /// An agent that is producing output.
    case working
    /// An agent that stopped (finished, or is asking something) while you were not looking.
    case attention

    public var priority: Int {
        switch self {
        case .shell: 0
        case .running: 1
        case .idle: 2
        case .working: 3
        case .attention: 4
        }
    }

    public var label: String {
        switch self {
        case .shell: "shell"
        case .running: "running"
        case .idle: "ready"
        case .working: "working"
        case .attention: "needs you"
        }
    }

    public static func aggregate(_ statuses: some Sequence<PaneStatus>) -> PaneStatus? {
        statuses.max { $0.priority < $1.priority }
    }
}

/// Turns twice-a-second observations of a pane into a PaneStatus.
///
/// An agent animates a spinner for as long as it works, so sustained output means
/// "working" and silence means "waiting for you". Output that only echoes typing is ignored.
/// An agent that reports its own state (see AgentReport) is believed instead.
public struct StatusTracker: Sendable {
    public struct Sample: Sendable {
        public var isAgent: Bool
        public var hasForegroundJob: Bool
        public var outputChanged: Bool
        public var recentInput: Bool
        /// The terminal title starts with a spinner glyph.
        public var titleSpinner: Bool
        /// The pane is on screen and the app is frontmost.
        public var seen: Bool
        public var bell: Bool
        /// What the agent itself says it is doing, if it does.
        public var report: AgentReport?

        public init(isAgent: Bool, hasForegroundJob: Bool, outputChanged: Bool, recentInput: Bool = false, titleSpinner: Bool = false, seen: Bool, bell: Bool = false, report: AgentReport? = nil) {
            self.isAgent = isAgent
            self.hasForegroundJob = hasForegroundJob
            self.outputChanged = outputChanged
            self.recentInput = recentInput
            self.titleSpinner = titleSpinner
            self.seen = seen
            self.bell = bell
            self.report = report
        }
    }

    /// Consecutive active samples before an agent counts as working (1.5 s).
    public static let activeThreshold = 3
    /// Consecutive quiet samples before a working agent counts as stopped (2 s).
    public static let quietThreshold = 4

    public private(set) var status: PaneStatus = .shell
    private var activeSamples = 0
    private var quietSamples = 0
    private var lastReport: AgentReport?

    public init() {}

    @discardableResult
    public mutating func update(_ sample: Sample) -> PaneStatus {
        guard sample.isAgent else {
            activeSamples = 0
            quietSamples = 0
            lastReport = nil
            // An agent that quit unseen keeps its flag until you look.
            if status == .attention, !sample.seen { return status }
            status = sample.hasForegroundJob ? .running : .shell
            return status
        }

        if let report = sample.report {
            activeSamples = 0
            quietSamples = 0
            status = status(for: report, sample)
            lastReport = report
            return status
        }
        lastReport = nil

        if sample.titleSpinner || (sample.outputChanged && !sample.recentInput) {
            activeSamples += 1
            quietSamples = 0
        } else if !sample.outputChanged {
            quietSamples += 1
            activeSamples = 0
        }

        switch status {
        case .working:
            if quietSamples >= Self.quietThreshold {
                status = sample.seen ? .idle : .attention
            }
        case .shell, .running, .idle, .attention:
            if sample.titleSpinner || activeSamples >= Self.activeThreshold {
                status = .working
            } else if sample.bell, !sample.seen {
                status = .attention
            } else if status == .attention {
                if sample.seen { status = .idle }
            } else {
                status = .idle
            }
        }
        return status
    }

    private func status(for report: AgentReport, _ sample: Sample) -> PaneStatus {
        switch report.state {
        case .working:
            return .working
        case .blocked:
            // Looking at the question does not answer it, so this stays until the agent moves on.
            return .attention
        case .idle, .done, .error:
            if sample.seen { return .idle }
            // A result keeps being reported after you have seen it; only a new one flags the pane.
            let isNewResult = report.state != .idle && report != lastReport
            return isNewResult || sample.bell || status == .working || status == .attention ? .attention : .idle
        }
    }
}
