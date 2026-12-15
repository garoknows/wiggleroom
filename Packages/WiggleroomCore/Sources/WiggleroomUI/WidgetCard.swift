import WiggleroomCore
import SwiftUI

/// Which tool a widget shows (the widget's "Tool" setting).
public enum WidgetTool: String, CaseIterable, Sendable {
    case claudeCode, codex, grok, all

    public var tool: Tool? {
        switch self {
        case .claudeCode: .claudeCode
        case .codex: .codex
        case .grok: .grok
        case .all: nil
        }
    }
}

/// What a widget shows, worked out from the App Group file and the widget's Tool setting.
public enum WidgetContent: Equatable, Sendable {
    /// One tool's numbers, with its name on top.
    case tool(ToolDisplay)
    /// Every tool that has numbers (All tools), closest to a limit first.
    case all([ToolDisplay])
    /// No numbers yet for this tool (or for any tool, when nil).
    case waiting(Tool?)
    /// This build can't share numbers with widgets (unsigned).
    case unavailable

    /// Picks the content for a widget. 0.1 widgets get Claude Code (the Tool setting's default).
    public static func make(choice: WidgetTool, tools: [ToolSnapshot], groupAvailable: Bool, context: DisplayContext) -> WidgetContent {
        guard groupAvailable else { return .unavailable }
        let displays = tools.map { ToolDisplay(tool: $0.tool, display: UsageFormatter.display($0.usage, context: context)) }
        if let one = choice.tool {
            return displays.first { $0.tool == one }.map { .tool($0) } ?? .waiting(one)
        }
        let ordered = ToolDisplay.closestFirst(displays)
        if ordered.isEmpty { return .waiting(nil) }
        return ordered.count == 1 ? .tool(ordered[0]) : .all(ordered)
    }
}

/// The widget, drawn the same way in Notification Center, the renders and the tests.
public struct WidgetCard: View {
    let content: WidgetContent
    let layout: CardLayout
    let live: Bool
    @Environment(\.colorScheme) private var scheme

    public init(content: WidgetContent, layout: CardLayout, live: Bool = true) {
        self.content = content
        self.layout = layout
        self.live = live
    }

    public var body: some View {
        let p = Palette(scheme)
        Group {
            switch content {
            case .tool(let t):
                if layout == .small {
                    SmallUsage(display: t.display, palette: p, live: live, toolName: t.tool.displayName)
                } else {
                    // The rows keep 0.1's layout; the tool's name goes on the "as of" line.
                    RowsUsage(display: t.display, palette: p, live: live, maxRows: 2, fillHeight: true, toolName: t.tool.displayName)
                }
            case .all(let tools):
                if layout == .small, let top = MenuBarChoice.highest.pick(from: tools) {
                    SmallUsage(display: top.display, palette: p, live: live, toolName: top.tool.displayName)
                } else {
                    AllToolsRows(tools: tools, palette: p)
                }
            case .waiting(let tool):
                // Codex and Grok say how to connect them; Claude Code (and All tools with
                // nothing connected) shows the setup steps.
                if let tool, let text = tool.widgetWaitingText(small: layout == .small) {
                    WaitingCard(layout: layout, palette: p, title: tool.displayName, text: text)
                } else {
                    EmptyCard(layout: layout, palette: p)
                }
            case .unavailable:
                UnavailableCard(layout: layout, palette: p)
            }
        }
        .foregroundStyle(p.text)
    }
}

struct ToolHeading: View {
    let name: String
    let palette: Palette
    var body: some View {
        Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.secondary).lineLimit(1)
    }
}

/// All tools, medium: one weekly row per tool, with the tool's name as the row's title.
/// The two-tool popover (0.2.1) uses the same rows, plus any other limit at 75% or more.
struct AllToolsRows: View {
    let tools: [ToolDisplay]
    let palette: Palette
    /// The widget's rows show clock times.
    var live = false

    var body: some View { widgetBody }

    /// The widget: the rows, then one "As of" line (`AllToolsAsOfLine`).
    /// Two tools get 0.2.3's rows, with the reset time on a line of its own. Three tools get
    /// compact rows (0.3.0), with the reset time next to the tool's name, because three of the
    /// roomier rows need about 171 of the medium widget's 138 points.
    private var widgetBody: some View {
        let entries = tools.prefix(3).flatMap { t in (t.display.primary.map { [$0] } ?? []).map { Entry(tool: t, row: $0) } }
        let compact = entries.count >= 3
        return VStack(alignment: .leading, spacing: compact ? 9 : 10) {
            ForEach(entries) { e in
                Group {
                    if compact {
                        CompactToolRow(tool: e.tool, row: e.row, palette: palette)
                    } else {
                        LimitRowView(row: Self.titled(e.row, e.tool), palette: palette, live: live,
                                     dimmed: e.tool.display.freshness == .veryStale, window: e.row.title)
                    }
                }
                .layoutProbe("widget: row \(e.tool.tool.rawValue)")
            }
            Spacer(minLength: 0)
            AllToolsAsOfLine(tools: Array(tools.prefix(3)))
                .layoutProbe("widget: as of")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One row: unique across tools (both have a "seven_day" limit).
    struct Entry: Identifiable {
        let tool: ToolDisplay
        let row: LimitRow
        var id: String { "\(tool.tool.rawValue)/\(row.id)" }
    }

    /// "Codex" as the title, "This week · Resets Monday 1:00 AM" below it.
    static func titled(_ original: LimitRow, _ t: ToolDisplay) -> LimitRow {
        var row = original
        row.resetText = original.compactResetText
        row.title = t.tool.displayName
        return row
    }
}

/// One tool in the medium widget's three-tool view: "Codex  This week · resets Mon 1:00 AM  64% used"
/// on one line, the bar below. The name and the percent are always whole; the reset text uses
/// the longest version that fits between them, so nothing is ever cut off.
struct CompactToolRow: View {
    let tool: ToolDisplay
    let row: LimitRow
    let palette: Palette

    /// The reset text from longest to shortest: "Resets Mon 1:00 AM", then "Mon 1:00 AM".
    /// (Until 1.0.0 the longest began with the limit's name, "This week · ".)
    static func resetTexts(_ row: LimitRow, _ tool: ToolDisplay) -> [String] {
        let full = AllToolsRows.titled(row, tool).resetText
        let short = row.resetTextShort
        let bare = short.replacingOccurrences(of: "Resets ", with: "")
        var out: [String] = []
        for text in [full, short, bare] where !out.contains(text) { out.append(text) }
        return out
    }

    var body: some View {
        let name = tool.tool.rawValue
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(tool.tool.displayName).font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).fixedSize()
                    .layoutProbe("widget: row part name \(name)")
                ViewThatFits(in: .horizontal) {
                    ForEach(Self.resetTexts(row, tool), id: \.self) { text in
                        Text(text).lineLimit(1).fixedSize()
                            .layoutProbe("widget: row part reset \(name)")
                    }
                    // Narrower than every version: the name and the percent alone.
                    Color.clear.frame(width: 0, height: 0)
                }
                .font(.system(size: 11))
                .foregroundStyle(palette.secondary)
                Spacer(minLength: 0)
                Text(row.percentText)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1).fixedSize()
                    .layoutProbe("widget: row part percent \(name)")
            }
            UsageBar(fraction: row.usedPercent / 100, color: palette.fill(row.level), track: palette.track, height: 7)
                .opacity(tool.display.freshness == .veryStale ? 0.45 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.id == LimitKind.weekly ? "\(tool.tool.displayName): \(row.percentText). \(row.resetText)."
                            : "\(tool.tool.displayName): \(row.percentText). \(row.title). \(row.resetText).")
    }
}

struct WaitingCard: View {
    let layout: CardLayout
    let palette: Palette
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                WiggleroomMark().frame(height: 22)
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            Text(text).font(.system(size: 11)).foregroundStyle(palette.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The medium widget's All tools "As of" line (0.2.3, D186 and D187): "As of 9:29 PM · Codex 8:21 PM",
/// the older tool's part in grey like the rest. Orange, with the clock icon, is only for a tool
/// without current numbers (1.0.1, the popover's rule). It uses the longest version that fits,
/// so it is never cut off.
public struct AllToolsAsOfLine: View {
    let tools: [ToolDisplay]
    let level: Int?
    @Environment(\.colorScheme) private var scheme

    /// `level` nil picks the longest version that fits; a number draws that version (tests, renders).
    public init(tools: [ToolDisplay], level: Int? = nil) {
        self.tools = tools
        self.level = level
    }

    public var body: some View {
        let line = WidgetAsOfLine.make(tools)
        let p = Palette(scheme)
        if let level {
            version(line, level: level, palette: p)
        } else {
            ViewThatFits(in: .horizontal) {
                version(line, level: 0, palette: p)
                version(line, level: 1, palette: p)
                version(line, level: 2, palette: p)
            }
        }
    }

    private func version(_ line: WidgetAsOfLine, level: Int, palette p: Palette) -> some View {
        HStack(spacing: 4) {
            if let shared = line.shared { AsOfLine(display: shared, palette: p) }
            ForEach(Array(zip(line.older, line.olderTexts(level: level)).enumerated()), id: \.offset) { _, part in
                Text("·").foregroundStyle(p.secondary)
                // A tool that is only behind is grey; one without current numbers is orange.
                HStack(spacing: 3) {
                    if part.0.warning {
                        Image(systemName: "clock.badge.exclamationmark").imageScale(.small)
                            .layoutProbe("widget: as of part clock \(part.0.tool.rawValue)")
                    }
                    Text(part.1)
                }
                .foregroundStyle(part.0.warning ? p.amber : p.secondary)
                .layoutProbe(part.0.warning ? "widget: as of part warning \(part.0.tool.rawValue)" : nil)
                .layoutProbe("widget: as of part \(part.0.tool.rawValue)")
            }
        }
        .font(.system(size: 10))
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spokenText)
    }
}
