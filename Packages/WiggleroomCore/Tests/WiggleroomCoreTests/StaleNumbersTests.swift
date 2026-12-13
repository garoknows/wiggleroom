import Foundation
import Testing
@testable import WiggleroomCore

/// 0.3.1, from the real-Mac check of the signed 0.3.0 (Dec 12, 2026).
///
/// What was seen: Codex had no new numbers for a month, and its weekly limit had reset three
/// weeks earlier. The popover row still read "This week · Reset <that old date and time>" with
/// "Waiting", Settings showed a green checkmark and "Connected" for it, and Tab stopped on it.
///
/// The rules tested here:
/// - A reset time that has passed is never shown. The row says since when there are no new numbers.
/// - A tool "has current numbers" when the menu bar would show a percent for it.
/// - Settings' status line follows the same state, in the same words as the popover.
/// - Tab and Option-Tab skip tools without current numbers. A click can still pick them.
@Suite struct StaleNumbersTests {
    /// Last read on a Thursday evening; the weekly limit reset a week later; "now" is a month on.
    let read = date(2026, 11, 12, 20, 21, tz: vegas)
    var reset: Date { read.addingTimeInterval(7 * 86400) }
    let now = date(2026, 12, 12, 19, 30, tz: vegas)

    func ctx(_ now: Date, _ clock: ClockStyle = .twelveHour) -> DisplayContext {
        DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: clock)
    }

    /// A tool with one weekly limit, read at `read` and resetting at `reset`, seen at `now`.
    func tool(_ t: Tool, week: Double = 64, read: Date, reset: Date, now: Date) -> ToolDisplay {
        let usage = UsageSnapshot(updatedAt: read, limits: [LimitWindow(id: "seven_day", usedPercent: week, resetsAt: reset, label: "This week", windowMinutes: 10080)])
        return ToolDisplay(tool: t, display: UsageFormatter.display(usage, context: ctx(now)))
    }

    var stale: ToolDisplay { tool(.codex, read: read, reset: reset, now: now) }
    func fresh(_ t: Tool, week: Double) -> ToolDisplay { tool(t, week: week, read: now.addingTimeInterval(-300), reset: now.addingTimeInterval(3 * 86400), now: now) }

    let all: [Tool] = [.claudeCode, .codex, .grok]
    let highest = MenuBarChoice.highest
    let claude = MenuBarChoice.tool(.claudeCode)
    let codex = MenuBarChoice.tool(.codex)
    let grok = MenuBarChoice.tool(.grok)

    // MARK: 2. Never a reset time that has passed

    @Test func aResetThatHasPassedIsNeverShown() throws {
        let row = try #require(stale.display.primary)
        #expect(row.resetText == "No new numbers since Nov 12")
        #expect(row.resetTextShort == "No new numbers since Nov 12")
        // The popover's compact row, under the tool's name.
        #expect(row.compactResetText == "This week · No new numbers since Nov 12")
        // No percent is guessed, as before.
        #expect(row.percent == nil && row.percentText == "Waiting" && row.usedPercent == 0)
        // Nothing the row shows holds the old reset's day or time.
        for text in [row.resetText, row.resetTextShort, row.compactResetText, row.percentText, row.title] {
            #expect(!text.contains("Nov 19") && !text.contains("8:21") && !text.contains("Reset "), "the row still shows the reset that passed: \(text)")
        }
    }

    /// "Since" names the last reading: a time today, then "yesterday", a weekday, a date.
    static let sinceCases: [(Double, String)] = [
        (7_200, "No new numbers since 10:00 AM"),      // read two hours ago, this morning
        (93_600, "No new numbers since yesterday"),    // 26 hours ago
        (262_800, "No new numbers since Mon"),         // three days and an hour ago
        (777_600, "No new numbers since Jan 5"),       // nine days ago
    ]

    @Test(arguments: sinceCases)
    func sinceNamesTheLastReading(ago: Double, expected: String) throws {
        let now = date(2027, 1, 14, 12, 0, tz: vegas)   // a Thursday, noon
        let read = now.addingTimeInterval(-ago)
        let d = tool(.codex, read: read, reset: read.addingTimeInterval(3600), now: now)
        let row = try #require(d.display.primary)
        #expect(row.resetText == expected && row.resetTextShort == expected)
    }

    @Test func sinceUsesThe24HourClockToo() {
        let now = date(2027, 1, 14, 12, 0, tz: vegas)
        let read = now.addingTimeInterval(-2 * 3600)
        let usage = UsageSnapshot(updatedAt: read, limits: [LimitWindow(id: "five_hour", usedPercent: 40, resetsAt: read.addingTimeInterval(3600))])
        #expect(UsageFormatter.display(usage, context: ctx(now, .twentyFourHour)).rows[0].resetText == "No new numbers since 10:00")
    }

    /// From the review: Claude Code drops a limit once it has reset, and Wiggleroom keeps that
    /// limit's last numbers while newer replies keep arriving for the other limit. The saved
    /// time is then the newest reply's, not the kept limit's reading, so the row must not say
    /// "since" with that time: it would be false, and it would move with every reply.
    @Test func aLimitKeptAfterItsResetNeverNamesALaterReply() throws {
        let morning = date(2027, 1, 14, 9, 10, tz: vegas), reset = date(2027, 1, 14, 13, 0, tz: vegas), reply = date(2027, 1, 14, 15, 5, tz: vegas)
        let week = date(2027, 1, 18, 1, 0, tz: vegas)
        let existing = UsageSnapshot(updatedAt: morning, limits: [
            LimitWindow(id: "five_hour", usedPercent: 80, resetsAt: reset), LimitWindow(id: "seven_day", usedPercent: 31, resetsAt: week)])
        let incoming = UsageSnapshot(updatedAt: reply, limits: [LimitWindow(id: "seven_day", usedPercent: 33, resetsAt: week)])
        let merged = SnapshotPolicy.merge(existing: existing, incoming: incoming, now: reply)
        #expect(merged.limits.count == 2 && merged.updatedAt == reply, "the kept limit is the case this test needs")
        let shown = UsageFormatter.display(merged, context: ctx(reply.addingTimeInterval(60)))
        let row = try #require(shown.row("five_hour"))
        #expect(row.percent == nil)
        #expect(row.resetText == "No new numbers since the reset" && row.resetTextShort == row.resetText, "the row says: \(row.resetText)")
        for text in [row.resetText, row.resetTextShort, row.compactResetText] {
            #expect(!text.contains("3:05") && !text.contains("1:00") && !text.contains("9:10"), "the row names a time it can't know or mustn't show: \(text)")
        }
        // The same when the kept limit is the weekly one: the tool's note says the same words.
        let weekly = UsageSnapshot(updatedAt: reply, limits: [LimitWindow(id: "seven_day", usedPercent: 31, resetsAt: reset)])
        let tool = ToolDisplay(tool: .claudeCode, display: UsageFormatter.display(weekly, context: ctx(reply.addingTimeInterval(60))))
        #expect(!tool.hasCurrentNumbers && tool.staleNote == "No new numbers since the reset")
        #expect(ToolStatusLine.row(tool: .claudeCode, status: "Connected", display: tool.display).lines == ["No new numbers since the reset"])
    }

    /// From the review: a reading from another year names the year.
    @Test func aReadingFromAnotherYearNamesTheYear() throws {
        let old = date(2025, 11, 12, 20, 21, tz: vegas)
        let row = try #require(tool(.codex, read: old, reset: old.addingTimeInterval(7 * 86400), now: now).display.primary)
        #expect(row.resetText == "No new numbers since Nov 12, 2025")
        // The same year: no year, as before.
        #expect(stale.display.primary?.resetText == "No new numbers since Nov 12")
    }

    /// A reset still ahead reads as before.
    @Test func aResetStillAheadIsShownAsBefore() throws {
        let row = try #require(fresh(.grok, week: 27).display.primary)
        #expect(row.resetText.hasPrefix("Resets ") && row.percent == 27)
        #expect(row.compactResetText.hasPrefix("This week · resets "))
    }

    // MARK: Which tools have current numbers

    @Test func aToolHasCurrentNumbersWhenTheMenuBarWouldShowItsPercent() {
        #expect(fresh(.claudeCode, week: 28).hasCurrentNumbers)
        #expect(fresh(.claudeCode, week: 28).staleNote == nil)
        #expect(!stale.hasCurrentNumbers)
        #expect(stale.staleNote == "No new numbers since Nov 12")
        // No limits at all: nothing to show.
        let empty = ToolDisplay(tool: .grok, display: UsageFormatter.display(UsageSnapshot(updatedAt: now, limits: []), context: ctx(now)))
        #expect(!empty.hasCurrentNumbers && empty.staleNote == nil)
        // Old numbers whose limit has NOT reset are still current: the percent is still true.
        let old = tool(.codex, read: now.addingTimeInterval(-2 * 86400), reset: now.addingTimeInterval(86400), now: now)
        #expect(old.hasCurrentNumbers && old.display.freshness == .veryStale)
        // The same answer as the menu bar: a percent there, or a dash.
        for t in [fresh(.claudeCode, week: 28), stale, empty, old] {
            let bar = MenuBarState.make(choice: .tool(t.tool), tools: [t], connected: all)
            #expect(t.hasCurrentNumbers == (bar.tool != nil), "\(t.tool) has current numbers: \(t.hasCurrentNumbers), the menu bar shows \(bar.title)")
        }
        // A plan with two limits where only the 5-hour one has reset still has its weekly number.
        let usage = UsageSnapshot(updatedAt: now.addingTimeInterval(-6 * 3600), limits: [
            LimitWindow(id: "five_hour", usedPercent: 80, resetsAt: now.addingTimeInterval(-3600)),
            LimitWindow(id: "seven_day", usedPercent: 31, resetsAt: now.addingTimeInterval(2 * 86400)),
        ])
        #expect(ToolDisplay(tool: .claudeCode, display: UsageFormatter.display(usage, context: ctx(now))).hasCurrentNumbers)
    }

    // MARK: 3. Settings' status line shows the same state as the popover

    @Test func settingsStatusFollowsThePopover() throws {
        // Current numbers: the checkmark and the time, as in 0.3.0.
        let good = fresh(.codex, week: 64)
        var r = ToolStatusLine.row(tool: .codex, status: "Connected", display: good.display)
        #expect(r.lines == ["Connected · \(good.display.asOfText)"] && r.checkmark && !r.warning)

        // Stale: no checkmark, orange, and the popover row's own words. No "As of" line under it.
        r = ToolStatusLine.row(tool: .codex, status: "Connected", display: stale.display)
        #expect(r.lines == ["No new numbers since Nov 12"], "Settings says \(r.lines)")
        #expect(!r.checkmark && r.warning)
        #expect(r.lines.first == stale.display.primary?.resetText, "Settings and the popover use different words")

        // Waiting for the first numbers: no checkmark, orange, the popover's note.
        for t in Tool.allCases {
            r = ToolStatusLine.row(tool: t, status: "Connected", display: nil)
            #expect(r.lines == ["Connected. \(t.waitingNote)"], "\(t): \(r.lines)")
            #expect(!r.checkmark && r.warning, "\(t) waiting: checkmark \(r.checkmark), warning \(r.warning)")
        }
        // Codex's and Grok's own "waiting" status texts are the same words, and get the same treatment.
        #expect(CodexStatusText.waiting == "Connected. \(Tool.codex.waitingNote)" && GrokStatusText.waiting == "Connected. \(Tool.grok.waitingNote)")
        r = ToolStatusLine.row(tool: .codex, status: CodexStatusText.waiting, display: nil)
        #expect(r.lines == [CodexStatusText.waiting] && !r.checkmark && r.warning)
        r = ToolStatusLine.row(tool: .grok, status: GrokStatusText.waiting, display: nil)
        #expect(r.lines == [GrokStatusText.waiting] && !r.checkmark && r.warning)

        // Not connected: plain, no checkmark, not orange.
        r = ToolStatusLine.row(tool: .grok, status: "Not connected", display: nil)
        #expect(r.lines == ["Not connected"] && !r.checkmark && !r.warning)
        // A status that is a sentence keeps its line, with the time under it, as before.
        r = ToolStatusLine.row(tool: .codex, status: "Connected, but not watching. Click Check Again.", display: good.display)
        #expect(r.lines == ["Connected, but not watching. Click Check Again.", good.display.asOfText] && !r.checkmark && !r.warning)
        // Claude Code's settings file can't be read, or the app was moved: orange, as before.
        r = ToolStatusLine.row(tool: .claudeCode, status: "Connected, but to a copy of Wiggleroom in another place. Click Update Connection.", display: good.display, needsAttention: true)
        #expect(!r.checkmark && r.warning)
        // Notes follow the status line.
        r = ToolStatusLine.row(tool: .claudeCode, status: "Connected", display: good.display, notes: ["Your own status line still runs after Wiggleroom.", ""])
        #expect(r.lines == ["Connected · \(good.display.asOfText)", "Your own status line still runs after Wiggleroom."] && r.checkmark)
        r = ToolStatusLine.row(tool: .claudeCode, status: "Connected", display: stale.display, notes: ["A note."])
        #expect(r.lines == ["No new numbers since Nov 12", "A note."] && !r.checkmark && r.warning)
    }

    /// The checkmark is there exactly when the tool is plainly connected and the menu bar would
    /// show its percent.
    @Test func theCheckmarkNeedsCurrentNumbers() {
        // (Which of these has current numbers is written out here, not asked of the code under test.)
        let displays: [(UsageDisplay?, Bool)] = [(fresh(.codex, week: 5).display, true), (stale.display, false), (nil, false)]
        for status in ["Connected", "Not connected", CodexStatusText.waiting, CodexStatusText.formatChanged, "Connected, but not watching. Click Check Again."] {
            for (d, current) in displays {
                let r = ToolStatusLine.row(tool: .codex, status: status, display: d)
                #expect(r.checkmark == (status == "Connected" && current), "\(status), current \(current): checkmark \(r.checkmark)")
                #expect(!(r.checkmark && r.warning))
            }
        }
    }

    // MARK: 4. Tab skips tools without current numbers

    func presses(_ times: Int, from start: MenuBarSetup, side: MenuBarSide = .left, forward: Bool = true, offersHighest: Bool = true,
                 connected: [Tool], tools: [ToolDisplay]) -> [MenuBarChoice?] {
        var setup = start
        var seen: [MenuBarChoice?] = []
        for _ in 0..<times {
            guard let next = MenuBarCycle.step(setup, side: side, forward: forward, offersHighest: offersHighest, connected: connected, tools: tools) else { seen.append(nil); continue }
            setup = next
            seen.append(setup.choice(side))
        }
        return seen
    }

    @Test func tabSkipsAStaleTool() {
        let tools = [fresh(.claudeCode, week: 28), stale, fresh(.grok, week: 61)]
        #expect(MenuBarCycle.choices(offersHighest: true, connected: all, tools: tools) == [highest, claude, grok])
        #expect(presses(6, from: MenuBarSetup(left: highest), connected: all, tools: tools) == [claude, grok, highest, claude, grok, highest])
        #expect(presses(6, from: MenuBarSetup(left: highest), forward: false, connected: all, tools: tools) == [grok, claude, highest, grok, claude, highest])
        // With every tool current, Codex is a stop again.
        let current = [fresh(.claudeCode, week: 28), fresh(.codex, week: 64), fresh(.grok, week: 61)]
        #expect(presses(4, from: MenuBarSetup(left: highest), connected: all, tools: current) == [claude, codex, grok, highest])
    }

    @Test func tabSkipsAToolThatIsWaitingForItsFirstNumbers() {
        // Grok is connected but has no numbers at all.
        let tools = [fresh(.claudeCode, week: 28), fresh(.codex, week: 64)]
        #expect(MenuBarCycle.choices(offersHighest: true, connected: all, tools: tools) == [highest, claude, codex])
        #expect(presses(4, from: MenuBarSetup(left: highest), connected: all, tools: tools) == [claude, codex, highest, claude])
        // Not connected is skipped as before, with numbers left over or not.
        #expect(MenuBarCycle.choices(offersHighest: true, connected: [.claudeCode, .codex], tools: tools + [fresh(.grok, week: 9)]) == [highest, claude, codex])
    }

    @Test func optionTabSkipsThemTooAndNeverLandsOnTheOtherSide() {
        let tools = [fresh(.claudeCode, week: 28), stale, fresh(.grok, week: 61)]
        // Left is Claude Code: the right side can go to Grok and to "Highest of my tools" only.
        #expect(presses(4, from: MenuBarSetup(left: claude, right: grok), side: .right, connected: all, tools: tools) == [highest, grok, highest, grok])
        #expect(presses(3, from: MenuBarSetup(left: claude, right: grok), side: .left, connected: all, tools: tools) == [highest, claude, highest])
    }

    /// A pick that sits on a stale tool (made with a click) moves on with the next press, and
    /// never comes back to it.
    @Test func tabMovesOnFromAStalePickAndAClickCanStillPickIt() {
        let tools = [fresh(.claudeCode, week: 28), stale, fresh(.grok, week: 61)]
        // The click's path is `picking`, which takes any choice.
        let clicked = MenuBarSetup(left: highest).picking(codex, side: .left)
        #expect(clicked.left == codex)
        #expect(MenuBarState.make(setup: clicked, tools: tools, connected: all).left == MenuBarState.sideDash)
        #expect(presses(4, from: clicked, connected: all, tools: tools) == [grok, highest, claude, grok])
        #expect(presses(4, from: clicked, forward: false, connected: all, tools: tools) == [claude, highest, grok, claude])
    }

    @Test func tabDoesNothingWhenThereIsNowhereWithNumbersToGo() {
        // Every tool stale or waiting: nothing would show a number.
        #expect(MenuBarCycle.choices(offersHighest: true, connected: all, tools: [stale]).isEmpty)
        #expect(MenuBarCycle.step(MenuBarSetup(left: highest), side: .left, forward: true, offersHighest: true, connected: all, tools: [stale]) == nil)
        #expect(MenuBarCycle.step(MenuBarSetup(left: codex), side: .left, forward: true, offersHighest: true, connected: all, tools: [stale]) == nil)
        // One tool with numbers and no "Highest of my tools" control: already on it.
        let one = [fresh(.claudeCode, week: 28), stale]
        #expect(MenuBarCycle.step(MenuBarSetup(left: claude), side: .left, forward: true, offersHighest: false, connected: [.claudeCode, .codex], tools: one) == nil)
        // One connected tool: nothing, as in 0.3.0.
        #expect(MenuBarCycle.step(MenuBarSetup(left: claude), side: .left, forward: true, offersHighest: true, connected: [.claudeCode], tools: [fresh(.claudeCode, week: 28)]) == nil)
    }

    /// From the review: Settings' note about the keys says what Tab does now. It no longer
    /// promises a switch "with two or more tools connected", which isn't always true.
    @Test func settingsNoteAboutTheKeysIsTrue() {
        for two in [false, true] {
            let note = MenuBarChoice.keysNote(two: two)
            #expect(note.contains("tools that have numbers"), "the note doesn't say which tools Tab stops on: \(note)")
            #expect(!note.contains("two or more tools connected"))
            #expect(note.contains("Tab") && note.contains("arrow keys") && note.contains("Option-Tab") == two)
        }
    }

    /// The help tag promises Tab only where a press would change something.
    @Test func theTabHelpShowsOnlyWhereTabDoesSomething() {
        let tools = [fresh(.claudeCode, week: 28), stale, fresh(.grok, week: 61)]
        #expect(MenuBarChoice.tabHelp(setup: MenuBarSetup(left: highest), offersHighest: true, connected: all, tools: tools) == MenuBarChoice.tabHelp(two: false))
        #expect(MenuBarChoice.tabHelp(setup: MenuBarSetup(left: claude, right: grok), offersHighest: true, connected: all, tools: tools) == MenuBarChoice.tabHelp(two: true))
        // Two connected tools, but only one has numbers and it is already the pick.
        #expect(MenuBarChoice.tabHelp(setup: MenuBarSetup(left: claude), offersHighest: false, connected: [.claudeCode, .codex], tools: [fresh(.claudeCode, week: 28), stale]) == nil)
        #expect(MenuBarChoice.tabHelp(setup: MenuBarSetup(left: highest), offersHighest: true, connected: all, tools: [stale]) == nil)
    }
}
