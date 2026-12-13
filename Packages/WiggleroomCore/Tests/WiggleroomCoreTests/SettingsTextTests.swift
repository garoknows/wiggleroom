import Foundation
import Testing
@testable import WiggleroomCore

/// The words of Settings' rows (0.3.0, the grouped Form): each tool's status line, and the
/// caption under a menu bar dropdown whose pick isn't connected.
@Suite struct SettingsTextTests {
    @Test func aShortStatusSharesItsLineWithTheTime() {
        #expect(ToolStatusLine.lines(status: "Connected", asOf: "As of 12:31 PM") == ["Connected · As of 12:31 PM"])
        #expect(ToolStatusLine.lines(status: "Not connected", asOf: "As of yesterday, 9:01 PM") == ["Not connected · As of yesterday, 9:01 PM"])
        // No numbers: the status alone, and never a dangling dot.
        #expect(ToolStatusLine.lines(status: "Connected", asOf: nil) == ["Connected"])
        #expect(ToolStatusLine.lines(status: "Not connected", asOf: nil) == ["Not connected"])
    }

    @Test func aStatusThatIsASentenceKeepsItsLine() {
        let words = "Connected, but not watching. Click Check Again."
        #expect(ToolStatusLine.lines(status: words, asOf: "As of 2:43 PM") == [words, "As of 2:43 PM"])
        for status in [CodexStatusText.notFound, CodexStatusText.waiting, CodexStatusText.noPlanLimits, CodexStatusText.formatChanged,
                       GrokStatusText.notFound, GrokStatusText.waiting, GrokStatusText.noPlanLimits, GrokStatusText.formatChanged] {
            #expect(ToolStatusLine.lines(status: status, asOf: nil) == [status])
            #expect(ToolStatusLine.lines(status: status, asOf: "As of 2:43 PM") == [status, "As of 2:43 PM"])
        }
    }

    @Test func notesFollowTheStatusLineAndEmptyOnesAreLeftOut() {
        #expect(ToolStatusLine.lines(status: "Connected", asOf: "As of 2:41 PM", notes: ["One.", "", "Two."])
                == ["Connected · As of 2:41 PM", "One.", "Two."])
        #expect(ToolStatusLine.lines(status: "Not connected", asOf: nil, notes: []) == ["Not connected"])
    }

    @Test func claudeCodesStatusSaysWhatTheSettingsFileSays() {
        let helper = "/Applications/Wiggleroom.app/Contents/MacOS/wiggleroom-statusline"
        let plain = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: helper, previous: nil))
        let own = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: helper, previous: "bash ~/.claude/zzline.sh"))
        var r = ToolStatusLine.claudeCode(plain, elsewhere: false)
        #expect(r.status == "Connected" && r.note == nil)
        r = ToolStatusLine.claudeCode(own, elsewhere: false)
        #expect(r.status == "Connected" && r.note == "Your own status line still runs after Wiggleroom.")
        // Moved app: the row must name the button that fixes it, and never read plain "Connected".
        r = ToolStatusLine.claudeCode(own, elsewhere: true)
        #expect(r.status == "Connected, but to a copy of Wiggleroom in another place. Click Update Connection." && r.note == nil)
        r = ToolStatusLine.claudeCode(.notConnected(hasOtherStatusLine: false), elsewhere: false)
        #expect(r.status == "Not connected" && r.note == nil)
        r = ToolStatusLine.claudeCode(.notConnected(hasOtherStatusLine: true), elsewhere: false)
        #expect(r.status == "Not connected" && r.note == "You have your own status line; Wiggleroom will keep it working.")
        r = ToolStatusLine.claudeCode(.noSettingsFile, elsewhere: false)
        #expect(r.status == "Not connected" && r.note == "Claude Code has no settings file yet; Wiggleroom will create one.")
        let refusal = ClaudeSettingsEditor.Refusal.unreadableFile("zz-invented-reason")
        r = ToolStatusLine.claudeCode(.unreadable(refusal), elsewhere: false)
        #expect(r.status == refusal.message && !r.status.isEmpty && r.note == nil)
    }

    /// The green checkmark goes in front of plain "Connected" and nothing else: not a tool
    /// that is waiting, not watched, missing, or connected to a moved copy. (Changed in 0.3.1:
    /// the rule is now `ToolStatusLine.row`, which also needs current numbers; see StaleNumbersTests.)
    @Test func onlyPlainConnectedGetsTheCheckmark() {
        let now = date(2027, 1, 14, 14, 45, tz: vegas)
        let numbers = UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-120), limits: [
            LimitWindow(id: "seven_day", usedPercent: 41, resetsAt: now.addingTimeInterval(86400))]), context: DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour))
        #expect(ToolStatusLine.row(tool: .codex, status: "Connected", display: numbers).checkmark)
        for status in ["Not connected", "Connected, but not watching. Click Check Again.", "Connected, but to a copy of Wiggleroom in another place. Click Update Connection.",
                       CodexStatusText.notFound, CodexStatusText.waiting, CodexStatusText.noPlanLimits, CodexStatusText.formatChanged,
                       GrokStatusText.notFound, GrokStatusText.waiting, GrokStatusText.noPlanLimits, GrokStatusText.formatChanged, "", "connected"] {
            #expect(!ToolStatusLine.row(tool: .codex, status: status, display: numbers).checkmark, "\(status) gets a checkmark")
        }
    }

    @Test func aPickThatIsNotConnectedGetsOneCaption() {
        let one = MenuBarSetup(left: .tool(.grok))
        #expect(one.notConnectedCaption(side: .left, connected: [.claudeCode, .codex]) == "Grok isn't connected")
        #expect(one.notConnectedCaption(side: .left, connected: [.grok]) == nil)
        // One number has no right side to speak of.
        #expect(one.notConnectedCaption(side: .right, connected: []) == nil)
        // "Highest of my tools" is never "not connected", even with nothing connected.
        #expect(MenuBarSetup(left: .highest).notConnectedCaption(side: .left, connected: []) == nil)
        // Two numbers: each side speaks for its own pick only.
        let two = MenuBarSetup(left: .tool(.claudeCode), right: .tool(.codex))
        #expect(two.notConnectedCaption(side: .left, connected: [.claudeCode]) == nil)
        #expect(two.notConnectedCaption(side: .right, connected: [.claudeCode]) == "Codex isn't connected")
        #expect(two.notConnectedCaption(side: .left, connected: []) == "Claude Code isn't connected")
    }
}
