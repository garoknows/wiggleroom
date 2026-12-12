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
    /// The popover's 5-hour countdown ticks; the widget's rows show clock times.
    var live = false
    /// The popover also shows each tool's other limits at 75% or more (`compactRows`); the
    /// medium widget only has room for the weekly rows.
    var popover = false
    /// The popover's way to pick the menu bar's tool (0.3). Nil in the widget.
    var picker: MenuBarPicker? = nil

    var body: some View {
        if popover { popoverBody } else { widgetBody }
    }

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

    /// The popover (0.2.2): a tool whose numbers are older than the freshest tool's level gets its
    /// own "Codex · As of 8:21 PM" line under its rows; the shared line covers the rest (D180).
    private var popoverBody: some View {
        let plan = ToolDisplay.asOfPlan(tools)
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(tools) { t in
                PickRow(tool: t.tool, picker: picker, palette: palette) {
                    VStack(alignment: .leading, spacing: 4) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(t.compactRows) { row in
                                LimitRowView(row: Self.titled(row, t), palette: palette, live: live,
                                             dimmed: t.display.freshness == .veryStale, window: row.title)
                            }
                        }
                        if plan.separate.contains(t.tool) {
                            AsOfLine(display: t.display, palette: palette, toolName: t.tool.displayName)
                        }
                    }
                }
            }
            if let picker {
                // The "As of" line starts at the rows' left edge (the marks' column, where the
                // footer's buttons start too), and the small "Highest of my
                // tools" control shares its line when both fit (they do for every "As of" text
                // Wiggleroom writes today), so picking adds no height. If they ever don't fit,
                // the control drops to a line of its own instead of being cut off.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let shared = plan.shared { AsOfLine(display: shared, palette: palette) }
                        Spacer(minLength: 0)
                        HighestOfMyToolsRow(picker: picker)
                    }
                    .layoutProbe("popover: as of row")
                    VStack(alignment: .leading, spacing: 10) {
                        if let shared = plan.shared { AsOfLine(display: shared, palette: palette) }
                        HighestOfMyToolsRow(picker: picker)
                    }
                }
            } else if let shared = plan.shared {
                AsOfLine(display: shared, palette: palette)
            }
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
        let window = row.title
        row.title = t.tool.displayName
        row.resetText = "\(window) · \(row.resetTextShort.replacingOccurrences(of: "Resets ", with: "resets "))"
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

    /// The reset text from longest to shortest: "This week · resets Mon 1:00 AM",
    /// "resets Mon 1:00 AM", "Mon 1:00 AM".
    static func resetTexts(_ row: LimitRow, _ tool: ToolDisplay) -> [String] {
        let full = AllToolsRows.titled(row, tool).resetText
        let short = row.resetTextShort.replacingOccurrences(of: "Resets ", with: "resets ")
        let bare = short.replacingOccurrences(of: "resets ", with: "")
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
        .accessibilityLabel("\(tool.tool.displayName): \(row.percentText). \(row.title). \(row.resetText).")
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

/// The popover's way to pick the menu bar's tool: the current choice and what to do with a new one.
public struct MenuBarPicker {
    /// The menu bar's pick, or its left and right picks with two numbers (0.3.0).
    public var setup: MenuBarSetup
    /// What the marks' help tags say about the Tab key, or nil where Tab does nothing.
    public var tabHelp: String? = nil
    /// The left pick (the only one with one number).
    public var choice: MenuBarChoice { setup.left }
    public var select: (MenuBarChoice) -> Void
    /// Which mark has the keyboard focus (0.3.0). The popover owns it, so it can take the focus
    /// (and with it the blue focus ring) off a mark after a click with the pointer.
    public var focus: FocusState<MenuBarChoice?>.Binding?

    public init(choice: MenuBarChoice, select: @escaping (MenuBarChoice) -> Void, focus: FocusState<MenuBarChoice?>.Binding? = nil) {
        self.init(setup: MenuBarSetup(left: choice), select: select, focus: focus)
    }

    public init(setup: MenuBarSetup, select: @escaping (MenuBarChoice) -> Void, focus: FocusState<MenuBarChoice?>.Binding? = nil) {
        self.setup = setup
        self.select = select
        self.focus = focus
    }

    /// The SF Symbol for a mark: an empty circle, the checkmark, or (with two numbers) the
    /// system's own lettered circles for the left and the right pick.
    public static func symbol(side: MenuBarSide?, two: Bool) -> String {
        switch (side, two) {
        case (nil, _): "circle"
        case (.left?, true): "l.circle.fill"
        case (.right?, true): "r.circle.fill"
        default: "checkmark.circle.fill"
        }
    }

    /// The mark for one choice, ready to draw.
    @MainActor func mark(_ choice: MenuBarChoice, name: String, palette: Palette) -> PickMark {
        PickMark(side: setup.side(of: choice), two: setup.showsTwo, label: MenuBarChoice.pickLabel(choice: choice, setup: setup),
                 tabHelp: tabHelp, name: name, palette: palette, choice: choice, focus: focus) { select(choice) }
    }
}

/// Ties a mark's keyboard focus to the popover's record of it, when there is one.
private struct MarkFocus: ViewModifier {
    let focus: FocusState<MenuBarChoice?>.Binding?
    let choice: MenuBarChoice

    func body(content: Content) -> some View {
        if let focus {
            content.focused(focus, equals: choice)
        } else {
            content
        }
    }
}

/// The small round mark in front of a row: a checkmark on the menu bar's tool, an empty circle
/// on the others. Clicking it (or anywhere on its row) makes that tool the menu bar's tool.
/// With two numbers (0.3.0) the two picked rows show a small L and R in the same filled circle
/// instead of the checkmark: which tool is on the left of the menu bar and which on the right.
struct PickMark: View {
    /// The mark's width plus the gap to the row.
    static let gutter: CGFloat = 20

    /// The side this row's pick is on, or nil when it isn't picked.
    let side: MenuBarSide?
    /// True when the menu bar shows two numbers.
    let two: Bool
    let label: String
    /// What the help tag adds about the Tab key, where Tab does something.
    var tabHelp: String? = nil
    /// "grok" or "highest": the layout tests find the mark by it.
    let name: String
    let palette: Palette
    /// What this mark picks, and the popover's record of which mark has the keyboard focus.
    var choice: MenuBarChoice = .highest
    var focus: FocusState<MenuBarChoice?>.Binding? = nil
    let action: () -> Void

    var selected: Bool { side != nil }

    /// What the layout tests see after the mark's name: " (selected)", or " (left)" and " (right)".
    static func probeSuffix(side: MenuBarSide?, two: Bool) -> String {
        guard let side else { return "" }
        return two ? " (\(side.rawValue))" : " (selected)"
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: MenuBarPicker.symbol(side: side, two: two))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? palette.blue : palette.secondary.opacity(0.7))
                .frame(width: 14, alignment: .leading)
        }
        .buttonStyle(.plain)
        .modifier(MarkFocus(focus: focus, choice: choice))
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        // The help tag also says what Tab does (and Option-Tab, with two numbers).
        .help(tabHelp.map { "\(label). \($0)" } ?? label)
        .layoutProbe("popover: mark \(name)\(Self.probeSuffix(side: side, two: two))")
    }
}

/// One tool's block with its mark in front. Without a picker it is just the block.
struct PickRow<Content: View>: View {
    let tool: Tool
    let picker: MenuBarPicker?
    let palette: Palette
    @ViewBuilder let content: Content

    var body: some View {
        if let picker {
            HStack(alignment: .firstTextBaseline, spacing: PickMark.gutter - 14) {
                picker.mark(.tool(tool), name: tool.rawValue, palette: palette)
                content
            }
            // The whole row is a click target for the pointer; VoiceOver uses the mark.
            .contentShape(Rectangle())
            .onTapGesture { picker.select(.tool(tool)) }
        } else {
            content
        }
    }
}

/// The popover's small "Highest of my tools" control: switches the menu bar back to automatic.
public struct HighestOfMyToolsRow: View {
    let picker: MenuBarPicker
    @Environment(\.colorScheme) private var scheme

    public init(picker: MenuBarPicker) {
        self.picker = picker
    }

    public var body: some View {
        let p = Palette(scheme)
        let selected = picker.setup.side(of: .highest) != nil
        HStack(alignment: .firstTextBaseline, spacing: PickMark.gutter - 14) {
            picker.mark(.highest, name: "highest", palette: p)
            Text(MenuBarChoice.highest.title).font(.system(size: 11))
                .foregroundStyle(selected ? p.text : p.secondary)
                .lineLimit(1)
                .fixedSize()
                .accessibilityHidden(true)
        }
        .layoutProbe("popover: highest control")
        .contentShape(Rectangle())
        .onTapGesture { picker.select(.highest) }
    }
}

/// The popover's cards, top to bottom (`PopoverPlan`): the menu bar's tool first, even while it
/// waits for numbers. One tool with numbers gets its full card under its name. Two or more get
/// the compact rows (0.2.1): each tool's weekly row, plus any other limit at 75% or more, and one
/// "As of" line. A connected tool without numbers yet says when they'll come. With a picker
/// (0.3), each tool has a mark in front and a "Highest of my tools" control sits at the bottom.
public struct ToolBlocks: View {
    let plan: PopoverPlan
    let live: Bool
    let picker: MenuBarPicker?
    @Environment(\.colorScheme) private var scheme

    public init(plan: PopoverPlan, live: Bool = true, picker: MenuBarPicker? = nil) {
        self.plan = plan
        self.live = live
        self.picker = picker
    }

    /// 0.2's form: the tools in the order given, the waiting ones after them, nothing to pick.
    public init(tools: [ToolDisplay], waiting: [Tool], live: Bool = true) {
        self.init(plan: PopoverPlan(pinnedWaiting: nil, tools: tools, waiting: waiting, showsPicker: false), live: live)
    }

    public var body: some View {
        let p = Palette(scheme)
        let tools = plan.tools
        VStack(alignment: .leading, spacing: 12) {
            if let top = plan.pinnedWaiting {
                waitingBlock(top, palette: p)
                if !tools.isEmpty { Divider() }
            }
            if tools.count >= 2 {
                AllToolsRows(tools: tools, palette: p, live: live, popover: true, picker: picker)
            } else {
                ForEach(tools) { t in
                    PickRow(tool: t.tool, picker: picker, palette: p) {
                        VStack(alignment: .leading, spacing: 6) {
                            ToolHeading(name: t.tool.displayName, palette: p)
                            UsageCard(content: .usage(t.display), layout: .popover, live: live)
                        }
                    }
                }
            }
            ForEach(Array(plan.waiting.enumerated()), id: \.element) { i, tool in
                if i > 0 || !tools.isEmpty || plan.pinnedWaiting != nil { Divider() }
                waitingBlock(tool, palette: p)
            }
            // With two or more tools the control shares the "As of" line (AllToolsRows).
            if let picker, tools.count < 2 { HighestOfMyToolsRow(picker: picker) }
        }
        .foregroundStyle(p.text)
    }

    private func waitingBlock(_ tool: Tool, palette p: Palette) -> some View {
        PickRow(tool: tool, picker: picker, palette: p) {
            VStack(alignment: .leading, spacing: 4) {
                ToolHeading(name: tool.displayName, palette: p)
                Text(tool.waitingNote)
                    .font(.system(size: 11)).foregroundStyle(p.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The medium widget's All tools "As of" line (0.2.3, D186 and D187): "As of 9:29 PM · Codex 8:21 PM",
/// the older tool's part in amber with the clock icon. It uses the longest version that fits, so
/// it is never cut off.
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
            ForEach(Array(line.olderTexts(level: level).enumerated()), id: \.offset) { _, text in
                Text("·").foregroundStyle(p.secondary)
                HStack(spacing: 3) {
                    Image(systemName: "clock.badge.exclamationmark").imageScale(.small)
                    Text(text)
                }
                .foregroundStyle(p.amber)
            }
        }
        .font(.system(size: 10))
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((line.shared.map { $0.freshness == .fresh ? [$0.asOfText] : ["\($0.asOfText). These numbers may be out of date"] } ?? [])
            .appending(contentsOf: line.older.map { "\($0.tool.displayName) as of \($0.time). These numbers may be out of date" })
            .joined(separator: ". "))
    }
}

private extension Array {
    func appending(contentsOf other: [Element]) -> [Element] { self + other }
}
