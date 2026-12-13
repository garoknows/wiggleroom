import AppKit
import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// The Settings window (the UI spec of Dec 12, 2026): compact, 340 points wide, as tall as its
/// content and never scrolling. Plain sections with small headers. Every choice is one click:
/// pills and switches, no dropdowns.
///
/// One alignment rule: every label starts on the left edge, every control ends on the right
/// edge, and a control sits on its label's row. Every row is 24 points tall.
/// Every title comes from `UIText` (Title Case) and every sentence from `UICaptions`.
public struct SettingsView<Model: WindowModel>: View {
    @ObservedObject var model: Model
    let openSetup: () -> Void
    @State private var confirmDelete = false
    @State private var confirmDisconnect = false
    /// What Connect, Disconnect or Delete had to say, shown once as an alert.
    @State private var outcome: String?

    public init(model: Model, openSetup: @escaping () -> Void) {
        self.model = model
        self.openSetup = openSetup
    }

    public var body: some View {
        // (Each section starts with a 16-point header, so 8 points between sections is enough.)
        VStack(alignment: .leading, spacing: 8) {
            tools
            menuBar
            alerts
            general
            about
        }
        .controlSize(.small)
        .padding(WindowSizes.settingsMargin)
        .frame(width: WindowSizes.settings.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // Command-R checks every tool again and Command-Q quits, the same keys as in the menu
        // bar's list. Invisible buttons hold the keys.
        .background(HStack {
            Button(UIText.checkAgain) { model.checkAgain() }.keyboardShortcut("r", modifiers: .command)
            Button(UIText.quit) { model.quit() }.keyboardShortcut("q", modifiers: .command)
        }.opacity(0).frame(width: 0, height: 0).accessibilityHidden(true))
        .onAppear { model.refreshConnection(); model.refreshNotificationPermission() }
        .confirmationDialog(UICaptions.disconnectQuestion, isPresented: $confirmDisconnect) {
            Button(UIText.disconnect) { model.disconnect(); report() }
        } message: {
            Text(UICaptions.disconnectMessage)
        }
        .confirmationDialog(UICaptions.deleteQuestion, isPresented: $confirmDelete) {
            Button(UIText.deleteConfirm, role: .destructive) { model.deleteAllData(); report() }
        } message: {
            Text(UICaptions.deleteMessage)
        }
        .alert(AboutText.name, isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button(UIText.ok) { outcome = nil }
        } message: {
            Text(outcome ?? UIText.ok)
        }
    }
}

// MARK: The sections

extension SettingsView {
    /// Shows what the last action had to say (its result, or why it didn't happen), once the
    /// question that started it has gone away.
    func report() {
        let message = model.lastMessage
        DispatchQueue.main.async { outcome = message }
    }

    /// A tool's numbers, or nil when it has none.
    func numbers(_ tool: Tool) -> UsageDisplay? {
        if tool == .claudeCode { return model.display }
        return model.toolDisplays.first { $0.tool == tool }?.display
    }

    /// Claude Code's settings file can't be read, or it points at a copy of Wiggleroom somewhere else.
    var claudeNeedsAttention: Bool {
        if case .unreadable = model.connection { return true }
        return model.connectedElsewhere
    }

    /// Each tool on one line: its name, a short status, and one small button.
    @ViewBuilder var tools: some View {
        let claude = ToolStatusLine.claudeCode(model.connection, elsewhere: model.connectedElsewhere)
        let claudeShort = ToolStatusLine.short(tool: .claudeCode, status: claude.status, display: numbers(.claudeCode), needsAttention: claudeNeedsAttention)
        let codexShort = ToolStatusLine.short(tool: .codex, status: model.codexStatusText, display: numbers(.codex))
        let grokShort = ToolStatusLine.short(tool: .grok, status: model.grokStatusText, display: numbers(.grok))
        SettingsSection(UIText.tools) {
            ToolRow(tool: .claudeCode, status: claudeShort, note: claude.note) {
                if model.isConnected && !model.connectedElsewhere {
                    SettingsButton(UIText.disconnect, row: Tool.claudeCode.displayName, width: WindowSizes.toolsButtonWidth) { confirmDisconnect = true }
                } else {
                    // (Also when the app was moved: connecting again points the setting at this copy.)
                    SettingsButton(UIText.connect, row: Tool.claudeCode.displayName, width: WindowSizes.toolsButtonWidth, prominent: true) {
                        model.connect()
                        report()
                    }
                }
            }
            ToolRow(tool: .codex, status: codexShort, note: nil) {
                toolButton(.codex, connected: model.codexConnected, installed: model.codexInstalled, status: codexShort,
                           connect: { model.connectCodex() }, disconnect: { model.disconnectCodex() }, check: { model.checkCodexAgain() })
            }
            ToolRow(tool: .grok, status: grokShort, note: nil) {
                toolButton(.grok, connected: model.grokConnected, installed: model.grokInstalled, status: grokShort,
                           connect: { model.connectGrok() }, disconnect: { model.disconnectGrok() }, check: { model.checkGrokAgain() })
            }
            // The full sentence for a status that is only a few words above.
            ForEach(Array([(Tool.claudeCode, claudeShort), (.codex, codexShort), (.grok, grokShort)].enumerated()), id: \.offset) { _, entry in
                if let detail = entry.1.detail {
                    SettingsCaption(detail, name: "detail \(entry.0.displayName)", warning: entry.1.warning)
                }
            }
            // A watcher that has stopped, in the same words as the popover. (Not for a tool
            // that already has a line of its own above: one line per tool is enough.)
            let explained = [(Tool.claudeCode, claudeShort), (.codex, codexShort), (.grok, grokShort)].filter { $0.1.detail != nil }.map(\.0.displayName)
            ForEach(Array(model.watcherLines.filter(\.stopped).filter { line in !explained.contains { line.text.contains($0) } }.enumerated()), id: \.offset) { i, line in
                SettingsCaption(line.text, name: "watcher \(i)", warning: true)
            }
            if !model.canShareWithWidget {
                SettingsCaption(UICaptions.unsigned, name: "unsigned")
            }
            // What each tool's numbers come from is on the privacy page; the link opens the browser.
            SettingsCaption(markdown: UICaptions.toolsFooterMarkdown, name: "tools footer")
        }
    }

    /// The one button of a Codex or Grok row: Connect, Disconnect, or Check Again when the row
    /// says the tool wasn't found or isn't being watched.
    @ViewBuilder func toolButton(_ tool: Tool, connected: Bool, installed: Bool, status: ToolStatusLine.Short,
                                 connect: @escaping () -> Void, disconnect: @escaping () -> Void, check: @escaping () -> Void) -> some View {
        if connected && (status.text == UIText.notWatching || status.text == UIText.notFound) {
            // The row's words ask for Check Again, and the tool can still be disconnected.
            HStack(spacing: 8) {
                SettingsButton(UIText.checkAgain, row: tool.displayName, width: WindowSizes.toolsButtonWidth, action: check).help(UICaptions.checkAgainHelp)
                SettingsButton(UIText.disconnect, row: tool.displayName, width: WindowSizes.toolsButtonWidth, action: disconnect)
            }
        } else if connected {
            SettingsButton(UIText.disconnect, row: tool.displayName, width: WindowSizes.toolsButtonWidth, action: disconnect)
        } else if installed {
            SettingsButton(UIText.connect, row: tool.displayName, width: WindowSizes.toolsButtonWidth, prominent: true, action: connect)
        } else {
            SettingsButton(UIText.checkAgain, row: tool.displayName, width: WindowSizes.toolsButtonWidth, action: check).help(UICaptions.checkAgainHelp)
        }
    }

    /// "Show" with five pills: Claude, Codex, Grok, Auto and Off. The first four are the
    /// popover's checkboxes, with the same rules. Off hides the menu bar item.
    @ViewBuilder var menuBar: some View {
        let pills = model.menuBarPills
        SettingsSection(UIText.menuBar) {
            SettingsRow(UIText.show) {
                HStack(spacing: 4) {
                    ForEach(Tool.allCases, id: \.self) { tool in
                        // A tool that isn't connected is greyed, unless its pill is on (so it can be turned off).
                        let usable = model.connectedTools.contains(tool) || pills.isOn(tool)
                        Pill(tool.displayName, isOn: pills.isOn(tool), enabled: usable, help: UICaptions.pillHelp,
                             probe: "settings: control \(UIText.show): \(tool.displayName)" + (pills.isOn(tool) ? " (on)" : usable ? "" : " (off, greyed)")) {
                            model.toggleMenuBarPill(tool)
                        }
                    }
                    Pill(UIText.auto, isOn: pills.auto, help: UICaptions.autoHelp,
                         probe: "settings: control \(UIText.show): \(UIText.auto)" + (pills.auto ? " (on)" : "")) {
                        model.toggleAuto()
                    }
                    Pill(UIText.off, isOn: pills.isOff, help: UICaptions.offHelp,
                         probe: "settings: control \(UIText.show): \(UIText.off)" + (pills.isOff ? " (on)" : "")) {
                        model.toggleOff()
                    }
                }
            }
            if pills.isOff {
                // With Off there is no menu bar item, and so no list to quit from.
                SettingsRow(UIText.notInMenuBar, help: UICaptions.hidden) {
                    SettingsButton(UIText.quit, row: UIText.notInMenuBar) { model.quit() }.help(UICaptions.quitHelp)
                }
            }
        }
    }

    /// "Alert At" with a pill per level. Both off means alerts are off.
    @ViewBuilder var alerts: some View {
        SettingsSection(UIText.alerts) {
            SettingsRow(UIText.alertAt, help: UICaptions.alerts) {
                HStack(spacing: 4) {
                    ForEach(AlertSettings.choices, id: \.self) { level in
                        Pill(UIText.level(level), isOn: model.alerts.isOn(level),
                             probe: "settings: control \(UIText.alertAt): \(UIText.level(level))" + (model.alerts.isOn(level) ? " (on)" : "")) {
                            model.alerts = model.alerts.toggling(level)
                        }
                    }
                }
            }
            if model.alerts.enabled && model.notificationsAllowed == false {
                SettingsRow(UIText.notifications) {
                    SettingsButton(UIText.openSettings, row: UIText.notifications) { model.openNotificationSettings() }
                }
            }
        }
    }

    @ViewBuilder var general: some View {
        SettingsSection(UIText.general) {
            SettingsRow(UIText.openAtLogin) {
                Toggle(UIText.openAtLogin, isOn: Binding(get: { model.launchAtLogin }, set: { on in
                    // macOS can refuse the change: say why, since the switch just flips back.
                    let before = model.lastMessage
                    model.setLaunchAtLogin(on)
                    if model.lastMessage != before { report() }
                }))
                    .labelsHidden().toggleStyle(.switch)
                    .layoutProbe("settings: control \(UIText.openAtLogin): switch")
            }
            SettingsRow(UIText.widget) {
                SettingsButton(UIText.showHow, row: UIText.widget, action: openSetup)
            }
            SettingsRow(UIText.yourData, help: UICaptions.data) {
                // Two buttons of one width, together exactly as wide as Show How… above them.
                HStack(spacing: 8) {
                    SettingsButton(UIText.reveal, row: UIText.yourData, width: WindowSizes.halfButtonWidth) { model.revealDataFile() }
                    SettingsButton(UIText.delete, row: UIText.yourData, width: WindowSizes.halfButtonWidth, role: .destructive) { confirmDelete = true }
                }
            }
        }
    }

    /// The version on the left; Releases, Sponsor and Help as links on the right. The links
    /// open in the browser: no code in Wiggleroom fetches anything.
    @ViewBuilder var about: some View {
        SettingsSection(UIText.about) {
            SettingsRow(AboutText.name, label: "\(AboutText.name) \(model.version)") {
                HStack(spacing: 2) {
                    SettingsLink(UIText.releases, to: AppLinks.releases)
                    SettingsDot()
                    SettingsLink(UIText.sponsor, to: AppLinks.sponsors)
                    SettingsDot()
                    SettingsLink(UIText.help, to: AppLinks.help)
                }
            }
            // Wiggleroom can't look for updates by itself (it never connects to the internet).
            SettingsCaption(markdown: UICaptions.updates, name: "updates", selectable: true)
            SettingsCaption(UICaptions.disclaimer, name: "disclaimer")
        }
    }
}

/// The app's name, as the About row's label.
enum AboutText {
    static let name = "Wiggleroom"
}

// MARK: The parts

/// A section: a small header, then its rows and captions.
struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 16, alignment: .leading)
                .layoutProbe("settings: header \(title)")
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One row, 24 points tall: its label at the left edge, its controls at the right edge.
struct SettingsRow<Controls: View>: View {
    let name: String
    let label: String
    /// A sentence about the row, as the label's help tag.
    let help: String?
    let controls: Controls

    init(_ name: String, label: String? = nil, help: String? = nil, @ViewBuilder controls: () -> Controls) {
        self.name = name
        self.label = label ?? name
        self.help = help
        self.controls = controls()
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(.system(size: 13))
                .lineLimit(1).fixedSize()
                .help(help ?? label)
                .layoutProbe("settings: label \(name)")
            Spacer(minLength: 8)
            controls
        }
        .frame(height: WindowSizes.settingsRowHeight)
        .layoutProbe("settings: row \(name)")
    }
}

/// A tool's row: its name in a column of its own, the short status right after it, the button
/// at the right edge.
struct ToolRow<Controls: View>: View {
    let tool: Tool
    let status: ToolStatusLine.Short
    /// More to say about a fine status, as its help tag.
    let note: String?
    let controls: Controls

    init(tool: Tool, status: ToolStatusLine.Short, note: String?, @ViewBuilder controls: () -> Controls) {
        self.tool = tool
        self.status = status
        self.note = note
        self.controls = controls()
    }

    var body: some View {
        let name = tool.displayName
        HStack(spacing: 0) {
            Text(name)
                .font(.system(size: 13))
                .lineLimit(1).fixedSize()
                .layoutProbe("settings: label \(name)")
                .frame(width: 56, alignment: .leading)
            // The sign and the words when they fit, then the words alone, then just the sign:
            // never cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    sign
                    Text(status.text).lineLimit(1).fixedSize().layoutProbe("settings: status words \(name)")
                }
                if let compact = status.compact {
                    HStack(spacing: 3) {
                        sign
                        Text(compact).lineLimit(1).fixedSize().layoutProbe("settings: status words \(name)")
                    }
                }
                Text(status.text).lineLimit(1).fixedSize().layoutProbe("settings: status words \(name)")
                sign
            }
            .font(.system(size: 11))
            .foregroundStyle(status.warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            .padding(.leading, 8)
            .help(note ?? status.detail ?? status.text)
            .accessibilityElement(children: .combine)
            .layoutProbe(status.checkmark ? "settings: connected mark \(name)" : nil)
            .layoutProbe(status.warning ? "settings: warning \(name)" : nil)
            .layoutProbe("settings: status \(name)")
            Spacer(minLength: 8)
            controls
        }
        .frame(height: WindowSizes.settingsRowHeight)
        .layoutProbe("settings: row \(name)")
    }

    @ViewBuilder var sign: some View {
        if status.checkmark {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        } else if status.warning {
            Image(systemName: "exclamationmark.triangle.fill")
        }
    }
}

/// A small button at the right end of a row. Every one has the same width.
struct SettingsButton: View {
    let title: String
    let row: String
    /// Nil: as wide as its title needs.
    let width: CGFloat?
    let role: ButtonRole?
    let prominent: Bool
    let action: () -> Void

    init(_ title: String, row: String, width: CGFloat? = WindowSizes.settingsButtonWidth, role: ButtonRole? = nil, prominent: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.row = row
        self.width = width
        self.role = role
        self.prominent = prominent
        self.action = action
    }

    var body: some View {
        let button = Button(role: role, action: action) { Text(title).lineLimit(1).fixedSize().frame(maxWidth: width == nil ? nil : .infinity) }
        Group {
            if prominent { button.buttonStyle(.borderedProminent) } else { button }
        }
        .frame(width: width)
        .layoutProbe("settings: control \(row): \(title)")
    }
}

/// A link in the About row. SwiftUI's Link opens the page in the browser.
struct SettingsLink: View {
    let title: String
    let address: String

    init(_ title: String, to address: String) {
        self.title = title
        self.address = address
    }

    var body: some View {
        Link(destination: URL(string: address)!) { Text(title).font(.system(size: 12)).lineLimit(1).fixedSize() }
            .layoutProbe("settings: control \(AboutText.name): \(title)")
    }
}

/// The dot between two links.
struct SettingsDot: View {
    var body: some View {
        Text(verbatim: "·").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 4).accessibilityHidden(true)
    }
}

/// A caption: a sentence in small text under a section's rows, wrapping instead of being cut off.
struct SettingsCaption: View {
    let text: String
    let markdown: Bool
    let name: String
    let warning: Bool
    let selectable: Bool

    init(_ text: String, name: String, warning: Bool = false) {
        self.text = text
        self.markdown = false
        self.name = name
        self.warning = warning
        self.selectable = false
    }

    init(markdown text: String, name: String, selectable: Bool = false) {
        self.text = text
        self.markdown = true
        self.name = name
        self.warning = false
        self.selectable = selectable
    }

    var body: some View {
        Group {
            if markdown, selectable {
                Text(.init(text)).textSelection(.enabled)
            } else if markdown {
                Text(.init(text))
            } else {
                Text(verbatim: text)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
        .layoutProbe("settings: caption \(name)")
    }
}
