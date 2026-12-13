import Foundation
import Testing
@testable import WiggleroomCore

/// The UI spec for 0.3.1 (Dec 12, 2026): one click for every choice. The menu bar's choice is
/// a row of pills (one per tool, plus Auto), alerts are two pills, and every title is in Title Case.
@Suite struct PillsTests {
    let claude = Tool.claudeCode, codex = Tool.codex, grok = Tool.grok
    let now = date(2027, 1, 14, 14, 45, tz: vegas)
    var ctx: DisplayContext { DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour) }

    func display(week: Double, read: Date, reset: Date) -> UsageDisplay {
        UsageFormatter.display(UsageSnapshot(updatedAt: read, limits: [LimitWindow(id: "seven_day", usedPercent: week, resetsAt: reset, label: "This week", windowMinutes: 10080)]), context: ctx)
    }
    var fresh: UsageDisplay { display(week: 41, read: now.addingTimeInterval(-180), reset: now.addingTimeInterval(3 * 86400)) }
    /// Last read on Jan 2; the weekly limit reset on Jan 9; "now" is Jan 14.
    var stale: UsageDisplay { display(week: 64, read: date(2027, 1, 2, 20, 21, tz: vegas), reset: date(2027, 1, 9, 20, 21, tz: vegas)) }

    // MARK: The menu bar pills

    @Test func onePillIsOneNumberAndTwoAreTwoInListOrder() {
        var p = MenuBarPills.autoOnly
        #expect(p.auto && p.tools.isEmpty && p.isShown && p.setup == MenuBarSetup(left: .highest))
        // Turning a tool on turns Auto off.
        p = p.toggling(grok)
        #expect(!p.auto && p.isOn(grok) && !p.isOn(claude) && p.setup == MenuBarSetup(left: .tool(grok)))
        // A second pill: two numbers, left to right in list order, whichever was turned on first.
        p = p.toggling(claude)
        #expect(p.isOn(grok) && p.isOn(claude) && !p.isOn(codex))
        #expect(p.shown == [claude, grok])
        #expect(p.setup == MenuBarSetup(left: .tool(claude), right: .tool(grok)))
        // Turning one off: one number again.
        #expect(p.toggling(claude).setup == MenuBarSetup(left: .tool(grok)))
    }

    @Test func aThirdPillTurnsOffTheOneTurnedOnLongestAgo() {
        // Grok first, then Claude Code, then Codex: Grok is the oldest and goes.
        var p = MenuBarPills.autoOnly.toggling(grok).toggling(claude).toggling(codex)
        #expect(p.shown == [claude, codex] && !p.isOn(grok), "on: \(p.shown)")
        // Then Grok again: Claude Code is now the oldest.
        p = p.toggling(grok)
        #expect(p.shown == [codex, grok] && !p.isOn(claude), "on: \(p.shown)")
        #expect(p.setup == MenuBarSetup(left: .tool(codex), right: .tool(grok)))
        #expect(p.tools.count == 2)
    }

    @Test func turningOffTheLastPillSwitchesToAuto() {
        let p = MenuBarPills.autoOnly.toggling(codex).toggling(codex)
        #expect(p.auto && p.tools.isEmpty && p.isShown)
        #expect(p == .autoOnly)
    }

    @Test func autoAndTheToolPillsTurnEachOtherOff() {
        let two = MenuBarPills.autoOnly.toggling(claude).toggling(grok)
        let auto = two.togglingAuto(canHide: false)
        #expect(auto.auto && auto.tools.isEmpty && auto.setup == MenuBarSetup(left: .highest))
        #expect(!auto.toggling(codex).auto)
        // In the popover Auto can't be turned off by itself: there would be nothing left to click.
        #expect(MenuBarPills.autoOnly.togglingAuto(canHide: false) == .autoOnly)
        // In Settings, turning off the last pill of all hides the menu bar item.
        let hidden = MenuBarPills.autoOnly.togglingAuto(canHide: true)
        #expect(!hidden.isShown && !hidden.auto && hidden.tools.isEmpty && hidden == .hidden)
        // From hidden, any pill shows it again.
        #expect(hidden.toggling(grok).setup == MenuBarSetup(left: .tool(grok)) && hidden.toggling(grok).isShown)
        #expect(hidden.togglingAuto(canHide: true) == .autoOnly)
        // Never Auto and a tool together, however the value is made.
        let odd = MenuBarPills(tools: [claude], auto: true)
        #expect(!odd.auto && odd.isOn(claude))
        #expect(MenuBarPills(tools: [claude, codex, grok, claude], auto: false).tools.count == 2)
    }

    /// Tab moves the one-number pick: one pill on, whatever was on before.
    @Test func pickingIsOneNumber() {
        let two = MenuBarPills.autoOnly.toggling(claude).toggling(grok)
        #expect(two.picking(.tool(codex)).shown == [codex])
        #expect(two.picking(.highest) == .autoOnly)
        #expect(MenuBarPills.hidden.picking(.tool(grok)).shown == [grok])
    }

    /// A tool that is disconnected loses its pill. With none left, Auto.
    @Test func aDisconnectedToolLosesItsPill() {
        let two = MenuBarPills.autoOnly.toggling(claude).toggling(grok)
        #expect(two.removing(grok).shown == [claude])
        #expect(two.removing(grok).removing(claude) == .autoOnly)
        #expect(two.removing(codex) == two)
        #expect(MenuBarPills.hidden.removing(grok) == .hidden)
    }

    // MARK: Section 4: existing settings carry over

    @Test func existingSettingsCarryOver() {
        // A picked tool becomes its one pill.
        var p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .tool(codex)), order: [])
        #expect(p.shown == [codex] && !p.auto)
        // Two numbers become two pills.
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .tool(grok), right: .tool(claude)), order: [])
        #expect(p.shown == [claude, grok] && !p.auto)
        // "Highest of my tools" becomes Auto.
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .highest), order: [])
        #expect(p == .autoOnly)
        // Highest on one side and a tool on the other (possible in 0.3.0): the tool's pill.
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .highest, right: .tool(grok)), order: [])
        #expect(p.shown == [grok] && !p.auto)
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .tool(claude), right: .highest), order: [])
        #expect(p.shown == [claude] && !p.auto)
        // The menu bar item switched off stays off, and its old pick is not shown as a pill.
        p = MenuBarPills(shown: false, setup: MenuBarSetup(left: .tool(codex)), order: [])
        #expect(!p.isShown && p == .hidden)
        // The saved turn-on order decides which pill is the oldest; without it, the left one is.
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .tool(claude), right: .tool(grok)), order: [grok, claude])
        #expect(p.tools == [grok, claude] && p.toggling(codex).shown == [claude, codex])
        p = MenuBarPills(shown: true, setup: MenuBarSetup(left: .tool(claude), right: .tool(grok)), order: [])
        #expect(p.tools == [claude, grok] && p.toggling(codex).shown == [codex, grok])
        // What is saved comes back the same.
        for pills in [MenuBarPills.autoOnly, .hidden, MenuBarPills.autoOnly.toggling(grok), MenuBarPills.autoOnly.toggling(grok).toggling(claude)] {
            let back = MenuBarPills(shown: pills.isShown, setup: pills.setup, order: MenuBarPills.turnOnOrder(from: pills.savedOrder))
            #expect(back == pills, "\(pills) came back as \(back)")
        }
        #expect(MenuBarPills.turnOnOrder(from: nil).isEmpty && MenuBarPills.turnOnOrder(from: "zz-not-a-tool,grok") == [grok])
    }

    // MARK: The alert pills

    @Test func theAlertPillsCarryOverAndToggle() {
        // The 0.3.0 switches become the pills.
        #expect(!AlertSettings.default.isOn(75) && AlertSettings.default.isOn(90))
        let both = AlertSettings(enabled: true, thresholds: [75, 90])
        #expect(both.isOn(75) && both.isOn(90))
        // "Alerts off" becomes both pills off, whatever levels were ticked underneath.
        let off = AlertSettings(enabled: false, thresholds: [75, 90])
        #expect(!off.isOn(75) && !off.isOn(90))
        // Turning a pill on from "off" turns alerts on with that level only.
        let on = off.toggling(75)
        #expect(on.enabled && on.thresholds == [75] && on.isOn(75) && !on.isOn(90))
        // Both off means alerts are off.
        let none = AlertSettings.default.toggling(90)
        #expect(!none.enabled && !none.isOn(90) && !none.isOn(75))
        #expect(AlertSettings.default.toggling(75).thresholds == [75, 90] && AlertSettings.default.toggling(75).enabled)
        // No alert is planned with both pills off.
        let tools = [ToolSnapshot(tool: .claudeCode, usage: UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 96, resetsAt: now.addingTimeInterval(86400))]))]
        #expect(AlertPlanner.evaluate(tools: tools, settings: none, record: AlertRecord(), now: now).alerts.isEmpty)
        #expect(!AlertPlanner.evaluate(tools: tools, settings: .default, record: AlertRecord(), now: now).alerts.isEmpty)
    }

    /// From the review: the setup window still has one switch, "Alert me when I pass 90%". It
    /// must mean the 90% pill, so the switch and the pills can never disagree.
    @Test func theSetupWindowsAlertSwitchIsThe90Pill() {
        let off = AlertSettings.default.toggling(90)
        let on = off.setting(90, on: true)
        #expect(on.enabled && on.thresholds == [90] && on.isOn(90), "turning the switch on from 'alerts off' gave \(on)")
        #expect(AlertSettings.default.setting(90, on: false) == off)
        // Only the 75% pill on: the 90% switch reads off, and turning it on keeps 75%.
        let seventyFive = off.toggling(75)
        #expect(!seventyFive.isOn(90) && seventyFive.setting(90, on: true).thresholds == [75, 90])
        // No change when it already is what is asked for.
        #expect(AlertSettings.default.setting(90, on: true) == .default && off.setting(90, on: false) == off)
    }

    /// From the review: what VoiceOver hears after a pill is toggled names what the menu bar shows now.
    @Test func theAnnouncementAfterATogglesNamesEveryNumber() {
        let tools = [ToolDisplay(tool: claude, display: fresh), ToolDisplay(tool: grok, display: display(week: 61, read: now.addingTimeInterval(-60), reset: now.addingTimeInterval(86400)))]
        let all: [Tool] = [claude, codex, grok]
        let two = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .tool(claude), right: .tool(grok)), tools: tools, connected: all)
        #expect(two == "Menu bar: Claude Code 41 percent, Grok 61 percent", "VoiceOver hears: \(two)")
        let one = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .tool(grok)), tools: tools, connected: all)
        #expect(one == "Menu bar: Grok, 61 percent", "VoiceOver hears: \(one)")
        let auto = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .highest), tools: tools, connected: all)
        #expect(auto.hasPrefix("Menu bar: Highest of my tools") && auto.contains("61 percent"), "VoiceOver hears: \(auto)")
        // A side without numbers says so.
        let dash = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .tool(claude), right: .tool(codex)), tools: tools, connected: all)
        #expect(dash == "Menu bar: Claude Code 41 percent, Codex has no numbers yet", "VoiceOver hears: \(dash)")
    }

    /// From the review: every pill in the popover says "Menu Bar", so VoiceOver needs the tool's
    /// name in its label. And only a watcher that has stopped gets an orange line: one that is
    /// just starting doesn't.
    @Test func thePopoverPillsNameTheirToolAndOnlyAStoppedWatcherWarns() {
        for tool in Tool.allCases {
            #expect(UICaptions.pillLabel(tool) == "\(tool.displayName) in the menu bar")
        }
        let lines = WatcherSummary.lines(tools: [claude, codex, grok], status: [claude: .starting, codex: .problem(WatcherSummary.codexStopped), grok: .watching])
        #expect(lines.count == 3)
        #expect(lines.filter(\.stopped).map(\.text) == ["Not watching Codex: \(WatcherSummary.codexStopped)"], "stopped: \(lines.filter(\.stopped).map(\.text))")
    }

    // MARK: Title Case

    @Test func theTitleCaseRule() {
        for good in ["Menu Bar", "Open at Login", "Alert At", "Show How…", "Auto: Highest", "Claude Code", "Your Data", "Delete…", "75%", "As of 10:42 PM",
                     "Since Nov 12", "No New Numbers Since Nov 12", "Since the Reset", "Update Connection", "Releases", "Wiggleroom 0.3.1", "Not Connected", "Quit"] {
            #expect(UIText.isTitleCase(good), "\(good) should count as Title Case")
        }
        for bad in ["Menu bar", "Open at login", "Show how…", "Highest of my tools", "your Data", "Alert at level", "of Mice", "Not connected", "menu Bar", "Check again"] {
            #expect(!UIText.isTitleCase(bad), "\(bad) should not count as Title Case")
        }
        // Only these small words may be lowercase inside a title, and never as its first word.
        #expect(UIText.smallWords == ["and", "or", "of", "at", "to", "the", "a"])
        #expect(UIText.titleCased("no new numbers since yesterday") == "No New Numbers Since Yesterday")
        #expect(UIText.titleCased("since the reset") == "Since the Reset")
        #expect(UIText.titleCased("as of Mon 9:01 PM") == "As of Mon 9:01 PM")
    }

    /// Every title the app shows is in the list, and every one is in Title Case.
    @Test func everyTitleIsInTitleCase() {
        #expect(UIText.titles.count >= 30, "the list of titles has only \(UIText.titles.count) entries")
        for title in UIText.titles {
            #expect(UIText.isTitleCase(title), "not in Title Case: \(title)")
        }
        for must in ["Tools", "Menu Bar", "Alerts", "General", "About", "Show", "Alert At", "Open at Login", "Widget", "Your Data", "Show How…", "Reveal", "Delete…",
                     "Connect", "Disconnect", "Update Connection", "Check Again", "Auto", "Auto: Highest", "Settings…", "Quit", "Releases", "Sponsor", "Help", "75%", "90%"] {
            #expect(UIText.titles.contains(must), "the list of titles lacks \(must)")
        }
        for tool in Tool.allCases { #expect(UIText.titles.contains(tool.displayName)) }
    }

    // MARK: The short status in Settings > Tools

    @Test func theShortStatusOfEachToolRow() {
        // Current numbers: the checkmark and the time.
        var s = ToolStatusLine.short(tool: codex, status: "Connected", display: fresh)
        #expect(s.text == "As of 2:42 PM" && s.checkmark && !s.warning && s.detail == nil, "\(s)")
        #expect(s.compact == nil)
        // Read yesterday, limit not reset: still current, with a shorter version for narrow room.
        let yesterday = display(week: 41, read: now.addingTimeInterval(-26 * 3600), reset: now.addingTimeInterval(86400))
        s = ToolStatusLine.short(tool: codex, status: "Connected", display: yesterday)
        #expect(s.text == "As of Yesterday 12:45 PM" && s.compact == "As of Yesterday" && s.checkmark, "\(s)")
        // Stale: orange, "Since Jan 2", no checkmark (fix 3 holds).
        s = ToolStatusLine.short(tool: codex, status: "Connected", display: stale)
        #expect(s.text == "Since Jan 2" && !s.checkmark && s.warning, "\(s)")
        // Waiting for its first numbers: orange, and the full sentence as the detail.
        s = ToolStatusLine.short(tool: grok, status: GrokStatusText.waiting, display: nil)
        #expect(s.text == "No Numbers Yet" && !s.checkmark && s.warning && s.detail == GrokStatusText.waiting, "\(s)")
        s = ToolStatusLine.short(tool: claude, status: "Connected", display: nil)
        #expect(s.text == "No Numbers Yet" && s.warning && s.detail == "Connected. \(claude.waitingNote)")
        // Not connected, not found.
        s = ToolStatusLine.short(tool: grok, status: "Not connected", display: nil)
        #expect(s.text == "Not Connected" && !s.checkmark && !s.warning && s.detail == nil)
        s = ToolStatusLine.short(tool: codex, status: CodexStatusText.notFound, display: nil)
        #expect(s.text == "Not Found" && !s.warning && s.detail == CodexStatusText.notFound)
        // Problems: a short orange title, and the full sentence as the detail.
        s = ToolStatusLine.short(tool: codex, status: "Connected, but not watching. Click Check Again.", display: fresh)
        #expect(s.text == "Not Watching" && s.warning && !s.checkmark)
        s = ToolStatusLine.short(tool: codex, status: CodexStatusText.noPlanLimits, display: nil)
        #expect(s.text == "No Plan Limits" && s.warning && s.detail == CodexStatusText.noPlanLimits)
        s = ToolStatusLine.short(tool: grok, status: GrokStatusText.formatChanged, display: fresh)
        #expect(s.text == "Needs Update" && s.warning && s.detail == GrokStatusText.formatChanged)
        s = ToolStatusLine.short(tool: claude, status: "Connected, but to a copy of Wiggleroom in another place. Click Update Connection.", display: fresh, needsAttention: true)
        #expect(s.text == "App Moved" && s.warning && !s.checkmark)
        // A status this version has no short title for is never shown as fine.
        s = ToolStatusLine.short(tool: claude, status: "zz-invented-reason the settings file can't be read", display: nil, needsAttention: true)
        #expect(s.text == "Needs Attention" && s.warning && s.detail == "zz-invented-reason the settings file can't be read")
        // Every short status is a title.
        for status in ["Connected", "Not connected", CodexStatusText.notFound, CodexStatusText.waiting, CodexStatusText.noPlanLimits, CodexStatusText.formatChanged,
                       GrokStatusText.notFound, GrokStatusText.noPlanLimits, "Connected, but not watching. Click Check Again."] {
            for d in [fresh, stale, nil] {
                let t = ToolStatusLine.short(tool: codex, status: status, display: d).text
                #expect(UIText.isTitleCase(t) && t.count <= 16, "\(status): \(t)")
            }
        }
    }

    // MARK: The popover's second line

    @Test func thePopoverRowsSecondLine() {
        // Current numbers: the limit and its reset, with a shorter version for narrow room.
        var s = ToolDisplay.popoverStatus(tool: codex, display: fresh)
        #expect(!s.warning && s.texts.first == "This week · resets Sun 2:45 PM", "\(s.texts)")
        #expect(s.texts.count >= 2 && s.texts.last == "resets Sun 2:45 PM")
        // Stale: the spec's words, in orange, and no reset time.
        s = ToolDisplay.popoverStatus(tool: codex, display: stale)
        #expect(s.warning && s.texts.first == "No New Numbers Since Jan 2", "\(s.texts)")
        #expect(s.texts.allSatisfy { !$0.contains("Jan 9") && !$0.contains("8:21") })
        #expect(s.texts.last == "Since Jan 2")
        // Waiting for its first numbers.
        s = ToolDisplay.popoverStatus(tool: grok, display: nil)
        #expect(s.warning && s.texts == ["No Numbers Yet"])
        for text in ToolDisplay.popoverStatus(tool: codex, display: stale).texts + ToolDisplay.popoverStatus(tool: grok, display: nil).texts {
            #expect(UIText.isTitleCase(text), "not in Title Case: \(text)")
        }
    }
}
