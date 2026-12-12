import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// The configurable widget: what each Tool setting shows, and that every state fits the
/// widget's real size (lesson 26).
@MainActor
@Suite(.noVisibleWindows) struct WidgetTests {
    let ctx = PreviewStates.context
    var claude: ToolSnapshot { ToolSnapshot(tool: .claudeCode, usage: SampleData.snapshot(now: PreviewStates.now, timeZone: PreviewStates.timeZone, age: 4 * 60)) }
    var codex: ToolSnapshot { ToolSnapshot(tool: .codex, usage: PreviewStates.codexUsage) }
    var grok: ToolSnapshot { ToolSnapshot(tool: .grok, usage: PreviewStates.grokUsage) }

    /// The medium widget's content area in Notification Center, and the small one's.
    static let medium = CGSize(width: 332, height: 138)
    static let small = CGSize(width: 138, height: 138)

    // MARK: 0.3: Grok in the widgets

    /// The Tool setting "Grok" shows Grok's numbers and nobody else's; without numbers it says
    /// how to connect Grok.
    @Test func theGrokSettingShowsGrok() {
        let three = [claude, codex, grok]
        guard case .tool(let g) = WidgetContent.make(choice: .grok, tools: three, groupAvailable: true, context: ctx) else { Issue.record("grok"); return }
        #expect(g.tool == .grok)
        #expect(g.display.primary?.percent == 27)
        #expect(WidgetContent.make(choice: .grok, tools: [claude, codex], groupAvailable: true, context: ctx) == .waiting(.grok))
        #expect(WidgetContent.make(choice: .grok, tools: three, groupAvailable: false, context: ctx) == .unavailable)
        // Every tool has a widget setting of its own, and each setting names a different tool.
        let settings = WidgetTool.allCases.compactMap(\.tool)
        #expect(Set(settings) == Set(Tool.allCases) && settings.count == Tool.allCases.count, "widget settings cover \(settings)")
        // The waiting card's words: they name Grok and Settings, in both sizes.
        for small in [true, false] {
            let text = Tool.grok.widgetWaitingText(small: small) ?? ""
            #expect(text.contains("Grok") && text.contains("Settings"), "the Grok waiting card says: \(text)")
            // From the review: the widget can't tell "not connected" from "connected, no numbers
            // yet" (or "no plan limit"), so its words must be true in both: it never just says "Connect".
            for tool in [Tool.codex, .grok] {
                let words = tool.widgetWaitingText(small: small) ?? ""
                #expect(words.hasPrefix("No numbers from \(tool.displayName) yet."), "\(tool) waiting card: \(words)")
                #expect(!words.hasPrefix("Connect") && !words.contains("click Connect next to"), "\(tool) waiting card tells a connected user to connect: \(words)")
            }
            #expect(!text.contains("Codex") && !text.contains("Claude"))
            #expect((Tool.codex.widgetWaitingText(small: small) ?? "").contains("Codex"))
            // Claude Code's widget shows the setup steps instead.
            #expect(Tool.claudeCode.widgetWaitingText(small: small) == nil)
        }
    }

    /// All tools with three tools: all three, closest to a limit first.
    @Test func allToolsHoldsThreeTools() {
        guard case .all(let all) = WidgetContent.make(choice: .all, tools: [claude, codex, grok], groupAvailable: true, context: ctx) else { Issue.record("all"); return }
        #expect(all.map(\.tool) == [.codex, .claudeCode, .grok])   // 64%, 41%, 27%
        // Two of three connected: the two-tool view, as in 0.2.
        guard case .all(let two) = WidgetContent.make(choice: .all, tools: [claude, grok], groupAvailable: true, context: ctx) else { Issue.record("two"); return }
        #expect(two.map(\.tool) == [.claudeCode, .grok])
    }

    /// Three tools with the given usage, as All tools content at the fixed moment.
    func threeTools(claude c: UsageSnapshot? = nil, codex x: UsageSnapshot? = nil, grok g: UsageSnapshot? = nil, now: Date = PreviewStates.now) -> WidgetContent {
        let ctx = DisplayContext(now: now, timeZone: PreviewStates.timeZone, clock: .twelveHour)
        return WidgetContent.make(choice: .all, tools: [
            ToolSnapshot(tool: .claudeCode, usage: c ?? claude.usage), ToolSnapshot(tool: .codex, usage: x ?? codex.usage), ToolSnapshot(tool: .grok, usage: g ?? grok.usage),
        ], groupAvailable: true, context: ctx)
    }

    /// The widest and tallest three-tool states: every tool at "100%+ used", resets exactly a
    /// week away (they show a date), a reset that has passed, and two tools with old numbers.
    var threeToolStates: [(String, WidgetContent)] {
        let now = PreviewStates.now
        func week(_ percent: Double, resets: TimeInterval, age: TimeInterval = 120, outOfRange: Bool = false) -> UsageSnapshot {
            UsageSnapshot(updatedAt: now.addingTimeInterval(-age), limits: [
                LimitWindow(id: LimitKind.weekly, usedPercent: percent, outOfRange: outOfRange, resetsAt: now.addingTimeInterval(resets), label: "This week", windowMinutes: 10080),
            ])
        }
        let weekAway: TimeInterval = 7 * 86400
        var cal = Calendar(identifier: .gregorian); cal.timeZone = PreviewStates.timeZone
        let afterMidnight = cal.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 0, minute: 30))!
        func old(_ minutes: Double) -> UsageSnapshot {
            UsageSnapshot(updatedAt: afterMidnight.addingTimeInterval(-minutes * 60), limits: [
                LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: afterMidnight.addingTimeInterval(4 * 86400), label: "This week", windowMinutes: 10080),
            ])
        }
        return [
            ("three tools", threeTools()),
            ("three tools, all over 100% and a week away", threeTools(claude: week(140, resets: weekAway, outOfRange: true), codex: week(130, resets: weekAway, outOfRange: true), grok: week(120, resets: weekAway, outOfRange: true))),
            ("three tools, one reset passed", threeTools(grok: week(88, resets: -3 * 3600))),
            ("three tools, Codex and Grok old", threeTools(codex: week(64, resets: 4 * 86400, age: 70 * 60), grok: week(27, resets: 3 * 86400, age: 3 * 86400))),
            ("three tools, longest dates", threeTools(claude: SampleData.snapshot(now: afterMidnight, timeZone: PreviewStates.timeZone, age: 32 * 60), codex: old(8 * 1440 + 32), grok: old(9 * 1440 + 47), now: afterMidnight)),
        ]
    }

    /// PRD section 5: All tools fits three tools at 332 x 138. Every tool's row is really there,
    /// inside the widget, one under the other, and the "As of" line is below them, also inside.
    /// (Measured on the rows themselves, laid out at the widget's real size: lesson 140.)
    @Test(arguments: [false, true])
    func allToolsFitsThreeToolsInTheMediumWidget(dark: Bool) {
        for (name, content) in threeToolStates {
            guard case .all(let tools) = content, tools.count == 3 else { Issue.record("\(name) isn't three tools: \(content)"); continue }
            let r = WindowHarness.popover(WidgetCard(content: content, layout: .medium, live: false)
                .frame(width: Self.medium.width, height: Self.medium.height), dark: dark)
            let rows = tools.map { r.frames["widget: row \($0.tool.rawValue)"] }
            #expect(!rows.contains(nil), "\(name): rows drawn for \(r.frames.keys.sorted())")
            var below: CGFloat = 0
            for (tool, frame) in zip(tools, rows) {
                guard let frame else { continue }
                #expect(frame.minY >= below - 0.5, "\(name): \(tool.tool)'s row starts at \(frame.minY), the one above ends at \(below)")
                #expect(frame.minX >= -0.5 && frame.maxX <= Self.medium.width + 0.5, "\(name): \(tool.tool)'s row spans x \(frame.minX)...\(frame.maxX)")
                #expect(frame.height >= 20, "\(name): \(tool.tool)'s row is only \(frame.height) points tall")
                below = frame.maxY
            }
            if let asOf = r.frames["widget: as of"] {
                #expect(asOf.minY >= below - 0.5, "\(name): the As of line starts at \(asOf.minY), the last row ends at \(below)")
                #expect(asOf.maxY <= Self.medium.height + 0.5, "\(name): the As of line ends at \(asOf.maxY) of \(Self.medium.height) points")
                #expect(asOf.maxX <= Self.medium.width + 0.5, "\(name): the As of line ends at x \(asOf.maxX)")
            } else {
                Issue.record("\(name): no As of line: \(r.frames.keys.sorted())")
            }
            // Nothing in a row is cut off: its name, its percent and whatever reset text it shows.
            for (probe, frame) in r.frames where probe.hasPrefix("widget: row part ") {
                #expect(frame.minX >= -0.5 && frame.maxX <= Self.medium.width + 0.5, "\(name): \(probe) spans x \(frame.minX)...\(frame.maxX)")
            }
            #expect(r.frames.keys.filter { $0.hasPrefix("widget: row part name ") }.count == 3, "\(name): every row shows its tool's name")
            #expect(r.frames.keys.filter { $0.hasPrefix("widget: row part percent ") }.count == 3, "\(name): every row shows its percent")
            // From the review: and its reset time, in whichever version fits. (The empty fallback has no probe.)
            #expect(r.frames.keys.filter { $0.hasPrefix("widget: row part reset ") }.count == 3, "\(name): every row shows a reset time: \(r.frames.keys.sorted())")
        }
    }

    /// Two tools keep 0.2.3's roomier rows (the reset time on its own line), so nothing changes
    /// for people with two tools. Three tools use the compact rows.
    @Test func twoToolsKeepTheRoomierRows() {
        let two = WidgetContent.make(choice: .all, tools: [claude, codex], groupAvailable: true, context: ctx)
        let r2 = WindowHarness.popover(WidgetCard(content: two, layout: .medium, live: false).frame(width: Self.medium.width, height: Self.medium.height), dark: false)
        let r3 = WindowHarness.popover(WidgetCard(content: threeTools(), layout: .medium, live: false).frame(width: Self.medium.width, height: Self.medium.height), dark: false)
        let tall = r2.frames["widget: row codex"]?.height ?? 0
        let compact = r3.frames["widget: row codex"]?.height ?? .infinity
        #expect(tall >= 38, "a two-tool row is \(tall) points tall")
        #expect(compact < tall - 8, "a three-tool row is \(compact) points tall, a two-tool row \(tall)")
    }

    /// The "As of" line with two older tools is never cut off: the widget draws the longest
    /// version that fits its 332 points, and the shortest version always fits.
    @Test func theAsOfLineFitsWithTwoOlderTools() {
        for (name, content) in threeToolStates {
            guard case .all(let tools) = content else { continue }
            let widths = (0..<WidgetAsOfLine.levels).map { NSHostingView(rootView: AllToolsAsOfLine(tools: tools, level: $0)).fittingSize.width }
            #expect(widths == widths.sorted(by: >), "\(name): a shorter version is wider: \(widths)")
            #expect(widths[WidgetAsOfLine.levels - 1] <= Self.medium.width + 0.5, "\(name): even the shortest line needs \(widths[WidgetAsOfLine.levels - 1]) points")
            // The line as the widget draws it (the longest version that fits), measured where it
            // really lands in a 332-point row. (Measuring a view that was given a fixed 332-point
            // frame always answers 332, so that check could never fail: found by a planted bug.)
            let r = WindowHarness.popover(HStack(spacing: 0) { AllToolsAsOfLine(tools: tools).layoutProbe("line"); Spacer(minLength: 0) }
                .frame(width: Self.medium.width, height: 20), dark: false)
            if let line = r.frames["line"] {
                #expect(line.minX >= -0.5 && line.maxX <= Self.medium.width + 0.5, "\(name): the line the widget draws spans x \(line.minX)...\(line.maxX)")
            } else {
                Issue.record("\(name): the As of line was never laid out")
            }
        }
        // The longest dates really need a shorter version (so this test would notice a line that never shortens).
        if case .all(let longest)? = threeToolStates.first(where: { $0.0 == "three tools, longest dates" })?.1 {
            let line = WidgetAsOfLine.make(longest)
            #expect(line.older.map(\.tool) == [.codex, .grok])
            let full = NSHostingView(rootView: AllToolsAsOfLine(tools: longest, level: 0)).fittingSize.width
            #expect(full > Self.medium.width, "the full line with the longest dates needs only \(full) points; pick longer dates for this test")
        }
    }

    /// The app hands every connected tool to the widgets and to alerts from one list. The app
    /// target has no tests, so this reads its source.
    @Test func theAppHandsEveryToolToTheWidgets() throws {
        let text = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("App/Sources/AppModel.swift"), encoding: .utf8)
        #expect(text.contains("AppGroupFiles.publishTools(toolSnapshots, to:"), "the widgets' file isn't written from the one list")
        #expect(text.contains("AlertPlanner.evaluate(tools: toolSnapshots,"), "alerts aren't planned from the one list")
        // The list comes from a switch over every tool with no default, so the compiler refuses a forgotten tool.
        let usage = try #require(text.range(of: "func usage(of tool: Tool) -> UsageSnapshot? {"), "AppModel has no usage(of:)")
        let body = text[usage.upperBound...].prefix(400)
        for tool in Tool.allCases {
            #expect(body.contains("case .\(String(describing: tool)):"), "usage(of:) has no case for \(tool)")
        }
        #expect(!body.prefix(while: { $0 != "}" }).contains("default:"), "usage(of:) must not have a default case")
        // Grok's numbers reach the widget when they change and leave it on Disconnect.
        for function in ["func refreshGrok()", "func disconnectGrok()"] {
            let start = try #require(text.range(of: function), "AppModel has no \(function)")
            let end = text[start.upperBound...].range(of: "\n    }\n")?.lowerBound ?? text.endIndex
            #expect(text[start.upperBound..<end].contains("publishToWidget()"), "\(function) doesn't update the widgets' file")
        }
    }

    /// The widget's own Tool list (in the widget target, which has no tests) offers every tool.
    @Test func theWidgetsToolListOffersEveryTool() throws {
        let text = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("Widgets/Sources/WiggleroomWidgets.swift"), encoding: .utf8)
        for tool in Tool.allCases {
            let name = String(describing: tool)
            #expect(text.contains(".\(name): \"\(tool.displayName)\","), "the widget's Tool list has no \(tool.displayName)")
            #expect(text.contains("case .\(name): .\(name)"), "the widget's Tool setting \(name) doesn't map to \(name)")
        }
        #expect(text.contains(".all: \"All tools\","))
    }

    /// A widget placed with 0.1 has no Tool setting yet; it gets the default, Claude Code, and
    /// reads 0.1's App Group file until the 0.2 app writes the new one.
    @Test func oneDotOneWidgetKeepsShowingClaudeCode() throws {
        let group = FileManager.default.temporaryDirectory.appendingPathComponent("wg-\(UUID().uuidString)", isDirectory: true)
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WIGGLEROOM_TEST_TMP"] ?? group.deletingLastPathComponent().path)
            .appendingPathComponent("wg-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try claude.usage.encoded().write(to: folder.appendingPathComponent(AppGroupFiles.snapshotName))
        let tools = AppGroupFiles.readTools(in: folder, now: PreviewStates.now)
        let content = WidgetContent.make(choice: .claudeCode, tools: tools, groupAvailable: true, context: ctx)
        guard case .tool(let t) = content else { Issue.record("expected Claude Code's numbers, got \(content)"); return }
        #expect(t.tool == .claudeCode)
        #expect(t.display.primary?.percent == 41)
    }

    @Test func eachToolSettingShowsTheRightThing() {
        let both = [claude, codex]
        guard case .tool(let c) = WidgetContent.make(choice: .codex, tools: both, groupAvailable: true, context: ctx) else { Issue.record("codex"); return }
        #expect(c.tool == .codex)
        guard case .all(let all) = WidgetContent.make(choice: .all, tools: both, groupAvailable: true, context: ctx) else { Issue.record("all"); return }
        #expect(all.map(\.tool) == [.codex, .claudeCode])   // Codex is at 64%, closest to a limit
        #expect(WidgetContent.make(choice: .codex, tools: [claude], groupAvailable: true, context: ctx) == .waiting(.codex))
        #expect(WidgetContent.make(choice: .all, tools: [], groupAvailable: true, context: ctx) == .waiting(nil))
        #expect(WidgetContent.make(choice: .all, tools: both, groupAvailable: false, context: ctx) == .unavailable)
        // All tools with one tool connected is just that tool.
        guard case .tool(let only) = WidgetContent.make(choice: .all, tools: [claude], groupAvailable: true, context: ctx) else { Issue.record("one"); return }
        #expect(only.tool == .claudeCode)
    }

    /// 0.2.3: All tools with a tool whose numbers are older (D186, D187).
    var oldToolStates: [(String, WidgetContent)] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = PreviewStates.timeZone
        func all(now: Date, claudeMinutes: Double, codexMinutes: Double) -> WidgetContent {
            let ctx = DisplayContext(now: now, timeZone: PreviewStates.timeZone, clock: .twelveHour)
            let c = SampleData.snapshot(now: now, timeZone: PreviewStates.timeZone, age: claudeMinutes * 60)
            let x = UsageSnapshot(updatedAt: now.addingTimeInterval(-codexMinutes * 60), limits: [
                LimitWindow(id: LimitKind.session, usedPercent: 12, resetsAt: now.addingTimeInterval(2 * 3600), label: "5-hour", windowMinutes: 300),
                LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: now.addingTimeInterval(4 * 86400), label: "This week", windowMinutes: 10080),
            ])
            return WidgetContent.make(choice: .all, tools: [ToolSnapshot(tool: .claudeCode, usage: c), ToolSnapshot(tool: .codex, usage: x)],
                                      groupAvailable: true, context: ctx)
        }
        let afterMidnight = cal.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 0, minute: 30))!
        return [
            ("all, Codex 70 minutes old", all(now: PreviewStates.now, claudeMinutes: 2, codexMinutes: 70)),
            ("all, Codex 3 days old", all(now: PreviewStates.now, claudeMinutes: 2, codexMinutes: 3 * 1440 + 30)),
            ("all, both stale", all(now: PreviewStates.now, claudeMinutes: 120, codexMinutes: 180)),
            // The longest texts: Claude Code from 11:58 PM yesterday (stale), Codex 8 days old.
            ("all, longest dates", all(now: afterMidnight, claudeMinutes: 32, codexMinutes: 8 * 1440 + 32)),
        ]
    }

    /// 0.2.3: the All tools "As of" line is never cut off. The full line fits the medium widget's
    /// 332 points even with the longest dates, and each shorter version really is shorter, down
    /// to one that fits a much narrower widget.
    @Test func allToolsAsOfLineIsNeverCutOff() {
        for (name, content) in oldToolStates {
            guard case .all(let tools) = content else { Issue.record("\(name) isn't All tools: \(content)"); continue }
            let widths = (0..<WidgetAsOfLine.levels).map {
                NSHostingView(rootView: AllToolsAsOfLine(tools: tools, level: $0)).fittingSize.width
            }
            #expect(widths[0] <= 332 + 0.5, "\(name): the full line needs \(widths[0]) of 332 points")
            #expect(widths == widths.sorted(by: >), "\(name): a shorter version is wider: \(widths)")
            if name == "all, longest dates" {
                #expect(widths[0] > widths[1] && widths[1] > widths[2], "longest dates: each version should be shorter: \(widths)")
                #expect(widths[2] <= 200, "the shortest version needs \(widths[2]) points")
            }
        }
    }

    /// Every widget state at the size Notification Center gives it (content area inside the
    /// 16-point margin): it must need no more height than there is.
    @Test func everyWidgetStateFits() {
        let both = [claude, codex]
        let contents: [(String, WidgetContent)] = [
            ("claude", WidgetContent.make(choice: .claudeCode, tools: both, groupAvailable: true, context: ctx)),
            ("codex", WidgetContent.make(choice: .codex, tools: both, groupAvailable: true, context: ctx)),
            ("all", WidgetContent.make(choice: .all, tools: both, groupAvailable: true, context: ctx)),
            ("codex waiting", .waiting(.codex)), ("claude waiting", .waiting(.claudeCode)), ("unavailable", .unavailable),
            ("grok", WidgetContent.make(choice: .grok, tools: both + [grok], groupAvailable: true, context: ctx)),
            ("grok waiting", .waiting(.grok)), ("nothing yet", .waiting(nil)),
        ] + oldToolStates + threeToolStates
        for (name, content) in contents {
            for (layout, size) in [(CardLayout.small, CGSize(width: 138, height: 138)), (.medium, CGSize(width: 332, height: 138))] {
                let need = NSHostingView(rootView: WidgetCard(content: content, layout: layout, live: false)
                    .frame(width: size.width).fixedSize(horizontal: false, vertical: true)).fittingSize
                #expect(need.height <= size.height + 0.5, "\(name) \(layout): needs \(need.height) of \(size.height) points")
                #expect(need.width <= size.width + 0.5, "\(name) \(layout): needs \(need.width) of \(size.width) points wide")
            }
        }
    }
}
