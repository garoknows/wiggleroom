import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

// 0.3.1: the fixes from the real-Mac check of the signed 0.3.0 (Dec 12, 2026).
//  1. Settings opened with a focus ring on Claude Code's "Disconnect…" button.
//  3. Settings showed a green checkmark for a tool the popover warned about.
//  4. Tab stopped on tools without current numbers.
//  5. The menu bar item changed width as Tab went through the tools.
// (2, the reset time that had passed, is tested with the words in StaleNumbersTests.)

@MainActor
@Suite(.serialized, .noVisibleWindows) struct Fixes031Tests {
    nonisolated static let schemes = [false, true]   // light, dark

    /// Three connected tools; Codex was last read a month ago and its weekly limit has reset since.
    func codexStale() -> PreviewWindowModel {
        let m = PreviewStates.threeTools()
        m.codexDisplay = PreviewStates.codexStale
        return m
    }

    static func controls(in view: NSView) -> [NSControl] {
        ((view as? NSControl).map { [$0] } ?? []) + view.subviews.flatMap(controls)
    }

    func key(_ type: NSEvent.EventType = .keyDown, _ characters: String = "\t", code: UInt16 = 48, at time: TimeInterval, window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil,
                                      characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
    }

    func mouse(_ type: NSEvent.EventType, at time: TimeInterval, window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil,
                                        eventNumber: 0, clickCount: 1, pressure: 1))
    }

    // MARK: 1. Nothing takes the keyboard focus when Settings opens

    /// The Settings window as the app builds it, never shown, with a clock the test sets.
    @MainActor final class OpenedSettings {
        let window: NSWindow
        var time: TimeInterval = 5_000
        var quiet: QuietFocusWindow? { window as? QuietFocusWindow }

        init(_ model: PreviewWindowModel) {
            _ = NSApplication.shared
            window = WindowFactory.makeWindow(title: "Wiggleroom Settings", root: SettingsView(model: model, openSetup: {}))
            quiet?.uptime = { [unowned self] in self.time }
            settle()
        }

        func settle() {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }

        /// A real control of the window (a dropdown is AppKit's own pop-up button).
        var control: NSControl? { window.contentView.flatMap { Fixes031Tests.controls(in: $0).first { $0.acceptsFirstResponder } } }
    }

    /// The proof the focus tests lean on (L159): in this run, a plain window that is never shown
    /// CAN give the keyboard focus to one of Settings' controls. Without that, "nothing has the
    /// focus" would prove nothing.
    func aPlainWindowCanGiveTheFocus() -> Bool {
        _ = NSApplication.shared
        let plain = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: PreviewStates.threeTools(), openSetup: {})))
        plain.isReleasedWhenClosed = false
        defer { plain.close() }
        plain.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        guard let control = plain.contentView.flatMap({ Self.controls(in: $0).first { $0.acceptsFirstResponder } }) else { return false }
        return plain.makeFirstResponder(control) && plain.firstResponder === control
    }

    @Test func thisRunCanGiveTheFocusToASettingsControl() {
        #expect(aPlainWindowCanGiveTheFocus(), "a plain window can't give the keyboard focus to a Settings control here, so the Settings focus tests check nothing")
    }

    /// The bug itself. With "Keyboard navigation" on, macOS hands the keyboard focus to the
    /// window's first control as it opens, before any key is pressed in it. The window refuses:
    /// nothing has the focus, so nothing has a ring and Space or Return press nothing.
    @Test func nothingTakesTheFocusWhenSettingsOpens() throws {
        try #require(aPlainWindowCanGiveTheFocus())
        let o = OpenedSettings(PreviewStates.threeTools())
        defer { o.window.close() }
        let control = try #require(o.control, "Settings has no control that can take the keyboard focus")
        // What macOS does by itself as the window opens.
        let given = o.window.makeFirstResponder(control)
        #expect(!given, "the window gave the keyboard focus to a \(type(of: control)) with no key pressed in it")
        #expect(o.window.firstResponder === o.window, "the keyboard focus is on \(String(describing: o.window.firstResponder.map { type(of: $0) }))")
        // Every control of the window is refused, not just the first.
        for c in Self.controls(in: try #require(o.window.contentView)) where c.acceptsFirstResponder {
            #expect(!o.window.makeFirstResponder(c) && o.window.firstResponder === o.window, "a \(type(of: c)) took the focus")
        }
        // The setup window is built the same way.
        let setup = WindowFactory.makeWindow(title: "Set Up Wiggleroom", root: SetupView(model: PreviewStates.threeTools(), done: {}))
        defer { setup.close() }
        #expect(setup is QuietFocusWindow, "the setup window is a \(type(of: setup))")
        #expect(o.window is QuietFocusWindow, "the Settings window is a \(type(of: o.window))")
    }

    /// Keyboard use still works: once a key is pressed in the window (Tab), the focus may move
    /// to a control. A click in the window may too (selecting the text of a caption needs it).
    @Test func aKeyPressOrAClickInTheWindowMayMoveTheFocus() throws {
        try #require(aPlainWindowCanGiveTheFocus())
        let o = OpenedSettings(PreviewStates.threeTools())
        defer { o.window.close() }
        let quiet = try #require(o.quiet, "the Settings window is a \(type(of: o.window))")
        let control = try #require(o.control)
        quiet.noteInput(try key(at: o.time, window: quiet))
        #expect(quiet.makeFirstResponder(control) && quiet.firstResponder === control, "Tab pressed in the window didn't move the focus")
        // Taking the focus off is always allowed.
        #expect(quiet.makeFirstResponder(nil) && quiet.firstResponder === quiet)
        // A key pressed a while ago is not this press.
        o.time += 12
        #expect(!quiet.makeFirstResponder(control) && quiet.firstResponder === quiet, "a key pressed 12 seconds ago still lets a control take the focus")
        // A click in the window.
        quiet.noteInput(try mouse(.leftMouseDown, at: o.time, window: quiet))
        #expect(quiet.makeFirstResponder(control) && quiet.firstResponder === control)
        _ = quiet.makeFirstResponder(nil)
        // The window forgets what was pressed in it when it opens again (and when it closes), so
        // a key pressed just before closing can't let macOS hand out the focus at the next opening.
        quiet.noteInput(try key(at: o.time, window: quiet))
        quiet.forgetInput()
        #expect(!quiet.makeFirstResponder(control) && quiet.firstResponder === quiet, "after forgetting the last key press, a control still took the focus")
        // Things that aren't a key press or a click never count: the pointer moving, scrolling,
        // a modifier key going down.
        for type in [NSEvent.EventType.mouseMoved, .scrollWheel, .flagsChanged, .keyUp, .mouseEntered] {
            #expect(!QuietFocusWindow.mayGiveFocus(type, age: 0), "event type \(type.rawValue) lets a control take the focus")
        }
        for type in [NSEvent.EventType.keyDown, .leftMouseDown, .leftMouseUp, .rightMouseDown] {
            #expect(QuietFocusWindow.mayGiveFocus(type, age: 0.2), "event type \(type.rawValue) doesn't let a control take the focus")
            #expect(!QuietFocusWindow.mayGiveFocus(type, age: QuietFocusWindow.recentInput + 0.5))
        }
        #expect(!QuietFocusWindow.mayGiveFocus(nil, age: 0))
        // From the review: with VoiceOver on, the keyboard focus may follow VoiceOver's cursor,
        // which sends the window no key press. The window lets it.
        o.time += 12
        quiet.forgetInput()
        #expect(!quiet.makeFirstResponder(control))
        quiet.voiceOver = { true }
        #expect(quiet.makeFirstResponder(control) && quiet.firstResponder === control, "with VoiceOver on, a control still can't take the focus")
        _ = quiet.makeFirstResponder(nil)
        quiet.voiceOver = { false }
        #expect(!quiet.makeFirstResponder(control))
        #expect(QuietFocusWindow.recentInput >= 0.5 && QuietFocusWindow.recentInput <= 2)
    }

    /// The app target has no tests, so this reads its source: both windows come from the tested
    /// factory, the window forgets earlier key presses before it is shown, and the opening step
    /// that the popover uses runs after it is shown.
    @Test func theAppOpensItsWindowsTheTestedWay() throws {
        let root = NoWindowCodeTests.repoRoot
        let delegate = try String(contentsOf: root.appendingPathComponent("App/Sources/AppDelegate.swift"), encoding: .utf8)
        #expect(delegate.contains("WindowFactory.makeWindow(title: title, root: root)"))
        #expect(delegate.contains("(w as? QuietFocusWindow)?.voiceOver = {"), "AppDelegate doesn't tell the window whether VoiceOver is on")
        #expect(!delegate.contains("NSWindow("), "AppDelegate builds a window of its own")
        let forget = try #require(delegate.range(of: "(w as? QuietFocusWindow)?.forgetInput()"), "AppDelegate doesn't make the window forget earlier key presses")
        // (Found by its argument, so this file names no window-showing call.)
        let shown = try #require(delegate.range(of: "AndOrderFront(nil)"), "AppDelegate no longer shows its windows the way this test knows")
        let opened = try #require(delegate.range(of: "PopoverFocus.didOpen(w)"), "AppDelegate doesn't run the opening step")
        #expect(forget.upperBound <= shown.lowerBound && shown.upperBound <= opened.lowerBound, "forget, show, then the opening step")
        let window = try String(contentsOf: root.appendingPathComponent("Packages/WiggleroomCore/Sources/WiggleroomWindows/QuietFocusWindow.swift"), encoding: .utf8)
        // (From the review: the calls themselves, not just the function's name.)
        for piece in ["override func sendEvent(_ event: NSEvent) {\n        noteInput(event)", "override func makeFirstResponder(_ responder: NSResponder?) -> Bool",
                      "override func becomeKey() {\n        if !handling { forgetInput() }", "override func close() {\n        forgetInput()\n        super.close()"] {
            #expect(window.contains(piece), "QuietFocusWindow no longer has: \(piece)")
        }
    }

    // MARK: 3. Settings shows a stale or waiting tool the way the popover does

    func settings(_ model: PreviewWindowModel, dark: Bool) -> WindowHarness.Result {
        WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark)
    }

    func marks(_ r: WindowHarness.Result) -> Set<String> {
        Set(r.frames.keys.filter { $0.hasPrefix("settings: connected mark ") }.map { String($0.dropFirst("settings: connected mark ".count)) })
    }

    func warnings(_ r: WindowHarness.Result) -> Set<String> {
        Set(r.frames.keys.filter { $0.hasPrefix("settings: warning ") }.map { String($0.dropFirst("settings: warning ".count)) })
    }

    @Test(arguments: schemes)
    func settingsHasNoCheckmarkForAToolWithoutCurrentNumbers(dark: Bool) throws {
        // Everything current: three checkmarks, nothing orange.
        let good = settings(PreviewStates.threeTools(), dark: dark)
        #expect(marks(good) == ["Claude Code", "Codex", "Grok"] && warnings(good).isEmpty, "marks \(marks(good).sorted()), warnings \(warnings(good).sorted())")
        // Codex is stale: its row loses the checkmark and its status line is orange.
        let stale = settings(codexStale(), dark: dark)
        #expect(marks(stale) == ["Claude Code", "Grok"], "Settings marks \(marks(stale).sorted()) with Codex stale")
        #expect(warnings(stale) == ["Codex"], "Settings warns about \(warnings(stale).sorted()) with Codex stale")
        // The orange line is the row's first caption, and it is one line (no "As of" under it).
        let line = try #require(stale.frames["settings: warning Codex"]), caption = try #require(stale.frames["settings: caption Codex 0"])
        #expect(line == caption)
        #expect(stale.frames["settings: caption Codex 1"] == nil, "the stale row has a second line")
        // Grok is waiting for its first numbers.
        let waiting = settings(PreviewStates.threeTools(grok: nil), dark: dark)
        #expect(marks(waiting) == ["Claude Code", "Codex"] && warnings(waiting) == ["Grok"], "marks \(marks(waiting).sorted()), warnings \(warnings(waiting).sorted())")
        // Claude Code is connected and nothing has arrived yet.
        let claude = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: "/Applications/Wiggleroom.app/Contents/MacOS/wiggleroom-statusline", previous: nil))
        let first = settings(PreviewWindowModel(connection: claude, display: nil), dark: dark)
        #expect(marks(first).isEmpty && warnings(first) == ["Claude Code"], "marks \(marks(first).sorted()), warnings \(warnings(first).sorted())")
        // Nothing sticks out of the window in any of these.
        for r in [good, stale, waiting, first] { #expect(WindowHarness.overflows(r).isEmpty, "\(WindowHarness.overflows(r))") }
    }

    /// The orange is really drawn: the stale row's status line has orange pixels, and the same
    /// row with current numbers has none.
    @Test func theStaleStatusLineIsDrawnInOrange() throws {
        func orange(_ r: WindowHarness.Result) throws -> Int {
            let rep = try #require(r.fullImage ?? r.image)
            // The Tools section is at the top: count orange pixels (red high, green middling,
            // blue low) in the picture's top part. The same window with every tool current is
            // the control: it has none at all, so any orange here is the stale row's.
            var n = 0
            for y in 0..<min(rep.pixelsHigh, 700) {
                for x in 0..<rep.pixelsWide {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.5 else { continue }
                    if c.redComponent > 0.85, c.greenComponent > 0.4, c.greenComponent < 0.75, c.blueComponent < 0.3 { n += 1 }
                }
            }
            return n
        }
        let stale = settings(codexStale(), dark: false), good = settings(PreviewStates.threeTools(), dark: false)
        _ = try #require(stale.frames["settings: warning Codex"])
        #expect(try orange(stale) > 40, "the stale status line isn't orange")
        #expect(try orange(good) == 0, "something is orange in Settings with every tool current")
    }

    @Test func settingsAsksTheTestedRuleForEveryToolRow() throws {
        let source = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("Packages/WiggleroomCore/Sources/WiggleroomWindows/SettingsView.swift"), encoding: .utf8)
        #expect(source.components(separatedBy: "ToolStatusLine.row(tool: ").count == 4, "each of the three rows asks the tested rule")
        #expect(!source.contains("ToolStatusLine.showsCheckmark("), "a row still decides its checkmark from the status text alone")
        // From the review: the note about the keys comes from the tested words.
        #expect(source.contains("MenuBarChoice.keysNote(two: model.showsTwoNumbers)") && !source.contains("two or more tools connected"))
    }

    // MARK: 4. Tab skips tools without current numbers; a click still picks them

    @Test func tabOnTheModelSkipsAStaleToolAndAClickStillPicksIt() {
        let m = codexStale()
        m.popoverWillOpen()
        var seen: [MenuBarChoice] = []
        for _ in 0..<6 { m.stepMenuBar(side: .left, forward: true); seen.append(m.menuBarChoice) }
        #expect(seen == [.tool(.claudeCode), .tool(.grok), .highest, .tool(.claudeCode), .tool(.grok), .highest], "Tab went through \(seen.map(\.rawValue))")
        // Through the popover's own key table, as the app does it.
        var said: [String] = []
        for _ in 0..<3 {
            PopoverKeys.perform(.step(.left, forward: false), on: m, openSettings: {}, close: {}, announce: { said.append($0) })
            #expect(m.menuBarChoice != .tool(.codex))
        }
        #expect(said.count == 3 && !said.contains { $0.contains("Codex") }, "VoiceOver heard \(said)")
        // A click on the row (or its mark) still picks Codex, and the menu bar shows a dash for it.
        m.pickMenuBar(.tool(.codex))
        #expect(m.menuBarChoice == .tool(.codex))
        #expect(MenuBarState.make(setup: m.menuBarSetup, tools: m.toolDisplays, connected: m.connectedTools).left == MenuBarState.sideDash)
        // The next press moves on from it.
        m.stepMenuBar(side: .left, forward: true)
        #expect(m.menuBarChoice == .tool(.grok))
        // Two numbers: Option-Tab skips Codex as well.
        m.menuBarChoice = .tool(.claudeCode); m.menuBarRight = .tool(.grok)
        var right: [MenuBarChoice?] = []
        for _ in 0..<4 { m.stepMenuBar(side: .right, forward: true); right.append(m.menuBarRight) }
        #expect(right == [.highest, .tool(.grok), .highest, .tool(.grok)], "Option-Tab went through \(right.map { $0?.rawValue ?? "nil" })")
        // A tool that is waiting for its first numbers is skipped the same way.
        let waiting = PreviewStates.threeTools(grok: nil)
        waiting.popoverWillOpen()
        var w: [MenuBarChoice] = []
        for _ in 0..<4 { waiting.stepMenuBar(side: .left, forward: true); w.append(waiting.menuBarChoice) }
        #expect(!w.contains(.tool(.grok)) && Set(w).count == 3, "Tab went through \(w.map(\.rawValue))")
    }

    /// The popover still draws a stale tool's row with its mark, so it can be clicked.
    @Test(arguments: schemes)
    func thePopoverKeepsTheStaleToolsRowAndMark(dark: Bool) throws {
        let r = WindowHarness.popover(PopoverView(model: codexStale(), openSettings: {}), dark: dark)
        #expect(r.frames.keys.contains { $0.hasPrefix("popover: mark codex") }, "no mark for Codex: \(r.frames.keys.sorted())")
        #expect(WindowHarness.overflows(r).isEmpty, "\(WindowHarness.overflows(r))")
    }

    // MARK: 5. The menu bar item has one width per mode

    static let values = ["0%", "47%", "100%", MenuBarState.sideDash]

    @Test func theMenuBarItemIsTheSameWidthForEveryValue() throws {
        // One number.
        let one = Self.values.map { ($0, MenuBarArt.item(left: $0, right: nil).size) }
        #expect(Set(one.map { $0.1.width }).count == 1, "with one number the item's widths are \(one.map { "\($0.0): \($0.1.width)" })")
        #expect(one.allSatisfy { $0.1 == MenuBarArt.itemSize(two: false) })
        // Two numbers: every pair.
        var two: [(String, NSSize)] = []
        for l in Self.values { for r in Self.values { two.append(("\(l) \(r)", MenuBarArt.item(left: l, right: r).size)) } }
        #expect(Set(two.map { $0.1.width }).count == 1, "with two numbers the item's widths are \(Set(two.map { $0.1.width }).sorted())")
        #expect(two.allSatisfy { $0.1 == MenuBarArt.itemSize(two: true) })
        // The width changes with the mode, and only with the mode.
        #expect(MenuBarArt.itemSize(two: true).width > MenuBarArt.itemSize(two: false).width)
        // Before any numbers exist the item is already as wide as it will be.
        #expect(MenuBarArt.item(left: "", right: nil).size == MenuBarArt.itemSize(two: false))
        // Every other percent fits the same width too.
        for p in stride(from: 0, through: 100, by: 1) {
            #expect(MenuBarArt.item(left: "\(p)%", right: nil).size.width == MenuBarArt.itemSize(two: false).width)
        }
        #expect(one.allSatisfy { $0.1.height == MenuBarArt.height } && MenuBarArt.height <= 22)
    }

    @Test func theItemIsSizedForTheWidestValueInMonospacedDigits() throws {
        // Digits all have one width, so "47%" and "11%" and "88%" take the same room.
        let widths = ["00%", "11%", "47%", "88%", "99%"].map(MenuBarArt.numberWidth)
        #expect(Set(widths).count == 1, "two-digit percents have the widths \(widths)")
        #expect(MenuBarArt.digitFont.pointSize == MenuBarArt.font.pointSize)
        // The room for a number holds the widest one, "100%", and is not wasteful.
        let widest = MenuBarArt.numberWidth("100%")
        #expect(MenuBarArt.slotWidth >= widest && MenuBarArt.slotWidth <= widest + 1, "the number's room is \(MenuBarArt.slotWidth) for a widest value of \(widest)")
        for v in Self.values { #expect(MenuBarArt.numberWidth(v) <= MenuBarArt.slotWidth) }
        // One number: the squiggle, a gap, the number. Two: number, gap, squiggle, gap, number.
        let squiggle = MenuBarArt.squiggleWidth()
        #expect(MenuBarArt.itemSize(two: false).width <= squiggle + 6 + MenuBarArt.slotWidth)
        #expect(MenuBarArt.itemSize(two: true).width <= 2 * MenuBarArt.slotWidth + squiggle + 2 * MenuBarArt.gap + 1)
        // Width is precious on a notched MacBook bar.
        #expect(MenuBarArt.itemSize(two: true).width <= 96, "100% ⌇ 100% is \(MenuBarArt.itemSize(two: true).width) points wide")
    }

    /// Nothing is cut off and the squiggle never moves: the same pixels hold it for every value.
    @Test func theSquiggleStaysPutAndNothingIsCutOff() throws {
        func alpha(_ image: NSImage) throws -> (rep: NSBitmapImageRep, columns: [Int]) {
            let rep = try #require(MenuBarArt.bitmap(of: image, scale: 2))
            var columns = [Int](repeating: 0, count: rep.pixelsWide)
            for x in 0..<rep.pixelsWide { for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { columns[x] += 1 } }
            return (rep, columns)
        }
        func edges(_ rep: NSBitmapImageRep) -> Int {
            var n = 0
            for x in 0..<rep.pixelsWide { for y in [0, rep.pixelsHigh - 1] where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { n += 1 } }
            for y in 0..<rep.pixelsHigh { for x in [0, rep.pixelsWide - 1] where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { n += 1 } }
            return n
        }
        // One number: the squiggle is the leftmost thing, in the same columns for every value.
        let squiggleEnd = Int((MenuBarArt.squiggleWidth() + 1) * 2)
        var first: [Int]?
        for v in Self.values {
            let image = MenuBarArt.item(left: v, right: nil)
            #expect(image.isTemplate)
            let (rep, columns) = try alpha(image)
            #expect(edges(rep) == 0, "\(v): something touches the picture's edge")
            let squiggle = Array(columns[0..<squiggleEnd])
            #expect(squiggle.reduce(0, +) > 30, "\(v): the squiggle is missing")
            if let first { #expect(squiggle == first, "\(v): the squiggle moved") } else { first = squiggle }
            #expect(columns[squiggleEnd...].reduce(0, +) > 8, "\(v): the number is missing")
        }
        // Two numbers: the squiggle is in the middle, in the same columns for every pair.
        let size = MenuBarArt.itemSize(two: true)
        let from = Int((MenuBarArt.slotWidth + MenuBarArt.gap) * 2), to = from + Int(MenuBarArt.squiggleWidth() * 2)
        var middle: [Int]?
        for l in Self.values {
            for r in Self.values {
                let (rep, columns) = try alpha(MenuBarArt.item(left: l, right: r))
                #expect(rep.pixelsWide == Int((size.width * 2).rounded(.up)))
                #expect(edges(rep) == 0, "\(l) \(r): something touches the picture's edge")
                let squiggle = Array(columns[from..<to])
                #expect(squiggle.reduce(0, +) > 30, "\(l) \(r): the squiggle is missing")
                if let middle { #expect(squiggle == middle, "\(l) \(r): the squiggle moved") } else { middle = squiggle }
                #expect(columns[0..<from].reduce(0, +) > 8 && columns[to...].reduce(0, +) > 8, "\(l) \(r): a number is missing")
                // Clear gaps on both sides of the squiggle.
                let gap = Int(MenuBarArt.gap * 2)
                #expect(columns[(from - gap + 1)..<(from - 1)].reduce(0, +) == 0 && columns[(to + 1)..<(to + gap - 1)].reduce(0, +) == 0, "\(l) \(r): the gaps beside the squiggle aren't clear")
            }
        }
    }

    /// The app draws the item with the tested picture and gives the button no title of its own
    /// (a title would make the item as wide as its text again).
    @Test func theAppDrawsTheItemAtAFixedWidth() throws {
        let bar = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("App/Sources/MenuBarController.swift"), encoding: .utf8)
        #expect(bar.contains("button.image = MenuBarArt.item(left: state.left, right: state.right)"), "MenuBarController doesn't draw the fixed-width item")
        #expect(bar.contains("button.imagePosition = .imageOnly") && bar.contains("button.title = \"\""))
        #expect(!bar.contains("button.title = state.title") && !bar.contains(".imageLeading"), "MenuBarController still sets a title next to the picture")
        #expect(!bar.contains("MenuBarArt.twoNumbers(") && !bar.contains("MenuBarArt.squiggle()"))
    }
}
