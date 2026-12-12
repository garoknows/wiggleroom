import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// 0.3.0: no mark in the popover shows a keyboard focus ring when the popover opens or after a
/// click with the pointer, and the keyboard still reaches every mark.
///
/// The bug (seen on a real Mac, Dec 9, 2026): with "Keyboard navigation" switched on in System
/// Settings, macOS gives the keyboard focus to a window's first control when it opens. In the
/// popover that is the top row's mark, which then had a square blue ring around it.
///
/// Since the Dec 10 addendum the app takes the Tab key for itself while the popover is open
/// (Tab switches the menu bar's pick: `PopoverKeys`, tested in PolishTests), so in the app no
/// key press moves the focus onto a mark any more. The tests below that walk the focus with
/// Tab still hold for the window's own key handling, which is what macOS uses when it hands
/// out the focus by itself.
///
/// A focus ring can't be drawn into an offscreen picture, so these tests read which mark has
/// the keyboard focus instead: the ring is drawn on the mark that has it, and on no other.
/// Everything happens in a window that is never shown.
///
/// Where they really run: only in a run with no screen (the direct runner in a sandboxed shell).
/// With a screen, on the build Mac and on CI, a window that isn't shown can't take the keyboard
/// focus, so each test prints a NOTE and checks nothing there. The real ring is a real-Mac check.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct PopoverFocusTests {
    /// Like the popover's own window, this one may take the keyboard (a plain window with no
    /// title bar may not, and SwiftUI then builds no keyboard stops at all). It is never shown.
    final class KeyableWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
    }

    /// The popover's content, as the app builds it, in a window that is never shown.
    @MainActor final class Opened {
        let model: PreviewWindowModel
        let recorder = LayoutRecorder()
        let window: NSWindow
        let host: NSView

        init(_ model: PreviewWindowModel) {
            _ = NSApplication.shared
            self.model = model
            let controller = WindowFactory.makePopoverContent(root: PopoverView(model: model, openSettings: {}).environment(\.layoutRecorder, recorder))
            window = KeyableWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 400), styleMask: [.borderless], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentViewController = controller
            host = controller.view
            settle()
            window.setContentSize(host.fittingSize)
            settle()
        }

        func settle() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }

        /// What macOS does when a window opens with Keyboard navigation on: the first control of
        /// the window's Tab order gets the keyboard focus. The first control is the one after
        /// the last, so this puts the focus on the last button (Quit Wiggleroom) and moves on by
        /// one. (SwiftUI only builds its keyboard stops for the marks once the focus moves, so
        /// they can't be picked out directly.) False when this run has no control to start from.
        /// While it happens, the app's last handled event is the click that opened the popover.
        @discardableResult func macOSGivesTheFocusToTheFirstControl() -> Bool {
            afterTheOpeningClick {
                guard let last = Self.keyViews(in: host).last(where: { $0 is NSButton }), window.makeFirstResponder(last) else { return false }
                settle()
                window.selectNextKeyView(nil)
                settle()
                return true
            }
        }

        /// Whether this run can put the keyboard focus on a mark at all, in a window that isn't
        /// shown: the same walk with a real Tab key as the current event. The tests check this
        /// first and say so when it fails, so a pass never means "nothing could be focused".
        /// It leaves the focus on nothing.
        func canFocusAMark() -> Bool {
            guard let last = Self.keyViews(in: host).last(where: { $0 is NSButton }), window.makeFirstResponder(last) else { return false }
            settle()
            pressTab()
            let focused = focusedMark != nil
            window.makeFirstResponder(nil)
            settle()
            return focused && focusedMark == nil
        }

        /// The same, but without letting anything else run in between: for a focus that macOS
        /// hands out a moment after the app's own step has already run.
        func macOSGivesTheFocusLate() -> Bool {
            guard let last = Self.keyViews(in: host).last(where: { $0 is NSButton }), window.makeFirstResponder(last) else { return false }
            window.selectNextKeyView(nil)
            return true
        }

        /// The Tab key, as the window handles it. While it is handled, it is the app's current
        /// event, as in the real app.
        func pressTab() {
            let before = PopoverFocus.currentEvent
            defer { PopoverFocus.currentEvent = before }
            let tab = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                       context: nil, characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48)
            PopoverFocus.currentEvent = { tab }
            window.selectNextKeyView(nil)
            settle()
        }

        /// Runs `body` as the released app would see it at that moment: the last event handled is
        /// the click that opened the popover, not a key press.
        func afterTheOpeningClick<T>(_ body: () -> T) -> T {
            let before = PopoverFocus.currentEvent
            defer { PopoverFocus.currentEvent = before }
            let click = NSEvent.mouseEvent(with: .leftMouseUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            PopoverFocus.currentEvent = { click }
            return body()
        }

        /// The mark that has the keyboard focus (and so the focus ring): "grok", "highest", or nil.
        var focusedMark: String? { recorder.focusedMark }

        /// A click with the pointer at a point given from the popover's top left, as the probes
        /// report it. While it is handled, it is the app's current event, as in the real app.
        /// With `during`, the press is delivered the same way but the app's current event is
        /// that one instead (a key press: what the app sees when Space presses a mark).
        func click(x: CGFloat, y: CGFloat, during other: NSEvent? = nil) throws {
            let at = NSPoint(x: x, y: host.bounds.height - y)
            let before = PopoverFocus.currentEvent
            defer { PopoverFocus.currentEvent = before }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let e = try #require(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                PopoverFocus.currentEvent = { other ?? e }
                if type == .leftMouseDown { host.mouseDown(with: e) } else { host.mouseUp(with: e) }
            }
            settle()
        }

        static func keyViews(in view: NSView) -> [NSView] {
            (view.canBecomeKeyView ? [view] : []) + view.subviews.flatMap(keyViews)
        }
    }

    /// Three tools, with the given tool pinned (nil: Highest of my tools).
    func threeTools(pinned: Tool?) -> PreviewWindowModel {
        let model = PreviewStates.threeTools()
        if let pinned { model.menuBarChoice = .tool(pinned) }
        return model
    }

    /// The marks from top to bottom, then the "Highest of my tools" control: the Tab order.
    func marks(_ o: Opened) -> [String] {
        let all = o.recorder.frames.filter { $0.key.hasPrefix("popover: mark ") }.sorted { $0.value.minY < $1.value.minY }
            .map { String($0.key.dropFirst("popover: mark ".count)).replacingOccurrences(of: " (selected)", with: "") }
        return all.filter { $0 != "highest" } + all.filter { $0 == "highest" }
    }

    /// The check the other tests lean on: this run can put the keyboard focus on a mark.
    /// Seen on Dec 9, 2026: it can where there is no screen at all (the direct runner inside a
    /// sandboxed shell), and it can't under `swift test` in a session with a screen, on the build
    /// Mac or on CI. So without a screen this test fails if focusing stops working (otherwise
    /// the focus tests would quietly check nothing), and with a screen it only says so.
    @Test func thisRunCanFocusAMark() {
        let o = Opened(threeTools(pinned: nil))
        defer { o.window.close() }
        let can = o.canFocusAMark()
        if NSScreen.main == nil {
            #expect(can, "this run has no screen but can't give the keyboard focus to a mark, so the focus tests check nothing")
        } else if can {
            print("NOTE thisRunCanFocusAMark: this run can focus a mark, so the focus tests really ran.")
        } else {
            Self.note("thisRunCanFocusAMark")
        }
    }

    static func note(_ test: String) {
        print("NOTE \(test): this run can't give the keyboard focus to a control in a window that isn't shown, so nothing was checked here.")
    }

    /// The bug itself. macOS puts the focus on the first control when the popover opens; after
    /// the app's own "the popover just opened" step, no mark has it. Checked with each tool on top.
    @Test(arguments: [nil, Tool.grok, .claudeCode, .codex])
    func openingThePopoverPutsNoFocusRingOnAMark(pinned: Tool?) throws {
        let o = Opened(threeTools(pinned: pinned))
        defer { o.window.close() }
        guard o.canFocusAMark() else { Self.note("openingThePopoverPutsNoFocusRingOnAMark"); return }
        // What the bug needed: macOS hands the focus to the first control, the top row's mark,
        // before any key is pressed. (Without the fix, that mark then has the focus: seen failing.)
        #expect(o.macOSGivesTheFocusToTheFirstControl())
        PopoverFocus.didOpen(o.window)
        o.settle()
        #expect(o.focusedMark == nil, "after the popover opens, \(o.focusedMark ?? "") has the keyboard focus and its ring")
        #expect(o.window.firstResponder === o.window, "the keyboard focus is still on \(String(describing: o.window.firstResponder.map { type(of: $0) }))")
        // And it stays off: nothing puts it back a moment later.
        o.settle()
        #expect(o.focusedMark == nil)
    }

    /// Keyboard use still works: after the popover opens, Tab goes to the top mark, then to
    /// each mark below it, then to "Highest of my tools".
    @Test func theTabKeyStillReachesEveryMark() throws {
        let o = Opened(threeTools(pinned: .grok))
        defer { o.window.close() }
        guard o.canFocusAMark() else { Self.note("theTabKeyStillReachesEveryMark"); return }
        o.macOSGivesTheFocusToTheFirstControl()
        PopoverFocus.didOpen(o.window)
        o.settle()
        let order = marks(o)
        #expect(order == ["grok", "codex", "claude-code", "highest"])
        var reached: [String] = []
        for _ in order {
            o.pressTab()
            reached.append(o.focusedMark ?? "nothing")
        }
        #expect(reached == order, "Tab reached \(reached)")
        // Opening again (macOS gives the focus to the first control again) clears it again.
        _ = o.macOSGivesTheFocusToTheFirstControl()
        PopoverFocus.didOpen(o.window)
        o.settle()
        #expect(o.focusedMark == nil)
        o.pressTab()
        #expect(o.focusedMark == "grok", "after a second opening, Tab went to \(o.focusedMark ?? "nothing")")
    }

    /// From the review: macOS may hand out the focus a moment after the popover is shown, when
    /// the app's step has already run and found nothing to clear. A mark only keeps the focus
    /// when a key press put it there, so that late focus is given back too, whenever it comes.
    @Test func aFocusThatArrivesAMomentLaterIsClearedToo() throws {
        let o = Opened(threeTools(pinned: .grok))
        defer { o.window.close() }
        // (First make SwiftUI build its keyboard stops, as in the other tests.)
        guard o.canFocusAMark() else { Self.note("aFocusThatArrivesAMomentLaterIsClearedToo"); return }
        // The app's step runs with nothing focused, and only then does macOS give the focus.
        PopoverFocus.didOpen(o.window)
        o.settle()
        o.afterTheOpeningClick {
            #expect(o.macOSGivesTheFocusLate())
            o.settle()
        }
        #expect(o.focusedMark == nil, "a focus that arrived after the step ran is still on \(o.focusedMark ?? "")")
        // The late look happens once: a Tab pressed afterwards keeps its focus.
        o.pressTab()
        o.settle()
        #expect(o.focusedMark == "grok", "Tab after the late look went to \(o.focusedMark ?? "nothing")")
    }

    /// From the review: Tab starts at the top mark of the popover as it is now, not as it was
    /// at an earlier opening. Open with Grok on top, pick Codex, open again.
    @Test func tabStartsAtTheTopMarkAfterTheOrderChanges() throws {
        let model = threeTools(pinned: .grok)
        let o = Opened(model)
        defer { o.window.close() }
        guard o.canFocusAMark() else { Self.note("tabStartsAtTheTopMarkAfterTheOrderChanges"); return }
        o.macOSGivesTheFocusToTheFirstControl()
        PopoverFocus.didOpen(o.window)
        o.settle()
        o.pressTab()
        #expect(o.focusedMark == "grok")
        _ = o.window.makeFirstResponder(nil)
        model.menuBarChoice = .tool(.codex)
        o.settle()
        #expect(o.macOSGivesTheFocusToTheFirstControl())
        PopoverFocus.didOpen(o.window)
        o.settle()
        #expect(o.focusedMark == nil)
        o.pressTab()
        #expect(o.focusedMark == "codex", "after the order changed, Tab went to \(o.focusedMark ?? "nothing")")
    }

    /// The step is safe when macOS gave the focus to nothing (Keyboard navigation off), and
    /// with no window at all.
    @Test func openingWithNoFocusChangesNothing() {
        let o = Opened(threeTools(pinned: nil))
        defer { o.window.close() }
        PopoverFocus.didOpen(o.window)
        o.settle()
        #expect(o.focusedMark == nil)
        #expect(o.window.firstResponder === o.window)
        PopoverFocus.didOpen(nil)
    }

    /// A click with the pointer never leaves a ring: even when the keyboard had put the focus on
    /// a mark, clicking a mark or a row takes it off. Where clicks aren't delivered to a window
    /// that isn't shown (any run with a screen, CI included), this says so and checks nothing;
    /// `onlyAPointerClickCounts` and `pickingFromTheKeyboardKeepsTheFocus` still run there.
    @Test func aClickWithThePointerLeavesNoFocusRing() throws {
        guard MenuBarPickTests.clicksReachUnshownWindows() else {
            print("NOTE aClickWithThePointerLeavesNoFocusRing: this run doesn't deliver clicks to a window that isn't shown, so nothing was checked here.")
            return
        }
        let o = Opened(threeTools(pinned: nil))
        defer { o.window.close() }
        guard o.canFocusAMark() else { Self.note("aClickWithThePointerLeavesNoFocusRing"); return }
        o.macOSGivesTheFocusToTheFirstControl()
        PopoverFocus.didOpen(o.window)
        o.settle()
        // The keyboard puts the focus on the top mark (Codex, the highest tool).
        o.pressTab()
        #expect(o.focusedMark == "codex")
        // A click on Grok's mark picks Grok, and no mark keeps a ring.
        let grok = try #require(o.recorder.frames["popover: mark grok"], "no mark for Grok: \(o.recorder.frames.keys.sorted())")
        try o.click(x: grok.midX, y: grok.midY)
        #expect(o.model.menuBarChoice == .tool(.grok), "the click picked \(o.model.menuBarChoice)")
        #expect(o.focusedMark == nil, "after a click, \(o.focusedMark ?? "") has the keyboard focus and its ring")
        // The same for a click anywhere on a row.
        o.pressTab()
        #expect(o.focusedMark != nil, "Tab should still reach a mark after a click")
        let claude = try #require(o.recorder.frames["popover: mark claude-code"] ?? o.recorder.frames["popover: mark claude-code (selected)"])
        try o.click(x: claude.midX + 120, y: claude.midY + 14)
        #expect(o.model.menuBarChoice == .tool(.claudeCode), "the row click picked \(o.model.menuBarChoice)")
        #expect(o.focusedMark == nil, "after a row click, \(o.focusedMark ?? "") has the keyboard focus and its ring")
    }

    /// Only a click with the pointer takes the focus away. A key press, or no event at all
    /// (VoiceOver pressing the mark), leaves it where the user put it.
    @Test func onlyAPointerClickCounts() throws {
        func mouse(_ type: NSEvent.EventType, at time: TimeInterval) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: time, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp] {
            #expect(PopoverFocus.isPointer(try mouse(type, at: 500), now: 500.02), "\(type.rawValue) is a click with the pointer")
        }
        // From the review: the app's "current event" is the last one it handled, so an old click
        // is still there when VoiceOver presses a mark later. Only a click from this moment counts.
        #expect(!PopoverFocus.isPointer(try mouse(.leftMouseUp, at: 500), now: 512), "a click from 12 seconds ago is not this press")
        #expect(PopoverFocus.isPointer(try mouse(.leftMouseUp, at: 500), now: 500.9))
        #expect(PopoverFocus.recentClick > 0.5 && PopoverFocus.recentClick <= 2)
        for (name, characters, code) in [("Space", " ", UInt16(49)), ("Return", "\r", 36), ("Tab", "\t", 48)] {
            let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
            #expect(!PopoverFocus.isPointer(key, now: 0), "\(name) is a key press, not a click")
        }
        #expect(!PopoverFocus.isPointer(nil, now: 0))
    }

    /// A pick made while a key press is being handled keeps the focus on the mark, so a keyboard
    /// user doesn't lose their place. A key press can't be delivered to a window that isn't
    /// shown (tried Dec 9, 2026), so the mark is pressed the way the click test presses it, while
    /// the app's current event is a Space key. Like the click test, it checks nothing in a run
    /// with a screen.
    @Test func pickingFromTheKeyboardKeepsTheFocus() throws {
        guard MenuBarPickTests.clicksReachUnshownWindows() else {
            print("NOTE pickingFromTheKeyboardKeepsTheFocus: this run doesn't deliver a press to a window that isn't shown, so nothing was checked here.")
            return
        }
        let o = Opened(threeTools(pinned: nil))
        defer { o.window.close() }
        guard o.canFocusAMark() else { Self.note("pickingFromTheKeyboardKeepsTheFocus"); return }
        o.macOSGivesTheFocusToTheFirstControl()
        PopoverFocus.didOpen(o.window)
        o.settle()
        o.pressTab()
        o.pressTab()
        #expect(o.focusedMark == "claude-code")
        let space = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: o.window.windowNumber,
                                                  context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
        let mark = try #require(o.recorder.frames["popover: mark claude-code"], "no mark for Claude Code: \(o.recorder.frames.keys.sorted())")
        try o.click(x: mark.midX, y: mark.midY, during: space)
        #expect(o.model.menuBarChoice == .tool(.claudeCode), "the press picked \(o.model.menuBarChoice)")
        #expect(o.focusedMark == "claude-code", "after picking with a key, the focus went to \(o.focusedMark ?? "nothing")")
    }

    /// The app calls the step right after it shows the popover. The app target has no tests,
    /// so this reads its source: the call is there, and it comes after the popover is shown.
    @Test func theAppClearsTheFocusRightAfterShowingThePopover() throws {
        let file = NoWindowCodeTests.repoRoot.appendingPathComponent("App/Sources/MenuBarController.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        // (The line that shows the popover is found by its last argument, so this file names no window-showing call.)
        let shown = try #require(text.range(of: "preferredEdge: .minY)"), "MenuBarController no longer shows the popover the way this test knows")
        let cleared = try #require(text.range(of: "PopoverFocus.didOpen(popover.contentViewController?.view.window)"), "MenuBarController doesn't call PopoverFocus.didOpen")
        #expect(shown.upperBound <= cleared.lowerBound, "PopoverFocus.didOpen must come after the popover is shown")
    }
}
