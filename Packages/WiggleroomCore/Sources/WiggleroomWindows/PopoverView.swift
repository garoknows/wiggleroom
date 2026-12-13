import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// The menu bar item's popover: compact, 280 points wide.
/// - One row per connected tool, always in list order (Claude, Codex, Grok), each with a
///   checkbox on the right: checked tools show in the menu bar, one or two, in list order.
/// - A footer with "As Of", the Auto: Highest checkbox, and Settings… and Quit as two equal buttons.
/// Nothing in it takes the keyboard focus, so nothing shows a focus ring as it opens: the keys
/// (Tab, the arrows, Space, Return, Escape) go through `PopoverKeys`.
public struct PopoverView<Model: WindowModel>: View {
    @ObservedObject var model: Model
    let openSettings: () -> Void
    @Environment(\.colorScheme) private var scheme
    /// Counts clicks on the Auto checkbox, so the box is drawn again even when a click changed
    /// nothing (Auto is already on): otherwise it could be left looking unchecked.
    @State private var autoClicks = 0

    public init(model: Model, openSettings: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
    }

    public var body: some View {
        let p = Palette(scheme)
        let pills = model.menuBarPills
        let rows = Tool.allCases.filter(model.connectedTools.contains)
        // The footer's "As Of" covers the tools with current numbers that are as fresh as the
        // freshest one. An older one starts its second line with its own time.
        let plan = ToolDisplay.asOfPlan(model.toolDisplays.filter(\.hasCurrentNumbers))
        VStack(alignment: .leading, spacing: WindowSizes.popoverMargin) {
            if rows.isEmpty {
                UsageCard(content: model.cardContent, layout: .popover, live: true)
            } else {
                ForEach(rows, id: \.self) { tool in
                    PopoverToolRow(tool: tool, display: model.toolDisplays.first { $0.tool == tool }?.display,
                                   older: plan.separate.contains(tool), everyLimit: rows.count == 1,
                                   isOn: pills.isOn(tool), cursor: model.popoverCursor == .tool(tool)) {
                        model.toggleMenuBarPill(tool)
                    }
                }
            }
            // A pill is on for a tool that isn't connected: no row carries it, so say why the menu bar shows a dash.
            ForEach(Array(model.menuBarSetup.notConnectedNotes(connected: model.connectedTools).enumerated()), id: \.element) { i, note in
                Label(note, systemImage: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(p.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutProbe("popover: not connected note \(i)")
            }
            HStack(alignment: .center, spacing: 8) {
                if let shared = plan.shared {
                    // Always grey: an old reading whose limit hasn't reset is no warning.
                    Text(UIText.asOf(shared.asOfTime)).lineLimit(1).fixedSize()
                        .font(.system(size: 11))
                        .foregroundStyle(p.secondary)
                        .layoutProbe("popover: as of")
                }
                Spacer(minLength: 8)
                // Auto: Highest, with its checkbox in the rows' column.
                HStack(spacing: 6) {
                    Text(UIText.autoHighest).font(.system(size: 11)).lineLimit(1).fixedSize()
                        .onTapGesture { model.toggleAuto() }
                        .accessibilityHidden(true)
                    Toggle(isOn: Binding(get: { pills.auto }, set: { _ in model.toggleAuto(); autoClicks += 1 })) { EmptyView() }
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .focusable(false)
                        .id(autoClicks)
                        .accessibilityLabel(UIText.autoHighest)
                        .layoutProbe("popover: check auto" + (pills.auto ? " (on)" : ""))
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(model.popoverCursor == .highest ? p.text.opacity(0.08) : Color.clear).padding(-4)
                    .layoutProbe(model.popoverCursor == .highest ? "popover: cursor auto" : nil))
            }
            .layoutProbe("popover: footer")
            // A watcher that has stopped still gets its line. "Watching …" is gone: the rows say it.
            ForEach(Array(model.watcherLines.filter(\.stopped).enumerated()), id: \.offset) { i, line in
                Label(line.text, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(p.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(UICaptions.checkAgainHelp)
                    .layoutProbe("popover: watcher problem \(i)")
            }
            HStack(spacing: 8) {
                Button(action: openSettings) { Text(UIText.settings).frame(maxWidth: .infinity) }
                    .focusable(false)
                    .help(UICaptions.settingsHelp)
                    .layoutProbe("popover: settings button")
                Button(action: { model.quit() }) { Text(UIText.quit).frame(maxWidth: .infinity) }
                    .focusable(false)
                    .help(UICaptions.quitHelp)
                    .layoutProbe("popover: quit button")
            }
        }
        .controlSize(.small)
        .padding(WindowSizes.popoverMargin)
        .frame(width: WindowSizes.popoverWidth)
        // As tall as the content, never taller.
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(p.text)
        .layoutProbe("popover: content")
        .background(p.card)
    }
}
