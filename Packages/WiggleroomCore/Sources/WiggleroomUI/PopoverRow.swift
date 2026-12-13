import WiggleroomCore
import SwiftUI

/// One tool's row in the popover: its name and percent on the title line, one grey line under
/// it (when its limit resets, with the reading's own time first when that is older than the
/// footer's), the usage bar, and a checkbox on the right. A checked tool shows in the menu bar.
/// The second line is orange only when the tool has no current numbers.
public struct PopoverToolRow: View {
    let tool: Tool
    /// The tool's numbers, or nil while it waits for its first ones.
    let display: UsageDisplay?
    /// True when this tool's reading is older than the footer's "As Of" covers: its own time
    /// then leads its second line.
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
        let line = ToolDisplay.popoverLine(tool: tool, display: display, older: older)
        let dimmed = display?.freshness == .veryStale
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                // The title line: only the name and the percent.
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(tool.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1).fixedSize()
                        .layoutProbe("popover: name \(raw)")
                    Spacer(minLength: 4)
                    Text(Self.percent(row))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(p.secondary)
                        .lineLimit(1).fixedSize()
                        .layoutProbe("popover: percent \(raw)")
                }
                // The longest version of the second line that fits; never cut off.
                ViewThatFits(in: .horizontal) {
                    ForEach(line.texts, id: \.self) { text in
                        Text(text).lineLimit(1).fixedSize()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(line.warning ? p.amber : p.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutProbe(line.warning ? "popover: warning \(raw)" : nil)
                .layoutProbe(older && !line.warning ? "popover: older \(raw)" : nil)
                .layoutProbe("popover: status \(raw)")
                UsageBar(fraction: (row?.usedPercent ?? 0) / 100, color: p.fill(row?.level ?? .normal), track: p.track, height: 6)
                    .opacity(dimmed ? 0.45 : 1)
                    .layoutProbe("popover: bar \(raw)")
                ForEach(extraRows) { extra in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            ViewThatFits(in: .horizontal) {
                                ForEach(ToolDisplay.extraLine(extra), id: \.self) { text in
                                    Text(text).lineLimit(1).fixedSize()
                                }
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
            // Checked: this tool shows in the menu bar. It never takes the keyboard focus; the
            // keys go through the popover's table.
            Toggle(isOn: Binding(get: { isOn }, set: { _ in toggle() })) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .focusable(false)
                .accessibilityLabel(UICaptions.pillLabel(tool))
                .layoutProbe("popover: check \(raw)" + (isOn ? " (on)" : ""))
        }
        // The arrow keys' row: a quiet highlight behind it, drawn outside its layout.
        .background(RoundedRectangle(cornerRadius: 6).fill(cursor ? p.text.opacity(0.08) : Color.clear).padding(-4)
            .layoutProbe(cursor ? "popover: cursor \(raw)" : nil))
        .foregroundStyle(p.text)
        .accessibilityElement(children: .contain)
        .layoutProbe("popover: row \(raw)")
    }
}
