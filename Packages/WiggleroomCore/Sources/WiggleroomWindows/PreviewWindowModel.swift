import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// A stand-in for the app's model with invented numbers and no side effects: every action does
/// nothing. The docs renders and the layout tests use it to draw the real windows.
@MainActor
public final class PreviewWindowModel: WindowModel {
    @Published public var connection: ClaudeSettingsEditor.Status
    @Published public var lastMessage: String?
    @Published public var canShareWithWidget: Bool
    @Published public var display: UsageDisplay?
    @Published public var isWatching = true
    @Published public var notificationsAllowed: Bool?
    @Published public var launchAtLogin = true
    @Published public var alerts: AlertSettings = .default
    @Published public var showMenuBar = true
    @Published public var menuBarChoice: MenuBarChoice = .default
    @Published public var menuBarRight: MenuBarChoice?
    @Published public var popoverOrder: MenuBarChoice?
    @Published public var popoverRows: [Tool] = []
    @Published public var pillOrder: [Tool] = []
    @Published public var popoverCursor: MenuBarChoice?
    /// How many times Check Again was asked for (the tests read it).
    public private(set) var checkAgainCount = 0
    public private(set) var quitCount = 0
    @Published public var codexConnected = false
    @Published public var codexInstalled = true
    @Published public var codexStatusText = "Not connected"
    @Published public var codexDisplay: UsageDisplay?
    @Published public var codexWatching = true
    @Published public var grokConnected = false
    @Published public var grokInstalled = true
    @Published public var grokStatusText = "Not connected"
    @Published public var grokDisplay: UsageDisplay?
    @Published public var grokWatching = true
    public var setupDone = false
    public let version = "1.0.0 (9)"

    public init(connection: ClaudeSettingsEditor.Status = .notConnected(hasOtherStatusLine: false),
                lastMessage: String? = nil, canShareWithWidget: Bool = true,
                display: UsageDisplay? = nil, notificationsAllowed: Bool? = true) {
        self.connection = connection
        self.lastMessage = lastMessage
        self.canShareWithWidget = canShareWithWidget
        self.display = display
        self.notificationsAllowed = notificationsAllowed
    }

    public var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }
    /// True draws the "Update Connection" state (the app was moved).
    public var connectedElsewhere = false
    public var cardContent: CardContent { display.map { .usage($0) } ?? .empty }
    public var toolDisplays: [ToolDisplay] {
        var out: [ToolDisplay] = []
        if let display { out.append(ToolDisplay(tool: .claudeCode, display: display)) }
        if codexConnected, let codexDisplay { out.append(ToolDisplay(tool: .codex, display: codexDisplay)) }
        if grokConnected, let grokDisplay { out.append(ToolDisplay(tool: .grok, display: grokDisplay)) }
        return ToolDisplay.closestFirst(out)
    }
    public var connectedTools: [Tool] {
        (isConnected || display != nil ? [Tool.claudeCode] : []) + (codexConnected ? [.codex] : []) + (grokConnected ? [.grok] : [])
    }

    public var watcherLines: [WatcherLine] {
        WatcherSummary.lines(tools: connectedTools, status: [
            .claudeCode: isWatching ? .watching : .problem("the data folder can't be read"),
            .codex: codexWatching ? .watching : .problem(WatcherSummary.codexNotFound),
            .grok: grokWatching ? .watching : .problem(WatcherSummary.folderMissing),
        ])
    }

    public func connect() {}
    public func disconnect() {}
    public func refreshConnection() {}
    public func refreshNotificationPermission() {}
    public func setLaunchAtLogin(_ on: Bool) {}
    public func revealDataFile() {}
    public func deleteAllData() {}
    public func openNotificationSettings() {}
    public func quit() { quitCount += 1 }
    public func connectCodex() {}
    public func disconnectCodex() {}
    public func checkCodexAgain() {}
    public func connectGrok() {}
    public func disconnectGrok() {}
    public func checkGrokAgain() {}
    public func checkAgain() { checkAgainCount += 1 }
}

/// Invented situations for the renders and the layout tests, all at one fixed moment:
/// Thursday Jan 14, 2027, 2:45 PM in Las Vegas, 12-hour clock.
@MainActor
public enum PreviewStates {
    public static let timeZone = TimeZone(identifier: "America/Los_Angeles")!
    public static let now: Date = {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        return cal.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 14, minute: 45))!
    }()
    public static let context = DisplayContext(now: now, timeZone: timeZone, clock: .twelveHour)

    /// A plan with both limits (5-hour session and weekly).
    public static var bothLimits: UsageDisplay {
        UsageFormatter.display(SampleData.snapshot(now: now, timeZone: timeZone, age: 4 * 60), context: context)
    }

    /// A plan that reports only the weekly limit.
    public static var weeklyOnly: UsageDisplay {
        var s = SampleData.snapshot(now: now, timeZone: timeZone, age: 3 * 60)
        s.limits.removeFirst()
        return UsageFormatter.display(s, context: context)
    }

    /// Invented Codex numbers: 5-hour 12%, this week 64%.
    public static var codexUsage: UsageSnapshot {
        UsageSnapshot(updatedAt: now.addingTimeInterval(-2 * 60), limits: [
            LimitWindow(id: LimitKind.session, usedPercent: 12, resetsAt: now.addingTimeInterval(2 * 3600 + 15 * 60), label: "5-hour", windowMinutes: 300),
            LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: SampleData.snapshot(now: now, timeZone: timeZone).limits[1].resetsAt, label: "This week", windowMinutes: 10080),
        ])
    }

    public static var codex: UsageDisplay { UsageFormatter.display(codexUsage, context: context) }

    /// Invented Codex numbers from 70 minutes ago (stale), next to fresh Claude Code numbers.
    public static var codexOld: UsageDisplay {
        var s = codexUsage
        s.updatedAt = now.addingTimeInterval(-70 * 60)
        return UsageFormatter.display(s, context: context)
    }

    /// Invented Codex numbers last read 12 days ago: its weekly limit has reset since, so it
    /// has no current numbers (0.3.1). Read Jan 2, weekly reset Jan 9; "now" is Jan 14.
    public static var codexStale: UsageDisplay {
        let read = now.addingTimeInterval(-12 * 86400 - 5 * 3600)
        return UsageFormatter.display(UsageSnapshot(updatedAt: read, limits: [
            LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: read.addingTimeInterval(7 * 86400), label: "This week", windowMinutes: 10080),
        ]), context: context)
    }

    /// Invented Codex numbers with the 5-hour limit at 82% (amber), so the compact popover adds its row.
    public static var codexWarning: UsageDisplay {
        var s = codexUsage
        s.limits[0].usedPercent = 82
        return UsageFormatter.display(s, context: context)
    }

    /// Invented Grok numbers: this week 27%, read 6 minutes ago (one weekly limit, like the real cache).
    public static var grokUsage: UsageSnapshot {
        UsageSnapshot(updatedAt: now.addingTimeInterval(-6 * 60), limits: [
            LimitWindow(id: LimitKind.weekly, usedPercent: 27, resetsAt: now.addingTimeInterval(3 * 86400 + 5 * 3600), label: "This week", windowMinutes: 10080),
        ])
    }

    public static var grok: UsageDisplay { UsageFormatter.display(grokUsage, context: context) }

    /// Invented Grok numbers from 70 minutes ago (stale), next to fresher tools.
    public static var grokOld: UsageDisplay {
        var s = grokUsage
        s.updatedAt = now.addingTimeInterval(-70 * 60)
        return UsageFormatter.display(s, context: context)
    }

    /// Claude Code, Codex and Grok all connected with numbers.
    public static func threeTools(grok grokDisplay: UsageDisplay? = PreviewStates.grok) -> PreviewWindowModel {
        let claude = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: helper, previous: "bash ~/.claude/statusline.sh"))
        let m = PreviewWindowModel(connection: claude, display: bothLimits)
        m.codexConnected = true
        m.codexDisplay = codex
        m.codexStatusText = "Connected"
        m.grokConnected = true
        m.grokDisplay = grokDisplay
        m.grokStatusText = grokDisplay == nil ? GrokStatusText.waiting : "Connected"
        return m
    }

    /// The longest message Connect can show, with a long file path that has no spaces to wrap at.
    public static let longConnectMessage = "Connected. Wiggleroom replaced the Headroom preview in your status line setting. Your own status line still runs after Wiggleroom. A backup of your previous settings is at ~/Library/Application_Support/io.github.garoknows.wiggleroom/settings-backups/settings-2027-01-14T22-45-00Z-an-invented-very-long-file-name.json."

    static let helper = "/Applications/Wiggleroom.app/Contents/MacOS/wiggleroom-statusline"

    /// The window states worth looking at, by name.
    /// Tools connected: 0 ("first-run"), 1 ("connected", Claude Code only), 2 ("two-tools"),
    /// plus Codex missing and the longest Codex message.
    public static func models() -> [(String, PreviewWindowModel)] {
        let claude = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: helper, previous: "bash ~/.claude/statusline.sh"))
        let firstRun = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil, notificationsAllowed: nil)
        let one = PreviewWindowModel(connection: claude, lastMessage: longConnectMessage, display: weeklyOnly)
        let two = PreviewWindowModel(connection: claude, display: bothLimits)
        two.codexConnected = true
        two.codexDisplay = codex
        two.codexStatusText = "Connected"
        two.menuBarChoice = .highest
        let noCodex = PreviewWindowModel(connection: claude, display: weeklyOnly)
        noCodex.codexInstalled = false
        noCodex.codexStatusText = CodexStatusText.notFound
        let unsigned = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: true), canShareWithWidget: false,
                                          display: bothLimits, notificationsAllowed: false)
        unsigned.codexConnected = true
        unsigned.codexStatusText = CodexStatusText.noPlanLimits
        // 0.2.2: Codex's numbers over an hour old, and Codex connected but not watched.
        let codexOld = PreviewWindowModel(connection: claude, display: bothLimits)
        codexOld.codexConnected = true
        codexOld.codexDisplay = PreviewStates.codexOld
        codexOld.codexStatusText = "Connected"
        let notWatched = PreviewWindowModel(connection: claude, display: bothLimits)
        notWatched.codexConnected = true
        notWatched.codexDisplay = codex
        notWatched.codexWatching = false
        notWatched.codexStatusText = "Connected, but not watching. Click Check Again."
        return [("first-run", firstRun), ("connected", one), ("two-tools", two), ("two-tools-codex-old", codexOld),
                ("codex-not-watched", notWatched), ("codex-not-found", noCodex), ("unsigned-alerts-off", unsigned)]
    }
}
