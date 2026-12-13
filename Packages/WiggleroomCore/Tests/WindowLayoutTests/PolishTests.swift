import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// 0.3.0 polish (the Dec 10 addendum): Tab switches the menu bar from the popover, the rows hold
/// still while it is open, the squiggle mark is black and white, two numbers fit the menu bar,
/// and the support and updates lines live in Settings only.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct PolishTests {
    nonisolated static let schemes = [false, true]   // light, dark

    func popover(_ model: PreviewWindowModel, dark: Bool = false) -> WindowHarness.Result {
        WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
    }

    /// The tools' marks top to bottom, then the "Highest of my tools" control, with what each
    /// shows: ["codex", "claude-code (selected)", "grok", "highest"].
    func marks(_ r: WindowHarness.Result) -> [String] {
        let all = r.frames.filter { $0.key.hasPrefix("popover: mark ") }.sorted { $0.value.minY < $1.value.minY }
            .map { String($0.key.dropFirst("popover: mark ".count)) }
        return all.filter { !$0.hasPrefix("highest") } + all.filter { $0.hasPrefix("highest") }
    }

    /// The same without what each mark shows: just the rows' order.
    func rows(_ r: WindowHarness.Result) -> [String] {
        marks(r).map { $0.components(separatedBy: " (")[0] }.filter { $0 != "highest" }
    }

    func key(_ code: UInt16, _ characters: String? = nil, _ modifiers: NSEvent.ModifierFlags = []) -> PopoverKeyAction? {
        PopoverKeys.action(keyCode: code, characters: characters, modifiers: modifiers)
    }

    /// Presses a key the way the app does: the table decides, then the model is changed.
    @discardableResult
    func press(_ code: UInt16, _ characters: String? = nil, _ modifiers: NSEvent.ModifierFlags = [], on model: PreviewWindowModel,
               said: inout [String], opened: inout Int, closed: inout Int) -> Bool {
        guard let action = key(code, characters, modifiers) else { return false }
        var o = 0, c = 0
        var lines: [String] = []
        PopoverKeys.perform(action, on: model, openSettings: { o += 1 }, close: { c += 1 }, announce: { lines.append($0) })
        opened += o; closed += c; said += lines
        return true
    }

    let tab: UInt16 = 48, down: UInt16 = 125, up: UInt16 = 126, escape: UInt16 = 53

    // MARK: The keys

    @Test func theKeyTable() {
        // Tab and Shift-Tab: the left number, forward and back.
        #expect(key(tab, "\t") == .step(.left, forward: true))
        #expect(key(tab, "\u{19}", [.shift]) == .step(.left, forward: false))
        // Option moves the right number instead.
        #expect(key(tab, "\t", [.option]) == .step(.right, forward: true))
        #expect(key(tab, "\t", [.option, .shift]) == .step(.right, forward: false))
        // The arrows do the same. They always arrive with the function and number pad marks.
        #expect(key(down, nil, [.function, .numericPad]) == .step(.left, forward: true))
        #expect(key(up, nil, [.function, .numericPad]) == .step(.left, forward: false))
        #expect(key(down, nil, [.function, .numericPad, .option]) == .step(.right, forward: true))
        #expect(key(up, nil, [.function, .numericPad, .option]) == .step(.right, forward: false))
        // Caps Lock changes nothing.
        #expect(key(tab, "\t", [.capsLock]) == .step(.left, forward: true))
        // The other controls' keys, the standard macOS ones.
        #expect(key(43, ",", [.command]) == .settings)
        #expect(key(15, "r", [.command]) == .checkAgain)
        #expect(key(12, "q", [.command]) == .quit)
        #expect(key(escape, "\u{1b}") == .close)
        // By the letter, not by where the key sits: Command-R on a Dvorak keyboard is the O key's place.
        #expect(key(31, "r", [.command]) == .checkAgain)
        #expect(key(15, "p", [.command]) == nil)
        #expect(key(15, "R", [.command, .capsLock]) == .checkAgain)
        // From the review: on a keyboard layout without Latin letters the key's own character is
        // not "r". The key's place on the keyboard is used then (the standard ANSI positions).
        #expect(key(15, "\u{043A}", [.command]) == .checkAgain, "Command-R on a Russian layout")
        #expect(key(12, "\u{0439}", [.command]) == .quit)
        #expect(key(43, "\u{0431}", [.command]) == .settings)
        #expect(key(14, "\u{0443}", [.command]) == nil, "another key on a Russian layout")
        // A held-down key repeats: Tab may keep stepping, the other keys act once.
        #expect(PopoverKeys.repeats(.step(.left, forward: true)) && PopoverKeys.repeats(.step(.right, forward: false)))
        #expect(!PopoverKeys.repeats(.checkAgain) && !PopoverKeys.repeats(.quit) && !PopoverKeys.repeats(.settings) && !PopoverKeys.repeats(.close))
        // Keys the popover leaves alone, so macOS and the buttons still get them.
        #expect(key(tab, "\t", [.command]) == nil, "Command-Tab switches apps")
        #expect(key(tab, "\t", [.control]) == nil)
        #expect(key(49, " ") == nil, "Space still presses a button")
        #expect(key(36, "\r") == nil, "Return is no longer needed, and is not taken either")
        #expect(key(15, "r") == nil, "a plain letter is not a command")
        #expect(key(12, "q", [.command, .shift]) == nil)
        #expect(key(escape, "\u{1b}", [.command]) == nil)
        #expect(key(123, nil, [.function, .numericPad]) == nil, "the Left arrow does nothing")
        // The help tags name the keys.
        #expect(PopoverKeys.settingsHelp.contains("\u{2318},"))
        #expect(PopoverKeys.quitHelp.contains("\u{2318}Q"))
        #expect(PopoverKeys.checkAgainHelp.contains("\u{2318}R"))
    }

    @Test func eachTabPressChangesTheMenuBarAtOnce() {
        let model = PreviewStates.threeTools()
        var said: [String] = [], opened = 0, closed = 0
        func bar() -> String {
            MenuBarState.make(setup: model.menuBarSetup, tools: model.toolDisplays, connected: model.connectedTools).text
        }
        // Invented numbers: Claude Code 41%, Codex 64%, Grok 27%. Highest is Codex.
        #expect(model.menuBarChoice == .highest && bar() == "64%")
        var seen: [String] = []
        for _ in 0..<5 {
            press(tab, "\t", on: model, said: &said, opened: &opened, closed: &closed)
            seen.append("\(model.menuBarChoice.title) \(bar())")
        }
        // The fixed order, wrapping around: not the on-screen order (Codex, Claude Code, Grok).
        #expect(seen == ["Claude Code 41%", "Codex 64%", "Grok 27%", "Highest of my tools 64%", "Claude Code 41%"])
        // VoiceOver hears each new pick.
        #expect(said == ["Menu bar: Claude Code, 41 percent", "Menu bar: Codex, 64 percent", "Menu bar: Grok, 27 percent",
                         "Menu bar: Highest of my tools, Codex, 64 percent", "Menu bar: Claude Code, 41 percent"])
        // Shift-Tab and the Up arrow go back, the Down arrow forward.
        press(tab, "\u{19}", [.shift], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarChoice == .highest)
        press(up, nil, [.function, .numericPad], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarChoice == .tool(.grok))
        press(down, nil, [.function, .numericPad], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarChoice == .highest)
        // Nothing else happened: no window opened or closed, and one number stayed one number.
        #expect(opened == 0 && closed == 0 && model.menuBarRight == nil && model.quitCount == 0)
    }

    @Test func tabSkipsAToolThatIsNotConnectedAndDoesNothingWithOneTool() {
        let model = PreviewStates.threeTools()
        model.codexConnected = false
        var said: [String] = [], opened = 0, closed = 0
        var seen: [MenuBarChoice] = []
        for _ in 0..<4 {
            press(tab, "\t", on: model, said: &said, opened: &opened, closed: &closed)
            seen.append(model.menuBarChoice)
        }
        #expect(seen == [.tool(.claudeCode), .tool(.grok), .highest, .tool(.claudeCode)])
        // The marks' help tag promises Tab only here, with two tools, not with one (from the review).
        #expect(PopoverCards(model: model).picker.tabHelp != nil)
        #expect(PopoverCards(model: PreviewWindowModel(display: PreviewStates.bothLimits)).picker.tabHelp == nil)
        // One connected tool: Tab is taken (so it can't put a focus ring anywhere) and does nothing.
        let one = PreviewWindowModel(display: PreviewStates.bothLimits)
        said = []
        for modifiers in [NSEvent.ModifierFlags(), [.shift], [.option]] {
            #expect(press(tab, "\t", modifiers, on: one, said: &said, opened: &opened, closed: &closed))
            #expect(one.menuBarChoice == .highest && one.menuBarRight == nil)
        }
        #expect(said == [], "nothing changed, so nothing is announced")
    }

    @Test func optionTabChangesTheRightNumberOnly() {
        let model = PreviewStates.threeTools()
        model.menuBarChoice = .tool(.claudeCode)
        model.menuBarRight = .tool(.grok)
        var said: [String] = [], opened = 0, closed = 0
        press(tab, "\t", [.option], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarSetup == MenuBarSetup(left: .tool(.claudeCode), right: .highest))
        press(tab, "\t", [.option], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarSetup == MenuBarSetup(left: .tool(.claudeCode), right: .tool(.codex)), "the right side skips Claude Code, which is on the left")
        #expect(said == ["Menu bar, right: Highest of my tools, Codex, 64 percent", "Menu bar, right: Codex, 64 percent"])
        // Plain Tab moves the left side and skips Codex, which is now on the right.
        press(tab, "\t", on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.menuBarSetup == MenuBarSetup(left: .tool(.grok), right: .tool(.codex)))
        // With one number, Option-Tab has no right side to change.
        let one = PreviewStates.threeTools()
        said = []
        press(tab, "\t", [.option], on: one, said: &said, opened: &opened, closed: &closed)
        #expect(one.menuBarSetup == MenuBarSetup(left: .highest) && said.isEmpty)
    }

    @Test func theOtherKeysReachTheirControls() {
        let model = PreviewStates.threeTools()
        var said: [String] = [], opened = 0, closed = 0
        press(43, ",", [.command], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(opened == 1 && closed == 0)
        press(15, "r", [.command], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.checkAgainCount == 1)
        press(escape, "\u{1b}", on: model, said: &said, opened: &opened, closed: &closed)
        #expect(closed == 1)
        press(12, "q", [.command], on: model, said: &said, opened: &opened, closed: &closed)
        #expect(model.quitCount == 1)
        // None of them touched the menu bar's pick.
        #expect(model.menuBarSetup == MenuBarSetup(left: .highest) && said.isEmpty && opened == 1 && closed == 1 && model.checkAgainCount == 1)
    }

    // MARK: The rows hold still

    @Test(arguments: schemes)
    func theRowsHoldStillWhileThePopoverIsOpen(dark: Bool) {
        let model = PreviewStates.threeTools()
        model.popoverWillOpen()
        let opened = popover(model, dark: dark)
        // Highest of my tools: Codex (64%), Claude Code (41%), Grok (27%).
        #expect(marks(opened) == ["codex", "claude-code", "grok", "highest (selected)"])
        var said: [String] = [], o = 0, c = 0
        var picked: [String] = []
        for _ in 0..<4 {
            press(tab, "\t", on: model, said: &said, opened: &o, closed: &c)
            let r = popover(model, dark: dark)
            #expect(rows(r) == ["codex", "claude-code", "grok"], "after Tab to \(model.menuBarChoice.title) the rows are \(rows(r))")
            #expect(abs(r.contentSize.height - opened.contentSize.height) <= 1, "the popover changed height on a Tab press")
            picked.append(marks(r).first { $0.contains("(") } ?? "none")
        }
        // The checkmark moves down the fixed order while the rows stay.
        #expect(picked == ["claude-code (selected)", "codex (selected)", "grok (selected)", "highest (selected)"])
        // A click holds still too: Grok is picked, and stays the third row.
        model.pickMenuBar(.tool(.grok))
        #expect(marks(popover(model, dark: dark)) == ["codex", "claude-code", "grok (selected)", "highest"])
        // The next time it opens, the picked row is on top.
        model.popoverWillOpen()
        #expect(marks(popover(model, dark: dark)) == ["grok (selected)", "codex", "claude-code", "highest"])
        // From the review: new numbers don't move the rows either. Grok is unpinned, the popover
        // opens (Codex 64%, Claude Code 41%, Grok 27%), and then Grok jumps to 91%.
        model.pickMenuBar(.highest)
        model.popoverWillOpen()
        #expect(rows(popover(model, dark: dark)) == ["codex", "claude-code", "grok"])
        var higher = PreviewStates.grokUsage
        higher.limits[0].usedPercent = 91.2
        model.grokDisplay = UsageFormatter.display(higher, context: PreviewStates.context)
        #expect(rows(popover(model, dark: dark)) == ["codex", "claude-code", "grok"], "new numbers moved the rows while the popover was open")
        model.popoverWillOpen()
        #expect(rows(popover(model, dark: dark)) == ["grok", "codex", "claude-code"])
    }

    @Test func aWaitingToolPickedWhileOpenStaysWhereItWas() {
        let model = PreviewStates.threeTools(grok: nil)
        model.popoverWillOpen()
        #expect(marks(popover(model)) == ["codex", "claude-code", "grok", "highest (selected)"])
        model.pickMenuBar(.tool(.grok))
        #expect(marks(popover(model)) == ["codex", "claude-code", "grok (selected)", "highest"])
        model.popoverWillOpen()
        #expect(marks(popover(model)) == ["grok (selected)", "codex", "claude-code", "highest"])
    }

    /// The Phase 3 fix must hold: no mark gets the keyboard focus (and its ring) when the popover
    /// opens, and changing the pick the way a Tab press does gives none either.
    /// What this does NOT prove (from the review): that the real Tab key never reaches the
    /// window. That is the app's key monitor returning nothing for a key it has dealt with, which
    /// `theAppUsesTheTestedPieces` can only read in the source. The real key is a real-Mac check.
    /// Like the other focus tests, this only really runs where there is no screen.
    @Test func switchingWithTabPutsNoFocusRingOnAnyMark() {
        let model = PreviewStates.threeTools()
        let o = PopoverFocusTests.Opened(model)
        defer { o.window.close() }
        guard o.canFocusAMark() else { PopoverFocusTests.note("switchingWithTabPutsNoFocusRingOnAnyMark"); return }
        #expect(o.macOSGivesTheFocusToTheFirstControl())
        PopoverFocus.didOpen(o.window)
        o.settle()
        #expect(o.focusedMark == nil)
        var said: [String] = [], opened = 0, closed = 0
        for _ in 0..<5 {
            press(tab, "\t", on: model, said: &said, opened: &opened, closed: &closed)
            o.settle()
            #expect(o.focusedMark == nil, "after Tab to \(model.menuBarChoice.title), \(o.focusedMark ?? "") has the keyboard focus and its ring")
            #expect(o.window.firstResponder === o.window)
        }
        #expect(said.count == 5)
    }

    // MARK: Two numbers in the popover

    @Test(arguments: schemes)
    func thePopoverShowsWhichToolIsOnWhichSide(dark: Bool) {
        let one = PreviewStates.threeTools()
        one.menuBarChoice = .tool(.claudeCode)
        let single = popover(one, dark: dark)
        let model = PreviewStates.threeTools()
        model.menuBarChoice = .tool(.claudeCode)
        model.menuBarRight = .tool(.grok)
        let r = popover(model, dark: dark)
        #expect(marks(r) == ["claude-code (left)", "codex", "grok (right)", "highest"])
        // No new rows or buttons: the same height and the same number of marks as with one number.
        #expect(abs(r.contentSize.height - single.contentSize.height) <= 1, "two numbers made the popover \(r.contentSize.height) tall, one number \(single.contentSize.height)")
        #expect(marks(r).count == marks(single).count)
        #expect(WindowHarness.overflows(r).isEmpty, "\(WindowHarness.overflows(r))")
        // "Highest of my tools" can be a side too.
        model.menuBarRight = .highest
        #expect(marks(popover(model, dark: dark)) == ["claude-code (left)", "codex", "grok", "highest (right)"])
        // A click on the right side's row swaps the two, so no tool is ever on both.
        model.menuBarRight = .tool(.grok)
        model.pickMenuBar(.tool(.grok))
        #expect(model.menuBarSetup == MenuBarSetup(left: .tool(.grok), right: .tool(.claudeCode)))
        // The marks are the system's own lettered circles, the checkmark with one number.
        #expect(MenuBarPicker.symbol(side: .left, two: true) == "l.circle.fill")
        #expect(MenuBarPicker.symbol(side: .right, two: true) == "r.circle.fill")
        #expect(MenuBarPicker.symbol(side: .left, two: false) == "checkmark.circle.fill")
        #expect(MenuBarPicker.symbol(side: nil, two: true) == "circle" && MenuBarPicker.symbol(side: nil, two: false) == "circle")
        for name in ["l.circle.fill", "r.circle.fill", "checkmark.circle.fill", "circle"] {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "macOS has no symbol called \(name)")
        }
    }

    @Test func aSideSetToAToolThatIsNotConnectedGetsItsOwnNote() {
        let model = PreviewStates.threeTools()
        model.grokConnected = false
        model.menuBarChoice = .tool(.claudeCode)
        model.menuBarRight = .tool(.grok)
        let r = popover(model)
        #expect(r.frames["popover: not connected note"] != nil)
        #expect(WindowHarness.overflows(r).isEmpty, "\(WindowHarness.overflows(r))")
        #expect(model.menuBarSetup.notConnectedNotes(connected: model.connectedTools) == ["The menu bar's right number is set to Grok, which isn't connected."])
        // One number keeps 0.3's words.
        #expect(MenuBarSetup(left: .tool(.grok)).notConnectedNotes(connected: [.codex]) == ["The menu bar is set to Grok, which isn't connected."])
        #expect(MenuBarSetup(left: .tool(.grok), right: .highest).notConnectedNotes(connected: [.grok]) == [])
    }

    // MARK: Settings

    @Test func settingsSwitchesBetweenOneAndTwoNumbers() {
        let model = PreviewStates.threeTools()
        model.menuBarChoice = .tool(.claudeCode)
        #expect(!model.showsTwoNumbers)
        model.showsTwoNumbers = true
        #expect(model.menuBarSetup == MenuBarSetup(left: .tool(.claudeCode), right: .tool(.codex)))
        model.menuBarSetup = model.menuBarSetup.picking(.tool(.grok), side: .right)
        #expect(model.menuBarRight == .tool(.grok))
        // Back to one number: the right side is dropped, and a later switch starts fresh.
        model.showsTwoNumbers = false
        #expect(model.menuBarRight == nil && model.menuBarChoice == .tool(.claudeCode))
        model.showsTwoNumbers = true
        #expect(model.menuBarRight == .tool(.codex), "the dropped right side came back as \(String(describing: model.menuBarRight))")
    }

    @Test(arguments: schemes, [false, true])
    func settingsFitsWithOneAndTwoNumbers(dark: Bool, legacyScrollers: Bool) {
        func settings(_ model: PreviewWindowModel) -> WindowHarness.Result {
            WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
        }
        let one = settings(PreviewStates.threeTools())
        #expect(one.frames["settings: menu bar count"] != nil, "Settings has no One number / Two numbers choice")
        #expect(one.frames["settings: menu bar picker"] != nil)
        #expect(one.frames["settings: menu bar right picker"] == nil, "one number has no Right list")
        #expect(WindowHarness.overflows(one).isEmpty, "Settings (one number): \(WindowHarness.overflows(one))")
        // Two numbers with the longest titles: nothing connected, so each list holds
        // "Claude Code (not connected)" and the other side's "(on the left)".
        for (name, model) in [("three tools", PreviewStates.threeTools()),
                              ("nothing connected", PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil))] {
            for (l, r) in [(MenuBarChoice.tool(.claudeCode), MenuBarChoice.tool(.grok)), (.highest, .tool(.claudeCode)), (.tool(.grok), .highest)] {
                model.menuBarChoice = l
                model.menuBarRight = r
                let two = settings(model)
                let left = two.frames["settings: menu bar picker"], right = two.frames["settings: menu bar right picker"]
                #expect(left != nil && right != nil, "Settings (\(name), two numbers) lacks a Left or Right list")
                if let left, let right { #expect(right.minY >= left.maxY - 1, "the Right list should be under the Left one") }
                #expect(WindowHarness.overflows(two).isEmpty, "Settings (\(name), \(l.title) / \(r.title)): \(WindowHarness.overflows(two))")
            }
        }
    }

    @Test(arguments: schemes, [false, true])
    func settingsAboutHasTheMarkTheUpdatesLineAndTheSupportLink(dark: Bool, legacyScrollers: Bool) {
        for (name, model) in PreviewStates.models() + [("three-tools", PreviewStates.threeTools())] {
            let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
            for probe in ["settings: about mark", "settings: updates line", "settings: support row", "settings: support link"] {
                #expect(r.frames[probe] != nil, "Settings (\(name)) has no \(probe)")
            }
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
            // The support link is under the updates line, in the last section, and is big enough to click.
            if let updates = r.frames["settings: updates line"], let link = r.frames["settings: support link"], let mark = r.frames["settings: about mark"] {
                #expect(updates.minY >= mark.maxY - 1, "the version row comes first")
                #expect(link.minY >= updates.maxY - 1)
                #expect(link.width >= 60 && link.height >= 12)
            } else {
                Issue.record("Settings (\(name)) lacks an About probe")
            }
        }
    }

    /// The support link is in Settings and nowhere else: not in the popover, the widgets or an
    /// alert, and nothing in the app's own code reminds anyone of it.
    @Test func theSupportLinkIsOnlyInSettings() throws {
        let root = NoWindowCodeTests.repoRoot
        var mentions: [String] = []
        var scanned = 0
        for folder in ["Packages/WiggleroomCore/Sources", "App", "Widgets"] {
            guard let e = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                scanned += 1
                let text = try String(contentsOf: url, encoding: .utf8)
                if text.range(of: "sponsor", options: .caseInsensitive) != nil || text.contains("AppLinks.") || text.contains("Support Wiggleroom") {
                    mentions.append(url.lastPathComponent)
                }
            }
        }
        #expect(scanned >= 30, "the scan found only \(scanned) files; is the folder layout right?")
        #expect(mentions.sorted() == ["MenuBarSides.swift", "SettingsView.swift"], "support is mentioned in \(mentions.sorted())")
        // The links are opened by SwiftUI's Link, in the browser. No code fetches anything.
        let settings = try String(contentsOf: root.appendingPathComponent("Packages/WiggleroomCore/Sources/WiggleroomWindows/SettingsView.swift"), encoding: .utf8)
        #expect(settings.contains("SettingsLink(AppLinks.supportButton, section: \"about\", to: AppLinks.sponsors)"))
        #expect(settings.contains("SettingsLink(\"Releases\", section: \"about\", to: AppLinks.releases)"))
        #expect(settings.contains("captions: [AppLinks.updateCommand]"))
        #expect(settings.contains("Link(destination: URL(string: address)!)"))
        #expect(!settings.contains("openURL"))
        #expect(AppLinks.updateLineMarkdown.contains("](\(AppLinks.releases))"))
        #expect(AppLinks.updateLine == "Get new versions with `brew upgrade --cask wiggleroom`, or from the Releases page.")
    }

    // MARK: Layout fixes after the Phase 4 look (Dec 11, 2026)

    /// Every dropdown in a Settings section has the same width, and both of their edges line
    /// up in one column, whatever each one shows. Checked with one number and with two, with
    /// the shortest and the longest choices.
    @Test(arguments: schemes, [false, true])
    func settingsDropdownsHaveOneWidthAndLineUp(dark: Bool, legacyScrollers: Bool) {
        let none = { PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil) }
        var states: [(String, PreviewWindowModel)] = []
        for (l, r) in [(MenuBarChoice.highest, MenuBarChoice?.none), (.tool(.codex), nil), (.tool(.claudeCode), .tool(.codex)), (.highest, .tool(.grok)), (.tool(.grok), .highest)] {
            for (name, model) in [("three tools", PreviewStates.threeTools()), ("nothing connected", none())] {
                model.menuBarChoice = l
                model.menuBarRight = r
                states.append(("\(name), \(l.title) / \(r?.title ?? "one number")", model))
            }
        }
        var widths = Set<Int>()
        for (name, model) in states {
            let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), dark: dark, legacyScrollers: legacyScrollers)
            let dropdowns = r.frames.filter { $0.key.hasPrefix("settings: dropdown ") }
            #expect(dropdowns.count == (model.menuBarRight == nil ? 2 : 3), "Settings (\(name)) has the dropdowns \(dropdowns.keys.sorted())")
            guard let first = dropdowns.values.first else { continue }
            for (probe, f) in dropdowns {
                #expect(abs(f.width - first.width) <= 0.5, "Settings (\(name)): \(probe) is \(f.width) wide, another is \(first.width)")
                #expect(abs(f.minX - first.minX) <= 0.5, "Settings (\(name)): \(probe) starts at x \(f.minX), another at \(first.minX)")
                #expect(abs(f.maxX - first.maxX) <= 0.5, "Settings (\(name)): \(probe) ends at x \(f.maxX), another at \(first.maxX)")
                widths.insert(Int(f.width.rounded()))
            }
            // Right-aligned: they end where the switch rows end.
            if let toggle = r.frames["settings: alerts toggle"] {
                #expect(abs(first.maxX - toggle.maxX) <= 1.5, "Settings (\(name)): the dropdowns end at x \(first.maxX), the Alerts switch at \(toggle.maxX)")
            } else {
                Issue.record("Settings (\(name)) has no Alerts switch probe")
            }
            // The labels are in one column: every row of the section starts at the same place.
            let rows = ["settings: menu bar count", "settings: menu bar picker", "settings: menu bar right picker"].compactMap { r.frames[$0] }
            #expect(Set(rows.map { Int($0.minX.rounded()) }).count == 1, "Settings (\(name)): the Menu bar rows start at \(rows.map(\.minX))")
            // The rows keep the same rhythm as the Alerts rows: label to label.
            let labels = ["settings: label menu bar count", "settings: label menu bar left", "settings: label menu bar right"].compactMap { r.frames[$0] }
            if let a = r.frames["settings: label alerts"], let b = r.frames["settings: label alerts level 75"], labels.count >= 2,
               model.menuBarSetup.notConnectedCaption(side: .left, connected: model.connectedTools) == nil {
                let alerts = b.minY - a.minY
                #expect(abs((labels[1].minY - labels[0].minY) - alerts) <= 0.5, "Settings (\(name)): Menu bar labels are \(labels[1].minY - labels[0].minY) apart, Alerts labels \(alerts)")
            } else if labels.count < 2 || r.frames["settings: label alerts"] == nil {
                Issue.record("Settings (\(name)) lacks the Alerts or Menu bar label probes: \(r.frames.keys.sorted())")
            }
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
        }
        // One width in every state too, on the 8-point grid, and wide enough for the longest choice.
        #expect(widths.count == 1, "the dropdowns' width changes with what they show: \(widths.sorted())")
        // What a closed dropdown can show: a choice's own name. "(on the left)" is only in the open menu.
        #expect(MenuBarChoice.options(connected: []).map(\.title) == MenuBarChoice.allCases.map(\.title))
        let longest = (MenuBarChoice.allCases.map(\.title) + ["One number", "Two numbers"])
            .map { NSAttributedString(string: $0, attributes: [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize)]).size().width }.max() ?? 0
        if let width = widths.first {
            #expect(width % 8 == 0, "the dropdowns are \(width) points wide, off the 8-point grid")
            #expect(CGFloat(width) >= longest + 36, "the dropdowns are \(width) wide, but the longest choice needs \(longest) plus the arrows")
            // Sized to "Highest of my tools", not wider than that needs (0.3.0).
            #expect(CGFloat(width) <= longest + 36 + 16, "the dropdowns are \(width) wide for a longest choice of \(longest)")
        }
    }

    /// The popover's footer: both buttons are the same size, side by side across the content's
    /// full width with an 8-point gap, and every gap above them is the same.
    @Test(arguments: schemes)
    func thePopoverFooterIsEven(dark: Bool) {
        let one = PreviewWindowModel(display: PreviewStates.bothLimits)
        let two = PreviewStates.models()[2].1
        let three = PreviewStates.threeTools()
        let twoNumbers = PreviewStates.threeTools(); twoNumbers.menuBarChoice = .tool(.claudeCode); twoNumbers.menuBarRight = .tool(.grok)
        let notWatched = PreviewStates.threeTools(); notWatched.grokWatching = false
        let empty = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
        let margin: CGFloat = 16
        for (name, model) in [("one tool", one), ("two tools", two), ("three tools", three), ("two numbers", twoNumbers), ("a tool not watched", notWatched), ("nothing connected", empty)] {
            let r = popover(model, dark: dark)
            guard let settings = r.frames["popover: settings button"], let quit = r.frames["popover: quit button"], let buttons = r.frames["popover: footer buttons"],
                  let divider = r.frames["popover: divider"], let watching = r.frames["popover: watcher lines"], let card = r.frames["popover: card"] else {
                Issue.record("popover (\(name)) lacks the footer probes: \(r.frames.keys.sorted())")
                continue
            }
            let width = r.contentSize.width, height = r.contentSize.height
            // The same width and height, side by side, 8 points apart.
            #expect(abs(settings.width - quit.width) <= 0.5, "popover (\(name)): Settings is \(settings.width) wide, Quit \(quit.width)")
            #expect(abs(settings.height - quit.height) <= 0.5 && abs(settings.minY - quit.minY) <= 0.5, "popover (\(name)): the buttons are \(settings) and \(quit)")
            #expect(abs((quit.minX - settings.maxX) - 8) <= 0.5, "popover (\(name)): the buttons are \(quit.minX - settings.maxX) apart")
            // Equal insets, lined up with the rows' left and right edges.
            #expect(abs(settings.minX - margin) <= 0.5 && abs((width - quit.maxX) - margin) <= 0.5, "popover (\(name)): the buttons span x \(settings.minX)...\(quit.maxX) of \(width)")
            #expect(abs(settings.minX - card.minX) <= 0.5 && abs(quit.maxX - card.maxX) <= 0.5, "popover (\(name)): the buttons span \(settings.minX)...\(quit.maxX), the rows \(card.minX)...\(card.maxX)")
            // The same gap above and below the divider and the "Watching" line, on the 8-point grid.
            let gaps = [divider.minY - card.maxY, watching.minY - divider.maxY, buttons.minY - watching.maxY]
            #expect(gaps.allSatisfy { abs($0 - gaps[0]) <= 0.5 }, "popover (\(name)): the footer gaps are \(gaps)")
            #expect(abs(gaps[0] - 16) <= 0.5, "popover (\(name)): the footer gaps are \(gaps[0]), not 16")
            // The bottom margin equals the side margin.
            #expect(abs((height - buttons.maxY) - margin) <= 0.5, "popover (\(name)): \(height - buttons.maxY) below the buttons, \(margin) beside them")
            // The "As of" and "Highest of my tools" row is on the same edges (two or more tools).
            if let row = r.frames["popover: as of row"] {
                #expect(abs(row.minX - settings.minX) <= 0.5 && abs(row.maxX - quit.maxX) <= 0.5, "popover (\(name)): the As of row spans x \(row.minX)...\(row.maxX), the buttons \(settings.minX)...\(quit.maxX)")
            } else {
                #expect(model.toolDisplays.count < 2, "popover (\(name)) has no As of row")
            }
            #expect(WindowHarness.overflows(r).isEmpty, "popover (\(name)): \(WindowHarness.overflows(r))")
            #expect(abs(height - (r.frames["popover: content"]?.height ?? 0)) <= 1)
        }
    }

    // MARK: The squiggle

    /// Every pixel of a picture as (red, green, blue, alpha), 0 to 255.
    func pixels(_ rep: NSBitmapImageRep) -> [(Int, Int, Int, Int)] {
        var out: [(Int, Int, Int, Int)] = []
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                out.append((Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()), Int((c.alphaComponent * 255).rounded())))
            }
        }
        return out
    }

    func render<V: View>(_ view: V, dark: Bool = false) -> NSBitmapImageRep? {
        let r = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light))
        r.scale = 1
        return r.cgImage.map { NSBitmapImageRep(cgImage: $0) }
    }

    /// Black and white only: no pixel of the mark has any color in it.
    @Test func theMarkIsBlackAndWhiteOnly() throws {
        for style in SquiggleStyle.variants {
            for (name, view, size) in [("icon", AnyView(WiggleroomMark(.icon, style: style).frame(width: 256, height: 256)), 256),
                                       ("tile", AnyView(WiggleroomMark(.tile, style: style).frame(width: 128, height: 128)), 128)] {
                let rep = try #require(render(view), "the \(name) didn't render")
                #expect(rep.pixelsWide == size && rep.pixelsHigh == size)
                let all = pixels(rep).filter { $0.3 > 0 }
                let colored = all.filter { abs($0.0 - $0.1) > 3 || abs($0.1 - $0.2) > 3 || abs($0.0 - $0.2) > 3 }
                #expect(colored.isEmpty, "\(colored.count) pixels of the \(name) (\(style.name)) have color, such as \(colored.prefix(3))")
                // A white squiggle on a black tile: both are really there.
                let white = all.filter { $0.0 > 240 && $0.3 > 240 }.count, black = all.filter { $0.0 < 15 && $0.3 > 240 }.count
                #expect(white > all.count / 50, "the \(name) (\(style.name)) has almost no white: \(white) of \(all.count)")
                #expect(black > all.count / 3, "the \(name) (\(style.name)) has too little black: \(black) of \(all.count)")
                #expect(black > white * 2, "the squiggle should be a line on the tile, not most of it")
            }
        }
        // Inside the app the squiggle takes the text color: dark in light mode, light in dark mode.
        for dark in [false, true] {
            let rep = try #require(render(WiggleroomMark().frame(height: 44).foregroundStyle(dark ? Color.white : Color.black), dark: dark))
            let ink = pixels(rep).filter { $0.3 > 200 }
            #expect(ink.count > 40, "the plain mark drew almost nothing")
            #expect(ink.allSatisfy { dark ? $0.0 > 235 && $0.1 > 235 && $0.2 > 235 : $0.0 < 20 && $0.1 < 20 && $0.2 < 20 }, "the plain mark isn't \(dark ? "white" : "black")")
            // Taller than wide: a soft S standing up.
            #expect(rep.pixelsHigh == 44 && rep.pixelsWide < 30 && rep.pixelsWide >= 12, "the plain mark is \(rep.pixelsWide) x \(rep.pixelsHigh)")
        }
    }

    /// Compact: one line with exactly two gentle bends, the upper one to the left and the lower
    /// one to the right, and round ends inside its box.
    @Test func theSquiggleHasTwoGentleBends() {
        for style in SquiggleStyle.variants {
            let box = CGRect(x: 10, y: 20, width: 100 * style.aspect, height: 100)
            let p = Squiggle.points(in: box, style: style)
            #expect(p.count == 7)
            let width = Squiggle.lineWidth(in: box, style: style)
            #expect(abs(width - style.weight * 100) < 0.001)
            // It starts and ends on the center line, half a stroke inside the box, and crosses it once in the middle.
            #expect(abs(p[0].x - box.midX) < 0.001 && abs(p[6].x - box.midX) < 0.001 && abs(p[3].x - box.midX) < 0.001)
            #expect(abs(p[0].y - (box.minY + width / 2)) < 0.001 && abs(p[6].y - (box.maxY - width / 2)) < 0.001)
            #expect(abs(p[3].y - box.midY) < 0.001)
            // Sampled along the line: left of center all the way down the top half, right of it
            // all the way down the bottom half, and the stroke stays inside the box.
            func point(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
                let u = 1 - t
                return CGPoint(x: u * u * u * a.x + 3 * u * u * t * b.x + 3 * u * t * t * c.x + t * t * t * d.x,
                               y: u * u * u * a.y + 3 * u * u * t * b.y + 3 * u * t * t * c.y + t * t * t * d.y)
            }
            var farLeft = box.midX, farRight = box.midX, lastY = p[0].y
            for i in 1..<50 {
                let t = CGFloat(i) / 50
                let upper = point(p[0], p[1], p[2], p[3], t), lower = point(p[3], p[4], p[5], p[6], t)
                #expect(upper.x < box.midX && lower.x > box.midX, "style \(style.name) has more than two bends")
                #expect(upper.y > lastY, "the line doubles back")
                lastY = upper.y
                farLeft = min(farLeft, upper.x); farRight = max(farRight, lower.x)
            }
            // Each bend swings out by the style's bend, and the whole stroke fits the box's width.
            #expect(abs((box.midX - farLeft) - style.bend * 100) < 0.5 && abs((farRight - box.midX) - style.bend * 100) < 0.5)
            #expect(farLeft - width / 2 >= box.minX - 0.5 && farRight + width / 2 <= box.maxX + 0.5)
            // Gentle and bold: the bends are shallow next to the height, and the stroke is thick.
            #expect(style.bend <= 0.25 && style.bend >= 0.08 && style.weight >= 0.12 && style.weight <= 0.22)
        }
        // The three variants differ only in weight and bend, and one of them is the one built.
        #expect(SquiggleStyle.variants.map(\.name) == ["A", "B", "C"])
        #expect(Set(SquiggleStyle.variants.map(\.weight)).count == 3 && Set(SquiggleStyle.variants.map(\.bend)).count == 3)
        #expect(SquiggleStyle.variants.contains(SquiggleStyle.chosen))
    }

    /// The site's icon is written from the same numbers, in black and white, with no blue left.
    @Test func theSiteIconIsTheSameSquiggle() throws {
        let svg = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("site/icon.svg"), encoding: .utf8)
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let box = tile.insetBy(dx: 0, dy: tile.height * (1 - WiggleroomMark.heightInTile) / 2)
        #expect(svg.contains(Squiggle.svg(in: box, style: .chosen, color: "#FFFFFF")), "site/icon.svg doesn't hold the built squiggle: \(Squiggle.svg(in: box, style: .chosen, color: "#FFFFFF"))")
        #expect(svg.contains("<rect x=\"100\" y=\"100\" width=\"824\" height=\"824\" rx=\"185.4\" fill=\"#000000\"/>"))
        // Every color in the file is black or white.
        let colors = svg.components(separatedBy: "#").dropFirst().map { String($0.prefix(6)).uppercased() }
        #expect(!colors.isEmpty && colors.allSatisfy { $0 == "000000" || $0 == "FFFFFF" }, "site/icon.svg has the colors \(colors)")
        #expect(!svg.lowercased().contains("3b82f6") && !svg.contains("rgb(") && !svg.contains("gradient"))
    }

    // MARK: The menu bar pictures

    @Test func theMenuBarPicturesAreTemplatesInBlackOnly() throws {
        let images = [("squiggle", MenuBarArt.squiggle()), ("two numbers", MenuBarArt.twoNumbers(left: "28%", right: "61%"))]
            + SquiggleStyle.variants.map { ("squiggle \($0.name)", MenuBarArt.squiggle(style: $0)) }
        for (name, image) in images {
            // A template image: macOS colors it for light, dark and tinted menu bars.
            #expect(image.isTemplate, "the \(name) picture isn't a template image")
            let rep = try #require(MenuBarArt.bitmap(of: image), "the \(name) picture didn't draw")
            let ink = pixels(rep).filter { $0.3 > 0 }
            #expect(ink.count > 20, "the \(name) picture is empty")
            #expect(ink.allSatisfy { $0.0 <= 2 && $0.1 <= 2 && $0.2 <= 2 }, "the \(name) picture has something other than black in it")
        }
    }

    @Test func theMenuBarPicturesFitTheBar() throws {
        let cap = MenuBarArt.font.capHeight
        // The squiggle sits beside the number like a letter: as tall as the digits plus a little.
        #expect(MenuBarArt.squiggleHeight >= cap && MenuBarArt.squiggleHeight <= cap + 3.5, "the squiggle is \(MenuBarArt.squiggleHeight) tall, the digits \(cap)")
        // Never taller than the bar (22 points on the smallest Mac screens).
        #expect(MenuBarArt.height <= 22)
        for style in SquiggleStyle.variants {
            let one = MenuBarArt.squiggle(style: style)
            #expect(one.size.height == MenuBarArt.height && one.size.width <= 10, "the squiggle picture (\(style.name)) is \(one.size)")
            // A little thicker than a menu bar letter's stroke (about 1.3 points), not a blob.
            let stroke = style.weight * MenuBarArt.squiggleHeight
            #expect(stroke >= 1.4 && stroke <= 2.6, "style \(style.name)'s stroke is \(stroke) points in the menu bar")
        }
        // The widest values. Width is precious on a notched MacBook bar: two numbers take no
        // more room than their digits, the squiggle and a small gap on each side of it.
        let widest = MenuBarArt.twoNumbers(left: "100%", right: "100%")
        let digits = MenuBarArt.textWidth("100%")
        #expect(widest.size.height == MenuBarArt.height)
        #expect(widest.size.width <= 2 * digits + 14, "100% ⌇ 100% is \(widest.size.width) wide for two numbers of \(digits)")
        #expect(widest.size.width <= 90, "100% ⌇ 100% is \(widest.size.width) points wide")
        #expect(widest.size == MenuBarArt.twoNumbersSize(left: "100%", right: "100%"))
        // Narrower than the same thing written as text with spaces around a letter.
        let asText = NSAttributedString(string: "100% S 100%", attributes: [.font: MenuBarArt.font]).size().width
        #expect(widest.size.width < asText)
        // Narrower values take less room, and a dash is the narrowest.
        let usual = MenuBarArt.twoNumbers(left: "28%", right: "61%"), dash = MenuBarArt.twoNumbers(left: "28%", right: "\u{2013}")
        #expect(usual.size.width < widest.size.width && dash.size.width < usual.size.width)
        // Nothing is cut off: ink on the left, in the middle (the squiggle) and on the right,
        // clear gaps on both sides of the squiggle, and nothing touching the top or bottom edge.
        let rep = try #require(MenuBarArt.bitmap(of: widest, scale: 2))
        func ink(columns: Range<Int>) -> Int {
            var n = 0
            for x in columns { for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { n += 1 } }
            return n
        }
        let leftEnd = Int(digits * 2), squiggle = Int(MenuBarArt.squiggleWidth() * 2), gap = Int(MenuBarArt.gap * 2)
        #expect(ink(columns: 0..<leftEnd) > 100, "the left number is missing")
        #expect(ink(columns: (leftEnd + gap)..<(leftEnd + gap + squiggle)) > 30, "the squiggle is missing")
        #expect(ink(columns: (leftEnd + 2 * gap + squiggle)..<rep.pixelsWide) > 100, "the right number is missing")
        #expect(ink(columns: (leftEnd + 1)..<(leftEnd + gap - 1)) == 0 && ink(columns: (leftEnd + gap + squiggle + 1)..<(leftEnd + 2 * gap + squiggle - 1)) == 0, "the gaps beside the squiggle aren't clear")
        var edge = 0
        for x in 0..<rep.pixelsWide { for y in [0, rep.pixelsHigh - 1] where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { edge += 1 } }
        #expect(edge == 0, "something is cut off at the top or bottom of the picture")
    }

    // MARK: The app's wiring and the docs

    /// The app target has no tests, so this reads its source: the menu bar item is drawn from
    /// the tested state, the keys go through the tested table, the rows are frozen just before
    /// the popover is shown, and the right side is saved and read back.
    @Test func theAppUsesTheTestedPieces() throws {
        let root = NoWindowCodeTests.repoRoot
        let bar = try String(contentsOf: root.appendingPathComponent("App/Sources/MenuBarController.swift"), encoding: .utf8)
        // (0.3.1: the item is one picture of a fixed width, `MenuBarArt.item`.)
        for piece in ["MenuBarState.make(setup: model.menuBarSetup", "MenuBarArt.item(left: state.left, right: state.right)",
                      "NSEvent.addLocalMonitorForEvents(matching: .keyDown)", "PopoverKeys.action(keyCode: code, characters: characters, modifiers: flags)",
                      "PopoverKeys.perform(action, on: model", "PopoverKeys.announce($0, from: window)", "popover.isShown"] {
            #expect(bar.contains(piece), "MenuBarController no longer has: \(piece)")
        }
        // From the review: only keys pressed in the popover's own window are taken, a key that
        // isn't the popover's goes on to whoever wants it, and a held-down command acts once.
        for piece in ["window.windowNumber == windowNumber", "return handled ? nil : event", "if isRepeat, !PopoverKeys.repeats(action) { return true }",
                      "event.characters ?? event.charactersIgnoringModifiers"] {
            #expect(bar.contains(piece), "MenuBarController no longer has: \(piece)")
        }
        let frozen = try #require(bar.range(of: "model.popoverWillOpen()"), "MenuBarController doesn't freeze the rows' order")
        let shown = try #require(bar.range(of: "preferredEdge: .minY)"))
        #expect(frozen.upperBound <= shown.lowerBound, "the rows' order must be set before the popover is shown")
        // The old gauge is gone from the menu bar.
        #expect(!bar.contains("gauge(") && !bar.contains("NSBezierPath"))
        let model = try String(contentsOf: root.appendingPathComponent("App/Sources/AppModel.swift"), encoding: .utf8)
        for piece in ["MenuBarSetup.stored(left: defaults.string(forKey: Keys.menuBarChoice), right: defaults.string(forKey: Keys.menuBarRight))",
                      "defaults.set(saved, forKey: Keys.menuBarRight)", "defaults.removeObject(forKey: Keys.menuBarRight)",
                      "didSet { defaults.set(menuBarChoice.rawValue, forKey: Keys.menuBarChoice) }", "menuBarRight = nil"] {
            #expect(model.contains(piece), "AppModel no longer has: \(piece)")
        }
    }

    /// The docs say what the app does (the same words, so they can't drift apart).
    @Test func theDocsCarryTheSupportAndUpdatesLines() throws {
        let root = NoWindowCodeTests.repoRoot
        func read(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
        let readme = try read("README.md")
        #expect(readme.contains("## Support Wiggleroom"))
        #expect(readme.contains("(\(AppLinks.sponsors))"))
        #expect(readme.contains(AppLinks.updateLine.replacingOccurrences(of: "the Releases page", with: "the [Releases](\(AppLinks.releases)) page")), "the README's install section lacks the updates line")
        #expect(readme.contains("Option-Tab"), "the README doesn't say what Option-Tab does")
        // The support section is the last thing before the license.
        let support = try #require(readme.range(of: "## Support Wiggleroom")), license = try #require(readme.range(of: "## License and credits"))
        #expect(support.lowerBound < license.lowerBound)
        #expect(!readme[support.upperBound..<license.lowerBound].contains("## "), "something sits between the Support section and the license")
        let privacy = try read("docs/PRIVACY.md")
        #expect(privacy.contains("Wiggleroom never connects to the internet. The Support Wiggleroom button in Settings opens in your browser only when you click it."))
        let funding = try read(".github/FUNDING.yml")
        #expect(funding.split(separator: "\n").contains("github: garoknows"))
        let site = try read("site/index.html")
        #expect(site.contains("Support Wiggleroom") && site.contains("href=\"\(AppLinks.sponsors)\""))
        // No link anywhere carries tracking.
        for (name, text) in [("README", readme), ("site", site)] {
            #expect(!text.contains("sponsors/garoknows?") && !text.contains("utm_"), "\(name) has a tracking parameter")
        }
    }
}
