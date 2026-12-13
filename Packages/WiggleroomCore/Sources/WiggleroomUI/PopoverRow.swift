import WiggleroomCore
import SwiftUI

/// One tool's row in the popover (the UI spec of Dec 12, 2026): its name and percent on the
/// first line, its reset time or status on the second, the usage bar, and its Menu Bar pill on
/// the right. A stale or waiting tool says so in orange on the second line.
public struct PopoverToolRow: View {
    let tool: Tool
    /// The tool's numbers, or nil while it waits for its first ones.
    let display: UsageDisplay?
    /// True when this tool's numbers are older than the footer's "As of" covers: its own time
    /// then shows beside its name, in amber.
    let older: Bool
    /// True shows every limit under the weekly row (one tool); false only limits at 75% or more.
    let everyLimit: Bool
    let isOn: Bool
    /// True while the arrow keys are on this row.
    let cursor: Bool
    let toggle: () -> Void
    @Environment(\.colorScheme) private var scheme

    public init(tool: Tool, display: UsageDisplay?, older: Bool, everyLimit: Bool, isOn: Bool, cursor: Bool, toggle: @escaping () -> Void) {
        self.tool = tool
        self.display = display
        self.older = older
        self.everyLimit = everyLimit
        self.isOn = isOn
        self.cursor = cursor
        self.toggle = toggle
    }

    /// "41%", "100%+" for a tool over its limit, or a dash without a number.
    static func percent(_ row: LimitRow?) -> String {
        guard let row, let pct = row.percent else { return MenuBarState.sideDash }
        return (row.outOfRange && row.usedPercent >= 100) ? "100%+" : "\(pct)%"
    }

    /// The other limits that get a line of their own under the weekly row.
    var extraRows: [LimitRow] {
        guard let display, let primary = display.primary else { return [] }
        return display.rows.filter { $0.id != primary.id && $0.percent != nil && (everyLimit || $0.level != .normal) }
    }

    public var body: some View {
        let p = Palette(scheme)
        let raw = tool.rawValue
        let row = display?.primary
        let status = ToolDisplay.popoverStatus(tool: tool, display: display)
        let dimmed = display?.freshness == .veryStale
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(tool.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1).fixedSize()
                        .layoutProbe("popover: name \(raw)")
                    if older, let display {
                        // Its own time, in amber, when it fits; otherwise just the clock.
                        ViewThatFits(in: .horizontal) {
                            Label(display.asOfTime, systemImage: "clock.badge.exclamationmark").labelStyle(.titleAndIcon).lineLimit(1).fixedSize()
                            Image(systemName: "clock.badge.exclamationmark")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(p.amber)
                        .help(UICaptions.olderHelp)
                        .accessibilityLabel(display.asOfText)
                        .layoutProbe("popover: older \(raw)")
                    }
                    Spacer(minLength: 4)
                    Text(Self.percent(row))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(p.secondary)
                        .lineLimit(1).fixedSize()
                        .layoutProbe("popover: percent \(raw)")
                }
                // The longest version of the second line that fits; never cut off.
                ViewThatFits(in: .horizontal) {
                    ForEach(status.texts, id: \.self) { text in
                        Text(text).lineLimit(1).fixedSize()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(status.warning ? p.amber : p.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutProbe(status.warning ? "popover: warning \(raw)" : nil)
                .layoutProbe("popover: status \(raw)")
                UsageBar(fraction: (row?.usedPercent ?? 0) / 100, color: p.fill(row?.level ?? .normal), track: p.track, height: 6)
                    .opacity(dimmed ? 0.45 : 1)
                    .layoutProbe("popover: bar \(raw)")
                ForEach(extraRows) { extra in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            ViewThatFits(in: .horizontal) {
                                Text(extra.compactResetText).lineLimit(1).fixedSize()
                                Text(extra.title).lineLimit(1).fixedSize()
                            }
                            Spacer(minLength: 4)
                            Text(Self.percent(extra)).monospacedDigit().lineLimit(1).fixedSize()
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(p.secondary)
                        UsageBar(fraction: extra.usedPercent / 100, color: p.fill(extra.level), track: p.track, height: 4)
                            .opacity(dimmed ? 0.45 : 1)
                    }
                    .padding(.top, 2)
                    .layoutProbe("popover: extra \(raw) \(extra.id)")
                }
            }
            Pill(UIText.menuBar, isOn: isOn, focusable: false, help: UICaptions.pillKeysHelp, label: UICaptions.pillLabel(tool),
                 probe: "popover: pill \(raw)" + (isOn ? " (on)" : ""), action: toggle)
        }
        // The arrow keys' row: a quiet highlight behind it, drawn outside its layout.
        .background(RoundedRectangle(cornerRadius: 6).fill(cursor ? p.text.opacity(0.08) : Color.clear).padding(-4)
            .layoutProbe(cursor ? "popover: cursor \(raw)" : nil))
        .foregroundStyle(p.text)
        .accessibilityElement(children: .contain)
        .layoutProbe("popover: row \(raw)")
    }
}
