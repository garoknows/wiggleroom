import AppKit
import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// The Settings window (0.3.0): a grouped Form, like System Settings. Every row has its label
/// on the left and its control on the right, explanations are section footers or a caption
/// under a row, and every text uses a system text style.
public struct SettingsView<Model: WindowModel>: View {
    @ObservedObject var model: Model
    let openSetup: () -> Void
    let maxHeight: CGFloat
    @State private var confirmDelete = false
    @State private var confirmDisconnect = false

    /// `maxHeight` is the tallest the window gets before it scrolls (the tests give others).
    public init(model: Model, openSetup: @escaping () -> Void, maxHeight: CGFloat = WindowSizes.settings.height) {
        self.model = model
        self.openSetup = openSetup
        self.maxHeight = maxHeight
    }

    public var body: some View {
        FitsUpTo(maxHeight: maxHeight) {
            Form {
                tools
                alerts
                menuBar
                general
                yourData
                about
            }
            .formStyle(.grouped)
        }
        .frame(width: WindowSizes.settings.width)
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

// MARK: The sections

extension SettingsView {
    /// A tool's numbers, or nil when it has none.
    func numbers(_ tool: Tool) -> UsageDisplay? {
        if tool == .claudeCode { return model.display }
        return model.toolDisplays.first { $0.tool == tool }?.display
    }

    /// Claude Code's settings file can't be read, or it points at a copy of Wiggleroom somewhere
    /// else: the status line is orange, as it was before 0.3.0.
    var claudeNeedsAttention: Bool {
        if case .unreadable = model.connection { return true }
        return model.connectedElsewhere
    }

    /// Each tool: its name, a status line ("Connected · As of 2:41 PM") and its button.
    @ViewBuilder var tools: some View {
        Section {
            // Each row shows the same state as the popover (0.3.1): the green checkmark only
            // with current numbers, and the popover's words in orange without them.
            let claude = ToolStatusLine.claudeCode(model.connection, elsewhere: model.connectedElsewhere)
            let claudeRow = ToolStatusLine.row(tool: .claudeCode, status: claude.status, display: numbers(.claudeCode),
                                               notes: [claude.note, model.lastMessage].compactMap { $0 }, needsAttention: claudeNeedsAttention)
            SettingsRow("Claude Code", probe: "Claude Code", captions: claudeRow.lines,
                        selectable: true, warning: claudeRow.warning, checkmark: claudeRow.checkmark) {
                if model.isConnected && !model.connectedElsewhere {
                    SettingsButton("Disconnect…", section: "tools", row: "Claude Code") { confirmDisconnect = true }
                } else {
                    SettingsButton(model.connectedElsewhere ? "Update Connection" : "Connect", section: "tools", row: "Claude Code", prominent: true) {
                        model.connect()
                    }
                }
            }
            .layoutProbe("settings: Claude Code row")
            let codexRow = ToolStatusLine.row(tool: .codex, status: model.codexStatusText, display: numbers(.codex))
            SettingsRow("Codex", probe: "Codex", captions: codexRow.lines, warning: codexRow.warning, checkmark: codexRow.checkmark) {
                if model.codexConnected {
                    // The row's words say "Click Check Again" when the watcher stopped: give it that button.
                    if model.codexStatusText.contains("Check Again") {
                        SettingsButton("Check Again", section: "tools", row: "Codex") { model.checkCodexAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Codex check again")
                    }
                    SettingsButton("Disconnect", section: "tools", row: "Codex") { model.disconnectCodex() }
                } else if model.codexInstalled {
                    SettingsButton("Connect", section: "tools", row: "Codex", prominent: true) { model.connectCodex() }
                } else {
                    SettingsButton("Check Again", section: "tools", row: "Codex") { model.checkCodexAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Codex check again")
                }
            }
            .layoutProbe("settings: Codex row")
            let grokRow = ToolStatusLine.row(tool: .grok, status: model.grokStatusText, display: numbers(.grok))
            SettingsRow("Grok", probe: "Grok", captions: grokRow.lines, warning: grokRow.warning, checkmark: grokRow.checkmark) {
                if model.grokConnected {
                    if model.grokStatusText.contains("Check Again") {
                        SettingsButton("Check Again", section: "tools", row: "Grok") { model.checkGrokAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Grok check again")
                    }
                    SettingsButton("Disconnect", section: "tools", row: "Grok") { model.disconnectGrok() }
                } else if model.grokInstalled {
                    SettingsButton("Connect", section: "tools", row: "Grok", prominent: true) { model.connectGrok() }
                } else {
                    SettingsButton("Check Again", section: "tools", row: "Grok") { model.checkGrokAgain() }.help(PopoverKeys.checkAgainHelp).layoutProbe("settings: Grok check again")
                }
            }
            .layoutProbe("settings: Grok row")
        } header: {
            Text("Tools")
        } footer: {
            SettingsFooter {
                // A watcher that isn't running, in the same words as the popover's footer (0.2.2).
                ForEach(Array(model.watcherLines.filter { !$0.ok }.enumerated()), id: \.offset) { i, line in
                    Label(line.text, systemImage: "exclamationmark.triangle").layoutProbe("settings: watcher line \(i)")
                }
                if !model.canShareWithWidget {
                    Text("This copy of Wiggleroom isn't signed, so it can't share numbers with widgets. The menu bar item still works. Install the signed release to use the widget.")
                        .layoutProbe("settings: unsigned note")
                }
                // What each tool's numbers come from is on the privacy page; the link opens the browser.
                Text(.init(AppLinks.toolsFooterMarkdown)).layoutProbe("settings: tools footer line")
            }
        }
    }

    @ViewBuilder var alerts: some View {
        Section {
            SettingsSwitch("Alert me when a tool nears a limit", probe: "alerts", isOn: $model.alerts.enabled)
                .layoutProbe("settings: alerts toggle")
            ForEach(AlertSettings.choices, id: \.self) { level in
                SettingsSwitch("When I pass \(level)%", probe: "alerts level \(level)", isOn: Binding(
                    get: { model.alerts.thresholds.contains(level) },
                    set: { on in
                        var t = Set(model.alerts.thresholds)
                        if on { t.insert(level) } else { t.remove(level) }
                        model.alerts = AlertSettings(enabled: model.alerts.enabled, thresholds: Array(t))
                    }))
                .disabled(!model.alerts.enabled)
                .layoutProbe("settings: alerts level \(level)")
            }
            if model.alerts.enabled && model.notificationsAllowed == false {
                SettingsRow("Notifications for Wiggleroom are turned off in System Settings.", probe: "notifications off") {
                    SettingsButton("Open Settings", section: "alerts") { model.openNotificationSettings() }
                }
                .layoutProbe("settings: notifications off row")
            }
        } header: {
            Text("Alerts")
        } footer: {
            SettingsFooter {
                Text("For every connected tool and every limit (5-hour and weekly). At most one alert per level, per tool, per limit, and only from fresh numbers.")
            }
        }
    }

    @ViewBuilder var menuBar: some View {
        Section {
            SettingsSwitch("Show in the menu bar", probe: "show in the menu bar", isOn: $model.showMenuBar)
            Group {
                SettingsRow("Show", probe: "menu bar count") {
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
        } header: {
            Text("Menu bar")
        } footer: {
            SettingsFooter {
                Text(model.showsTwoNumbers
                     ? "The squiggle sits between the two numbers. In the menu bar's list, with two or more tools connected, Tab or the arrow keys switch the left number and Option-Tab switches the right one."
                     : "In the menu bar's list, with two or more tools connected, Tab or the arrow keys switch the tool right away.")
                    .layoutProbe("settings: menu bar keys note")
            }
        }
    }

    /// "Menu bar shows", or "Left" and "Right" with two numbers. Built from the tool list: a
    /// tool that isn't connected is greyed in the menu, and so is the other side's pick, which
    /// says "(on the right)". A pick that isn't connected gets one caption line under the row.
    func sidePicker(_ title: String, side: MenuBarSide) -> some View {
        let options = MenuBarSetup.options(side: side, setup: model.menuBarSetup, connected: model.connectedTools)
        let current = model.menuBarSetup.choice(side) ?? .default
        let caption = model.menuBarSetup.notConnectedCaption(side: side, connected: model.connectedTools)
        return SettingsRow(title, probe: "menu bar \(side.rawValue)", captions: caption.map { [$0] } ?? []) {
            SettingsDropdown(label: title, items: options.map { .init(title: $0.title, enabled: $0.enabled) },
                             selected: options.firstIndex { $0.choice == current } ?? 0) { index in
                guard options.indices.contains(index), options[index].enabled else { return }
                model.menuBarSetup = model.menuBarSetup.picking(options[index].choice, side: side)
            }
            .settingsDropdown(side.rawValue)
        }
    }

    @ViewBuilder var general: some View {
        Section {
            SettingsSwitch("Open at login", probe: "open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                .layoutProbe("settings: Open at login toggle")
            SettingsRow("Widget", probe: "widget") {
                SettingsButton("Show How…", section: "general", action: openSetup)
            }
            SettingsRow("Wiggleroom runs in the background to keep the widget up to date", probe: "quit") {
                SettingsButton("Quit Wiggleroom", section: "general") { model.quit() }
                    .keyboardShortcut("q", modifiers: .command)
                    .help(PopoverKeys.quitHelp)
            }
            .layoutProbe("settings: Quit row")
        } header: {
            Text("General")
        }
    }

    @ViewBuilder var yourData: some View {
        Section {
            SettingsRow("Data file", probe: "data file") {
                SettingsButton("Reveal in Finder", section: "data") { model.revealDataFile() }
            }
            .layoutProbe("settings: data buttons")
            SettingsRow("Delete all Wiggleroom data", probe: "delete data") {
                SettingsButton("Delete…", section: "data", role: .destructive) { confirmDelete = true }
            }
        } header: {
            Text("Your data")
        } footer: {
            SettingsFooter {
                Text("Wiggleroom keeps only the percent used, the reset times, the limit names and when they were updated, for each tool. It has no network code and never reads your Claude, Codex or Grok sign-in.")
            }
        }
    }

    @ViewBuilder var about: some View {
        Section {
            HStack(spacing: 8) {
                WiggleroomMark().frame(height: 16).layoutProbe("settings: about mark")
                Text("Wiggleroom \(model.version)")
            }
            .layoutProbe("settings: label version")
            // Wiggleroom can't look for updates by itself (it never connects to the internet),
            // so it says where new versions come from. The buttons open the browser.
            SettingsRow("Updates", probe: "updates", captions: [AppLinks.updateCommand], selectable: true) {
                SettingsLink("Releases", section: "about", to: AppLinks.releases)
            }
            .layoutProbe("settings: updates line")
            // The one place Wiggleroom mentions support. No reminders anywhere else.
            SettingsRow("Support", probe: "support", captions: [AppLinks.supportCaption]) {
                SettingsLink(AppLinks.supportButton, section: "about", to: AppLinks.sponsors)
                    .layoutProbe("settings: support link")
            }
            .layoutProbe("settings: support row")
            SettingsRow("Help", probe: "help") {
                SettingsLink("Help and Source Code", section: "about", to: AppLinks.help)
            }
        } header: {
            Text("About")
        } footer: {
            SettingsFooter {
                Text("An independent open-source project. Not made by or affiliated with Anthropic, OpenAI or xAI.")
                    .layoutProbe("settings: disclaimer")
            }
        }
    }
}

// MARK: The parts of a row

/// One row: its label on the left, with any caption lines under it, and its control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    let probe: String
    let captions: [String]
    let selectable: Bool
    /// True draws the first caption in orange: something is wrong and needs a click.
    let warning: Bool
    /// True puts the green checkmark in front of the first caption ("Connected").
    let checkmark: Bool
    let control: Control

    init(_ title: String, probe: String, captions: [String] = [], selectable: Bool = false, warning: Bool = false, checkmark: Bool = false,
         @ViewBuilder control: () -> Control) {
        self.checkmark = checkmark
        self.title = title
        self.probe = probe
        self.captions = captions
        self.selectable = selectable
        self.warning = warning
        self.control = control()
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) { control }
                .frame(minHeight: WindowSizes.settingsControlHeight)
        } label: {
            Text(title).layoutProbe("settings: label \(probe)")
            ForEach(Array(captions.enumerated()), id: \.offset) { i, line in
                Group {
                    if checkmark && i == 0 {
                        // One Text, so the Form still draws it as the row's caption.
                        Text("\(Text(Image(systemName: "checkmark.circle.fill")).foregroundStyle(.green)) \(line)")
                            .layoutProbe("settings: connected mark \(probe)")
                    } else if selectable { Text(line).textSelection(.enabled) } else { Text(line) }
                }
                .foregroundStyle(warning && i == 0 ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .layoutProbe(warning && i == 0 ? "settings: warning \(probe)" : nil)
                .layoutProbe("settings: caption \(probe) \(i)")
            }
        }
    }
}

/// A switch row, the way a grouped Form draws one: the name on the left, the switch on the right.
struct SettingsSwitch: View {
    let title: String
    let probe: String
    @Binding var isOn: Bool

    init(_ title: String, probe: String, isOn: Binding<Bool>) {
        self.title = title
        self.probe = probe
        self._isOn = isOn
    }

    var body: some View {
        // Built like every other row (label left, control right) and given a button's height,
        // so every one-line row is equally tall. VoiceOver still reads the switch's name.
        LabeledContent {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch)
                .layoutProbe("settings: switch \(probe)")
                .frame(minHeight: WindowSizes.settingsControlHeight)
        } label: {
            Text(title).layoutProbe("settings: label \(probe)")
        }
    }
}

/// A button at the right of a row. Every one in a section has the section's one width.
struct SettingsButton: View {
    let title: String
    let section: String
    /// Which row it is in, where a section shows the same title twice (Tools).
    let row: String?
    let role: ButtonRole?
    let prominent: Bool
    let action: () -> Void

    init(_ title: String, section: String, row: String? = nil, role: ButtonRole? = nil, prominent: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.section = section
        self.row = row
        self.role = role
        self.prominent = prominent
        self.action = action
    }

    var body: some View {
        let button = Button(role: role, action: action) { Text(title).frame(maxWidth: .infinity) }
        Group {
            if prominent { button.buttonStyle(.borderedProminent) } else { button }
        }
        .settingsControl("button \(section): \(title)" + (row.map { " [\($0)]" } ?? ""), width: WindowSizes.settingsButtonWidths[section])
    }
}

/// A button that opens a web page in the browser. SwiftUI's Link does the opening: no code
/// in Wiggleroom fetches anything.
struct SettingsLink: View {
    let title: String
    let section: String
    let address: String

    init(_ title: String, section: String, to address: String) {
        self.title = title
        self.section = section
        self.address = address
    }

    var body: some View {
        Link(destination: URL(string: address)!) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.bordered)
            .settingsControl("button \(section): \(title)", width: WindowSizes.settingsButtonWidths[section])
    }
}

/// A section's footer: its lines one under the other, in the Form's own footer style.
struct SettingsFooter<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) { content }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// As tall as its content up to `maxHeight`, and no taller: past that the Form inside scrolls.
struct FitsUpTo: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let form = subviews.first else { return .zero }
        let ideal = form.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? ideal.width, height: min(ideal.height, maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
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

extension View {
    /// A dropdown in Settings: every one has the same fixed width and sits at the right end of
    /// its row, so both edges line up in one column whatever each one shows. The probe measures
    /// the control itself, not the room it was given.
    func settingsDropdown(_ name: String) -> some View {
        settingsControl("dropdown \(name)", width: WindowSizes.settingsDropdownWidth)
    }

    /// A control at the right of a Settings row, measured as itself and held to one width.
    func settingsControl(_ name: String, width: CGFloat?) -> some View {
        layoutProbe("settings: \(name)")
            .frame(width: width, alignment: .trailing)
    }

    /// Text that wraps onto more lines instead of making its row wider.
    func wrapping() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}
