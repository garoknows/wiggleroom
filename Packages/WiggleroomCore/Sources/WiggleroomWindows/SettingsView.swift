import AppKit
import WiggleroomCore
import WiggleroomUI
import SwiftUI

public struct SettingsView<Model: WindowModel>: View {
    @ObservedObject var model: Model
    let openSetup: () -> Void
    @State private var confirmDelete = false
    @State private var confirmDisconnect = false

    public init(model: Model, openSetup: @escaping () -> Void) {
        self.model = model
        self.openSetup = openSetup
    }

    var codexSymbol: String {
        if !model.codexInstalled { return "questionmark.circle" }
        if !model.codexConnected { return "circle" }
        return model.codexStatusText == "Connected" ? "checkmark.circle.fill" : "clock"
    }

    var grokSymbol: String {
        if !model.grokInstalled { return "questionmark.circle" }
        if !model.grokConnected { return "circle" }
        return model.grokStatusText == "Connected" ? "checkmark.circle.fill" : "clock"
    }

    public var body: some View {
        // Sections laid out by Wiggleroom itself (0.1.0 used a grouped Form, whose width and
        // margins depend on the Xcode version that built the app and on the scroll bar setting).
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsSection("Tools") {
                    ToolRow("Claude Code") {
                        if model.isConnected && !model.connectedElsewhere {
                            Button("Disconnect…") { confirmDisconnect = true }
                        } else {
                            Button(model.connectedElsewhere ? "Update Connection" : "Connect") {
                                model.connect()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    } status: {
                        ConnectionStatusRow(model: model).wrapping()
                        if let message = model.lastMessage {
                            Text(message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                .wrapping()
                        }
                    }
                    .layoutProbe("settings: Claude Code row")
                    Divider()
                    ToolRow("Codex") {
                        if model.codexConnected {
                            // The row's words say "Click Check Again" when the watcher stopped: give it that button.
                            if model.codexStatusText.contains("Check Again") {
                                Button("Check Again") { model.checkCodexAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Codex check again")
                            }
                            Button("Disconnect") { model.disconnectCodex() }
                        } else if model.codexInstalled {
                            Button("Connect") { model.connectCodex() }.buttonStyle(.borderedProminent)
                        } else {
                            Button("Check Again") { model.checkCodexAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Codex check again")
                        }
                    } status: {
                        Label(model.codexStatusText, systemImage: codexSymbol)
                            .foregroundStyle(model.codexConnected && model.codexStatusText == "Connected" ? Color.green : Color.secondary)
                            .wrapping()
                        if model.codexConnected {
                            Text("Wiggleroom reads only the usage numbers from the end of Codex's newest session log. It changes nothing in Codex.")
                                .font(.caption).foregroundStyle(.secondary).wrapping()
                        }
                    }
                    .layoutProbe("settings: Codex row")
                    Divider()
                    ToolRow("Grok") {
                        if model.grokConnected {
                            if model.grokStatusText.contains("Check Again") {
                                Button("Check Again") { model.checkGrokAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Grok check again")
                            }
                            Button("Disconnect") { model.disconnectGrok() }
                        } else if model.grokInstalled {
                            Button("Connect") { model.connectGrok() }.buttonStyle(.borderedProminent)
                        } else {
                            Button("Check Again") { model.checkGrokAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Grok check again")
                        }
                    } status: {
                        Label(model.grokStatusText, systemImage: grokSymbol)
                            .foregroundStyle(model.grokConnected && model.grokStatusText == "Connected" ? Color.green : Color.secondary)
                            .wrapping()
                        if model.grokConnected {
                            Text("Wiggleroom reads only your weekly percent, its reset time and the time of the reading, from one small usage file that Grok Bot keeps on this Mac. It never opens Grok Bot's other files and changes nothing in Grok. Grok Bot doesn't document this file, so a Grok Bot update can stop it working.")
                                .font(.caption).foregroundStyle(.secondary).wrapping()
                        }
                    }
                    .layoutProbe("settings: Grok row")
                    Divider()
                    Text(.init("More tools: Wiggleroom adds a tool when it can read the tool's limits on your Mac, without your sign-in and without the internet. [See which are coming.](https://github.com/garoknows/wiggleroom/blob/main/docs/TOOLS.md)"))
                        .font(.caption).foregroundStyle(.secondary).wrapping()
                }

                SettingsSection("Status") {
                    // The same watcher lines as the popover's footer (0.2.2).
                    ForEach(Array(model.watcherLines.enumerated()), id: \.offset) { i, line in
                        Label(line.text, systemImage: line.ok ? "checkmark.circle" : "exclamationmark.triangle")
                            .wrapping()
                            .layoutProbe("settings: watcher line \(i)")
                    }
                    Text(model.display.map { "Claude Code: \($0.asOfText)" } ?? "No numbers from Claude Code yet. They arrive with your next Claude Code reply.")
                        .foregroundStyle(.secondary)
                        .wrapping()
                    if let codex = model.toolDisplays.first(where: { $0.tool == .codex }) {
                        Text("Codex: \(codex.display.asOfText)").foregroundStyle(.secondary).wrapping()
                    }
                    if let grok = model.toolDisplays.first(where: { $0.tool == .grok }) {
                        Text("Grok: \(grok.display.asOfText)").foregroundStyle(.secondary).wrapping()
                    }
                    if !model.canShareWithWidget {
                        Label("This copy of Wiggleroom isn't signed, so it can't share numbers with widgets. The menu bar item still works. Install the signed release to use the widget.", systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                            .wrapping()
                    }
                }

                SettingsSection("Alerts") {
                    SwitchRow("Alert me when a tool nears a limit", isOn: $model.alerts.enabled)
                        .layoutProbe("settings: alerts toggle")
                    ForEach(AlertSettings.choices, id: \.self) { level in
                        SwitchRow("When I pass \(level)%", isOn: Binding(
                            get: { model.alerts.thresholds.contains(level) },
                            set: { on in
                                var t = Set(model.alerts.thresholds)
                                if on { t.insert(level) } else { t.remove(level) }
                                model.alerts = AlertSettings(enabled: model.alerts.enabled, thresholds: Array(t))
                            }))
                        .disabled(!model.alerts.enabled)
                        .padding(.leading, 18)
                        .layoutProbe("settings: alerts level \(level)")
                    }
                    if model.alerts.enabled && model.notificationsAllowed == false {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Notifications for Wiggleroom are turned off in System Settings.").foregroundStyle(.secondary)
                                .wrapping()
                            Spacer(minLength: 8)
                            Button("Open Settings") { model.openNotificationSettings() }
                        }
                        .layoutProbe("settings: notifications off row")
                    }
                    Text("For every connected tool and every limit (5-hour and weekly). At most one alert per level, per tool, per limit, and only from fresh numbers.").font(.caption).foregroundStyle(.secondary)
                        .wrapping()
                }

                SettingsSection("Menu bar") {
                    SwitchRow("Show in the menu bar", isOn: $model.showMenuBar)
                    Group {
                        HStack {
                            Text("Show").wrapping()
                            Spacer(minLength: 8)
                            SettingsDropdown(label: "Show", items: [.init(title: "One number"), .init(title: "Two numbers")],
                                             selected: model.showsTwoNumbers ? 1 : 0) { model.showsTwoNumbers = $0 == 1 }
                                .settingsDropdown("show")
                        }
                        .layoutProbe("settings: menu bar count")
                        // One number: "Menu bar shows". Two numbers: a Left and a Right list,
                        // and the same pick can't be on both sides (0.3.0).
                        sidePicker(model.showsTwoNumbers ? "Left" : "Menu bar shows", side: .left)
                            .layoutProbe("settings: menu bar picker")
                        if model.showsTwoNumbers {
                            sidePicker("Right", side: .right)
                                .layoutProbe("settings: menu bar right picker")
                        }
                    }
                    .disabled(!model.showMenuBar)
                    Text(model.showsTwoNumbers
                         ? "The squiggle sits between the two numbers. In the menu bar's list, with two or more tools connected, Tab or the arrow keys switch the left number and Option-Tab switches the right one."
                         : "In the menu bar's list, with two or more tools connected, Tab or the arrow keys switch the tool right away.")
                        .font(.caption).foregroundStyle(.secondary)
                        .wrapping()
                        .layoutProbe("settings: menu bar keys note")
                }

                SettingsSection("General") {
                    SwitchRow("Open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                        .layoutProbe("settings: Open at login toggle")
                    Button("Show How to Add the Widget…", action: openSetup)
                }

                SettingsSection("Your data") {
                    Text("Wiggleroom keeps only the percent used, the reset times, the limit names and when they were updated, for each tool. It has no network code and never reads your Claude, Codex or Grok sign-in.")
                        .foregroundStyle(.secondary)
                        .wrapping()
                    HStack {
                        Button("Reveal Data File") { model.revealDataFile() }
                        Spacer(minLength: 8)
                        Button("Delete All Wiggleroom Data…", role: .destructive) { confirmDelete = true }
                    }
                    .layoutProbe("settings: data buttons")
                }

                SettingsSection(nil) {
                    HStack(alignment: .center) {
                        WiggleroomMark().frame(height: 15).layoutProbe("settings: about mark")
                        Text("Wiggleroom \(model.version)").foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Link("Help and source code", destination: URL(string: "https://github.com/garoknows/wiggleroom")!)
                    }
                    // Wiggleroom can't look for updates by itself (it never connects to the
                    // internet), so it says where new versions come from. The link opens in the browser.
                    Text(.init(AppLinks.updateLineMarkdown))
                        .font(.caption).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .wrapping()
                        .layoutProbe("settings: updates line")
                    // The one place Wiggleroom mentions support. No reminders anywhere else.
                    HStack(alignment: .firstTextBaseline) {
                        Text(AppLinks.supportNote).font(.caption).foregroundStyle(.secondary)
                            .wrapping()
                        Spacer(minLength: 8)
                        Link(AppLinks.supportTitle, destination: URL(string: AppLinks.sponsors)!)
                            .layoutProbe("settings: support link")
                    }
                    .layoutProbe("settings: support row")
                    HStack(alignment: .firstTextBaseline) {
                        Text("Wiggleroom runs in the background to keep the widget up to date.").font(.caption).foregroundStyle(.secondary)
                            .wrapping()
                        Spacer(minLength: 8)
                        Button("Quit Wiggleroom") { model.quit() }
                            .keyboardShortcut("q", modifiers: .command)
                            .help(PopoverKeys.quitHelp)
                    }
                    .layoutProbe("settings: Quit row")
                    Text("An independent open-source project. Not made by or affiliated with Anthropic, OpenAI or xAI.")
                        .font(.caption).foregroundStyle(.secondary)
                        .wrapping()
                }
            }
            // Measured inside the padding: the sections themselves must fit what the window shows.
            .layoutProbe("settings: content")
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: WindowSizes.settings.width, height: WindowSizes.settings.height)
        // Command-R checks every tool again, the same key as in the menu bar's list. One
        // invisible button holds the key, because two Check Again buttons can show at once.
        .background(Button("Check Again") { model.checkAgain() }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true))
        .onAppear { model.refreshConnection(); model.refreshNotificationPermission() }
        .confirmationDialog("Disconnect Wiggleroom from Claude Code?", isPresented: $confirmDisconnect) {
            Button("Disconnect") { model.disconnect() }
        } message: {
            Text("Your previous status line setting is put back. The widget keeps showing the last numbers it has.")
        }
        .confirmationDialog("Delete all Wiggleroom data?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.deleteAllData() }
        } message: {
            Text("This disconnects Wiggleroom from Claude Code (your previous status line comes back), deletes the saved numbers and the widget's copy, and resets Wiggleroom's settings. Backups of your Claude Code settings are kept.")
        }
    }
}

extension SettingsView {
    /// "Menu bar shows", or "Left" and "Right" with two numbers. Built from the tool list: a
    /// tool that isn't connected is greyed and says "(not connected)", and the other side's
    /// pick is greyed and says "(on the right)".
    func sidePicker(_ title: String, side: MenuBarSide) -> some View {
        HStack {
            Text(title).wrapping()
            Spacer(minLength: 8)
            let options = MenuBarSetup.options(side: side, setup: model.menuBarSetup, connected: model.connectedTools)
            let current = model.menuBarSetup.choice(side) ?? .default
            SettingsDropdown(label: title, items: options.map { .init(title: $0.title, enabled: $0.enabled) },
                             selected: options.firstIndex { $0.choice == current } ?? 0) { index in
                guard options.indices.contains(index), options[index].enabled else { return }
                model.menuBarSetup = model.menuBarSetup.picking(options[index].choice, side: side)
            }
            .settingsDropdown(side.rawValue)
        }
    }
}

/// A dropdown that is exactly as wide as the room it is given. SwiftUI's own menu picker only
/// takes a width as a maximum where there is a screen (it shrinks to its text, so three of them
/// in a column had three widths), so this is AppKit's pop-up button itself.
struct SettingsDropdown: NSViewRepresentable {
    struct Item: Equatable {
        var title: String
        /// False for a choice that is shown greyed and can't be picked.
        var enabled = true
    }

    /// What VoiceOver calls it ("Show", "Left").
    let label: String
    let items: [Item]
    let selected: Int
    let select: (Int) -> Void

    @MainActor final class Coordinator: NSObject {
        var select: (Int) -> Void
        init(select: @escaping (Int) -> Void) { self.select = select }
        @objc func changed(_ sender: NSPopUpButton) { select(sender.indexOfSelectedItem) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(select: select) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.autoenablesItems = false   // the greyed choices stay greyed
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.select = select
        if button.itemTitles != items.map(\.title) {
            button.removeAllItems()
            button.addItems(withTitles: items.map(\.title))
        }
        for (index, item) in items.enumerated() { button.item(at: index)?.isEnabled = item.enabled }
        if button.indexOfSelectedItem != selected { button.selectItem(at: selected) }
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityLabel(label)
    }

    /// As wide as it is told to be, and as tall as a pop-up button is.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let own = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? own.width, height: own.height)
    }
}

struct ConnectionStatusRow<Model: WindowModel>: View {
    @ObservedObject var model: Model

    var body: some View {
        switch model.connection {
        case .connected(let c):
            if model.connectedElsewhere {
                Label("Connected, but to a copy of Wiggleroom in another place. Click Update Connection.", systemImage: "exclamationmark.triangle")
            } else {
                Label(c.previous == nil ? "Connected" : "Connected. Your own status line still runs after Wiggleroom.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        case .notConnected(let other):
            Label(other ? "Not connected. You have your own status line; Wiggleroom will keep it working." : "Not connected", systemImage: "circle")
        case .noSettingsFile:
            Label("Not connected. Claude Code has no settings file yet; Wiggleroom will create one.", systemImage: "circle")
        case .unreadable(let r):
            Label(r.message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }
}

/// A titled group of rows on a rounded background, like System Settings.
struct SettingsSection<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.headline).padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.background.secondary))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.separator, lineWidth: 0.5))
        }
    }
}

/// A setting with its name on the left and a switch on the right. The name wraps if it's long.
struct SwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        self._isOn = isOn
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title).wrapping()
            Spacer(minLength: 0)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

extension View {
    /// A dropdown in Settings: every one has the same fixed width and sits at the right end of
    /// its row, so both edges line up in one column whatever each one shows. The probe measures
    /// the control itself, not the room it was given.
    func settingsDropdown(_ name: String) -> some View {
        layoutProbe("settings: dropdown \(name)")
            .frame(width: WindowSizes.settingsDropdownWidth, alignment: .trailing)
    }

    /// Text that wraps onto more lines instead of making its row wider.
    func wrapping() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

/// One tool in the Tools section: its name, its one button on the right, its status below.
struct ToolRow<Action: View, Status: View>: View {
    let name: String
    let button: Action
    let status: Status

    init(_ name: String, @ViewBuilder button: () -> Action, @ViewBuilder status: () -> Status) {
        self.name = name
        self.button = button()
        self.status = status()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Text(name).font(.body.weight(.semibold)).wrapping()
                Spacer(minLength: 0)
                button
            }
            status
        }
    }
}
