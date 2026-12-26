import AppKit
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

@Suite struct PaletteTests {
    static let added = ["ember", "evergreen", "abyss", "aubergine", "signal", "graphite", "fjord", "rosewood", "daylight", "paper"]

    @Test func themesAreCompleteAndOldOnesStay() {
        let ids = Palette.all.map(\.id)
        #expect(ids == ["hexo-blue", "black", "hologram", "midnight-blue", "mocha", "dracula", "nord", "gruvbox"] + Self.added)
        #expect(Set(ids).count == ids.count)
        #expect(Set(Palette.all.map(\.name)).count == ids.count)
        #expect(Palette.all.allSatisfy { $0.ansi.count == 16 })
        #expect(Palette.all.filter { !$0.isDark }.map(\.id) == ["daylight", "paper"])
        #expect(Palette.named("no such theme").id == SavedState.defaultTheme)
        #expect(Set(Palette.all.map(\.background)).count == ids.count)
    }

    @Test func contrastRatio() {
        #expect(abs(Contrast.ratio(0x000000, 0xFFFFFF) - 21) < 0.001)
        #expect(Contrast.ratio(0x336699, 0x336699) == 1)
    }

    @Test(arguments: added) func newThemesAreReadable(id: String) {
        let palette = Palette.named(id)
        #expect(Contrast.ratio(palette.foreground, palette.background) >= 10)
        #expect(Contrast.ratio(palette.foreground, palette.selection) >= 4.5)
        for surface in [palette.background, palette.chrome, palette.sidebar, palette.card] {
            #expect(Contrast.ratio(palette.text, surface) >= 7)
            #expect(Contrast.ratio(palette.textDim, surface) >= 4.5)
            #expect(Contrast.ratio(palette.textFaint, surface) >= 3)
        }
        for index in 1..<16 { #expect(Contrast.ratio(palette.ansi[index], palette.background) >= (index == 8 ? 3.5 : 4.5), "ANSI \(index)") }
    }

    @Test(arguments: added) func newThemesTellStatesApart(id: String) {
        let palette = Palette.named(id), states = palette.stateColors
        #expect(palette.states != nil)
        #expect(Set(states.all).count == 5)
        for surface in [palette.background, palette.chrome, palette.sidebar] {
            for color in [states.working, states.needsYou, states.sleeping, states.error] { #expect(Contrast.ratio(color, surface) >= 4.5) }
            #expect(Contrast.ratio(states.stopped, surface) >= 3)
        }
    }

    @Test func olderThemesTakeStatesFromTheirAnsiColors() {
        let palette = Palette.named("nord")
        #expect(palette.stateColors == StateColors(working: palette.ansi[4], needsYou: palette.ansi[11], sleeping: palette.ansi[2], stopped: palette.textFaint, error: palette.ansi[1]))
    }

    @Test func lightThemesStayAlmostSolid() {
        #expect(abs(Palette.named("hexo-blue").opacity(forTransparency: 0.7) - 0.3) < 0.001)
        #expect(Palette.named("hexo-blue").opacity(forTransparency: 1) == 0.04)
        #expect(Palette.named("paper").opacity(forTransparency: 0.7) == 0.88)
        #expect(Palette.named("paper").opacity(forTransparency: 0) == 1)
    }
}

@Suite struct ProjectIdentityTests {
    @Test func colorsReadOnEveryTheme() {
        for palette in Palette.all {
            for surface in [palette.background, palette.chrome, palette.sidebar, palette.card] {
                for color in ProjectColor.allCases { #expect(Contrast.ratio(color.hex(onDark: palette.isDark), surface) >= 4, "\(color) on \(palette.id)") }
            }
        }
    }

    /// A project must not look like a status: a green project next to a green "sleeping" says nothing.
    @Test func colorsAreNotStatusColors() {
        func lab(_ hex: UInt32) -> [Double] {
            let c = [16, 8, 0].map { shift -> Double in
                let v = Double((hex >> UInt32(shift)) & 0xFF) / 255
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
            let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
            let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
            return [0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s]
        }
        func distance(_ a: UInt32, _ b: UInt32) -> Double { zip(lab(a), lab(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot() }
        // The default theme and the ones added with project colors.
        let ids = ["hexo-blue", "ember", "evergreen", "abyss", "aubergine", "signal", "graphite", "fjord", "rosewood", "daylight", "paper"]
        let palettes = Palette.all.filter { ids.contains($0.id) }
        #expect(palettes.count == ids.count)
        for palette in palettes {
            let states = palette.stateColors
            for color in ProjectColor.allCases {
                for state in [states.working, states.needsYou, states.sleeping, states.stopped, states.error] {
                    #expect(distance(color.hex(onDark: palette.isDark), state) >= 0.055, "\(color) on \(palette.id)")
                }
            }
        }
    }

    @Test func iconsExist() {
        #expect(Set(ProjectIcon.all.map(\.id)).count == ProjectIcon.all.count)
        #expect(Set(ProjectIcon.all.map(\.symbol)).count == ProjectIcon.all.count)
        for icon in ProjectIcon.all { #expect(NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil) != nil, "\(icon.symbol)") }
    }

    @Test func automaticLooksAreDistinct() {
        var taken: [ProjectIdentity] = []
        for index in 0..<ProjectIcon.all.count { taken.append(.automatic(name: "x\(index)", taken: taken)) }
        #expect(Set(taken.prefix(ProjectColor.allCases.count).map(\.color)).count == ProjectColor.allCases.count)
        #expect(Set(taken.map(\.icon.id)).count == ProjectIcon.all.count)
        // With every icon in use they start over instead of failing.
        #expect(ProjectIdentity.automatic(name: "one more", taken: taken).icon == ProjectIcon.all[0])
    }

    @Test func automaticIconSuitsTheName() {
        let first = ProjectIdentity.automatic(name: "billing-api", taken: [])
        #expect(first.icon.id == "server")
        #expect(ProjectIdentity.automatic(name: "Home", taken: []).icon.id == "home")
        // Taken already, so the second one looks different.
        #expect(ProjectIdentity.automatic(name: "users-api", taken: [first]).icon.id != "server")
    }

    @Test func savedLooksAreKeptAndGapsFilled() {
        let chosen = ProjectIdentity(color: .pink, icon: ProjectIcon.named("game")!)
        var unknown = SavedProject(name: "new", path: "/n", identity: chosen)
        unknown.color = "ultraviolet"
        let looks = ProjectIdentity.resolve([SavedProject(name: "a", path: "/a"), SavedProject(name: "b", path: "/b", identity: chosen), SavedProject(name: "c", path: "/c", identity: chosen), unknown])
        #expect(looks[1] == chosen && looks[2] == chosen)
        #expect(looks[3].icon == chosen.icon)
        #expect(Set([looks[0].color, looks[1].color, looks[3].color]).count == 3)
    }

    /// Written by version 2.1.0, which knew no colors or icons. It must load with every project in it.
    @Test func stateFromBeforeLooks() throws {
        let old = #"""
        {"activeProject":"6FC90753-6692-47F7-BF97-B34B9FD17C77","agentCommand":"claude","blurRadius":30,"fontSize":13,"fontSmoothing":false,"optionAsMeta":true,
         "projects":[{"activeTab":0,"id":"2E3A8A66-83C2-432B-8991-29CCEE473C25","name":"Home","path":"/Users/me","tabs":[]},
          {"activeTab":0,"id":"6FC90753-6692-47F7-BF97-B34B9FD17C77","name":"demo-project","path":"/tmp/demo","tabs":[{"activePane":"5FB5708E-1104-4146-911A-C29A205D3C50","id":"F2244D06-FDBB-4764-B474-A2E126D6674D",
           "panes":{"5FB5708E-1104-4146-911A-C29A205D3C50":{"agent":true,"agentName":"claude","cwd":"/tmp/demo"},"C5027797-4D56-4E50-9A66-A6931A4FD30A":{"agent":false,"cwd":"/tmp/demo"}},
           "tree":{"split":{"axis":"horizontal","first":{"leaf":{"_0":"C5027797-4D56-4E50-9A66-A6931A4FD30A"}},"ratio":0.5,"second":{"leaf":{"_0":"5FB5708E-1104-4146-911A-C29A205D3C50"}}}}}]}],
         "resumeAgents":false,"shiftTabSwitchesTabs":true,"showLimits":false,"showMonitor":true,"sidebarHidden":false,"sidebarWidth":250,"theme":"black","transparency":0,"version":1}
        """#
        let state = try JSONDecoder().decode(SavedState.self, from: Data(old.utf8))
        #expect(state.projects.map(\.name) == ["Home", "demo-project"])
        #expect(state.projects[1].tabs[0].tree.leaves.count == 2)
        #expect(state.projects.allSatisfy { $0.color == nil && $0.icon == nil })
        let looks = ProjectIdentity.resolve(state.projects)
        #expect(looks[0].color != looks[1].color && looks[0].icon != looks[1].icon)
    }

    @Test func looksRoundTrip() throws {
        let look = ProjectIdentity(color: .violet, icon: ProjectIcon.named("flame")!)
        let saved = SavedProject(name: "a", path: "/a", identity: look)
        let decoded = try JSONDecoder().decode(SavedProject.self, from: JSONEncoder().encode(saved))
        #expect(decoded == saved)
        #expect(ProjectIdentity.resolve([decoded]) == [look])
    }
}

@Suite struct LocalFileTests {
    @Test func linksToFiles() {
        #expect(LocalFile.path(fromLink: "file:///private/tmp/a%20b/images/1.png") == "/private/tmp/a b/images/1.png")
        #expect(LocalFile.path(fromLink: "file://localhost/tmp/1.png") == "/tmp/1.png")
        #expect(LocalFile.path(fromLink: " /tmp/1.png\n") == "/tmp/1.png")
        #expect(LocalFile.path(fromLink: "~/1.png") == NSHomeDirectory() + "/1.png")
        // On another machine, or not a file at all.
        #expect(LocalFile.path(fromLink: "file://server/tmp/1.png") == nil)
        #expect(LocalFile.path(fromLink: "https://example.com/1.png") == nil)
        #expect(LocalFile.path(fromLink: "1.png") == nil)
    }

    @Test func pictures() {
        for name in ["/a/1.png", "/a/1.JPG", "/a/1.heic", "/a/1.gif", "/a/1.webp"] { #expect(LocalFile.isPicture(name), "\(name)") }
        for name in ["/a/1.swift", "/a/run.command", "/a/png", "/a/Tool.app"] { #expect(!LocalFile.isPicture(name), "\(name)") }
    }

    @Test func pastedPaths() {
        #expect(LocalFile.pasteText(for: ["/tmp/1.png"]) == "/tmp/1.png ")
        #expect(LocalFile.pasteText(for: ["/tmp/Screenshot 1 (2).png", "/b"]) == #"/tmp/Screenshot\ 1\ \(2\).png /b "#)
        #expect(LocalFile.pasteText(for: ["/tmp/$(rm x);'q'"]) == #"/tmp/\$\(rm\ x\)\;\'q\' "#)
        #expect(LocalFile.pasteText(for: ["/tmp/é.png"]) == "/tmp/é.png ")
        // A line break in a name would press Return.
        #expect(LocalFile.pasteText(for: ["/tmp/a\nrm -rf b", "/ok"]) == "/ok ")
        #expect(LocalFile.pasteText(for: []) == "")
    }
}

@Suite struct SwitchingTests {
    @Test func draggedRowFindsItsPlace() {
        #expect(Switching.slot(at: 23, rowHeight: 46, count: 5) == 0)
        #expect(Switching.slot(at: 45.9, rowHeight: 46, count: 5) == 0)
        #expect(Switching.slot(at: 46, rowHeight: 46, count: 5) == 1)
        #expect(Switching.slot(at: 200, rowHeight: 46, count: 5) == 4)
        // Past either end it stays at the end.
        #expect(Switching.slot(at: -80, rowHeight: 46, count: 5) == 0)
        #expect(Switching.slot(at: 9000, rowHeight: 46, count: 5) == 4)
        #expect(Switching.slot(at: 10, rowHeight: 46, count: 0) == 0)
    }

    @Test func steppingGoesAround() {
        #expect(Switching.step(from: 0, by: -1, count: 3) == 2)
        #expect(Switching.step(from: 2, by: 1, count: 3) == 0)
        #expect(Switching.step(from: 1, by: -4, count: 3) == 0)
        #expect(Switching.step(from: 0, by: 1, count: 1) == nil)
        #expect(Switching.step(from: 5, by: 1, count: 3) == nil)
    }

    @Test func nextMatch() {
        let agents: Set = [1, 3]
        #expect(Switching.next(after: 1, count: 4, where: agents.contains) == 3)
        #expect(Switching.next(after: 3, count: 4, where: agents.contains) == 1)
        #expect(Switching.next(after: nil, count: 4) { $0 == 0 } == 0)
        // The only match is where you are.
        #expect(Switching.next(after: 2, count: 4) { $0 == 2 } == 2)
        #expect(Switching.next(after: 0, count: 4) { _ in false } == nil)
        #expect(Switching.next(after: nil, count: 0) { _ in true } == nil)
    }

    @Test func successorAfterRemoval() {
        let ids = (0..<4).map { _ in UUID() }
        #expect(Switching.successor(of: ids[1], in: ids, removing: [ids[0]]) == ids[1])
        #expect(Switching.successor(of: ids[1], in: ids, removing: [ids[1], ids[2]]) == ids[3])
        #expect(Switching.successor(of: ids[3], in: ids, removing: [ids[3]]) == ids[2])
        #expect(Switching.successor(of: ids[0], in: ids, removing: Set(ids)) == nil)
        #expect(Switching.successor(of: nil, in: [], removing: []) == nil)
    }

    @Test func previousProjectTogglesAndSkipsRemovedOnes() {
        let a = UUID(), b = UUID(), c = UUID()
        var recent = RecentVisits()
        #expect(recent.previous(to: nil, among: [a, b, c]) == nil)
        for id in [a, b, c] { recent.visit(id) }
        #expect(recent.previous(to: c, among: [a, b, c]) == b)
        recent.visit(b)
        #expect(recent.previous(to: b, among: [a, b, c]) == c)
        #expect(recent.previous(to: b, among: [a, b]) == a)
        #expect(recent.previous(to: b, among: [b]) == nil)
    }
}

@Suite struct AppIconTests {
    @Test func everyIconIsDrawn() {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Assets/Icons").standardizedFileURL
        #expect(AppIcon.all.first?.id == SavedState.defaultIcon)
        #expect(Set(AppIcon.all.map(\.id)).count == AppIcon.all.count)
        for icon in AppIcon.all { #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(icon.id + ".png").path), "\(icon.id)") }
        #expect(AppIcon.known("cube") == "cube")
        #expect(AppIcon.known("gone") == SavedState.defaultIcon)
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
