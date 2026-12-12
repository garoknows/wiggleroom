import Foundation
import Testing
@testable import WiggleroomCore

/// 0.3.0 polish (the Dec 10 addendum): Tab switches the menu bar's pick, the menu bar can show
/// two numbers, and the two links Settings can open are fixed.
@Suite struct MenuBarSidesTests {
    let now = date(2027, 1, 14, 14, 45, tz: vegas)
    var ctx: DisplayContext { DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour) }

    /// A tool with a weekly limit at `week` percent. `week` nil: no limits at all.
    func tool(_ t: Tool, week: Double?, resetPassed: Bool = false) -> ToolDisplay {
        var limits: [LimitWindow] = []
        if let week {
            limits.append(LimitWindow(id: "seven_day", usedPercent: week, resetsAt: now.addingTimeInterval(resetPassed ? -600 : 4 * 86400)))
        }
        return ToolDisplay(tool: t, display: UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-900), limits: limits), context: ctx))
    }

    let all: [Tool] = [.claudeCode, .codex, .grok]
    let highest = MenuBarChoice.highest
    let claude = MenuBarChoice.tool(.claudeCode)
    let codex = MenuBarChoice.tool(.codex)
    let grok = MenuBarChoice.tool(.grok)

    /// Presses Tab `times` times on `side` and returns every pick it lands on.
    func presses(_ times: Int, from start: MenuBarSetup, side: MenuBarSide = .left, forward: Bool = true, connected: [Tool]) -> [MenuBarChoice?] {
        var setup = start
        var seen: [MenuBarChoice?] = []
        for _ in 0..<times {
            guard let next = MenuBarCycle.step(setup, side: side, forward: forward, offersHighest: true, connected: connected) else { seen.append(nil); continue }
            setup = next
            seen.append(setup.choice(side))
        }
        return seen
    }

    // MARK: The order Tab goes through

    @Test func theOrderIsFixedHighestThenTheToolsInTheUsualOrder() {
        #expect(MenuBarCycle.choices(offersHighest: true, connected: all) == [highest, claude, codex, grok])
        // Whatever order the connected tools arrive in (the popover sorts them by percent).
        #expect(MenuBarCycle.choices(offersHighest: true, connected: [.grok, .claudeCode, .codex]) == [highest, claude, codex, grok])
        // "Highest of my tools" only when the popover offers it.
        #expect(MenuBarCycle.choices(offersHighest: false, connected: all) == [claude, codex, grok])
    }

    @Test func tabGoesForwardAndWrapsAround() {
        #expect(presses(5, from: MenuBarSetup(left: highest), connected: all) == [claude, codex, grok, highest, claude])
        // From the last one it wraps to the first.
        #expect(presses(1, from: MenuBarSetup(left: grok), connected: all) == [highest])
    }

    @Test func shiftTabGoesBackAndWrapsAround() {
        #expect(presses(5, from: MenuBarSetup(left: highest), forward: false, connected: all) == [grok, codex, claude, highest, grok])
        #expect(presses(1, from: MenuBarSetup(left: claude), forward: false, connected: all) == [highest])
    }

    @Test func toolsThatAreNotConnectedAreSkipped() {
        // Codex isn't connected: Tab never lands on it, in either direction.
        let two: [Tool] = [.claudeCode, .grok]
        #expect(MenuBarCycle.choices(offersHighest: true, connected: two) == [highest, claude, grok])
        #expect(presses(4, from: MenuBarSetup(left: highest), connected: two) == [claude, grok, highest, claude])
        #expect(presses(4, from: MenuBarSetup(left: highest), forward: false, connected: two) == [grok, claude, highest, grok])
        // The pick is on a tool that isn't connected (it was disconnected later): Tab moves on
        // to the next connected choice after it in the fixed order, Shift-Tab to the one before.
        #expect(presses(1, from: MenuBarSetup(left: codex), connected: two) == [grok])
        #expect(presses(1, from: MenuBarSetup(left: codex), forward: false, connected: two) == [claude])
    }

    @Test func withOneConnectedToolOrNoneTabDoesNothing() {
        for connected in [[Tool.grok], [Tool.claudeCode], []] {
            for start in [highest, claude, grok] {
                #expect(MenuBarCycle.step(MenuBarSetup(left: start), side: .left, forward: true, offersHighest: true, connected: connected) == nil,
                        "\(start) with \(connected) connected")
                #expect(MenuBarCycle.step(MenuBarSetup(left: start), side: .left, forward: false, offersHighest: true, connected: connected) == nil)
            }
        }
    }

    @Test func tabNeverChangesTheOtherSideOrTheNumberOfNumbers() throws {
        var setup = MenuBarSetup(left: claude, right: grok)
        for _ in 0..<7 {
            setup = try #require(MenuBarCycle.step(setup, side: .left, forward: true, offersHighest: true, connected: all))
            #expect(setup.right == grok)
            #expect(setup.left != grok, "Tab put Grok on the left while it is on the right")
        }
        // With one number, the right side stays empty whatever is pressed.
        var one = MenuBarSetup(left: claude)
        for _ in 0..<5 {
            one = try #require(MenuBarCycle.step(one, side: .left, forward: true, offersHighest: true, connected: all))
            #expect(one.right == nil)
        }
    }

    // MARK: Two numbers

    @Test func tabSkipsWhateverIsOnTheRight() {
        // Grok is on the right: the left side goes Highest, Claude Code, Codex and round again.
        #expect(presses(4, from: MenuBarSetup(left: highest, right: grok), connected: all) == [claude, codex, highest, claude])
        #expect(presses(3, from: MenuBarSetup(left: highest, right: grok), forward: false, connected: all) == [codex, claude, highest])
        // "Highest of my tools" on the right is skipped the same way.
        #expect(presses(3, from: MenuBarSetup(left: claude, right: highest), connected: all) == [codex, grok, claude])
    }

    @Test func optionTabChangesTheRightSideAndSkipsTheLeft() throws {
        let start = MenuBarSetup(left: claude, right: grok)
        #expect(presses(4, from: start, side: .right, connected: all) == [highest, codex, grok, highest])
        #expect(presses(3, from: start, side: .right, forward: false, connected: all) == [codex, highest, grok])
        // The left side never moves.
        var setup = start
        for _ in 0..<6 {
            setup = try #require(MenuBarCycle.step(setup, side: .right, forward: true, offersHighest: true, connected: all))
            #expect(setup.left == claude)
            #expect(setup.right != claude)
        }
        // With one number there is no right side to change.
        #expect(MenuBarCycle.step(MenuBarSetup(left: claude), side: .right, forward: true, offersHighest: true, connected: all) == nil)
    }

    @Test func twoToolsAndTwoNumbersStillLeaveSomewhereToGo() {
        let two: [Tool] = [.claudeCode, .codex]
        // Left Claude Code, right Codex: the left side can only swap with "Highest of my tools".
        #expect(presses(3, from: MenuBarSetup(left: claude, right: codex), connected: two) == [highest, claude, highest])
    }

    @Test func theSameToolIsNeverOnBothSides() {
        // Picking the right side's tool for the left swaps the two.
        let swapped = MenuBarSetup(left: claude, right: grok).picking(grok, side: .left)
        #expect(swapped == MenuBarSetup(left: grok, right: claude))
        #expect(MenuBarSetup(left: claude, right: grok).picking(claude, side: .right) == MenuBarSetup(left: grok, right: claude))
        // An ordinary pick changes one side only.
        #expect(MenuBarSetup(left: claude, right: grok).picking(codex, side: .left) == MenuBarSetup(left: codex, right: grok))
        #expect(MenuBarSetup(left: claude, right: grok).picking(highest, side: .right) == MenuBarSetup(left: claude, right: highest))
        // With one number, a pick is the left one and no right side appears.
        #expect(MenuBarSetup(left: claude).picking(grok, side: .left) == MenuBarSetup(left: grok))
        #expect(MenuBarSetup(left: claude).picking(grok, side: .right) == MenuBarSetup(left: claude))
        // Every pick from every start: the two sides always differ.
        for l in MenuBarChoice.allCases {
            for r in MenuBarChoice.allCases where r != l {
                for pick in MenuBarChoice.allCases {
                    for side in MenuBarSide.allCases {
                        let s = MenuBarSetup(left: l, right: r).picking(pick, side: side)
                        #expect(s.right != nil && s.left != s.right, "\(l)/\(r) picking \(pick) on \(side) gave \(s)")
                        #expect(s.choice(side) == pick)
                    }
                }
            }
        }
    }

    @Test func settingsGreysTheOtherSidesPick() {
        let setup = MenuBarSetup(left: claude, right: grok)
        let left = MenuBarSetup.options(side: .left, setup: setup, connected: all)
        #expect(left.map(\.title) == ["Highest of my tools", "Claude Code", "Codex", "Grok (on the right)"])
        #expect(left.map(\.enabled) == [true, true, true, false])
        let right = MenuBarSetup.options(side: .right, setup: setup, connected: [.claudeCode, .grok])
        #expect(right.map(\.title) == ["Highest of my tools", "Claude Code (on the left)", "Codex", "Grok"])
        #expect(right.map(\.enabled) == [true, false, false, true])
        #expect(right.map(\.choice) == MenuBarChoice.allCases)
        // One number: the list is the 0.3 list.
        #expect(MenuBarSetup.options(side: .left, setup: MenuBarSetup(left: claude), connected: [.claudeCode]) == MenuBarChoice.options(connected: [.claudeCode]))
    }

    @Test func switchingToTwoNumbersPicksADifferentRightSide() {
        #expect(MenuBarSetup(left: claude).showingTwo(connected: all) == MenuBarSetup(left: claude, right: codex))
        #expect(MenuBarSetup(left: highest).showingTwo(connected: all) == MenuBarSetup(left: highest, right: claude))
        // The first connected tool that isn't on the left.
        #expect(MenuBarSetup(left: claude).showingTwo(connected: [.claudeCode, .grok]) == MenuBarSetup(left: claude, right: grok))
        // Nothing else connected: "Highest of my tools", never the same tool twice.
        #expect(MenuBarSetup(left: claude).showingTwo(connected: [.claudeCode]) == MenuBarSetup(left: claude, right: highest))
        #expect(MenuBarSetup(left: highest).showingTwo(connected: []).right != highest)
        // Already two: nothing changes.
        #expect(MenuBarSetup(left: claude, right: grok).showingTwo(connected: all) == MenuBarSetup(left: claude, right: grok))
        for l in MenuBarChoice.allCases {
            for connected in [[], [Tool.codex], all] {
                let s = MenuBarSetup(left: l).showingTwo(connected: connected)
                #expect(s.right != nil && s.right != l && s.left == l)
            }
        }
    }

    @Test func switchingBackToOneNumberDropsTheRightSide() {
        let one = MenuBarSetup(left: claude, right: grok).showingOne()
        #expect(one == MenuBarSetup(left: claude, right: nil))
        #expect(!one.showsTwo)
        // Nothing is left behind to save: the right side's saved value is gone too.
        #expect(one.savedRight == nil)
        #expect(MenuBarSetup(left: claude, right: grok).savedRight == "grok")
        // And the menu bar is back to one number, the left pick's.
        let state = MenuBarState.make(setup: one, tools: [tool(.claudeCode, week: 28), tool(.grok, week: 61)], connected: all)
        #expect(state.right == nil)
        #expect(state.title == " 28%")
    }

    @Test func theSavedValuesBringBackTheSameSetup() {
        for l in MenuBarChoice.allCases {
            #expect(MenuBarSetup.stored(left: l.rawValue, right: nil) == MenuBarSetup(left: l))
            for r in MenuBarChoice.allCases where r != l {
                let setup = MenuBarSetup(left: l, right: r)
                #expect(MenuBarSetup.stored(left: setup.left.rawValue, right: setup.savedRight) == setup)
            }
        }
        // Nothing saved (a first launch, or an upgrade from 0.2): one number, Highest of my tools.
        #expect(MenuBarSetup.stored(left: nil, right: nil) == MenuBarSetup(left: highest))
        #expect(MenuBarSetup.stored(left: "codex", right: nil) == MenuBarSetup(left: codex))
        // A right side this version doesn't know, or the same as the left: still two numbers,
        // and never the same pick twice.
        let unknown = MenuBarSetup.stored(left: "grok", right: "a-tool-from-the-future")
        #expect(unknown.left == grok && unknown.right != nil && unknown.right != grok)
        let same = MenuBarSetup.stored(left: "grok", right: "grok")
        #expect(same.left == grok && same.right != nil && same.right != grok)
    }

    // MARK: What the menu bar shows

    @Test func twoNumbersShowTheLeftPickTheSquiggleAndTheRightPick() {
        let tools = [tool(.claudeCode, week: 28), tool(.codex, week: 45), tool(.grok, week: 61)]
        let state = MenuBarState.make(setup: MenuBarSetup(left: claude, right: grok), tools: tools, connected: all)
        #expect(state.left == "28%")
        #expect(state.right == "61%")
        #expect(state.text == "28% \u{2307} 61%")
        // Nothing beside the picture: both numbers are drawn in it.
        #expect(state.title == "")
        // The hover tag and VoiceOver say both, with the tools' names.
        #expect(state.tooltip == "Wiggleroom: Claude Code 28 percent, Grok 61 percent")
        // The other way round.
        let flipped = MenuBarState.make(setup: MenuBarSetup(left: grok, right: claude), tools: tools, connected: all)
        #expect(flipped.text == "61% \u{2307} 28%")
        // "Highest of my tools" on a side names the tool it found.
        let auto = MenuBarState.make(setup: MenuBarSetup(left: highest, right: claude), tools: tools, connected: all)
        #expect(auto.text == "61% \u{2307} 28%")
        #expect(auto.tooltip == "Wiggleroom: Grok 61 percent, Claude Code 28 percent")
        // Percentages round up, as everywhere else, and 100% is only shown when it is reached.
        let odd = MenuBarState.make(setup: MenuBarSetup(left: claude, right: grok), tools: [tool(.claudeCode, week: 28.2), tool(.grok, week: 99.1)], connected: all)
        #expect(odd.text == "29% \u{2307} 99%")
    }

    @Test func oneNumberIsExactlyWhatItWasBefore() {
        let tools = [tool(.claudeCode, week: 28), tool(.codex, week: 45), tool(.grok, week: 61)]
        for choice in MenuBarChoice.allCases {
            for (t, c) in [(tools, all), ([], all), ([], []), ([tools[0]], [Tool.claudeCode])] {
                let old = MenuBarState.make(choice: choice, tools: t, connected: c)
                let new = MenuBarState.make(setup: MenuBarSetup(left: choice), tools: t, connected: c)
                #expect(new.title == old.title && new.tooltip == old.tooltip && new.tool == old.tool && new.gaugeFraction == old.gaugeFraction,
                        "\(choice): \(new) is not \(old)")
                #expect(new.right == nil)
                #expect(new.left == old.title.trimmingCharacters(in: .whitespaces))
                #expect(new.text == new.left)
            }
        }
    }

    /// The same rule as one number (PRD section 4): a side never falls back to another tool.
    @Test func aSideWithoutNumbersShowsADashNeverAnotherTool() {
        let tools = [tool(.claudeCode, week: 28), tool(.codex, week: 45)]
        // Grok is connected but has no numbers yet.
        let waiting = MenuBarState.make(setup: MenuBarSetup(left: claude, right: grok), tools: tools, connected: all)
        #expect(waiting.text == "28% \u{2307} \u{2013}")
        #expect(waiting.tooltip == "Wiggleroom: Claude Code 28 percent, Grok has no numbers yet")
        // Grok isn't connected at all, on the left this time.
        let gone = MenuBarState.make(setup: MenuBarSetup(left: grok, right: codex), tools: tools, connected: [.claudeCode, .codex])
        #expect(gone.text == "\u{2013} \u{2307} 45%")
        #expect(gone.tooltip == "Wiggleroom: Grok isn't connected, Codex 45 percent")
        // Its week reset since the last reading: waiting, not 0% and not another tool.
        let reset = MenuBarState.make(setup: MenuBarSetup(left: claude, right: grok), tools: tools + [tool(.grok, week: 88, resetPassed: true)], connected: all)
        #expect(reset.right == "\u{2013}")
        #expect(reset.tooltip == "Wiggleroom: Claude Code 28 percent, Grok is waiting for new numbers")
        // Both sides empty: two dashes, and no percent anywhere.
        let none = MenuBarState.make(setup: MenuBarSetup(left: grok, right: highest), tools: [], connected: [.grok])
        #expect(none.text == "\u{2013} \u{2307} \u{2013}")
        #expect(!none.text.contains("%"))
        #expect(none.tooltip == "Wiggleroom: Grok has no numbers yet, no numbers yet")
        // Every pair of picks, with only Claude Code having numbers: any side that isn't Claude
        // Code or "Highest" shows the dash, never Claude Code's 28%.
        for l in MenuBarChoice.allCases {
            for r in MenuBarChoice.allCases where r != l {
                let s = MenuBarState.make(setup: MenuBarSetup(left: l, right: r), tools: [tool(.claudeCode, week: 28)], connected: all)
                for (pick, shown) in [(l, s.left), (r, s.right ?? "missing")] {
                    let wants = (pick == claude || pick == highest) ? "28%" : "\u{2013}"
                    #expect(shown == wants, "\(pick) shows \(shown) in \(l)/\(r)")
                }
            }
        }
    }

    @Test func theWidestValuesAreStillCompact() {
        let full = MenuBarState.make(setup: MenuBarSetup(left: claude, right: grok), tools: [tool(.claudeCode, week: 100), tool(.grok, week: 100)], connected: all)
        #expect(full.text == "100% \u{2307} 100%")
        // No tool names or letters in the bar, and only the two single spaces around the squiggle.
        #expect(full.text.filter { $0 == " " }.count == 2)
        #expect(full.text.allSatisfy { !$0.isLetter })
    }

    // MARK: VoiceOver

    @Test func eachPressAnnouncesTheNewPick() {
        let tools = [tool(.claudeCode, week: 28), tool(.codex, week: 45), tool(.grok, week: 61)]
        func say(_ setup: MenuBarSetup, _ side: MenuBarSide = .left, tools t: [ToolDisplay]? = nil, connected c: [Tool]? = nil) -> String {
            MenuBarAnnouncement.text(setup: setup, side: side, tools: t ?? tools, connected: c ?? all)
        }
        #expect(say(MenuBarSetup(left: grok)) == "Menu bar: Grok, 61 percent")
        #expect(say(MenuBarSetup(left: claude)) == "Menu bar: Claude Code, 28 percent")
        // "Highest of my tools" says which tool that is right now.
        #expect(say(MenuBarSetup(left: highest)) == "Menu bar: Highest of my tools, Grok, 61 percent")
        // A pick without numbers says so instead of a percent.
        #expect(say(MenuBarSetup(left: grok), tools: [tools[0]]) == "Menu bar: Grok, no numbers yet")
        #expect(say(MenuBarSetup(left: grok), tools: [tools[0]], connected: [.claudeCode]) == "Menu bar: Grok, not connected")
        #expect(say(MenuBarSetup(left: highest), tools: []) == "Menu bar: Highest of my tools, no numbers yet")
        // Two numbers: it says which side changed.
        #expect(say(MenuBarSetup(left: claude, right: grok), .left) == "Menu bar, left: Claude Code, 28 percent")
        #expect(say(MenuBarSetup(left: claude, right: grok), .right) == "Menu bar, right: Grok, 61 percent")
    }

    @Test func voiceOverSaysWhichSideAMarkIsOn() {
        // One number: the 0.3 labels.
        let one = MenuBarSetup(left: grok)
        #expect(MenuBarChoice.pickLabel(choice: grok, setup: one) == "Shown in the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: codex, setup: one) == "Show Codex in the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: highest, setup: one) == "Show the highest of my tools in the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: highest, setup: MenuBarSetup(left: highest)) == "Highest of my tools, shown in the menu bar")
        // Two numbers: left and right.
        let two = MenuBarSetup(left: claude, right: grok)
        #expect(MenuBarChoice.pickLabel(choice: claude, setup: two) == "Shown on the left of the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: grok, setup: two) == "Shown on the right of the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: codex, setup: two) == "Show Codex on the left of the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: highest, setup: two) == "Show the highest of my tools on the left of the menu bar")
        #expect(MenuBarChoice.pickLabel(choice: highest, setup: MenuBarSetup(left: claude, right: highest)) == "Highest of my tools, shown on the right of the menu bar")
        // The help tag says what Tab does, and Option-Tab once there is a right side.
        #expect(MenuBarChoice.tabHelp(two: false).contains("Tab"))
        #expect(!MenuBarChoice.tabHelp(two: false).contains("Option"))
        #expect(MenuBarChoice.tabHelp(two: true).contains("Option-Tab"))
        // From the review: the tag only promises Tab where Tab does something (two or more connected tools).
        #expect(MenuBarChoice.tabHelp(two: false, connected: [.claudeCode, .grok]) == MenuBarChoice.tabHelp(two: false))
        #expect(MenuBarChoice.tabHelp(two: true, connected: [.claudeCode, .grok]) == MenuBarChoice.tabHelp(two: true))
        #expect(MenuBarChoice.tabHelp(two: false, connected: [.claudeCode]) == nil)
        #expect(MenuBarChoice.tabHelp(two: true, connected: []) == nil)
    }

    // MARK: The rows hold still while the popover is open

    @Test func theRowsKeepTheOrderTheyHadWhenThePopoverOpened() {
        let tools = [tool(.claudeCode, week: 28), tool(.codex, week: 45), tool(.grok, week: 61)]
        // Opened on "Highest of my tools": Grok (61%), Codex, Claude Code.
        let opened = highest.popoverPlan(tools: tools, waiting: [], orderedBy: highest, right: nil)
        #expect(opened.tools.map(\.tool) == [.grok, .codex, .claudeCode])
        // Tab moves the pick to Claude Code, then Codex: the rows stay where they were.
        for pick in [claude, codex, grok, highest] {
            let plan = pick.popoverPlan(tools: tools, waiting: [], orderedBy: highest, right: nil)
            #expect(plan.tools.map(\.tool) == [.grok, .codex, .claudeCode], "picking \(pick) moved the rows to \(plan.tools.map(\.tool))")
        }
        // The next time it opens, the picked row is on top.
        #expect(claude.popoverPlan(tools: tools, waiting: [], orderedBy: claude, right: nil).tools.map(\.tool) == [.claudeCode, .grok, .codex])
        // With no order given (the renders and the tests), the pick is the order, as before.
        #expect(claude.popoverPlan(tools: tools, waiting: [], orderedBy: nil, right: nil) == claude.popoverPlan(tools: tools, waiting: []))
        // A waiting tool that was pinned at opening stays the top row while the pick moves away.
        let waiting = codex.popoverPlan(tools: [tools[0], tools[1]], waiting: [.grok], orderedBy: grok, right: nil)
        #expect(waiting.pinnedWaiting == .grok)
        #expect(waiting.tools.map(\.tool) == [.codex, .claudeCode])
        #expect(waiting.waiting == [])
        // And a waiting tool picked while the popover is open stays below, where it was.
        let later = grok.popoverPlan(tools: [tools[0], tools[1]], waiting: [.grok], orderedBy: highest, right: nil)
        #expect(later.pinnedWaiting == nil)
        #expect(later.waiting == [.grok])
    }

    /// From the review: new numbers arriving while the popover is open must not move the rows
    /// either. Only the order they had at opening counts.
    @Test func newNumbersDoNotMoveTheRowsWhileThePopoverIsOpen() {
        let opened = [tool(.claudeCode, week: 41), tool(.codex, week: 64), tool(.grok, week: 27)]
        let rows = highest.popoverPlan(tools: opened, waiting: [], orderedBy: highest, right: nil).tools.map(\.tool)
        #expect(rows == [.codex, .claudeCode, .grok])
        // Claude Code jumps to 70% (a reply came in, or Check Again was pressed): still the second row.
        let later = [tool(.claudeCode, week: 70), tool(.codex, week: 64), tool(.grok, week: 27)]
        #expect(highest.popoverPlan(tools: later, waiting: [], orderedBy: highest, right: nil, rows: rows).tools.map(\.tool) == [.codex, .claudeCode, .grok])
        // Without the held order (the next opening) it is first.
        #expect(highest.popoverPlan(tools: later, waiting: [], orderedBy: highest, right: nil, rows: []).tools.map(\.tool) == [.claudeCode, .codex, .grok])
        // Grok's week resets while open (it has no percent now): it stays the third row.
        let reset = [tool(.claudeCode, week: 41), tool(.codex, week: 64, resetPassed: true), tool(.grok, week: 27)]
        #expect(highest.popoverPlan(tools: reset, waiting: [], orderedBy: highest, right: nil, rows: rows).tools.map(\.tool) == [.codex, .claudeCode, .grok])
        // A tool that only got its first numbers while open comes after the rows that were there.
        let two = [tool(.codex, week: 64), tool(.grok, week: 27)]
        let heldTwo = highest.popoverPlan(tools: two, waiting: [.claudeCode], orderedBy: highest, right: nil).tools.map(\.tool)
        #expect(highest.popoverPlan(tools: later, waiting: [], orderedBy: highest, right: nil, rows: heldTwo).tools.map(\.tool) == [.codex, .grok, .claudeCode])
        // A tool that was disconnected meanwhile just leaves; the others keep their places.
        #expect(highest.popoverPlan(tools: [later[0], later[2]], waiting: [], orderedBy: highest, right: nil, rows: rows).tools.map(\.tool) == [.claudeCode, .grok])
    }

    @Test func theMarksShowWheneverASideIsPinned() {
        let one = [tool(.claudeCode, week: 28)]
        // One tool and nothing pinned: no marks, as before.
        #expect(!highest.popoverPlan(tools: one, waiting: [], orderedBy: nil, right: nil).showsPicker)
        // The right side pinned to a tool: the marks show, so it can be seen and undone.
        #expect(highest.popoverPlan(tools: one, waiting: [], orderedBy: nil, right: claude).showsPicker)
        #expect(claude.popoverPlan(tools: one, waiting: [], orderedBy: nil, right: highest).showsPicker)
    }

    // MARK: The links

    @Test func theTwoLinksAreFixedAndCarryNoTracking() throws {
        #expect(AppLinks.sponsors == "https://github.com/sponsors/garoknows")
        #expect(AppLinks.releases == "https://github.com/garoknows/wiggleroom/releases")
        for link in [AppLinks.sponsors, AppLinks.releases, AppLinks.help, AppLinks.privacy] {
            let parts = try #require(URLComponents(string: link))
            #expect(parts.scheme == "https")
            #expect(parts.host == "github.com")
            #expect(parts.query == nil && parts.fragment == nil, "\(link) carries something after the address")
            #expect(parts.user == nil && parts.port == nil)
            #expect(!link.contains("?") && !link.contains("&") && !link.contains("utm") && !link.contains("ref="))
        }
        #expect(AppLinks.updateCommand == "brew upgrade --cask wiggleroom")
        #expect(AppLinks.supportNote == "Wiggleroom is free and open source. If it's useful to you, you can sponsor its development.")
        #expect(AppLinks.supportCaption == "Free and open source. Sponsoring helps keep it going.")
        #expect(AppLinks.supportButton == "Support Wiggleroom…")
        #expect(AppLinks.help == "https://github.com/garoknows/wiggleroom")
        #expect(AppLinks.privacy == "https://github.com/garoknows/wiggleroom/blob/main/docs/PRIVACY.md")
        #expect(AppLinks.toolsFooter == "Wiggleroom reads only usage numbers that each tool saves on your Mac. Details")
        #expect(AppLinks.toolsFooterMarkdown == "Wiggleroom reads only usage numbers that each tool saves on your Mac. [Details](\(AppLinks.privacy))")
    }
}
