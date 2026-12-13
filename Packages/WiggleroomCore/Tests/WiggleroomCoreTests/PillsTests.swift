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
        let auto = two.togglingAuto()
        #expect(auto.auto && auto.tools.isEmpty && auto.setup == MenuBarSetup(left: .highest))
        #expect(!auto.toggling(codex).auto)
        // Auto can't be turned off by itself, in the popover or in Settings (1.0.0): the old
        // "every pill off hides the item" rule is gone. Hiding is what Off is for.
        #expect(MenuBarPills.autoOnly.togglingAuto() == .autoOnly, "a click on Auto while it is on gave \(MenuBarPills.autoOnly.togglingAuto())")
        // Never Auto and a tool together, however the value is made.
        let odd = MenuBarPills(tools: [claude], auto: true)
        #expect(!odd.auto && odd.isOn(claude))
        #expect(MenuBarPills(tools: [claude, codex, grok, claude], auto: false).tools.count == 2)
    }

    /// 1.0.0: Off is a pill of its own. It hides the menu bar item, for people who only use
    /// the widget. Any other pill shows it again.
    @Test func offHidesTheMenuBarItem() {
        for shown in [MenuBarPills.autoOnly, MenuBarPills.autoOnly.toggling(grok), MenuBarPills.autoOnly.toggling(grok).toggling(claude)] {
            #expect(!shown.isOff && shown.isShown)
            let off = shown.togglingOff()
            #expect(off.isOff && !off.isShown && !off.auto && off.tools.isEmpty && off == .hidden, "Off from \(shown) gave \(off)")
        }
        let off = MenuBarPills.hidden
        #expect(off.isOff)
        // From Off, a tool pill or Auto shows the item with that choice.
        #expect(off.toggling(grok).setup == MenuBarSetup(left: .tool(grok)) && !off.toggling(grok).isOff)
        #expect(off.togglingAuto() == .autoOnly)
        // A click on Off while it is on goes back to Auto: one pill is always on.
        #expect(off.togglingOff() == .autoOnly)
        // Exactly one of: Off, Auto, or one or two tools.
        for p in [MenuBarPills.hidden, .autoOnly, MenuBarPills.autoOnly.toggling(codex), MenuBarPills.autoOnly.toggling(codex).toggling(grok)] {
            #expect([p.isOff, p.auto, !p.tools.isEmpty].filter { $0 }.count == 1, "\(p)")
        }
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
        #expect(two == "Menu bar: Claude 41 percent, Grok 61 percent", "VoiceOver hears: \(two)")
        let one = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .tool(grok)), tools: tools, connected: all)
        #expect(one == "Menu bar: Grok, 61 percent", "VoiceOver hears: \(one)")
        let auto = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .highest), tools: tools, connected: all)
        #expect(auto.hasPrefix("Menu bar: Highest of my tools") && auto.contains("61 percent"), "VoiceOver hears: \(auto)")
        // A side without numbers says so.
        let dash = MenuBarAnnouncement.text(pills: MenuBarSetup(left: .tool(claude), right: .tool(codex)), tools: tools, connected: all)
        #expect(dash == "Menu bar: Claude 41 percent, Codex has no numbers yet", "VoiceOver hears: \(dash)")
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
                     "Connect", "Disconnect", "Check Again", "Auto", "Off", "Auto: Highest", "Settings…", "Quit", "Releases", "Sponsor", "Help", "75%", "90%"] {
            #expect(UIText.titles.contains(must), "the list of titles lacks \(must)")
        }
        for tool in Tool.allCases { #expect(UIText.titles.contains(tool.displayName)) }
    }

    // MARK: The short status in Settings > Tools

    @Test func theShortStatusOfEachToolRow() {
        // Current numbers: the checkmark and the time.
        var s = ToolStatusLine.short(tool: codex, status: "Connected", display: fresh)
        #expect(s.text == "As Of 2:42 PM" && s.checkmark && !s.warning && s.detail == nil, "\(s)")
        #expect(s.compact == nil)
        // Read yesterday, limit not reset: still current, with a shorter version for narrow room.
        let yesterday = display(week: 41, read: now.addingTimeInterval(-26 * 3600), reset: now.addingTimeInterval(86400))
        s = ToolStatusLine.short(tool: codex, status: "Connected", display: yesterday)
        #expect(s.text == "As Of Yesterday 12:45 PM" && s.compact == "As Of Yesterday" && s.checkmark, "\(s)")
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

    /// 1.0.0: every row's second line follows one Title Case pattern, and never says "This week".
    @Test func thePopoverRowsSecondLine() {
        // Current numbers: "Resets Sun 2:45 PM".
        var s = ToolDisplay.popoverLine(tool: codex, display: fresh, older: false)
        #expect(!s.warning && s.texts == ["Resets Sun 2:45 PM"], "\(s.texts)")
        // The words after "Resets" are capitalized too.
        let tomorrow = display(week: 12, read: now.addingTimeInterval(-60), reset: date(2027, 1, 15, 1, 0, tz: vegas))
        #expect(ToolDisplay.popoverLine(tool: claude, display: tomorrow, older: false).texts == ["Resets Tomorrow 1:00 AM"])
        let today = display(week: 12, read: now.addingTimeInterval(-60), reset: date(2027, 1, 14, 23, 10, tz: vegas))
        #expect(ToolDisplay.popoverLine(tool: claude, display: today, older: false).texts == ["Resets Today 11:10 PM"])
        // A reading older than the footer's time: its own time first, in the same grey line.
        s = ToolDisplay.popoverLine(tool: codex, display: fresh, older: true)
        #expect(!s.warning && s.texts.first == "As Of 2:42 PM · Resets Sun 2:45 PM", "\(s.texts)")
        #expect(s.texts.last == "Resets Sun 2:45 PM", "the shortest version drops the reading's time: \(s.texts)")
        // Stale: orange, since when, and no reset time.
        s = ToolDisplay.popoverLine(tool: codex, display: stale, older: false)
        #expect(s.warning && s.texts.first == "No New Numbers Since Jan 2", "\(s.texts)")
        #expect(s.texts.allSatisfy { !$0.contains("Jan 9") && !$0.contains("8:21") })
        #expect(s.texts.last == "Since Jan 2")
        // Waiting for its first numbers.
        s = ToolDisplay.popoverLine(tool: grok, display: nil, older: false)
        #expect(s.warning && s.texts == ["No Numbers Yet"])
        // Every version of every line is in Title Case and none says "This week".
        let all = [fresh, tomorrow, today, stale, nil].flatMap { d in [false, true].flatMap { ToolDisplay.popoverLine(tool: codex, display: d, older: $0).texts } }
        for text in all {
            #expect(UIText.isTitleCase(text) && !text.lowercased().contains("this week") && !text.contains("resets") && !text.contains("As of"), "the line: \(text)")
        }
        // From the review: a tool whose only limit isn't the weekly one keeps that limit's name,
        // so the line still says which limit resets. The weekly one is never named.
        let session = UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-60), limits: [
            LimitWindow(id: "five_hour", usedPercent: 40, resetsAt: date(2027, 1, 14, 17, 0, tz: vegas))]), context: ctx)
        #expect(ToolDisplay.popoverLine(tool: claude, display: session, older: false).texts == ["Current Session · Resets Today 5:00 PM", "Resets Today 5:00 PM"])
        #expect(session.rows[0].compactResetText == "Current session · Resets today 5:00 PM" && fresh.rows[0].compactResetText == "Resets Sun 2:45 PM")
        // A limit's own line under a row (the 5-hour limit, say), with a shorter version.
        #expect(ToolDisplay.extraLine(session.rows[0]) == ["Current Session · Resets Today 5:00 PM", "Current Session"])
        // The menu bar's tooltip, which VoiceOver reads too, doesn't say "This week" either.
        let tip = MenuBarState.make(choice: .tool(claude), tools: [ToolDisplay(tool: claude, display: fresh)], connected: [claude]).tooltip
        #expect(tip == "Wiggleroom: Claude, 41% used", "the tooltip: \(tip)")
        let sessionTip = MenuBarState.make(choice: .tool(claude), tools: [ToolDisplay(tool: claude, display: session)], connected: [claude]).tooltip
        #expect(sessionTip == "Wiggleroom: Claude, Current session 40% used", "the tooltip: \(sessionTip)")
        // Orange only without current numbers: an old reading whose limit hasn't reset is not a warning.
        let old = display(week: 30, read: now.addingTimeInterval(-3 * 86400), reset: now.addingTimeInterval(86400))
        #expect(!ToolDisplay.popoverLine(tool: grok, display: old, older: true).warning && !ToolDisplay.popoverLine(tool: grok, display: old, older: false).warning)
    }

    /// 1.0.0: the tool is called "Claude" everywhere in the app. "Claude Code" stays only where
    /// people are told to open Claude Code or about its status line and settings file.
    @Test func noUIStringSaysClaudeCode() {
        #expect(Tool.claudeCode.displayName == "Claude")
        let tools = [ToolDisplay(tool: claude, display: fresh), ToolDisplay(tool: codex, display: stale)]
        let all: [Tool] = [claude, codex, grok]
        var shown: [String] = UIText.titles
        shown += [UICaptions.toolsFooter, UICaptions.unsigned, UICaptions.hidden, UICaptions.alerts, UICaptions.data, UICaptions.updates, UICaptions.disclaimer,
                  UICaptions.pillHelp, UICaptions.autoHelp, UICaptions.offHelp, UICaptions.settingsHelp, UICaptions.quitHelp, UICaptions.checkAgainHelp]
        shown += Tool.allCases.map(UICaptions.pillLabel)
        for choice in MenuBarChoice.allCases {
            shown.append(MenuBarState.make(choice: choice, tools: tools, connected: all).tooltip)
            shown.append(MenuBarAnnouncement.text(pills: MenuBarSetup(left: choice), tools: tools, connected: all))
        }
        shown.append(MenuBarState.make(setup: MenuBarSetup(left: .tool(claude), right: .tool(codex)), tools: tools, connected: all).tooltip)
        shown += WatcherSummary.lines(tools: all, status: [claude: .watching, codex: .problem(WatcherSummary.codexStopped), grok: .watching]).map(\.text)
        shown += WatcherSummary.lines(tools: [claude], status: [claude: .problem("the data folder can't be read")]).map(\.text)
        shown += MenuBarSetup(left: .tool(claude)).notConnectedNotes(connected: [codex])
        for status in ["Connected", "Not connected", "Connected, but to a copy of Wiggleroom in another place. Click Connect."] {
            for d in [fresh, stale, nil] {
                let s = ToolStatusLine.short(tool: claude, status: status, display: d, needsAttention: status.hasPrefix("Connected, but"))
                shown.append(s.text)
                shown += ToolDisplay.popoverLine(tool: claude, display: d, older: true).texts
            }
        }
        let usage = UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 96, resetsAt: now.addingTimeInterval(86400))])
        for alert in AlertPlanner.evaluate(tools: [ToolSnapshot(tool: claude, usage: usage)], settings: .default, record: AlertRecord(), now: now).alerts {
            shown += [alert.title, alert.body(context: ctx)]
        }
        #expect(shown.count >= 70, "only \(shown.count) strings were gathered")
        #expect(shown.contains { $0.contains("Claude") }, "nothing names Claude at all: is the gathering right?")
        for text in shown { #expect(!text.contains("Claude Code"), "still says Claude Code: \(text)") }
        // "Update Connection" is gone too: the button is Connect.
        for text in shown + UICaptions.all { #expect(!text.contains("Update Connection"), "still says Update Connection: \(text)") }
        #expect(ToolStatusLine.claudeCode(.connected(StatuslineCommand(executablePath: "/zz/elsewhere", previous: nil)), elsewhere: true).status.hasSuffix("Click Connect."))
        // The places that keep the full name tell people to open Claude Code, or are about its
        // status line and settings file.
        for kept in [Tool.claudeCode.waitingNote, UICaptions.disconnectQuestion, UICaptions.deleteMessage] { #expect(kept.contains("Claude Code")) }
    }
}
