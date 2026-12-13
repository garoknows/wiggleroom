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

    /// Settings' "Show: One number / Two numbers". Going back to one drops the right pick.
    public var showsTwoNumbers: Bool {
        get { menuBarRight != nil }
        set { menuBarSetup = newValue ? menuBarSetup.showingTwo(connected: connectedTools) : menuBarSetup.showingOne() }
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
    }

    /// A pick from the popover (a click on a row or its mark): the left number. Picking the
    /// tool that is on the right swaps the two sides.
    public func pickMenuBar(_ choice: MenuBarChoice) {
        menuBarSetup = menuBarSetup.picking(choice, side: .left)
    }

    /// One press of Tab (or an arrow key) in the popover: moves that side's pick to the next
    /// choice that has a number to show, and saves it. Returns what VoiceOver should say, or
    /// nil when nothing changed (nowhere else to go, or no right side).
    @discardableResult
    public func stepMenuBar(side: MenuBarSide, forward: Bool) -> String? {
        let offersHighest = popoverPlan.showsPicker
        // Tab only stops where there is a number to show (0.3.1).
        guard let next = MenuBarCycle.step(menuBarSetup, side: side, forward: forward, offersHighest: offersHighest, connected: connectedTools, tools: toolDisplays) else { return nil }
        menuBarSetup = next
        return MenuBarAnnouncement.text(setup: next, side: side, tools: toolDisplays, connected: connectedTools)
    }
}

/// The real sizes of Wiggleroom's windows, in one place so the app, the renders and the layout
/// tests all use the same numbers.
public enum WindowSizes {
    public static let setup = CGSize(width: 620, height: 720)
    /// Settings is this wide. It is as tall as its content, up to this height, and then scrolls.
    public static let settings = CGSize(width: 500, height: 640)
    public static let popoverWidth: CGFloat = 320
    /// The popover's margin on every side, and the gap between its footer's parts.
    public static let popoverMargin: CGFloat = 16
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
