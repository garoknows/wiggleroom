import Foundation

// The UI spec for 0.3.1 (Dec 12, 2026): one click for every choice. No dropdowns: the menu
// bar's choice is a row of pills (toggle buttons), one per tool plus Auto, and the alert levels
// are two pills. This file holds the rules behind them, so they are tested without the app.

/// Which Menu Bar pills are on.
/// - One tool pill on: one number. Two on: two numbers, left to right in list order (Claude
///   Code, Codex, Grok). Turning on a third turns off the one turned on longest ago.
/// - Turning off the last tool pill switches to Auto (the highest of the tools).
/// - Auto and the tool pills turn each other off. Auto can't be turned off by itself.
/// - Off (1.0.0) is a pill of its own, in Settings: it hides the menu bar item, for people who
///   only use the widget. Exactly one of these is always true: Off, Auto, or one or two tools.
public struct MenuBarPills: Equatable, Sendable {
    /// The tool pills that are on, the one turned on longest ago first. Never more than two.
    public private(set) var tools: [Tool]
    /// True when the Auto pill is on. Never together with a tool pill.
    public private(set) var auto: Bool

    /// Off: Wiggleroom isn't in the menu bar.
    public static let hidden = MenuBarPills(tools: [], auto: false)
    /// Only Auto on: one number, the highest of the tools.
    public static let autoOnly = MenuBarPills(tools: [], auto: true)

    /// However the value is made, it follows the rules: no tool twice, the newest two tools,
    /// and Auto only while no tool pill is on.
    public init(tools: [Tool], auto: Bool) {
        var unique: [Tool] = []
        for tool in tools.reversed() where !unique.contains(tool) { unique.append(tool) }
        self.tools = Array(unique.prefix(2).reversed())
        self.auto = auto && self.tools.isEmpty
    }

    /// The pills for settings saved by 0.3.0 or earlier (spec section 4), and for what this
    /// version saves. `shown` is the old "Show in the menu bar" switch, `setup` the old pick or
    /// picks, and `order` the saved turn-on order (empty when there is none: then the left
    /// pill counts as the older one).
    /// - A picked tool becomes its one pill, two numbers become two pills, and "Highest of my
    ///   tools" becomes Auto.
    /// - "Highest" on one side with a tool on the other (0.3.0 allowed it) becomes that tool's pill.
    /// - A menu bar item that was switched off stays off: every pill off.
    public init(shown: Bool, setup: MenuBarSetup, order: [Tool]) {
        guard shown else { self = .hidden; return }
        let picked = [setup.left.tool, setup.right?.tool].compactMap { $0 }
        guard !picked.isEmpty else { self = .autoOnly; return }
        let place = { (t: Tool) in order.firstIndex(of: t) ?? Int.max }
        let byAge = picked.enumerated().sorted { a, b in
            place(a.element) != place(b.element) ? place(a.element) < place(b.element) : a.offset < b.offset
        }.map(\.element)
        self.init(tools: byAge, auto: false)
    }

    /// False when Off is on: the menu bar item is hidden.
    public var isShown: Bool { auto || !tools.isEmpty }

    /// True when the Off pill is on.
    public var isOff: Bool { !isShown }

    public func isOn(_ tool: Tool) -> Bool { tools.contains(tool) }

    /// The tool pills that are on, in list order: the left number, then the right one.
    public var shown: [Tool] { Tool.allCases.filter(tools.contains) }

    /// What the menu bar shows for these pills. Left and right simply follow list order.
    public var setup: MenuBarSetup {
        let s = shown
        switch s.count {
        case 0: return MenuBarSetup(left: .highest)
        case 1: return MenuBarSetup(left: .tool(s[0]))
        default: return MenuBarSetup(left: .tool(s[0]), right: .tool(s[1]))
        }
    }

    /// A click on a tool's pill.
    public func toggling(_ tool: Tool) -> MenuBarPills {
        if isOn(tool) {
            let rest = tools.filter { $0 != tool }
            // Turning off the last pill switches to Auto.
            return rest.isEmpty ? .autoOnly : MenuBarPills(tools: rest, auto: false)
        }
        // (The initializer keeps the newest two: a third turns off the oldest.)
        return MenuBarPills(tools: tools + [tool], auto: false)
    }

    /// A click on Auto. Turning it on turns the tool pills (and Off) off. A click while it is
    /// already on changes nothing: one choice is always on.
    public func togglingAuto() -> MenuBarPills { .autoOnly }

    /// A click on the Off pill: hides the menu bar item. A click while it is already on goes
    /// back to Auto.
    public func togglingOff() -> MenuBarPills { isOff ? .autoOnly : .hidden }

    /// The Tab key's pick: one number, this choice only.
    public func picking(_ choice: MenuBarChoice) -> MenuBarPills {
        choice.tool.map { MenuBarPills(tools: [$0], auto: false) } ?? .autoOnly
    }

    /// A tool was disconnected: its pill goes off. With none left, Auto (a hidden item stays hidden).
    public func removing(_ tool: Tool) -> MenuBarPills {
        isOn(tool) ? toggling(tool) : self
    }

    /// The turn-on order as it is saved: "grok,claude-code".
    public var savedOrder: String { tools.map(\.rawValue).joined(separator: ",") }

    public static func turnOnOrder(from saved: String?) -> [Tool] {
        (saved ?? "").split(separator: ",").compactMap { Tool(rawValue: String($0)) }
    }
}

extension AlertSettings {
    /// Whether the pill for a level ("75%", "90%") is on. "Alerts off" is both pills off.
    public func isOn(_ level: Int) -> Bool { enabled && thresholds.contains(level) }

    /// A click on a level's pill. Both off means alerts are off, and the first pill turned
    /// on again turns them on with that level only.
    public func toggling(_ level: Int) -> AlertSettings {
        var on = enabled ? Set(thresholds) : []
        if on.contains(level) { on.remove(level) } else { on.insert(level) }
        return AlertSettings(enabled: !on.isEmpty, thresholds: Array(on))
    }
}

extension AlertSettings {
    /// A level's pill set on or off: what the setup window's one switch ("Alert me when I pass
    /// 90%") does, so that switch and the pills in Settings can never disagree.
    public func setting(_ level: Int, on: Bool) -> AlertSettings {
        isOn(level) == on ? self : toggling(level)
    }
}

extension WatcherLine {
    /// True for a watcher that has stopped ("Not watching Codex: …"): the popover and Settings
    /// give it an orange line. A watcher that is only starting gets none.
    public var stopped: Bool { !ok && text.hasPrefix("Not watching") }
}

extension MenuBarAnnouncement {
    /// What VoiceOver says after a pill was turned on or off: every number the menu bar shows
    /// now. One number: "Menu bar: Grok, 61 percent". Two: "Menu bar: Claude Code 41 percent,
    /// Grok 61 percent".
    public static func text(pills setup: MenuBarSetup, tools: [ToolDisplay], connected: [Tool]) -> String {
        guard setup.showsTwo else { return text(setup: setup, side: .left, tools: tools, connected: connected) }
        let state = MenuBarState.make(setup: setup, tools: tools, connected: connected)
        return "Menu bar: " + state.tooltip.dropFirst("Wiggleroom: ".count)
    }
}

extension UICaptions {
    /// What VoiceOver calls a tool's Menu Bar pill in the popover, where every pill shows the same two words.
    public static func pillLabel(_ tool: Tool) -> String { "\(tool.displayName) in the menu bar" }
}

/// Every title Wiggleroom's windows show, in one place, and the Title Case rule they follow
/// (spec principle 3): section headers, row labels, buttons, pills and short statuses.
/// Sentences and captions stay in sentence case and are not listed here.
public enum UIText {
    // Sections
    public static let tools = "Tools"
    public static let menuBar = "Menu Bar"
    public static let alerts = "Alerts"
    public static let general = "General"
    public static let about = "About"
    // Row labels
    public static let show = "Show"
    public static let alertAt = "Alert At"
    public static let openAtLogin = "Open at Login"
    public static let widget = "Widget"
    public static let yourData = "Your Data"
    public static let notifications = "Notifications Are Off"
    public static let notInMenuBar = "Menu Bar Item Hidden"
    // Buttons and links
    public static let connect = "Connect"
    public static let disconnect = "Disconnect"
    public static let checkAgain = "Check Again"
    public static let showHow = "Show How…"
    public static let reveal = "Reveal"
    public static let delete = "Delete…"
    /// The confirming button of the "Delete all Wiggleroom data?" question: the final action, so no ellipsis.
    public static let deleteConfirm = "Delete"
    public static let openSettings = "Open Settings"
    public static let settings = "Settings…"
    public static let quit = "Quit"
    public static let releases = "Releases"
    public static let sponsor = "Sponsor"
    public static let help = "Help"
    public static let details = "Details"
    public static let cancel = "Cancel"
    public static let ok = "OK"
    // Pills
    public static let auto = "Auto"
    public static let off = "Off"
    public static let autoHighest = "Auto: Highest"
    public static func level(_ percent: Int) -> String { "\(percent)%" }
    // Short statuses
    public static let notConnected = "Not Connected"
    public static let notFound = "Not Found"
    public static let noNumbersYet = "No Numbers Yet"
    public static let notWatching = "Not Watching"
    public static let noPlanLimits = "No Plan Limits"
    public static let needsUpdate = "Needs Update"
    public static let appMoved = "App Moved"
    public static let needsAttention = "Needs Attention"
    // Window titles
    public static let settingsWindow = "Wiggleroom Settings"
    public static let setupWindow = "Set Up Wiggleroom"

    /// Every fixed title, for the test that reads them all.
    public static let titles: [String] = [
        tools, menuBar, alerts, general, about, show, alertAt, openAtLogin, widget, yourData, notifications, notInMenuBar,
        connect, disconnect, checkAgain, showHow, reveal, delete, openSettings, settings, quit,
        releases, sponsor, help, details, cancel, ok, auto, off, autoHighest,
        notConnected, notFound, noNumbersYet, notWatching, noPlanLimits, needsUpdate, appMoved, needsAttention, settingsWindow, setupWindow, deleteConfirm,
    ] + AlertSettings.choices.map(level) + Tool.allCases.map(\.displayName)

    /// The only words that may be lowercase inside a title. Never as its first word.
    public static let smallWords: Set<String> = ["and", "or", "of", "at", "to", "the", "a"]

    /// True when every word of a title starts with a capital letter, except the small words
    /// inside it. Words that start with a digit or a symbol ("75%", "10:42") pass as they are.
    public static func isTitleCase(_ title: String) -> Bool {
        let words = title.split(separator: " ")
        guard !words.isEmpty else { return false }
        for (index, word) in words.enumerated() {
            guard let first = word.first, first.isLetter, first.isLowercase else { continue }
            if index == 0 || !smallWords.contains(String(word).lowercased()) { return false }
        }
        return true
    }

    /// "As of 2:41 PM" as a title. The owner's pattern (Dec 13, 2026) writes it "As Of".
    public static func asOf(_ time: String) -> String { "As Of " + titleCased(time) }

    /// A phrase turned into a title: "since the reset" becomes "Since the Reset".
    public static func titleCased(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).enumerated().map { index, word in
            guard let first = word.first, first.isLetter, first.isLowercase else { return String(word) }
            if index > 0, smallWords.contains(String(word)) { return String(word) }
            return first.uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }
}

extension ToolStatusLine {
    /// One tool's status in the compact Settings (spec section 3): a few words beside the
    /// tool's name, and the full sentence (when there is more to say) as a line under the list.
    public struct Short: Equatable, Sendable {
        /// "As Of 10:42 PM", "Since Nov 12", "Not Connected": a title.
        public var text: String
        /// True puts the green checkmark in front.
        public var checkmark: Bool
        /// True draws it in orange.
        public var warning: Bool
        /// The full sentence, when the few words aren't the whole story.
        public var detail: String?
        /// A shorter title for when `text` doesn't fit beside the name: "As of Yesterday" for
        /// "As of Yesterday 2:41 PM". Nil when there is none.
        public var compact: String? = nil
    }

    /// The short status, from the same rule as before (`row`): the green checkmark only with
    /// current numbers, orange for a stale or waiting tool and for anything that needs a click.
    public static func short(tool: Tool, status: String, display: UsageDisplay?, needsAttention: Bool = false) -> Short {
        let full = row(tool: tool, status: status, display: display, needsAttention: needsAttention)
        if full.checkmark, let display {
            // (Numbers from an earlier day: the day alone is the shorter version.)
            return Short(text: UIText.asOf(display.asOfTime), checkmark: true, warning: false, detail: nil,
                         compact: display.asOfDay.map(UIText.asOf))
        }
        let waiting = "Connected. \(tool.waitingNote)"
        if let display, status == "Connected", let since = ToolDisplay(tool: tool, display: display).staleSince {
            return Short(text: UIText.titleCased("since \(since)"), checkmark: false, warning: true, detail: nil)
        }
        if display == nil, status == "Connected" || status == waiting {
            return Short(text: UIText.noNumbersYet, checkmark: false, warning: true, detail: waiting)
        }
        switch status {
        case "Connected": return Short(text: UIText.noNumbersYet, checkmark: false, warning: true, detail: nil)
        case "Not connected": return Short(text: UIText.notConnected, checkmark: false, warning: false, detail: nil)
        case CodexStatusText.notFound, GrokStatusText.notFound: return Short(text: UIText.notFound, checkmark: false, warning: false, detail: status)
        case CodexStatusText.noPlanLimits, GrokStatusText.noPlanLimits: return Short(text: UIText.noPlanLimits, checkmark: false, warning: true, detail: status)
        case CodexStatusText.formatChanged, GrokStatusText.formatChanged: return Short(text: UIText.needsUpdate, checkmark: false, warning: true, detail: status)
        default: break
        }
        if status.hasPrefix("Connected, but not watching") { return Short(text: UIText.notWatching, checkmark: false, warning: true, detail: nil) }
        if status.hasPrefix("Connected, but to a copy") { return Short(text: UIText.appMoved, checkmark: false, warning: true, detail: nil) }
        // A status with no short title of its own is never shown as fine.
        return Short(text: UIText.needsAttention, checkmark: false, warning: true, detail: status)
    }
}

extension ToolDisplay {
    /// When the tool's numbers are older than its last reset: since when ("Nov 12", "the
    /// reset"). Nil when it has current numbers, or none at all.
    public var staleSince: String? {
        guard let note = staleNote, note.hasPrefix(UsageFormatter.staleLead) else { return nil }
        return String(note.dropFirst(UsageFormatter.staleLead.count))
    }

    /// The second line of a tool's row in the popover, longest version first so the row can use
    /// the longest that fits. One Title Case pattern (Dec 13, 2026), and never the limit's name:
    /// - Current numbers: "Resets Tomorrow 1:00 AM", "Resets Tue 11:10 AM".
    /// - A reading older than the footer's time (`older`): its own time first, "As Of 11:26 AM ·
    ///   Resets Tue 11:10 AM", then with the day alone, then without it.
    /// - Stale: "No New Numbers Since Nov 12", then "Since Nov 12". Never a reset time.
    /// - Waiting for its first numbers: "No Numbers Yet".
    /// `warning` (orange) is true only without current numbers: waiting, or stale. An old
    /// reading whose limit hasn't reset is not a warning (Grok Bot only saves numbers when it is used).
    public static func popoverLine(tool: Tool, display: UsageDisplay?, older: Bool) -> (texts: [String], warning: Bool) {
        // The one rule the widgets' "As of" follows too.
        let warning = NumbersWarning.applies(to: display)
        guard let display, let row = display.primary else { return ([UIText.noNumbersYet], warning) }
        if let since = ToolDisplay(tool: tool, display: display).staleSince {
            return ([UIText.titleCased("no new numbers since \(since)"), UIText.titleCased("since \(since)")], warning)
        }
        guard row.percent != nil else { return ([UIText.noNumbersYet], warning) }
        let reset = UIText.titleCased(row.resetTextShort)
        // A tool whose main limit isn't the weekly one says which limit it is, when there is room.
        let named = row.id == LimitKind.weekly ? [reset] : [UIText.titleCased(row.compactResetText), reset]
        guard older else { return (named, warning) }
        var texts = ["\(UIText.asOf(display.asOfTime)) · \(reset)"]
        if let day = display.asOfDay { texts.append("\(UIText.asOf(day)) · \(reset)") }
        return (texts + [reset], warning)
    }

    /// A limit's own line under a tool's row (its 5-hour limit, say): "Current Session · Resets 3:00 PM".
    public static func extraLine(_ row: LimitRow) -> [String] {
        [UIText.titleCased("\(row.title) · \(row.resetTextShort)"), UIText.titleCased(row.title)]
    }
}

/// Every sentence Wiggleroom's Settings and popover show: captions, help tags and questions.
/// They stay in sentence case (spec principle 3). The titles are in `UIText`.
public enum UICaptions {
    /// Settings > Tools: the one line under the rows, as plain text and with its link.
    public static let toolsFooter = "Reads only numbers each tool saves on your Mac. Details"
    public static let toolsFooterMarkdown = "Reads only numbers each tool saves on your Mac. [Details](\(AppLinks.privacy))"
    public static let unsigned = "This copy isn't signed, so widgets get no numbers from it."
    public static let hidden = "Wiggleroom isn't in the menu bar. Pick anything but Off to show it."
    public static let alerts = "One alert per level, for each tool and each limit."
    public static let data = "Keeps only percents, reset times and limit names. No network code."
    public static let updates = "Updates: `\(AppLinks.updateCommand)`, or the Releases page."
    public static let disclaimer = "Independent and open source. Not affiliated with Anthropic, OpenAI or xAI."
    public static let disconnectQuestion = "Disconnect Wiggleroom from Claude Code?"
    public static let disconnectMessage = "Your previous status line setting is put back. The widget keeps showing the last numbers it has."
    public static let deleteQuestion = "Delete all Wiggleroom data?"
    public static let deleteMessage = "This disconnects Wiggleroom from Claude Code (your previous status line comes back), deletes the saved numbers and the widget's copy, and resets Wiggleroom's settings. Backups of your Claude Code settings are kept."
    public static let ownStatusLine = "Your own status line still runs after Wiggleroom."
    // Help tags
    public static let pillHelp = "Show this tool in the menu bar. Two tools show two numbers."
    public static let autoHelp = "Show the highest of your tools in the menu bar."
    public static let offHelp = "Take Wiggleroom out of the menu bar. The widgets keep working."
    public static let settingsHelp = "Settings (\u{2318},)"
    public static let quitHelp = "Quit Wiggleroom (\u{2318}Q)"
    public static let checkAgainHelp = "Check Again (\u{2318}R)"
    public static let on = "On"
    public static let off = "Off"

    public static let all: [String] = [
        toolsFooter, unsigned, hidden, alerts, data, updates, disclaimer, disconnectQuestion, disconnectMessage, deleteQuestion, deleteMessage,
        ownStatusLine, pillHelp, autoHelp, offHelp,
    ]
}
