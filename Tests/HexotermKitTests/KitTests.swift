import CoreGraphics
import Foundation
import Testing
@testable import HexotermKit

@Suite struct SplitTreeTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func splitAndRemove() {
        var tree = SplitNode.leaf(a)
        tree = tree.inserting(b, beside: a, axis: .horizontal)
        tree = tree.inserting(c, beside: b, axis: .vertical)
        #expect(tree.leaves == [a, b, c])
        #expect(tree.removing(b)?.leaves == [a, c])
        #expect(tree.removing(a)?.removing(b) == .leaf(c))
        #expect(SplitNode.leaf(a).removing(a) == nil)
    }

    @Test func layoutFillsTheRectangle() {
        let tree = SplitNode.leaf(a).inserting(b, beside: a, axis: .horizontal).inserting(c, beside: b, axis: .vertical)
        let layout = tree.layout(in: CGRect(x: 0, y: 0, width: 1001, height: 601), gap: 1)
        #expect(layout.panes[a] == CGRect(x: 0, y: 0, width: 500, height: 601))
        #expect(layout.panes[b] == CGRect(x: 501, y: 0, width: 500, height: 300))
        #expect(layout.panes[c] == CGRect(x: 501, y: 301, width: 500, height: 300))
        #expect(layout.dividers.count == 2)
    }

    @Test func neighbors() {
        let tree = SplitNode.leaf(a).inserting(b, beside: a, axis: .horizontal).inserting(c, beside: b, axis: .vertical)
        #expect(tree.neighbor(of: a, toward: .right) == b)
        #expect(tree.neighbor(of: b, toward: .down) == c)
        #expect(tree.neighbor(of: c, toward: .left) == a)
        #expect(tree.neighbor(of: c, toward: .up) == b)
        #expect(tree.neighbor(of: a, toward: .left) == nil)
    }

    @Test func ratioIsClampedAndAddressedByPath() {
        let tree = SplitNode.leaf(a).inserting(b, beside: a, axis: .horizontal).inserting(c, beside: b, axis: .vertical)
        guard case .split(_, let outer, _, .split(_, let inner, _, _)) = tree.settingRatio(0.99, at: [1]) else {
            Issue.record("unexpected shape")
            return
        }
        #expect(outer == 0.5)
        #expect(inner == 0.9)
    }
}

@Suite struct StatusTrackerTests {
    func run(_ tracker: inout StatusTracker, _ count: Int, _ sample: StatusTracker.Sample) {
        for _ in 0..<count { tracker.update(sample) }
    }

    @Test func shellAndForegroundJob() {
        var tracker = StatusTracker()
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: false, outputChanged: true, seen: true)) == .shell)
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: true, outputChanged: true, seen: true)) == .running)
    }

    @Test func agentWorksThenNeedsAttentionWhenUnseen() {
        var tracker = StatusTracker()
        #expect(tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false)) == .idle)
        run(&tracker, 3, .init(isAgent: true, hasForegroundJob: true, outputChanged: true, seen: false))
        #expect(tracker.status == .working)
        run(&tracker, 3, .init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false))
        #expect(tracker.status == .working)
        tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false))
        #expect(tracker.status == .attention)
        tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: true))
        #expect(tracker.status == .idle)
    }

    @Test func agentFinishingInViewGoesStraightToIdle() {
        var tracker = StatusTracker()
        run(&tracker, 3, .init(isAgent: true, hasForegroundJob: true, outputChanged: true, seen: true))
        run(&tracker, 4, .init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: true))
        #expect(tracker.status == .idle)
    }

    @Test func typingIsNotWork() {
        var tracker = StatusTracker()
        run(&tracker, 10, .init(isAgent: true, hasForegroundJob: true, outputChanged: true, recentInput: true, seen: true))
        #expect(tracker.status == .idle)
    }

    @Test func titleSpinnerMeansWorkingImmediately() {
        var tracker = StatusTracker()
        #expect(tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, titleSpinner: true, seen: true)) == .working)
    }

    @Test func bellFlagsAnUnseenAgent() {
        var tracker = StatusTracker()
        tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false))
        #expect(tracker.update(.init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false, bell: true)) == .attention)
    }

    @Test func attentionSurvivesTheAgentExitingUnseen() {
        var tracker = StatusTracker()
        run(&tracker, 3, .init(isAgent: true, hasForegroundJob: true, outputChanged: true, seen: false))
        run(&tracker, 4, .init(isAgent: true, hasForegroundJob: true, outputChanged: false, seen: false))
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: false, outputChanged: false, seen: false)) == .attention)
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: false, outputChanged: false, seen: true)) == .shell)
    }
}

@Suite struct AgentReportTests {
    func sample(_ report: AgentReport?, seen: Bool, output: Bool = false, spinner: Bool = false) -> StatusTracker.Sample {
        .init(isAgent: true, hasForegroundJob: true, outputChanged: output, titleSpinner: spinner, seen: seen, report: report)
    }

    @Test func blockedNeedsYouEvenWhileYouLook() {
        var tracker = StatusTracker()
        let blocked = AgentReport(state: .blocked, reason: .permission)
        for _ in 0..<6 { #expect(tracker.update(sample(blocked, seen: true)) == .attention) }
        #expect(tracker.update(sample(.init(state: .working), seen: true)) == .working)
    }

    @Test func reportsWinOverOutputAndSilence() {
        var tracker = StatusTracker()
        for _ in 0..<10 { #expect(tracker.update(sample(.init(state: .working), seen: true)) == .working) }
        for _ in 0..<10 { #expect(tracker.update(sample(.init(state: .idle), seen: true, output: true, spinner: true)) == .idle) }
    }

    @Test func aResultFlagsThePaneOnlyOnce() {
        var tracker = StatusTracker()
        let done = AgentReport(state: .done, message: "fixed the bug")
        tracker.update(sample(.init(state: .working), seen: false))
        #expect(tracker.update(sample(done, seen: false)) == .attention)
        #expect(tracker.update(sample(done, seen: false)) == .attention)
        #expect(tracker.update(sample(done, seen: true)) == .idle)
        #expect(tracker.update(sample(done, seen: false)) == .idle)
        #expect(tracker.update(sample(.init(state: .error), seen: false)) == .attention)
    }

    @Test func idleOnlyFlagsAnAgentThatWasWorking() {
        var tracker = StatusTracker()
        #expect(tracker.update(sample(.init(state: .idle), seen: false)) == .idle)
        tracker.update(sample(.init(state: .working), seen: false))
        #expect(tracker.update(sample(.init(state: .idle), seen: false)) == .attention)
    }

    @Test func withoutReportsTheOldRulesApplyAgain() {
        var tracker = StatusTracker()
        tracker.update(sample(.init(state: .working), seen: true))
        for _ in 0..<3 { #expect(tracker.update(sample(nil, seen: true)) == .working) }
        #expect(tracker.update(sample(nil, seen: true)) == .idle)
    }

    @Test func reportsOfOtherProgramsAreIgnored() {
        var tracker = StatusTracker()
        let blocked = AgentReport(state: .blocked)
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: true, outputChanged: false, seen: false, report: blocked)) == .running)
        #expect(tracker.update(.init(isAgent: false, hasForegroundJob: false, outputChanged: false, seen: false, report: blocked)) == .shell)
    }

    @Test func mostUrgentReportIsShown() {
        let working = AgentReport(state: .working), blocked = AgentReport(state: .blocked, message: "a"), later = AgentReport(state: .blocked, message: "b")
        #expect(AgentReport.mostUrgent([blocked, working, .init(state: .done), .init(state: .error)]) == blocked)
        #expect(AgentReport.mostUrgent([blocked, later, working]) == later)
        #expect(AgentReport.mostUrgent([working, .init(state: .done), .init(state: .idle)]) == working)
        #expect(AgentReport.mostUrgent([]) == nil)
    }

    @Test func aReportLeavesWithItsProgram() {
        var inbox = AgentReportInbox()
        let blocked = AgentReport(state: .blocked)
        // The report can arrive before the program that wrote it is noticed.
        inbox.receive([blocked])
        #expect(inbox.sampled(foreground: 100) == false)
        #expect(inbox.sampled(foreground: 100) == false)
        #expect(inbox.current == blocked)
        #expect(inbox.sampled(foreground: nil) == true)
        #expect(inbox.current == nil)
    }

    @Test func theNextProgramDoesNotInheritAReport() {
        var inbox = AgentReportInbox()
        inbox.sampled(foreground: 100)
        inbox.receive([.init(state: .blocked)])
        inbox.sampled(foreground: 100)
        #expect(inbox.sampled(foreground: 200) == true)
        #expect(inbox.current == nil)
        // Its own first report, in the same half second as its start, is kept.
        inbox.receive([.init(state: .idle)])
        #expect(inbox.sampled(foreground: 300) == false)
        #expect(inbox.current?.state == .idle)
    }

    @Test func explanations() {
        #expect(AgentReport(state: .blocked, reason: .permission, message: "run npm test").explanation == "Permission: run npm test")
        #expect(AgentReport(state: .blocked, reason: .auth).explanation == "Needs you to sign in")
        #expect(AgentReport(state: .blocked).explanation == "Waiting for you")
        #expect(AgentReport(state: .error, message: "rate limited").explanation == "Failed: rate limited")
        #expect(AgentReport(state: .working, message: "reading").explanation == nil)
    }

    @Test func untrustedTextBecomesOnePlainLine() {
        #expect(AgentReport(state: .done, message: " a\n\tb\u{1b}[31m \u{202e}c\u{200b}d ").message == "a b [31m cd")
        #expect(AgentReport(state: .done, message: "\u{202e}\n").message == nil)
        #expect(AgentReport(state: .done, message: String(repeating: "x", count: 900)).message?.count == 200)
    }
}

@Suite struct LimitTests {
    let now = Date(timeIntervalSince1970: 1_797_940_000)

    @Test func claudeCache() throws {
        let json = #"""
        {"cachedUsageUtilization":{"fetchedAtMs":1797940606993,"utilization":{"five_hour":null,"seven_day":{"utilization":52},"limits":[
        {"kind":"weekly_all","group":"weekly","percent":52,"percent_precise":51.2,"resets_at":"2026-12-25T18:00:00+00:00","scope":null},
        {"kind":"weekly_scoped","group":"weekly","percent":33,"resets_at":"2026-12-25T18:00:00.123456+00:00","scope":{"model":{"display_name":"Fable"}}}]}}}
        """#
        let limits = try #require(LimitParser.claude(Data(json.utf8)))
        #expect(limits.windows.map(\.label) == ["Weekly", "Weekly Fable"])
        #expect(abs(limits.windows[0].used - 0.512) < 0.0001)
        #expect(limits.windows.allSatisfy { $0.resetsAt != nil })
        #expect(limits.tightest(at: now)?.label == "Weekly")
        #expect(limits.windows[0].used(at: Date(timeIntervalSince1970: 1_900_000_000)) == 0)
        #expect(LimitParser.claude(Data("{}".utf8)) == nil)
    }

    @Test func claudeWithoutLimitsList() {
        let json = #"{"cachedUsageUtilization":{"fetchedAtMs":1,"utilization":{"five_hour":{"utilization":10,"resets_at":null},"seven_day":null}}}"#
        #expect(LimitParser.claude(Data(json.utf8))?.windows == [LimitWindow(label: "5-hour", used: 0.1)])
    }

    @Test func codexAppServer() throws {
        let lines = #"""
        {"id":1,"result":{}}
        {"method":"skills/changed","params":{}}
        {"id":2,"result":{"rateLimits":{"primary":{"usedPercent":25,"windowDurationMins":43200,"resetsAt":1800532657},"secondary":null}}}
        """#
        let limits = try #require(LimitParser.codex(Data(lines.utf8), now: now))
        #expect(limits.windows == [LimitWindow(label: "30-day", used: 0.25, resetsAt: Date(timeIntervalSince1970: 1_800_532_657))])
        #expect(LimitParser.windowName(minutes: 300) == "5-hour")
        #expect(LimitParser.windowName(minutes: 10_080) == "Weekly")
        #expect(LimitParser.codex(Data("nonsense".utf8), now: now) == nil)
    }

    @Test func agyReportsWhatIsLeft() throws {
        let json = #"""
        {"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"window":"5h","remaining_fraction":0.75,"reset_time":"2026-12-22T14:43:37Z"}]},
        {"name":"Claude and GPT models","buckets":[{"window":"weekly","remaining_fraction":1}]}]}}}
        """#
        let limits = try #require(LimitParser.agy(Data(json.utf8), now: now))
        #expect(limits.windows.map(\.label) == ["5-hour Gemini", "Weekly Claude and GPT"])
        #expect(limits.windows.map(\.used) == [0.25, 0])
        #expect(limits.windows[1].resetsAt == nil)
    }

    @Test func durations() {
        #expect(TimeFormat.short(42) == "42s")
        #expect(TimeFormat.short(3_600 * 3 + 300) == "3h 5m")
        #expect(TimeFormat.short(86_400 * 2 + 3_600 * 4) == "2d 4h")
    }
}

@Suite struct ProcessTests {
    @Test func descendantsBelongToTheirTerminal() {
        // 10 -> 11 -> 12, 20 -> 21, and an unrelated 30.
        let members = ProcessTree.members(of: [10, 20], parents: [10: 1, 11: 10, 12: 11, 20: 1, 21: 20, 30: 1])
        #expect(Set(members[10] ?? []) == [10, 11, 12])
        #expect(Set(members[20] ?? []) == [20, 21])
    }

    @Test func gitHead() {
        #expect(GitHead.parse(head: "ref: refs/heads/feature/x\n") == "feature/x")
        #expect(GitHead.parse(head: String(repeating: "a", count: 40)) == "aaaaaaa")
        #expect(GitHead.parse(head: "") == nil)
    }

    @Test func resumeCommands() {
        #expect(AgentCommand.resume("claude", last: true) == "claude --continue")
        #expect(AgentCommand.resume("codex", last: true) == "codex resume --last")
        #expect(AgentCommand.resume("kimi", last: true) == "kimi")
    }

    @Test func panesFromOlderFiles() throws {
        let old = try JSONDecoder().decode(SavedPane.self, from: Data(#"{"agent":true,"cwd":"/tmp"}"#.utf8))
        #expect(old.agent && old.agentName == nil)
        let plain = try JSONDecoder().decode(SavedPane.self, from: Data(#"{"cwd":"/tmp"}"#.utf8))
        #expect(!plain.agent)
    }
}

@Suite struct MiscTests {
    @Test func fuzzy() {
        #expect(Fuzzy.score("hx", in: "Hexoterm") != nil)
        #expect(Fuzzy.score("xh", in: "Hexoterm") == nil)
        #expect(Fuzzy.score("", in: "anything") == 0)
        let wordStart = Fuzzy.score("api", in: "billing-api")!
        let scattered = Fuzzy.score("api", in: "marketplace-ui")!
        #expect(wordStart > scattered)
    }

    @Test func pathAbbreviation() {
        #expect(PathDisplay.abbreviate("/Users/me/code/x", home: "/Users/me") == "~/code/x")
        #expect(PathDisplay.abbreviate("/Users/me", home: "/Users/me") == "~")
        #expect(PathDisplay.abbreviate("/Users/merlin", home: "/Users/me") == "/Users/merlin")
    }

    @Test func stateRoundTripsAndToleratesMissingKeys() throws {
        let pane = UUID(), other = UUID()
        var state = SavedState()
        let tree = SplitNode.leaf(pane).inserting(other, beside: pane, axis: .vertical)
        let tab = SavedTab(tree: tree, panes: [pane: SavedPane(cwd: "/tmp"), other: SavedPane(cwd: "/")], activePane: other)
        state.projects = [SavedProject(name: "demo", path: "/tmp", tabs: [tab])]
        state.fontSize = 15
        state.theme = "dracula"
        state.icon = "cube"
        state.showActivityLine = false
        let decoded = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
        #expect(decoded.projects[0].tabs[0].panesByID[pane]?.cwd == "/tmp")

        let sparse = try JSONDecoder().decode(SavedState.self, from: Data(#"{"fontSize": 500, "agentCommand": "ignored"}"#.utf8))
        #expect(sparse.fontSize == 32)
        #expect(sparse.theme == "hexo-blue")
        #expect(sparse.icon == "orbit")
        #expect(sparse.showActivityLine)
        #expect(sparse.projects.isEmpty)
    }

    @Test func byteFormatting() {
        #expect(ByteFormat.rate(0) == "0 KB/s")
        #expect(ByteFormat.rate(340_400) == "340 KB/s")
        #expect(ByteFormat.rate(1_250_000) == "1.2 MB/s")
        #expect(ByteFormat.gigabytes(36 * 1_073_741_824) == "36.0 GB")
    }

    @Test func iTermFontSetting() {
        #expect(SavedState.parseITermFont("0xProtoNF-Regular 12")?.name == "0xProtoNF-Regular")
        #expect(SavedState.parseITermFont("SF Mono Regular 13.5")?.size == 13.5)
        #expect(SavedState.parseITermFont("Monaco") == nil)
        #expect(SavedState.parseITermFont("Monaco 400") == nil)
    }

}
