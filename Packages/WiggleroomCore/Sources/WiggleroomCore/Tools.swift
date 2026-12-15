import Foundation

/// The AI coding tools Wiggleroom can show. A tool is added only when it hands over its plan's
/// limits through a channel its maker supports (docs/TOOLS.md).
public enum Tool: String, Codable, CaseIterable, Sendable {
    case claudeCode = "claude-code"
    case codex
    /// Grok (0.3): the weekly pool that Grok Bot, Grok Build and the Grok apps share.
    case grok

    /// The plain-text name shown everywhere (no logos or brand colors). Since 1.0.0 the first
    /// tool is called "Claude" in the app. "Claude Code" stays only where people are told to
    /// open Claude Code, or about its status line and settings file.
    public var displayName: String {
        switch self {
        case .claudeCode: "Claude"
        case .codex: "Codex"
        case .grok: "Grok"
        }
    }

    /// What the popover says under a connected tool that has no numbers yet.
    public var waitingNote: String {
        switch self {
        case .claudeCode: "Your numbers appear after Claude Code's next reply."
        case .codex: "Your numbers appear after Codex's next reply."
        case .grok: "Your numbers appear the next time Grok Bot updates your usage."
        }
    }

    /// What a widget set to this tool says while the tool has no numbers. The widget can't tell
    /// "not connected" from "connected, but no numbers yet", so the words are true for both.
    /// Nil for Claude Code, whose widget shows the setup steps instead.
    public func widgetWaitingText(small: Bool) -> String? {
        switch self {
        case .claudeCode: nil
        case .codex, .grok:
            small ? "No numbers from \(displayName) yet. See Tools in Wiggleroom's Settings."
                : "No numbers from \(displayName) yet. Open Wiggleroom, go to Settings, Tools, and look at the \(displayName) row: connect it there, or read what it is waiting for."
        }
    }
}

/// One tool's numbers. `usage` is the same snapshot shape 0.1 used, so every rule (merging,
/// plausibility, rounding up, the 100% guard, "as of" staleness) works the same for every tool.
public struct ToolSnapshot: Codable, Equatable, Sendable {
    public var tool: Tool
    public var usage: UsageSnapshot

    public init(tool: Tool, usage: UsageSnapshot) {
        self.tool = tool
        self.usage = usage
    }
}

/// The App Group file from 0.2 on: one snapshot per connected tool. It has its own name
/// (`snapshots.json`), so 0.1 never reads it, and 0.2 keeps writing 0.1's `snapshot.json` for
/// Claude Code, so a downgrade keeps working.
public struct ToolsFile: Equatable, Sendable {
    public static let currentFormat = 2

    public var format: Int
    public var tools: [ToolSnapshot]

    public init(format: Int = ToolsFile.currentFormat, tools: [ToolSnapshot]) {
        self.format = format
        self.tools = tools
    }

    public func usage(_ tool: Tool) -> UsageSnapshot? { tools.first { $0.tool == tool }?.usage }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = [.sortedKeys]
        return try e.encode(Wire(format: format, tools: tools.map { WireTool(tool: $0.tool.rawValue, usage: $0.usage) }))
    }

    /// Reads the file. A tool this version doesn't know (written by a newer Wiggleroom) is
    /// skipped instead of making the whole file unreadable. Only the newest entry per tool counts.
    public static func decode(_ data: Data) -> ToolsFile? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        guard let w = try? d.decode(Wire.self, from: data), w.format == currentFormat else { return nil }
        var seen = Set<Tool>()
        var tools: [ToolSnapshot] = []
        for t in w.tools {
            guard let tool = Tool(rawValue: t.tool), let usage = t.usage, seen.insert(tool).inserted else { continue }
            tools.append(ToolSnapshot(tool: tool, usage: usage))
        }
        return ToolsFile(format: w.format, tools: tools)
    }

    private struct Wire: Codable {
        var format: Int
        var tools: [WireTool]
    }

    private struct WireTool: Codable {
        var tool: String
        var usage: UsageSnapshot?

        init(tool: String, usage: UsageSnapshot) {
            self.tool = tool
            self.usage = usage
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            tool = try c.decode(String.self, forKey: .tool)
            usage = try? c.decode(UsageSnapshot.self, forKey: .usage)
        }
    }
}

/// Limits named by their length in minutes, for tools that report a window length instead of a
/// name (Codex). Never assumes "primary" means 5-hour (PRD section 4).
public enum WindowNaming {
    /// A stable limit id: about 300 minutes is the 5-hour window, about 10080 the weekly one,
    /// anything else `window_<minutes>`.
    public static func id(windowMinutes m: Int) -> String {
        if abs(m - 300) <= 30 { return LimitKind.session }
        if abs(m - 10080) <= 720 { return LimitKind.weekly }
        return "window_\(max(0, m))"
    }

    /// The row title: "5-hour", "This week", or "N-hour" / "N-day" for anything else.
    public static func label(windowMinutes m: Int) -> String {
        if abs(m - 300) <= 30 { return "5-hour" }
        if abs(m - 10080) <= 720 { return "This week" }
        if m >= 1440 { return "\(max(1, Int((Double(m) / 1440).rounded())))-day" }
        return "\(max(1, Int((Double(m) / 60).rounded())))-hour"
    }
}

/// One tool's card, ready to draw.
public struct ToolDisplay: Equatable, Sendable, Identifiable {
    public var tool: Tool
    public var display: UsageDisplay
    public var id: Tool { tool }

    public init(tool: Tool, display: UsageDisplay) {
        self.tool = tool
        self.display = display
    }

    /// How close this tool is to any of its limits: its highest percent among limits that have
    /// numbers (a limit whose reset passed doesn't count). -1 when it has none.
    public var closeness: Double {
        display.rows.filter { $0.percent != nil }.map(\.usedPercent).max() ?? -1
    }

    /// Its weekly percent (or its first limit's), for "Highest of my tools". -1 when unknown.
    public var weeklyPercent: Double {
        guard let p = display.primary, p.percent != nil else { return -1 }
        return p.usedPercent
    }

    /// True when the menu bar would show a percent for this tool (0.3.1): its weekly limit (or
    /// its first one) has numbers, and that limit hasn't reset since they were read. Old numbers
    /// whose limit has not reset still count: the percent is still true.
    public var hasCurrentNumbers: Bool { display.hasCurrentNumbers }

    /// "No new numbers since Nov 12" when the tool's numbers are older than its last reset;
    /// nil when it has current numbers, or none at all. The popover's row and Settings' status
    /// line both show these words.
    public var staleNote: String? {
        guard let row = display.primary, row.percent == nil, case .passed = row.reset else { return nil }
        return row.resetText
    }

    /// Closest to a limit first; ties keep the usual order (Claude Code, then Codex).
    public static func closestFirst(_ tools: [ToolDisplay]) -> [ToolDisplay] {
        tools.enumerated().sorted { a, b in
            a.element.closeness != b.element.closeness ? a.element.closeness > b.element.closeness
                : (Tool.allCases.firstIndex(of: a.element.tool)! < Tool.allCases.firstIndex(of: b.element.tool)!)
        }.map(\.element)
    }
}

/// What the menu bar item shows: the highest of the tools (automatic), or one tool the user picked
/// ("pinned"). The list is built from `Tool`, so a tool added later joins it on its own (0.3).
public enum MenuBarChoice: Hashable, Sendable {
    /// The weekly percent of whichever connected tool is closest to its limit (the default).
    case highest
    /// One tool, picked by the user. It always wins: see `MenuBarState`.
    case tool(Tool)

    public static let `default` = MenuBarChoice.highest

    /// "Highest of my tools", then every tool in the usual order.
    public static var allCases: [MenuBarChoice] { [.highest] + Tool.allCases.map(MenuBarChoice.tool) }

    /// The pinned tool, or nil for "Highest of my tools".
    public var tool: Tool? {
        if case .tool(let t) = self { return t }
        return nil
    }

    public var title: String {
        switch self {
        case .highest: "Highest of my tools"
        case .tool(let t): t.displayName
        }
    }

    /// What is saved in the preferences: "highest" or the tool's own id. 0.2 saved the same
    /// words ("highest", "claude-code", "codex"), so an upgrade keeps the choice.
    public var rawValue: String {
        switch self {
        case .highest: "highest"
        case .tool(let t): t.rawValue
        }
    }

    public init?(rawValue: String) {
        if rawValue == "highest" {
            self = .highest
        } else if let tool = Tool(rawValue: rawValue) {
            self = .tool(tool)
        } else {
            return nil
        }
    }

    /// The saved choice. A missing value, or a tool this version doesn't have (removed in a
    /// later version, or saved by a newer one), is "Highest of my tools".
    public static func stored(_ raw: String?) -> MenuBarChoice {
        raw.flatMap(MenuBarChoice.init(rawValue:)) ?? .default
    }

    /// The tool whose weekly row the menu bar shows, or nil when that tool has no numbers.
    /// A pinned tool is never replaced by another one.
    public func pick(from tools: [ToolDisplay]) -> ToolDisplay? {
        switch self {
        case .tool(let t): return tools.first { $0.tool == t }
        case .highest:
            // The first tool of the "Highest of my tools" order, which the popover uses too.
            return ToolDisplay.highestFirst(tools).first
        }
    }
}

/// One line of the "Menu bar shows" list in Settings.
public struct MenuBarOption: Equatable, Sendable, Identifiable {
    public var choice: MenuBarChoice
    /// "Codex", or "Claude Code (on the left)" for the other side's pick.
    public var title: String
    /// False for a tool that isn't connected: it is shown greyed and can't be picked.
    public var enabled: Bool
    public var id: String { choice.rawValue }
}

extension MenuBarChoice {
    /// Every choice, with tools that aren't connected greyed. Their names stay as they are:
    /// Settings says "Grok isn't connected" under the row instead (0.3.0).
    public static func options(connected: [Tool]) -> [MenuBarOption] {
        allCases.map { choice in
            guard let tool = choice.tool, !connected.contains(tool) else {
                return MenuBarOption(choice: choice, title: choice.title, enabled: true)
            }
            return MenuBarOption(choice: choice, title: choice.title, enabled: false)
        }
    }

    /// The popover's one-line note when the pinned tool isn't connected (so it has no row to
    /// carry the checkmark, and the menu bar shows a dash). Nil in every other case.
    public func notConnectedNote(connected: [Tool]) -> String? {
        guard let tool, !connected.contains(tool) else { return nil }
        return "The menu bar is set to \(tool.displayName), which isn't connected."
    }

    /// What VoiceOver says for the mark on a tool's row in the popover.
    public static func pickLabel(tool: Tool, selected: Bool) -> String {
        selected ? "Shown in the menu bar" : "Show \(tool.displayName) in the menu bar"
    }

    /// What VoiceOver says for the popover's "Highest of my tools" control.
    public static func highestLabel(selected: Bool) -> String {
        selected ? "Highest of my tools, shown in the menu bar" : "Show the highest of my tools in the menu bar"
    }
}

/// Everything the menu bar item shows, worked out in one place so it can be tested: the text
/// next to the squiggle, the tooltip, and which tool the number belongs to. (`gaugeFraction`
/// fed 0.2's gauge icon. The squiggle doesn't fill up, so the app no longer draws it.)
public struct MenuBarState: Equatable, Sendable {
    /// " 64%", " \u{2013}" for a pinned tool without numbers, or "" when nothing is connected yet.
    public var title: String
    public var tooltip: String
    /// 0 to 1. Always 0 when no percent is shown.
    public var gaugeFraction: Double
    /// The tool whose percent is shown, or nil when no percent is shown.
    public var tool: Tool?
    /// The left number as plain text ("28%", or "–" for a pick without numbers). With one
    /// number it is the only one, and it is "" when nothing is connected yet (0.3.0).
    public var left: String = ""
    /// The right number ("61%" or "–"), or nil when the menu bar shows one number.
    public var right: String? = nil

    /// What a pinned tool without numbers shows instead of a percent.
    public static let dash = " \u{2013}"

    /// `tools` are the tools that have numbers, `connected` every connected tool.
    /// The selection always wins (PRD section 4): a pinned tool that is waiting, has no numbers
    /// or isn't connected shows a dash. It never shows another tool's percent.
    public static func make(choice: MenuBarChoice, tools: [ToolDisplay], connected: [Tool]) -> MenuBarState {
        switch choice {
        case .highest:
            // Only this choice picks a tool by itself.
            guard let top = ToolDisplay.highestFirst(tools).first, let shown = number(of: top) else {
                return MenuBarState(title: "", tooltip: "Wiggleroom: no numbers yet", gaugeFraction: 0, tool: nil)
            }
            return shown
        case .tool(let pinned):
            // Only the pinned tool's own entry is ever looked at.
            let own = tools.first { $0.tool == pinned }
            if let own, let shown = number(of: own) { return shown }
            let why: String
            if !connected.contains(pinned) {
                why = "isn't connected"
            } else if own?.display.primary != nil {
                why = "is waiting for new numbers"   // its limit has reset since the last reading
            } else {
                why = "has no numbers yet"
            }
            return MenuBarState(title: dash, tooltip: "Wiggleroom: \(pinned.displayName) \(why)", gaugeFraction: 0, tool: nil)
        }
    }

    /// One tool's weekly percent (or its first limit's), or nil when it has none to show.
    private static func number(of t: ToolDisplay) -> MenuBarState? {
        guard let row = t.display.primary, let pct = row.percent else { return nil }
        // (The weekly limit is the expected one and isn't named: "Claude, 41% used". Another one is.)
        let limit = row.id == LimitKind.weekly ? "" : "\(row.title) "
        return MenuBarState(title: " \(pct)%", tooltip: "Wiggleroom: \(t.tool.displayName), \(limit)\(row.percentText)",
                            gaugeFraction: max(0, min(1, row.usedPercent / 100)), tool: t.tool)
    }
}

/// The menu bar item's text and tooltip for one tool (0.2's entry point, kept for its tests).
/// The app uses `MenuBarState`.
public enum MenuBarText {
    /// Just the percent: the tooltip names the tool, and the popover's top row is the same tool
    /// (0.2.1). 0.2.0 and 0.2.1 added a C or X tag, removed in 0.2.2 because a lone letter confused people.
    public static func make(choice: MenuBarChoice, picked: ToolDisplay?) -> (title: String, tooltip: String) {
        // 0.2 had no "not connected" wording, so the chosen tool counts as connected here.
        let connected = (picked.map { [$0.tool] } ?? []) + (choice.tool.map { [$0] } ?? [])
        let state = MenuBarState.make(choice: choice, tools: picked.map { [$0] } ?? [], connected: connected)
        return (state.title, state.tooltip)
    }
}

// MARK: 0.2.1: one order for the menu bar and the popover, the compact popover, the footer

extension ToolDisplay {
    /// The "Highest of my tools" order: highest weekly percent (or first limit) first, a tool
    /// without numbers last, and ties in the usual order (Claude Code, then Codex).
    public static func highestFirst(_ tools: [ToolDisplay]) -> [ToolDisplay] {
        let rank = { (t: ToolDisplay) in Tool.allCases.firstIndex(of: t.tool) ?? 0 }
        return tools.sorted { a, b in
            a.weeklyPercent != b.weeklyPercent ? a.weeklyPercent > b.weeklyPercent : rank(a) < rank(b)
        }
    }

    /// The rows this tool gets in the compact (two-tool) popover: its weekly row (or its first
    /// limit), then any other limit at 75% or more, the same point where its bar turns amber.
    /// A limit whose reset has passed shows no percent, so it is never added.
    public var compactRows: [LimitRow] {
        guard let primary = display.primary else { return [] }
        return [primary] + display.rows.filter { $0.id != primary.id && $0.percent != nil && $0.level != .normal }
    }
}

extension MenuBarChoice {
    /// The popover's order: the tool the menu bar shows comes first, so the two never disagree.
    /// The rest follow the "Highest of my tools" order.
    public func popoverOrder(_ tools: [ToolDisplay]) -> [ToolDisplay] {
        let ordered = ToolDisplay.highestFirst(tools)
        guard let top = pick(from: tools) else { return ordered }
        return [top] + ordered.filter { $0.tool != top.tool }
    }

    /// The popover's blocks, top to bottom (0.3).
    public func popoverPlan(tools: [ToolDisplay], waiting: [Tool]) -> PopoverPlan {
        let lifted = tool.flatMap { waiting.contains($0) ? $0 : nil }
        let rest = Tool.allCases.filter { waiting.contains($0) && $0 != lifted }
        return PopoverPlan(pinnedWaiting: lifted, tools: popoverOrder(tools), waiting: rest,
                           showsPicker: self != .highest || tools.count + waiting.count >= 2)
    }
}

/// The popover's tool blocks in order: the pinned tool first even while it is waiting for
/// numbers, then the tools with numbers, then the other waiting tools.
public struct PopoverPlan: Equatable, Sendable {
    /// The pinned tool, when it is connected but has no numbers yet. It is the top row.
    public var pinnedWaiting: Tool?
    /// Tools with numbers: the menu bar's tool first, then the "Highest of my tools" order.
    public var tools: [ToolDisplay]
    /// The other connected tools without numbers, in the usual order.
    public var waiting: [Tool]
    /// Whether the rows get their marks and the "Highest of my tools" control: with two or more
    /// connected tools, or whenever a tool is pinned (so a pin can always be undone here).
    public var showsPicker: Bool

    public init(pinnedWaiting: Tool?, tools: [ToolDisplay], waiting: [Tool], showsPicker: Bool) {
        self.pinnedWaiting = pinnedWaiting
        self.tools = tools
        self.waiting = waiting
        self.showsPicker = showsPicker
    }
}

/// What a tool's watcher is doing, for the popover's footer.
public enum WatchStatus: Equatable, Sendable {
    case starting
    case watching
    /// Not watching, with the reason in plain words.
    case problem(String)
}

/// One line of the popover's footer.
public struct WatcherLine: Equatable, Sendable {
    public var text: String
    /// False when the line reports a problem (it gets the warning icon).
    public var ok: Bool

    public init(text: String, ok: Bool) {
        self.text = text
        self.ok = ok
    }
}

/// The popover's footer: one line naming every connected tool that is being watched, and a line
/// of its own for each one that isn't (problems first, so they're seen).
public enum WatcherSummary {
    /// Codex's folder is missing (Codex isn't installed yet) or macOS wouldn't watch it.
    public static let codexNotFound = "its folder isn't there or can't be watched"
    /// Codex is connected but its watcher was stopped.
    public static let codexStopped = "open Settings and click Check Again"

    /// The same words for any tool whose folder is watched (Codex, Grok).
    public static let folderMissing = codexNotFound
    public static let stopped = codexStopped

    /// `tools` are the connected tools, with one watcher status per tool (0.3). With none
    /// connected, Claude Code's watcher is the one setup waits on. A connected tool with no
    /// status given counts as not watched, never as watched.
    public static func lines(tools: [Tool], status: [Tool: WatchStatus]) -> [WatcherLine] {
        let shown = tools.isEmpty ? [Tool.claudeCode] : Tool.allCases.filter(tools.contains)
        var out: [WatcherLine] = []
        var watching: [String] = []
        for tool in shown {
            switch status[tool] ?? .problem(stopped) {
            case .watching: watching.append(tool.displayName)
            case .starting: out.append(WatcherLine(text: "Starting to watch \(tool.displayName)…", ok: false))
            case .problem(let why): out.append(WatcherLine(text: "Not watching \(tool.displayName): \(why)", ok: false))
            }
        }
        if watching.count == 1 {
            // One tool: the same words as 0.2.0.
            out.append(WatcherLine(text: "Watching for new numbers from \(watching[0])", ok: true))
        } else if watching.count > 1 {
            // Short enough for one line in the popover: "Watching Claude Code, Codex and Grok".
            let names = watching.dropLast().joined(separator: ", ") + " and " + watching.last!
            out.append(WatcherLine(text: "Watching \(names)", ok: true))
        }
        return out
    }

    /// The two-tool form from 0.2, kept for its callers and tests.
    public static func lines(tools: [Tool], claudeCode: WatchStatus, codex: WatchStatus) -> [WatcherLine] {
        lines(tools: tools, status: [.claudeCode: claudeCode, .codex: codex])
    }
}

// MARK: 0.2.2: the popover's "As of" lines

/// Which "As of" lines the compact popover shows.
public struct AsOfPlan: Equatable, Sendable {
    /// The shared line's numbers (time and freshness), or nil when there are no tools.
    public var shared: UsageDisplay?
    /// Tools that get a line of their own under their rows.
    public var separate: Set<Tool>

    public init(shared: UsageDisplay?, separate: Set<Tool>) {
        self.shared = shared
        self.separate = separate
    }
}

extension ToolDisplay {
    /// The compact popover's "As of" lines (DECISIONS D180). The shared line covers the tools
    /// as fresh as the freshest one, and shows the oldest time among them, so it is never fresher
    /// than any number it covers. A tool at a worse level (read 30 minutes ago or more, or 6
    /// hours ago or more) gets its own time, so the shared time never speaks for a tool nobody
    /// has used lately. The levels decide only which time is shown, never a colour.
    public static func asOfPlan(_ tools: [ToolDisplay]) -> AsOfPlan {
        func level(_ f: Freshness) -> Int {
            switch f {
            case .fresh: 0
            case .stale: 1
            case .veryStale: 2
            }
        }
        guard let best = tools.map({ level($0.display.freshness) }).min() else { return AsOfPlan(shared: nil, separate: []) }
        let covered = tools.filter { level($0.display.freshness) == best }
        let separate = Set(tools.filter { level($0.display.freshness) > best }.map(\.tool))
        return AsOfPlan(shared: covered.min { $0.display.updatedAt < $1.display.updatedAt }?.display, separate: separate)
    }
}

// MARK: 0.2.3: the medium widget's All tools "As of" line

/// The medium widget's one bottom line with the popover's rule (D180, D186, D187):
/// "As of 9:29 PM · Codex 8:21 PM". Orange is only for a tool without current numbers (1.0.1).
public struct WidgetAsOfLine: Equatable, Sendable {
    /// One older tool's part.
    public struct Older: Equatable, Sendable {
        public var tool: Tool
        public var time: String
        public var day: String?
        /// True draws this part in orange: the tool has no current numbers (`NumbersWarning`).
        public var warning = false
    }

    /// The shared "As of" (time and freshness), or nil when there are no tools.
    public var shared: UsageDisplay?
    public var older: [Older]
    /// True draws the shared time in orange: the tools it covers have no current numbers.
    public var sharedWarning: Bool { shared.map { NumbersWarning.applies(to: $0) } ?? false }

    /// What VoiceOver reads for the whole line. Only a part drawn as a warning gets the note.
    public var spokenText: String {
        var parts = shared.map { [sharedWarning ? "\($0.asOfText), \(NumbersWarning.spokenNote)" : $0.asOfText] } ?? []
        parts += older.map { "\($0.tool.displayName) as of \($0.time)" + ($0.warning ? ", \(NumbersWarning.spokenNote)" : "") }
        return parts.joined(separator: ". ")
    }

    /// How many shorter versions there are (0 is the full line).
    public static let levels = 3

    /// The same split as the popover's footer: the shared time covers the tools with current
    /// numbers that are as fresh as the freshest one (the oldest of their times). Every other
    /// tool adds its own name and time, in the tools' order: grey when it is only behind, orange
    /// when it has no current numbers (`NumbersWarning`, 1.0.1). When no tool has current
    /// numbers, the shared time covers them all the same way, in orange.
    public static func make(_ tools: [ToolDisplay]) -> WidgetAsOfLine {
        let current = tools.filter(\.hasCurrentNumbers)
        let covered = current.isEmpty ? tools : current
        let plan = ToolDisplay.asOfPlan(covered)
        let older = tools.filter { t in plan.separate.contains(t.tool) || !covered.contains { $0.tool == t.tool } }
            .map { Older(tool: $0.tool, time: $0.display.asOfTime, day: $0.display.asOfDay, warning: NumbersWarning.applies(to: $0.display)) }
        return WidgetAsOfLine(shared: plan.shared, older: older)
    }

    /// Each older tool's part, from longest (level 0) to shortest: "Codex Mon 9:01 PM", then
    /// "Codex Mon" (a time today stays, since it is all there is to say), then just "Codex".
    /// The widget picks the longest that fits, so the line is never cut off.
    public func olderTexts(level: Int) -> [String] {
        older.map { o in
            let name = o.tool.displayName
            switch level {
            case ..<1: return "\(name) \(o.time)"
            case 1: return "\(name) \(o.day ?? o.time)"
            default: return name
            }
        }
    }
}
