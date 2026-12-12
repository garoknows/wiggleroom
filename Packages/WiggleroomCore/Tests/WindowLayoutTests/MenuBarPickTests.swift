import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// 0.3: picking the menu bar's tool from the popover, and the "Menu bar shows" list in Settings.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct MenuBarPickTests {
    nonisolated static let schemes = [false, true]   // light, dark

    func popover(_ model: PreviewWindowModel, dark: Bool = false) -> WindowHarness.Result {
        WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
    }

    /// The marks in a popover by name: the tools' marks top to bottom, then the "Highest of my
    /// tools" control (wherever it sits): ["codex (selected)", "claude-code", "grok", "highest"].
    func marks(_ r: WindowHarness.Result) -> [String] {
        let all = r.frames.filter { $0.key.hasPrefix("popover: mark ") }.sorted { $0.value.minY < $1.value.minY }
            .map { String($0.key.dropFirst("popover: mark ".count)) }
        return all.filter { !$0.hasPrefix("highest") } + all.filter { $0.hasPrefix("highest") }
    }

    /// Fits, is 320 wide, and is exactly as tall as its content.
    func checkFit(_ name: String, _ r: WindowHarness.Result) {
        #expect(WindowHarness.overflows(r).isEmpty, "popover (\(name)): \(WindowHarness.overflows(r))")
        #expect(r.contentSize.width == WindowSizes.popoverWidth, "popover (\(name)) is \(r.contentSize.width) wide")
        let content = r.frames["popover: content"]?.height ?? .infinity
        #expect(abs(r.contentSize.height - content) <= 1, "popover (\(name)) is \(r.contentSize.height) tall for \(content) of content")
    }

    @Test(arguments: schemes)
    func everyToolHasAMarkAndTheChoiceHasTheCheckmark(dark: Bool) {
        // Highest of my tools: the control at the bottom has the checkmark, no tool has.
        let auto = PreviewStates.threeTools()
        let a = popover(auto, dark: dark)
        checkFit("three tools, highest", a)
        #expect(marks(a) == ["codex", "claude-code", "grok", "highest (selected)"])
        // Each tool pinned in turn: it has the checkmark and is the top row.
        for tool in Tool.allCases {
            let model = PreviewStates.threeTools()
            model.menuBarChoice = .tool(tool)
            let r = popover(model, dark: dark)
            checkFit("three tools, \(tool) pinned", r)
            let m = marks(r)
            #expect(m.first == "\(tool.rawValue) (selected)", "\(tool) pinned: the marks are \(m)")
            #expect(m.last == "highest")
            #expect(m.filter { $0.hasSuffix("(selected)") }.count == 1, "\(tool) pinned: exactly one checkmark, got \(m)")
            #expect(m.count == 4)
            // Marks add no height: the same popover with "Highest" chosen is as tall.
            #expect(abs(r.contentSize.height - a.contentSize.height) <= 1, "\(tool) pinned is \(r.contentSize.height) tall, highest \(a.contentSize.height)")
        }
        // The tools' marks sit in a column left of the rows, inside the popover's 16-point margin.
        for (name, f) in a.frames where name.hasPrefix("popover: mark ") {
            if !name.contains("highest") {
                #expect(f.minX >= 16 - 0.5 && f.maxX <= 16 + 20, "\(name) spans x \(f.minX)...\(f.maxX)")
            }
            #expect(f.width >= 12 && f.height >= 10, "\(name) is only \(f.width) x \(f.height): too small to click")
        }
        // With two or more tools the "Highest of my tools" control shares the "As of" line: it
        // is below every tool's mark and ends at the right margin.
        if let highest = a.frames["popover: mark highest (selected)"], let control = a.frames["popover: highest control"] {
            let lowestTool = a.frames.filter { $0.key.hasPrefix("popover: mark ") && !$0.key.contains("highest") }.map(\.value.maxY).max() ?? 0
            #expect(highest.minY > lowestTool, "the Highest control should be below the tools' rows")
            #expect(abs(control.maxX - (WindowSizes.popoverWidth - 16)) <= 1, "the Highest control ends at x \(control.maxX)")
        } else {
            Issue.record("the Highest control's probes never reported: \(a.frames.keys.sorted())")
        }
    }

    /// PRD section 4: the pinned tool is the top row even while it waits for numbers.
    @Test(arguments: schemes)
    func aPinnedToolThatIsWaitingIsTheTopRow(dark: Bool) {
        let model = PreviewStates.threeTools(grok: nil)
        model.menuBarChoice = .tool(.grok)
        let r = popover(model, dark: dark)
        checkFit("grok pinned and waiting", r)
        #expect(marks(r) == ["grok (selected)", "codex", "claude-code", "highest"])
        // Not pinned: the waiting tool stays below the tools with numbers.
        let unpinned = PreviewStates.threeTools(grok: nil)
        #expect(marks(popover(unpinned, dark: dark)) == ["codex", "claude-code", "grok", "highest (selected)"])
        // Pinned to a tool that isn't connected: no row has the checkmark, and neither has Highest.
        let gone = PreviewStates.threeTools()
        gone.grokConnected = false
        gone.menuBarChoice = .tool(.grok)
        let g = popover(gone, dark: dark)
        checkFit("grok pinned, not connected", g)
        #expect(marks(g) == ["codex", "claude-code", "highest"])
        // One line says why, and it wraps inside the popover.
        #expect(g.frames["popover: not connected note"] != nil, "no note for a pinned tool that isn't connected")
        #expect(r.frames["popover: not connected note"] == nil, "a connected pinned tool needs no note")
    }

    /// One connected tool and nothing pinned: the popover is exactly 0.2's (no marks, same height).
    @Test func oneToolAndNoPinLooksLikeBefore() {
        let one = PreviewWindowModel(display: PreviewStates.bothLimits)
        let r = popover(one)
        #expect(marks(r) == [])
        let old = NSHostingView(rootView: ToolBlocks(tools: one.toolDisplays, waiting: [], live: true)
            .frame(width: WindowSizes.popoverWidth - 32).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        #expect(abs((r.frames["popover: card"]?.height ?? 0) - old) <= 1)
        // The same tool pinned: the marks appear, so the pin can be undone here.
        one.menuBarChoice = .tool(.claudeCode)
        let pinned = popover(one)
        checkFit("one tool pinned", pinned)
        #expect(marks(pinned) == ["claude-code (selected)", "highest"])
        // Pinned to a tool that isn't there, with nothing connected at all.
        let empty = PreviewWindowModel(display: nil)
        empty.menuBarChoice = .tool(.codex)
        let e = popover(empty)
        checkFit("nothing connected, codex pinned", e)
        #expect(marks(e) == ["highest"])
        #expect(e.frames["popover: not connected note"] != nil)
        empty.menuBarChoice = .highest
        #expect(marks(popover(empty)) == [])
    }

    /// Picking in the popover sets the model's choice (the menu bar item draws from it).
    @Test func pickingSetsTheModelsChoice() {
        let model = PreviewStates.threeTools()
        #expect(model.menuBarChoice == .highest)
        let cards = PopoverCards(model: model)
        cards.picker.select(.tool(.grok))
        #expect(model.menuBarChoice == .tool(.grok))
        #expect(PopoverCards(model: model).picker.choice == .tool(.grok))
        cards.picker.select(.highest)
        #expect(model.menuBarChoice == .highest)
    }

    /// Whether this test run delivers a mouse click to a SwiftUI button in a window that was
    /// never shown. Seen on Dec 9, 2026: it does when the tests run where there is no screen at
    /// all (the direct runner inside a sandboxed shell). It does not under `swift test` in a
    /// session with a screen, on the build Mac or on CI.
    static func clicksReachUnshownWindows() -> Bool {
        final class Counter { var presses = 0 }
        let counter = Counter()
        // The same kind of button as the marks (plain style: drawn and tracked by SwiftUI).
        let host = NSHostingView(rootView: Button(action: { counter.presses += 1 }) { Color.blue.frame(width: 120, height: 40) }.buttonStyle(.plain))
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 120, height: 40), styleMask: [.borderless], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        w.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: 60, y: 20), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return false }
            if type == .leftMouseDown { host.mouseDown(with: e) } else { host.mouseUp(with: e) }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        w.close()
        return counter.presses == 1
    }

    /// A real mouse click on a mark, and one on the row's text, handed to the popover's view in a
    /// window that is never shown: each makes that tool the menu bar's tool.
    /// Where such clicks aren't delivered at all (checked first with a plain button), this test
    /// says so and checks nothing. So it is an extra check in runs without a screen, not one CI
    /// makes: on CI the wiring is covered by `pickingSetsTheModelsChoice` and the marks' probes.
    @Test func clickingAMarkOrARowPicksThatTool() throws {
        guard Self.clicksReachUnshownWindows() else {
            print("NOTE clickingAMarkOrARowPicksThatTool: this run doesn't deliver clicks to a window that isn't shown, so nothing was checked here.")
            return
        }
        let model = PreviewStates.threeTools()
        let recorder = LayoutRecorder()
        let host = NSHostingView(rootView: PopoverView(model: model, openSettings: {}).environment(\.layoutRecorder, recorder))
        let size = host.fittingSize
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        w.contentView = host
        func settle() { host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
        /// Clicks at a point given from the top left of the popover, as the probes report it.
        func click(x: CGFloat, y: CGFloat) throws {
            let at = NSPoint(x: x, y: size.height - y)
            for (type, count) in [(NSEvent.EventType.leftMouseDown, 1), (.leftMouseUp, 1)] {
                let e = try #require(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1))
                if type == .leftMouseDown { host.mouseDown(with: e) } else { host.mouseUp(with: e) }
            }
            settle()
        }
        settle()
        #expect(model.menuBarChoice == .highest)
        // The round mark in front of Grok.
        let grok = try #require(recorder.frames["popover: mark grok"], "no mark for Grok: \(recorder.frames.keys.sorted())")
        try click(x: grok.midX, y: grok.midY)
        #expect(model.menuBarChoice == .tool(.grok), "clicking Grok's mark picked \(model.menuBarChoice)")
        // Anywhere on a row: the middle of Claude Code's row, well right of its mark.
        let claude = try #require(recorder.frames["popover: mark claude-code"], "no mark for Claude Code: \(recorder.frames.keys.sorted())")
        try click(x: claude.midX + 120, y: claude.midY + 14)
        #expect(model.menuBarChoice == .tool(.claudeCode), "clicking Claude Code's row picked \(model.menuBarChoice)")
        // The "Highest of my tools" control.
        // (Its probe was recorded under its first name; the frame only reports again when it moves.)
        let highest = try #require(recorder.frames["popover: mark highest (selected)"] ?? recorder.frames["popover: mark highest"], "no Highest control: \(recorder.frames.keys.sorted())")
        try click(x: highest.midX, y: highest.midY)
        #expect(model.menuBarChoice == .highest, "clicking Highest of my tools picked \(model.menuBarChoice)")
        w.close()
    }

    // Not tested here: that VoiceOver really reads the marks' labels. SwiftUI builds its
    // accessibility elements only when an assistive app asks, and a test can't ask without
    // showing a window (tried Dec 9, 2026: the walk found no elements). The label texts are
    // tested in MenuBarChoiceTests.voiceOverSaysWhatAMarkDoes.

    /// Settings: the closed "Menu bar shows" picker fits with every choice, including the longest
    /// one ("Claude Code (not connected)").
    @Test(arguments: schemes, [false, true])
    func settingsFitsWithEveryMenuBarChoice(dark: Bool, legacyScrollers: Bool) {
        for choice in MenuBarChoice.allCases {
            // Nothing connected, so every tool reads "(not connected)"; and everything connected.
            let none = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
            none.menuBarChoice = choice
            let all = PreviewStates.threeTools()
            all.menuBarChoice = choice
            for (name, model) in [("nothing connected", none), ("three tools", all)] {
                let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
                #expect(r.frames["settings: menu bar picker"] != nil, "Settings (\(name), \(choice)) has no menu bar picker")
                #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name), \(choice)): \(WindowHarness.overflows(r))")
            }
        }
    }
}
