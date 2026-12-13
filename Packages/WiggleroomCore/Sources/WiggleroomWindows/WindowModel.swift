import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// What the setup window, the Settings window and the menu bar popover read and do.
/// The app's AppModel provides the real one. The docs renders and the layout tests use an
/// invented one, so every window can be drawn and measured at its real size without the app.
@MainActor
public protocol WindowModel: ObservableObject {
    var connection: ClaudeSettingsEditor.Status { get }
    var isConnected: Bool { get }
    /// True when the setting points at a Wiggleroom in another place (the app was moved).
    var connectedElsewhere: Bool { get }
    var lastMessage: String? { get }
    /// False in unsigned builds, which have no App Group to share numbers with the widget.
    var canShareWithWidget: Bool { get }
    var display: UsageDisplay? { get }
    var cardContent: CardContent { get }
    /// Every connected tool's watcher: the popover's footer (0.2.1) and Settings' Status (0.2.2).
    var watcherLines: [WatcherLine] { get }
    var notificationsAllowed: Bool? { get }
    var launchAtLogin: Bool { get }
    var version: String { get }
    var alerts: AlertSettings { get set }
    var showMenuBar: Bool { get set }
    var setupDone: Bool { get set }
    /// The menu bar's pick. With two numbers it is the left one.
    var menuBarChoice: MenuBarChoice { get set }
    /// The right pick, or nil when the menu bar shows one number (0.3.0).
    var menuBarRight: MenuBarChoice? { get set }
    /// The pick the popover's rows were ordered by when it last opened, so the rows hold still
    /// while it is open. Nil (the renders and the tests) orders by the pick itself.
    var popoverOrder: MenuBarChoice? { get set }
    /// The tools with numbers in the order their rows had when the popover last opened, so new
    /// numbers don't move the rows while it is open either. Empty orders afresh.
    var popoverRows: [Tool] { get set }
    /// The tool pills that are on, the one turned on longest ago first (the UI spec of Dec 12).
    var pillOrder: [Tool] { get set }
    /// The row the arrow keys are on in the popover, or nil before any key is pressed.
    var popoverCursor: MenuBarChoice? { get set }

    // Codex (0.2)
    var codexConnected: Bool { get }
    var codexInstalled: Bool { get }
    var codexStatusText: String { get }
    // Grok (0.3)
    var grokConnected: Bool { get }
    /// True when Grok Bot's folder is on this Mac.
    var grokInstalled: Bool { get }
    var grokStatusText: String { get }
    /// Every connected tool with numbers, closest to a limit first.
    var toolDisplays: [ToolDisplay] { get }
    /// Connected tools, with or without numbers yet.
    var connectedTools: [Tool] { get }

    func connect()
    func disconnect()
    func refreshConnection()
    func refreshNotificationPermission()
    func setLaunchAtLogin(_ on: Bool)
    func revealDataFile()
    func deleteAllData()
    func openNotificationSettings()
    func quit()
    func connectCodex()
    func disconnectCodex()
    func checkCodexAgain()
    func connectGrok()
    func disconnectGrok()
    func checkGrokAgain()
    /// Reads every tool's numbers again now (Command-R in the popover and in Settings).
    func checkAgain()
}

extension WindowModel {
    /// The menu bar's one or two picks as one value.
    public var menuBarSetup: MenuBarSetup {
        get { MenuBarSetup(left: menuBarChoice, right: menuBarRight) }
        set {
            if menuBarChoice != newValue.left { menuBarChoice = newValue.left }
            if menuBarRight != newValue.right { menuBarRight = newValue.right }
        }
    }

    /// Connected tools that have no numbers yet.
    public var waitingTools: [Tool] {
        connectedTools.filter { t in !toolDisplays.contains { $0.tool == t } }
    }

    /// The popover's blocks, in the order they had when it opened.
    public var popoverPlan: PopoverPlan {
menuBarChoice.popoverPlan(tools: toolDisplays, waiting: waitingTools, orderedBy: popoverOrder, right: menuBarRight, rows: popoverRows)
    }

    /// Call just before the popover is shown: the picked row goes to the top now, and the rows
    /// then hold still until the next opening.
    public func popoverWillOpen() {
        popoverOrder = menuBarChoice
        popoverRows = []
        popoverRows = popoverPlan.tools.map(\.tool)
        // No row has the cursor until a key is pressed.
        popoverCursor = nil
    }

    /// The Menu Bar pills, as one value. They are what the old "Show in the menu bar" switch,
    /// the pick and the right pick were, so settings saved by 0.3.0 carry over as they are.
    public var menuBarPills: MenuBarPills {
        get { MenuBarPills(shown: showMenuBar, setup: menuBarSetup, order: pillOrder) }
        set {
            if newValue.isShown { menuBarSetup = newValue.setup }
            if pillOrder != newValue.tools { pillOrder = newValue.tools }
            if showMenuBar != newValue.isShown { showMenuBar = newValue.isShown }
        }
    }

    /// A click on a tool's Menu Bar pill, in the popover or in Settings.
    public func toggleMenuBarPill(_ tool: Tool) {
        menuBarPills = menuBarPills.toggling(tool)
    }

    /// A click on Auto, in the popover or in Settings.
    public func toggleAuto() {
        menuBarPills = menuBarPills.togglingAuto()
    }

    /// A click on Settings' Off pill: hides the menu bar item (or, from Off, goes back to Auto).
    public func toggleOff() {
        menuBarPills = menuBarPills.togglingOff()
    }

    /// The popover's rows top to bottom, then the Auto pill: what the arrow keys walk.
    /// The list order is fixed: Claude Code, Codex, Grok.
    public var popoverChoices: [MenuBarChoice] {
        Tool.allCases.filter(connectedTools.contains).map(MenuBarChoice.tool) + [.highest]
    }

    /// Tab (or Shift-Tab) in the popover: moves the one-number pick to the next choice that
    /// has a number to show, in the fixed order Auto, Claude Code, Codex, Grok, and saves it.
    /// The cursor goes with it. Returns what VoiceOver should say, or nil when nothing changed.
    @discardableResult
    public func stepPick(forward: Bool) -> String? {
        let one = MenuBarSetup(left: menuBarPills.setup.left)
        guard let next = MenuBarCycle.step(one, side: .left, forward: forward, offersHighest: true, connected: connectedTools, tools: toolDisplays) else { return nil }
        menuBarPills = menuBarPills.picking(next.left)
        popoverCursor = next.left
        return MenuBarAnnouncement.text(setup: menuBarSetup, side: .left, tools: toolDisplays, connected: connectedTools)
    }

    /// The Down (or Up) arrow in the popover: moves the row cursor, and changes nothing else.
    public func moveCursor(forward: Bool) {
        let all = popoverChoices
        guard !all.isEmpty else { return }
        guard let now = popoverCursor, let i = all.firstIndex(of: now) else {
            popoverCursor = forward ? all.first : all.last
            return
        }
        popoverCursor = all[((i + (forward ? 1 : -1)) % all.count + all.count) % all.count]
    }

    /// Space or Return in the popover: toggles the pill of the row the cursor is on. Nothing
    /// without a cursor. Returns what VoiceOver should say.
    @discardableResult
    public func toggleCursorPill() -> String? {
        guard let cursor = popoverCursor else { return nil }
        let before = menuBarPills
        if let tool = cursor.tool { toggleMenuBarPill(tool) } else { toggleAuto() }
        // Nothing to say when the press changed nothing (Auto, already on).
        guard menuBarPills != before else { return nil }
        return MenuBarAnnouncement.text(pills: menuBarSetup, tools: toolDisplays, connected: connectedTools)
    }
}

/// The real sizes of Wiggleroom's windows, in one place so the app, the renders and the layout
/// tests all use the same numbers.
public enum WindowSizes {
    public static let setup = CGSize(width: 620, height: 720)
    /// Settings is this wide and as tall as its content, which never needs more than this
    /// height (a test measures every state, and the worst mix of them). It never scrolls.
    public static let settings = CGSize(width: 340, height: 560)
    public static let popoverWidth: CGFloat = 280
    /// The popover's margin on every side, and the gap between its parts.
    public static let popoverMargin: CGFloat = 12
    /// Settings' margin on every side, and the gap between its sections.
    public static let settingsMargin: CGFloat = 16
    /// One height for every Settings row, and one width for the buttons at its right end.
    public static let settingsRowHeight: CGFloat = 24
    /// One width for every button at the right of a section (1.0.0). Tools: Connect,
    /// Disconnect and Check Again. The other sections: Show How…, Quit and Open Settings, which
    /// are exactly as wide as Reveal and Delete… together with the 8 points between them.
    public static let toolsButtonWidth: CGFloat = 80
    public static let halfButtonWidth: CGFloat = 56
    public static let settingsButtonWidth: CGFloat = 2 * halfButtonWidth + 8
    /// One width for every dropdown in Settings, so their edges line up in a column. On the
    /// 8-point grid, and sized to the longest choice a closed dropdown shows ("Highest of my tools").
    public static let settingsDropdownWidth: CGFloat = 168
    /// The least room a Settings row gives its control, so a row with a switch is as tall as
    /// one with a button or a dropdown.
    public static let settingsControlHeight: CGFloat = 24
    /// One width for the buttons at the right of a Settings section's rows, by section. Each is
    /// on the 8-point grid and holds the section's longest title.
    public static let settingsButtonWidths: [String: CGFloat] = [
        "tools": 144, "alerts": 120, "general": 136, "data": 136, "about": 168,
    ]
}
