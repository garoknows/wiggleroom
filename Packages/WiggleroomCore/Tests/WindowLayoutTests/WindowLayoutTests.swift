import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

// Lesson 26: every window and the popover are opened offscreen at their real size, exactly as
// the app opens them (WindowFactory), and nothing may be wider than what can be seen.
// Wiggleroom 0.1.0's setup window failed this: its content was laid out 756 points wide in a
// 620-point window, so 68 points were cut off each side.

@MainActor
@Suite(.serialized, .noVisibleWindows) struct WindowLayoutTests {
    nonisolated static let schemes = [false, true]   // light, dark

    @Test(arguments: schemes, [false, true])
    func setupWindowFitsItsWindow(dark: Bool, legacyScrollers: Bool) {
        // The states include the longest Connect message (a long file path) and the unsigned note.
        // (Larger Dynamic Type sizes don't change these macOS windows: measured identical.)
        for (state, model) in PreviewStates.models() {
            let r = WindowHarness.window(SetupView(model: model, sample: PreviewStates.bothLimits, done: {}),
                                         dark: dark, legacyScrollers: legacyScrollers)
            #expect(r.contentSize.width == WindowSizes.setup.width, "setup (\(state)) window is \(r.contentSize.width) wide")
            #expect(r.frames["setup: content"] != nil, "the setup content probe never reported")
            #expect(WindowHarness.overflows(r).isEmpty, "setup (\(state)): \(WindowHarness.overflows(r))")
        }
    }

    /// Each picture is laid out (not only drawn) no wider than the room it's given: the width of
    /// the content, which is less when scroll bars take space.
    @Test func setupPicturesAreLaidOutInsideTheContent() {
        let r = WindowHarness.window(SetupView(model: PreviewWindowModel(), sample: PreviewStates.bothLimits, done: {}), dark: false)
        guard let room = r.frames["setup: content"] else { Issue.record("the setup content probe never reported"); return }
        for n in 1...3 {
            // Where the picture is laid out, and where it is actually drawn after scaling.
            for name in ["setup: picture \(n)", "setup: picture \(n) drawn"] {
                let f = r.frames[name]
                #expect(f != nil, "\(name) probe never reported")
                if let f {
                    #expect(f.minX >= room.minX - 0.5 && f.maxX <= room.maxX + 0.5,
                            "\(name) spans x \(f.minX)...\(f.maxX); the content spans \(room.minX)...\(room.maxX)")
                }
            }
        }
        // The widest picture (700 points) is scaled down to fill the room exactly, not cut off.
        let laidOut = r.frames["setup: picture 3"]?.width ?? 0
        let drawn = r.frames["setup: picture 3 drawn"]?.width ?? 0
        #expect(abs(drawn - laidOut) < 1 && abs(laidOut - room.width) < 1,
                "picture 3 is laid out \(laidOut) wide and drawn \(drawn) wide; the content is \(room.width) wide (window \(r.contentSize.width), visible \(r.visibleWidth))")
    }

    @Test(arguments: schemes, [false, true])
    func settingsWindowFitsItsWindow(dark: Bool, legacyScrollers: Bool) {
        for (state, model) in PreviewStates.models() {
            let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
            #expect(r.contentSize.width == WindowSizes.settings.width, "Settings (\(state)) window is \(r.contentSize.width) wide")
            #expect(r.frames["settings: label Claude Code"] != nil && r.frames["settings: data buttons"] != nil && r.frames["settings: disclaimer"] != nil, "the Settings probes never reported")
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(state)): \(WindowHarness.overflows(r))")
        }
    }

    /// A watcher that isn't running is said in Settings > Tools, in the popover footer's own
    /// words (0.2.2). The "Watching…" line is left out: each tool's row says "Connected" (0.3.0).
    @Test func settingsShowsEveryWatcherThatIsNotRunning() {
        let model = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: PreviewStates.bothLimits)
        model.codexConnected = true
        model.codexDisplay = PreviewStates.codex
        model.codexWatching = false
        #expect(model.watcherLines.count == 2)
        let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: false)
        #expect(model.watcherLines.map(\.ok) == [false, true])
        #expect(r.frames["settings: watcher line 0"] != nil, "\(model.watcherLines[0].text) isn't in Settings")
        #expect(r.frames["settings: watcher line 1"] == nil, "a watcher that is running needs no line")
        // Everything watched: no line at all.
        let fine = WindowHarness.window(SettingsView(model: PreviewStates.threeTools(), openSetup: {}), dark: false)
        #expect(fine.frames["settings: watcher line 0"] == nil)
        #expect(!fine.frames.isEmpty)
    }

    /// The popover is as tall as its content: one row and no gap for a weekly-only plan. With two
    /// tools it is compact (0.2.1): each tool's weekly row, plus any other limit at 75% or more.
    @Test(arguments: schemes)
    func popoverSizesToItsContent(dark: Bool) {
        let weekly = PreviewWindowModel(display: PreviewStates.weeklyOnly)
        let both = PreviewWindowModel(display: PreviewStates.bothLimits)
        let two = PreviewWindowModel(display: PreviewStates.bothLimits)
        two.codexConnected = true
        two.codexDisplay = PreviewStates.codex
        let twoWarning = PreviewWindowModel(display: PreviewStates.bothLimits)
        twoWarning.codexConnected = true
        twoWarning.codexDisplay = PreviewStates.codexWarning
        // 0.2.2: Codex's numbers are over an hour old, so Codex gets its own "As of" line.
        let codexOld = PreviewWindowModel(display: PreviewStates.bothLimits)
        codexOld.codexConnected = true
        codexOld.codexDisplay = PreviewStates.codexOld
        let codexWaiting = PreviewWindowModel(display: PreviewStates.weeklyOnly)
        codexWaiting.codexConnected = true
        var heights: [String: CGFloat] = [:]
        for (name, model) in [("weekly-only", weekly), ("both", both), ("two-tools", two), ("two-tools-warning", twoWarning), ("two-tools-codex-old", codexOld), ("codex-waiting", codexWaiting)] {
            let r = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
            #expect(WindowHarness.overflows(r).isEmpty, "popover (\(name)): \(WindowHarness.overflows(r))")
            #expect(r.contentSize.width == WindowSizes.popoverWidth)
            // The cards are shown at their natural height, not stretched to fill the popover.
            let natural = naturalCardHeight(model)
            let card = r.frames["popover: card"]?.height ?? .infinity
            #expect(card <= natural + 1, "popover (\(name)): the cards are \(card) tall but need only \(natural)")
            // And the popover has no empty space around its content.
            let content = r.frames["popover: content"]?.height ?? .infinity
            #expect(abs(r.contentSize.height - content) <= 1, "popover (\(name)) is \(r.contentSize.height) tall for \(content) of content")
            heights[name] = r.contentSize.height
        }
        if let one = heights["weekly-only"], let b = heights["both"], let t = heights["two-tools"], let w = heights["two-tools-warning"] {
            #expect(one < b, "a second limit should add a row: \(one), \(b)")
            // Two tools with low 5-hour limits take no more room than one tool with both limits.
            #expect(t <= b, "the two-tool popover should be compact: \(t) tall, one tool with both limits is \(b)")
            // A 5-hour limit at 75% or more adds its row.
            #expect(w > t, "a 5-hour limit at 75% or more should add a row: \(w), \(t)")
            // An old tool adds its own small "As of" line, much less than a row.
            if let o = heights["two-tools-codex-old"] {
                #expect(o > t + 8 && o < w, "an old tool should add one small line: \(o), two tools \(t), with a row \(w)")
            }
        }
    }
}

// 0.3: Grok as the third tool in the popover and in Settings > Tools.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct GrokLayoutTests {
    nonisolated static let schemes = [false, true]   // light, dark

    func popover(_ model: PreviewWindowModel, dark: Bool) -> WindowHarness.Result {
        WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
    }

    /// Everything the popover would show for `model`, measured the same way as the 0.2 tests.
    func check(_ name: String, _ model: PreviewWindowModel, dark: Bool) -> CGFloat {
        let r = popover(model, dark: dark)
        #expect(WindowHarness.overflows(r).isEmpty, "popover (\(name)): \(WindowHarness.overflows(r))")
        #expect(r.contentSize.width == WindowSizes.popoverWidth)
        let natural = naturalCardHeight(model)
        let card = r.frames["popover: card"]?.height ?? .infinity
        #expect(card <= natural + 1, "popover (\(name)): the cards are \(card) tall but need only \(natural)")
        let content = r.frames["popover: content"]?.height ?? .infinity
        #expect(abs(r.contentSize.height - content) <= 1, "popover (\(name)) is \(r.contentSize.height) tall for \(content) of content")
        return r.contentSize.height
    }

    @Test func thePreviewModelCountsGrokAsATool() {
        let three = PreviewStates.threeTools()
        #expect(Set(three.toolDisplays.map(\.tool)) == [.claudeCode, .codex, .grok])
        #expect(three.connectedTools == [.claudeCode, .codex, .grok])
        #expect(three.watcherLines == [WatcherLine(text: "Watching Claude Code, Codex and Grok", ok: true)])
        // Connected, no numbers yet: a connected tool, but not one with numbers.
        let waiting = PreviewStates.threeTools(grok: nil)
        #expect(Set(waiting.toolDisplays.map(\.tool)) == [.claudeCode, .codex])
        #expect(waiting.connectedTools == [.claudeCode, .codex, .grok])
        // Not connected: Grok appears nowhere.
        let two = PreviewStates.threeTools()
        two.grokConnected = false
        #expect(Set(two.toolDisplays.map(\.tool)) == [.claudeCode, .codex])
        #expect(two.connectedTools == [.claudeCode, .codex])
        #expect(two.watcherLines == [WatcherLine(text: "Watching Claude Code and Codex", ok: true)])
        // Connected but its folder can't be watched: the footer says so.
        let lost = PreviewStates.threeTools()
        lost.grokWatching = false
        #expect(lost.watcherLines == [WatcherLine(text: "Not watching Grok: \(WatcherSummary.folderMissing)", ok: false),
                                      WatcherLine(text: "Watching Claude Code and Codex", ok: true)])
    }

    /// Three tools stay compact: one weekly row each. Grok's row adds one row's height to the
    /// two-tool popover, and nothing is cut off.
    @Test(arguments: schemes)
    func thePopoverFitsThreeTools(dark: Bool) {
        let twoModel = PreviewStates.threeTools()
        twoModel.grokConnected = false
        let two = check("two-tools", twoModel, dark: dark)
        let three = check("three-tools", PreviewStates.threeTools(), dark: dark)
        let row = three - two
        #expect(row > 30 && row < 70, "Grok should add one row to the popover: two tools \(two), three tools \(three)")
        // Grok's numbers over an hour old: its own small "As of" line, much less than a row.
        let old = check("three-tools-grok-old", PreviewStates.threeTools(grok: PreviewStates.grokOld), dark: dark)
        #expect(old > three + 8 && old < three + 30, "an old Grok should add one small line: \(old), three tools \(three)")
        // Grok alone (the only connected tool): its full card under its name.
        let alone = PreviewWindowModel(display: nil)
        alone.grokConnected = true
        alone.grokDisplay = PreviewStates.grok
        #expect(alone.toolDisplays.map(\.tool) == [.grok])
        _ = check("grok-only", alone, dark: dark)
    }

    /// Grok connected with no numbers yet: a short note under its name says when they'll come.
    @Test(arguments: schemes)
    func thePopoverSaysWhenGroksNumbersArrive(dark: Bool) {
        let twoModel = PreviewStates.threeTools()
        twoModel.grokConnected = false
        let two = check("two-tools", twoModel, dark: dark)
        let waiting = check("grok-waiting", PreviewStates.threeTools(grok: nil), dark: dark)
        #expect(waiting > two + 30, "a waiting Grok should add its name and a note: \(waiting), two tools \(two)")
    }

    @Test(arguments: schemes, [false, true])
    func settingsHasAGrokRowThatFits(dark: Bool, legacyScrollers: Bool) {
        let notFound = PreviewStates.threeTools(grok: nil)
        notFound.grokConnected = false
        notFound.grokInstalled = false
        notFound.grokStatusText = GrokStatusText.notFound
        let changed = PreviewStates.threeTools(grok: nil)
        changed.grokStatusText = GrokStatusText.formatChanged   // the longest Grok sentence
        for (state, model) in [("three-tools", PreviewStates.threeTools()), ("grok-waiting", PreviewStates.threeTools(grok: nil)),
                               ("grok-not-found", notFound), ("grok-format-changed", changed)] {
            let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
            #expect(r.contentSize.width == WindowSizes.settings.width)
            #expect(r.frames["settings: Grok row"] != nil, "Settings (\(state)) has no Grok row")
            #expect(r.frames["settings: Codex row"] != nil && r.frames["settings: Claude Code row"] != nil)
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(state)): \(WindowHarness.overflows(r))")
        }
    }
}

/// 0.3.0 (left from the Phase 1 review): whenever a row says "Click Check Again", the row has a
/// Check Again button, and it fits next to Disconnect.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct CheckAgainTests {
    @Test(arguments: [false, true], [false, true])
    func aRowThatSaysCheckAgainHasThatButton(dark: Bool, legacyScrollers: Bool) {
        let words = "Connected, but not watching. Click Check Again."
        #expect(CodexStatusText.text(connected: true, installed: true, status: .ok, watching: false, hasNumbers: true) == words)
        #expect(GrokStatusText.text(connected: true, installed: true, status: .ok, watching: false, hasNumbers: true) == words)
        let lost = PreviewStates.threeTools()
        lost.codexWatching = false; lost.codexStatusText = words
        lost.grokWatching = false; lost.grokStatusText = words
        let r = WindowHarness.window(SettingsView(model: lost, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
        #expect(WindowHarness.overflows(r).isEmpty, "Settings (not watching): \(WindowHarness.overflows(r))")
        for tool in ["Codex", "Grok"] {
            let button = r.frames["settings: \(tool) check again"]
            #expect(button != nil, "the \(tool) row says Click Check Again but has no such button")
            if let button { #expect(button.width > 40 && button.maxX <= r.visibleWidth + 0.5) }
        }
        // Watching as usual: only Disconnect.
        let fine = WindowHarness.window(SettingsView(model: PreviewStates.threeTools(), openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
        #expect(fine.frames["settings: Codex check again"] == nil && fine.frames["settings: Grok check again"] == nil)
        // Not installed: the row's one button is Check Again, as before.
        let missing = PreviewStates.threeTools(grok: nil)
        missing.grokConnected = false; missing.grokInstalled = false; missing.grokStatusText = GrokStatusText.notFound
        let m = WindowHarness.window(SettingsView(model: missing, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
        #expect(m.frames["settings: Grok check again"] != nil)
    }
}

/// The height the popover's cards need, built here from the model's tools and not through
/// `PopoverCards`, so a wrong or extra block in the popover shows up as a difference.
@MainActor func naturalCardHeight(_ model: PreviewWindowModel) -> CGFloat {
    let waiting = model.connectedTools.filter { t in !model.toolDisplays.contains { $0.tool == t } }
    let plan = model.menuBarChoice.popoverPlan(tools: model.toolDisplays, waiting: waiting)
    let picker = plan.showsPicker ? MenuBarPicker(choice: model.menuBarChoice, select: { _ in }) : nil
    return NSHostingView(rootView: ToolBlocks(plan: plan, live: true, picker: picker)
        .frame(width: WindowSizes.popoverWidth - 32).fixedSize(horizontal: false, vertical: true)).fittingSize.height
}
