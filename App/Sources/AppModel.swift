import AppKit
import Combine
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows
import ServiceManagement
import UserNotifications
import WidgetKit

/// Everything the app's windows and menu show, and every action they can take.
@MainActor
final class AppModel: WindowModel {
    let paths = WiggleroomPaths.currentUser()
    /// The App Group folder shared with the widget. Nil in unsigned builds.
    let groupFolder = AppGroupFiles.folder()
    let defaults = UserDefaults.standard

    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var watcherState: UsageWatcher.State = .starting
    @Published private(set) var connection: ClaudeSettingsEditor.Status = .noSettingsFile
    @Published var lastMessage: String?
    @Published var lastBackup: URL?
    @Published private(set) var now = Date()
    @Published private(set) var notificationsAllowed: Bool?
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    @Published var showMenuBar: Bool { didSet { defaults.set(showMenuBar, forKey: Keys.menuBar); onMenuBarChange?(showMenuBar) } }
    @Published var menuBarChoice: MenuBarChoice { didSet { defaults.set(menuBarChoice.rawValue, forKey: Keys.menuBarChoice) } }
    /// The right number's pick, or nil for one number (0.3.0). Saved on every change, so a pick
    /// made with Tab survives a relaunch. Nothing is kept for it while one number is shown.
    @Published var menuBarRight: MenuBarChoice? {
        didSet {
            if let saved = MenuBarSetup(left: menuBarChoice, right: menuBarRight).savedRight {
                defaults.set(saved, forKey: Keys.menuBarRight)
            } else {
                defaults.removeObject(forKey: Keys.menuBarRight)
            }
        }
    }
    /// The pick the popover's rows were ordered by when it last opened.
    @Published var popoverOrder: MenuBarChoice?
    /// The rows' order at that moment, so new numbers don't move them while it is open.
    @Published var popoverRows: [Tool] = []
    /// The tool pills that are on, the one turned on longest ago first (the UI spec of Dec 12).
    /// Saved, so "a third pill turns off the oldest" still knows which is the oldest after a relaunch.
    @Published var pillOrder: [Tool] {
        didSet { defaults.set(MenuBarPills(tools: pillOrder, auto: false).savedOrder, forKey: Keys.pillOrder) }
    }
    /// The row the arrow keys are on in the popover.
    @Published var popoverCursor: MenuBarChoice?

    // Codex (0.2). Connecting is only an opt-in: nothing in Codex changes.
    @Published private(set) var codexConnected: Bool
    @Published private(set) var codexStatus: CodexStatus = .noSessions
    @Published private(set) var codexSnapshot: UsageSnapshot?
    @Published private(set) var codexWatcherState: CodexWatcher.State = .stopped
    let codexPaths = CodexPaths(home: WiggleroomPaths.currentUser().home)
    private var codexWatcher: CodexWatcher?

    // Grok (0.3). Connecting is only an opt-in: nothing in Grok or Grok Bot changes.
    @Published private(set) var grokConnected: Bool
    @Published private(set) var grokStatus: GrokStatus = .waiting
    @Published private(set) var grokSnapshot: UsageSnapshot?
    @Published private(set) var grokWatcherState: GrokWatcher.State = .stopped
    let grokPaths = GrokBotPaths(home: WiggleroomPaths.currentUser().home)
    private var grokWatcher: GrokWatcher?
    @Published var alerts: AlertSettings { didSet { saveAlerts() } }

    var onMenuBarChange: ((Bool) -> Void)?
    private var watcher: UsageWatcher?
    private var clock: Timer?

    enum Keys {
        static let menuBar = "showMenuBar"
        static let alerts = "alertSettings"
        static let alertRecord = "alertRecord"
        static let setupDone = "setupDone"
        static let menuBarChoice = "menuBarShows"
        static let menuBarRight = "menuBarShowsRight"
        static let pillOrder = "menuBarPillOrder"
        static let codexConnected = "codexConnected"
        static let grokConnected = "grokConnected"
    }

    init() {
        showMenuBar = defaults.bool(forKey: Keys.menuBar)   // off by default (PRD section 5)
        let stored = MenuBarSetup.stored(left: defaults.string(forKey: Keys.menuBarChoice), right: defaults.string(forKey: Keys.menuBarRight))
        // Settings saved by 0.3.0 carry over as pills (spec section 4): a picked tool is its one
        // pill, two numbers are two pills, "Highest of my tools" is Auto, and a menu bar item
        // that was switched off stays off. What the pills mean is what the menu bar shows.
        let pills = MenuBarPills(shown: defaults.bool(forKey: Keys.menuBar), setup: stored,
                                 order: MenuBarPills.turnOnOrder(from: defaults.string(forKey: Keys.pillOrder)))
        let setup = pills.isShown ? pills.setup : stored
        menuBarChoice = setup.left
        menuBarRight = setup.right
        pillOrder = pills.tools
        codexConnected = defaults.bool(forKey: Keys.codexConnected)   // off until the user connects
        grokConnected = defaults.bool(forKey: Keys.grokConnected)     // off until the user connects
        if let d = defaults.data(forKey: Keys.alerts), let a = try? JSONDecoder().decode(AlertSettings.self, from: d) {
            alerts = a
        } else {
            alerts = .default
        }
    }

    var setupDone: Bool {
        get { defaults.bool(forKey: Keys.setupDone) }
        set { defaults.set(newValue, forKey: Keys.setupDone) }
    }

    var connectionHelper: Connection { Connection(settingsURL: paths.claudeSettings, backupFolder: paths.backupFolder, executablePath: HelperLocation.executablePath) }

    func start() {
        let w = UsageWatcher(folder: paths.supportFolder)
        w.onChange = { [weak self] in self?.refresh() }
        w.onState = { [weak self] s in self?.watcherState = s }
        watcher = w
        w.start()
        watcherState = w.state
        refreshConnection()
        if codexConnected {
            codexSnapshot = CodexStore.load(paths: paths)
            startCodexWatcher()
        }
        if grokConnected {
            grokSnapshot = GrokStore.load(paths: paths)
            startGrokWatcher()
        }
        refresh()
        refreshCodex()
        refreshGrok()
        refreshNotificationPermission()
        // Once a minute: bars dim, resets pass, a tool falls behind the others. Cheap: nothing is read from disk.
        clock = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.now = Date() }
        }
    }

    // MARK: Numbers

    /// Reads the status line program's file, keeps the best good data, hands it to the widget.
    func refresh() {
        now = Date()
        // Temp files a cancelled status line run left behind.
        SecureFile.removeStaleTempFiles(in: paths.supportFolder, olderThan: 60)
        let fromScript = SecureFile.readSmallFile(paths.usageFile).flatMap(UsageSnapshot.decode)
        let fromGroup = groupFolder.flatMap { AppGroupFiles.readSnapshot(in: $0, now: now) }
        // Never replace good data with bad or older data (lesson 12).
        var best = snapshot ?? fromGroup
        if SnapshotPolicy.shouldReplace(current: best, with: fromScript, now: now) { best = fromScript }
        if let best, !SnapshotPolicy.isPlausible(best, now: now) { return }
        if best != snapshot { snapshot = best }
        publishToWidget()
        evaluateAlerts()
    }

    /// A connected tool's numbers, or nil. The switch has no catch-all case, so the compiler
    /// refuses a tool added later until it is handled here.
    func usage(of tool: Tool) -> UsageSnapshot? {
        switch tool {
        case .claudeCode: snapshot
        case .codex: codexConnected ? codexSnapshot : nil
        case .grok: grokConnected ? grokSnapshot : nil
        }
    }

    /// Every connected tool that has numbers: the one list the widgets and the alerts both use.
    var toolSnapshots: [ToolSnapshot] {
        Tool.allCases.compactMap { tool in usage(of: tool).map { ToolSnapshot(tool: tool, usage: $0) } }
    }

    /// Hands every connected tool's numbers to the widget (and 0.1's file for Claude Code).
    func publishToWidget() {
        guard let folder = groupFolder else { return }
        if AppGroupFiles.publishTools(toolSnapshots, to: folder, now: now) { WidgetCenter.shared.reloadAllTimelines() }
    }

    // MARK: Codex

    /// Runs the Codex reader. New good numbers replace the old ones; a failed read never does
    /// (lesson 12), so a format change keeps the last numbers and lets "as of" go stale.
    func refreshCodex() {
        guard codexConnected else { return }
        now = Date()
        let reading = CodexReader.read(paths: codexPaths, now: now)
        codexStatus = reading.status
        if let usage = reading.usage, SnapshotPolicy.shouldReplace(current: codexSnapshot, with: usage, now: now) {
            codexSnapshot = usage
            try? CodexStore.save(usage, paths: paths)
        }
        publishToWidget()
        evaluateAlerts()
    }

    func connectCodex() {
        codexConnected = true
        defaults.set(true, forKey: Keys.codexConnected)
        startCodexWatcher()
        refreshCodex()
    }

    /// Stops watching, and removes Codex's numbers from Wiggleroom and the widget.
    /// Nothing in Codex's own folder is touched.
    func disconnectCodex() {
        codexWatcher?.stop()
        codexWatcher = nil
        codexWatcherState = .stopped
        codexConnected = false
        defaults.set(false, forKey: Keys.codexConnected)
        // A disconnected tool loses its Menu Bar pill.
        menuBarPills = menuBarPills.removing(.codex)
        codexSnapshot = nil
        CodexStore.remove(paths: paths)
        publishToWidget()
    }

    /// Command-R: reads every tool's numbers again now, and starts any watcher that had stopped.
    func checkAgain() {
        watcher?.arm()
        refreshConnection()
        refresh()
        if codexConnected { checkCodexAgain() }
        if grokConnected { checkGrokAgain() }
    }

    /// "Check again" after installing Codex.
    func checkCodexAgain() {
        codexWatcher?.arm()
        if codexConnected { refreshCodex() } else { objectWillChange.send() }
    }

    var codexInstalled: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: codexPaths.codexFolder.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func startCodexWatcher() {
        let w = codexWatcher ?? CodexWatcher(paths: codexPaths)
        w.onChange = { [weak self] in self?.refreshCodex() }
        w.onState = { [weak self] s in self?.codexWatcherState = s }
        codexWatcher = w
        w.start()
        codexWatcherState = w.state
    }

    var codexDisplay: UsageDisplay? {
        codexSnapshot.map { UsageFormatter.display($0, context: DisplayContext(now: now)) }
    }

    // MARK: Grok

    /// Runs the Grok reader. New good numbers replace the old ones; a failed read never does
    /// (lesson 12), so a format change keeps the last numbers and lets "as of" go stale.
    func refreshGrok() {
        guard grokConnected else { return }
        now = Date()
        let reading = GrokBotCacheReader.read(paths: grokPaths, now: now)
        if reading.status != grokStatus { grokStatus = reading.status }
        let kept = GrokPolicy.keep(current: grokSnapshot, reading: reading, now: now)
        if kept != grokSnapshot {
            grokSnapshot = kept
            if let kept { try? GrokStore.save(kept, paths: paths) } else { GrokStore.remove(paths: paths) }
        }
        publishToWidget()
        evaluateAlerts()
    }

    func connectGrok() {
        grokConnected = true
        defaults.set(true, forKey: Keys.grokConnected)
        startGrokWatcher()
        refreshGrok()
    }

    /// Stops watching, and removes Grok's numbers from Wiggleroom and the widget.
    /// Nothing in Grok Bot's own folder is touched.
    func disconnectGrok() {
        grokWatcher?.stop()
        grokWatcher = nil
        grokWatcherState = .stopped
        grokConnected = false
        defaults.set(false, forKey: Keys.grokConnected)
        menuBarPills = menuBarPills.removing(.grok)
        grokSnapshot = nil
        grokStatus = .waiting
        GrokStore.remove(paths: paths)
        publishToWidget()
    }

    /// "Check again" after installing Grok Bot.
    func checkGrokAgain() {
        grokWatcher?.arm()
        if grokConnected { refreshGrok() } else { objectWillChange.send() }
    }

    var grokInstalled: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: grokPaths.appFolder.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func startGrokWatcher() {
        let w = grokWatcher ?? GrokWatcher(paths: grokPaths)
        w.onChange = { [weak self] in self?.refreshGrok() }
        w.onState = { [weak self] s in self?.grokWatcherState = s }
        grokWatcher = w
        w.start()
        grokWatcherState = w.state
    }

    var grokDisplay: UsageDisplay? {
        grokSnapshot.map { UsageFormatter.display($0, context: DisplayContext(now: now)) }
    }

    var grokStatusText: String {
        GrokStatusText.text(connected: grokConnected, installed: grokInstalled, status: grokStatus,
                            watching: grokWatcherState == .watching, hasNumbers: grokSnapshot != nil)
    }

    /// Every connected tool with numbers, closest to a limit first.
    var toolDisplays: [ToolDisplay] {
        var out: [ToolDisplay] = []
        if let d = display { out.append(ToolDisplay(tool: .claudeCode, display: d)) }
        if codexConnected, let d = codexDisplay { out.append(ToolDisplay(tool: .codex, display: d)) }
        if grokConnected, let d = grokDisplay { out.append(ToolDisplay(tool: .grok, display: d)) }
        return ToolDisplay.closestFirst(out)
    }

    var connectedTools: [Tool] {
        var out: [Tool] = []
        if isConnected || snapshot != nil { out.append(.claudeCode) }
        if codexConnected { out.append(.codex) }
        if grokConnected { out.append(.grok) }
        return out
    }

    var codexStatusText: String {
        CodexStatusText.text(connected: codexConnected, installed: codexInstalled, status: codexStatus,
                             watching: codexWatcherState == .watching, hasNumbers: codexSnapshot != nil)
    }

    var display: UsageDisplay? {
        snapshot.map { UsageFormatter.display($0, context: DisplayContext(now: now)) }
    }

    var cardContent: CardContent {
        if let d = display { return .usage(d) }
        return .empty
    }

    // MARK: Claude Code connection

    func refreshConnection() {
        connection = connectionHelper.status()
    }

    /// True when the setting points at a Wiggleroom in another place (the app was moved).
    var connectedElsewhere: Bool {
        if case .connected(let c) = connection { return c.executablePath != HelperLocation.executablePath }
        return false
    }

    var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }

    func connect() {
        report(connectionHelper.connect())
    }

    func disconnect() {
        report(connectionHelper.disconnect())
    }

    private func report(_ outcome: Connection.Outcome) {
        switch outcome {
        case .done(let summary, let backup):
            lastMessage = backup.map { "\(summary) A backup of your previous settings is at \($0.path)." } ?? summary
            lastBackup = backup
        case .refused(let why):
            lastMessage = why
        }
        refreshConnection()
    }

    // MARK: Alerts

    private func saveAlerts() {
        if let d = try? JSONEncoder().encode(alerts) { defaults.set(d, forKey: Keys.alerts) }
        // Ask macOS for permission only when alerts are on and the user hasn't been asked yet.
        if alerts.enabled && notificationsAllowed == nil { requestNotificationPermission() }
    }

    /// Alerts are only planned (and recorded as sent) when macOS will actually show them, so a
    /// week's alert isn't marked as sent while notifications are still off.
    func evaluateAlerts() {
        guard notificationsAllowed == true else { return }
        let record = defaults.data(forKey: Keys.alertRecord).flatMap { try? JSONDecoder().decode(AlertRecord.self, from: $0) } ?? AlertRecord()
        let result = AlertPlanner.evaluate(tools: toolSnapshots, settings: alerts, record: record, now: Date())
        if result.record != record, let d = try? JSONEncoder().encode(result.record) { defaults.set(d, forKey: Keys.alertRecord) }
        for alert in result.alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body(context: DisplayContext(now: Date()))
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.identifier, content: content, trigger: nil))
        }
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            Task { @MainActor in
                self.notificationsAllowed = granted
                self.evaluateAlerts()
            }
        }
    }

    func refreshNotificationPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status = settings.authorizationStatus
            Task { @MainActor in
                self.notificationsAllowed = status == .notDetermined ? nil : (status == .authorized || status == .provisional)
                if status == .notDetermined && self.alerts.enabled && self.setupDone {
                    // Alerts are on by default, so ask once even if the toggle was never touched.
                    self.requestNotificationPermission()
                } else {
                    self.evaluateAlerts()
                }
            }
        }
    }

    // MARK: Login item

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastMessage = "macOS didn't change the login setting: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Data

    func revealDataFile() {
        let target = FileManager.default.fileExists(atPath: paths.usageFile.path) ? paths.usageFile : paths.supportFolder
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    /// Disconnects (so the file isn't recreated), then removes every file Wiggleroom made.
    func deleteAllData() {
        var notes: [String] = []
        if isConnected {
            switch connectionHelper.disconnect() {
            case .done(let summary, _): notes.append(summary)
            case .refused(let why): notes.append(why)
            }
        }
        if codexConnected { disconnectCodex() }
        if grokConnected { disconnectGrok() }
        let problems = DataEraser.eraseAll(paths: paths, appGroupFolder: groupFolder)
        if let id = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: id) }
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        snapshot = nil
        WidgetCenter.shared.reloadAllTimelines()
        showMenuBar = false
        menuBarChoice = .default
        menuBarRight = nil
        pillOrder = []
        alerts = .default
        notes.append(problems.isEmpty ? "All Wiggleroom data was deleted." : "Some files couldn't be deleted: \(problems.joined(separator: "; ")).")
        lastMessage = notes.joined(separator: " ")
        refreshConnection()
        watcher?.arm()
    }

    // MARK: Status text


    /// The popover's footer: one line for the watched tools, one per tool that isn't watched.
    var watcherLines: [WatcherLine] {
        let claude: WatchStatus = switch watcherState {
        case .starting: .starting
        case .watching: .watching
        case .problem(let why): .problem(why)
        }
        let codex: WatchStatus = switch codexWatcherState {
        case .watching: .watching
        case .waitingForCodex: .problem(WatcherSummary.codexNotFound)
        case .stopped: .problem(WatcherSummary.codexStopped)
        }
        let grok: WatchStatus = switch grokWatcherState {
        case .watching: .watching
        case .waitingForGrok: .problem(WatcherSummary.folderMissing)
        case .stopped: .problem(WatcherSummary.stopped)
        }
        return WatcherSummary.lines(tools: connectedTools, status: [.claudeCode: claude, .codex: codex, .grok: grok])
    }

    var canShareWithWidget: Bool { groupFolder != nil }

    func openNotificationSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(u) }
    }

    func quit() { NSApp.terminate(nil) }

    var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
