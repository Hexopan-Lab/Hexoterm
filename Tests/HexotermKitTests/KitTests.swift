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
        let decoded = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
        #expect(decoded.projects[0].tabs[0].panesByID[pane]?.cwd == "/tmp")

        let sparse = try JSONDecoder().decode(SavedState.self, from: Data(#"{"fontSize": 500, "agentCommand": "ignored"}"#.utf8))
        #expect(sparse.fontSize == 32)
        #expect(sparse.theme == "black")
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
