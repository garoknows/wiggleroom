import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

// The Settings window as a grouped Form (Dec 12, 2026): system text styles only, one leading
// edge for every row label, one width for the controls at the right of a section's rows, and
// a compact window that is as tall as its content up to a limit.

@MainActor
@Suite(.serialized, .noVisibleWindows) struct SettingsFormTests {
    nonisolated static let schemes = [false, true]   // light, dark

    /// The states that between them show every row, caption and button title.
    static func states() -> [(String, PreviewWindowModel)] {
        let none = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
        let two = PreviewStates.models()[2].1
        let twoNumbers = PreviewStates.threeTools(); twoNumbers.menuBarChoice = .tool(.claudeCode); twoNumbers.menuBarRight = .tool(.grok)
        let pinnedGone = PreviewStates.threeTools(); pinnedGone.grokConnected = false
        pinnedGone.grokStatusText = "Not connected"; pinnedGone.menuBarChoice = .tool(.grok)
        let moved = PreviewStates.threeTools(); moved.connectedElsewhere = true
        let lost = PreviewStates.threeTools()
        lost.codexWatching = false; lost.codexStatusText = "Connected, but not watching. Click Check Again."
        let missing = PreviewStates.threeTools(grok: nil)
        missing.grokConnected = false; missing.grokInstalled = false; missing.grokStatusText = GrokStatusText.notFound
        return [("nothing connected", none), ("two tools", two), ("three tools", PreviewStates.threeTools()), ("two numbers", twoNumbers),
                ("pinned tool not connected", pinnedGone), ("app moved", moved), ("codex not watched", lost), ("grok not found", missing)]
            + PreviewStates.models().filter { ["connected", "unsigned-alerts-off"].contains($0.0) }
    }

    func settings(_ model: PreviewWindowModel, dark: Bool, legacyScrollers: Bool = false, maxHeight: CGFloat? = nil) -> WindowHarness.Result {
        let view = maxHeight.map { SettingsView(model: model, openSetup: {}, maxHeight: $0) } ?? SettingsView(model: model, openSetup: {})
        return WindowHarness.window(view, dark: dark, legacyScrollers: legacyScrollers)
    }

    static var source: String {
        get throws {
            try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("Packages/WiggleroomCore/Sources/WiggleroomWindows/SettingsView.swift"), encoding: .utf8)
        }
    }

    // MARK: Native style

    /// Settings is a grouped Form, and every font in it is a system text style: no point sizes,
    /// no weights or designs of its own, no control sizes.
    @Test func settingsIsAGroupedFormWithSystemTextStylesOnly() throws {
        let source = try Self.source
        #expect(source.contains("Form {") && source.contains(".formStyle(.grouped)"))
        let styles: Set<String> = [".largeTitle", ".title", ".title2", ".title3", ".headline", ".subheadline", ".body", ".callout", ".footnote", ".caption", ".caption2"]
        var fonts = 0
        for piece in source.components(separatedBy: ".font(").dropFirst() {
            fonts += 1
            let argument = String(piece.prefix { $0 != ")" && $0 != "\n" })
            #expect(styles.contains(argument), "Settings sets a font that isn't a plain system text style: .font(\(argument))")
        }
        #expect(fonts >= 1, "the scan found no font at all; is it reading the right file?")
        for banned in ["size:", "Font.system", "Font.custom", ".custom(", "NSFont", ".controlSize", ".fontWeight", ".fontDesign", ".weight(", ".scaleEffect", "ScrollView {", "RoundedRectangle"] {
            #expect(!source.contains(banned), "Settings uses \(banned)")
        }
    }

    // MARK: One leading edge

    /// Every row's label starts at the same x, in every section and state.
    @Test(arguments: schemes, [false, true])
    func everyRowLabelStartsAtOneEdge(dark: Bool, legacyScrollers: Bool) {
        var seen = Set<String>()
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark, legacyScrollers: legacyScrollers)
            let labels = r.frames.filter { $0.key.hasPrefix("settings: label ") }
            #expect(labels.count >= 16, "Settings (\(name)) reported only \(labels.count) row labels: \(labels.keys.sorted())")
            guard let edge = labels.values.map(\.minX).min() else { continue }
            for (probe, f) in labels {
                #expect(abs(f.minX - edge) <= 0.5, "Settings (\(name)): \(probe) starts at x \(f.minX), another label at \(edge)")
                #expect(f.width > 8, "Settings (\(name)): \(probe) is \(f.width) wide")
            }
            // Captions sit under their label, on the same edge.
            for (probe, f) in r.frames where probe.hasPrefix("settings: caption ") {
                #expect(abs(f.minX - edge) <= 0.5, "Settings (\(name)): \(probe) starts at x \(f.minX), the labels at \(edge)")
            }
            // One-line rows keep one rhythm, whether they hold a switch, a button or a dropdown.
            let pitch = { (a: String, b: String) -> CGFloat? in
                guard let a = labels["settings: label \(a)"], let b = labels["settings: label \(b)"] else { return nil }
                return b.minY - a.minY
            }
            let pitches = [pitch("alerts", "alerts level 75"), pitch("alerts level 75", "alerts level 90"), pitch("show in the menu bar", "menu bar count"),
                           pitch("open at login", "widget"), pitch("data file", "delete data")]
            #expect(!pitches.contains(nil), "Settings (\(name)) lacks a row label")
            let found = pitches.compactMap { $0 }
            #expect((found.max() ?? 0) - (found.min() ?? 0) <= 0.5 && (found.min() ?? 0) >= 32 && (found.max() ?? 99) <= 44, "Settings (\(name)): one-line rows are \(found) apart")
            seen.formUnion(labels.keys)
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
        }
        // Every section is in there: tools, alerts, menu bar, general, your data, about.
        for label in ["Claude Code", "Codex", "Grok", "alerts", "alerts level 75", "alerts level 90", "notifications off", "show in the menu bar",
                      "menu bar count", "menu bar left", "menu bar right", "open at login", "widget", "quit", "data file", "delete data",
                      "version", "updates", "support", "help"] {
            #expect(seen.contains("settings: label \(label)"), "no state showed the row label \(label)")
        }
    }

    // MARK: One width on the right

    /// In every section the buttons at the right share one width and one right edge, the same
    /// rule as the dropdowns; the width is on the 8-point grid and holds the longest title.
    @Test(arguments: schemes, [false, true])
    func theControlsOnTheRightShareAWidthInEachSection(dark: Bool, legacyScrollers: Bool) {
        var titles: [String: Set<String>] = [:]
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark, legacyScrollers: legacyScrollers)
            let buttons = r.frames.filter { $0.key.hasPrefix("settings: button ") }
            let dropdowns = r.frames.filter { $0.key.hasPrefix("settings: dropdown ") }
            #expect(buttons.count >= 9, "Settings (\(name)) reported only the buttons \(buttons.keys.sorted())")
            #expect(dropdowns.count >= 2)
            var bySection: [String: [(String, CGRect)]] = [:]
            for (probe, f) in buttons {
                // "settings: button tools: Disconnect"
                let rest = probe.dropFirst("settings: button ".count)
                guard let colon = rest.firstIndex(of: ":") else { Issue.record("odd probe \(probe)"); continue }
                let section = String(rest[..<colon])
                // The title, without the row's name that Tools buttons carry: "Disconnect [Codex]".
                let title = String(rest[rest.index(colon, offsetBy: 2)...]).components(separatedBy: " [")[0]
                bySection[section, default: []].append((title, f))
                titles[section, default: []].insert(title)
            }
            for (section, list) in bySection {
                guard let want = WindowSizes.settingsButtonWidths[section] else { Issue.record("no width for the section \(section)"); continue }
                for (title, f) in list {
                    #expect(abs(f.width - want) <= 0.5, "Settings (\(name)): \(section) button \(title) is \(f.width) wide, the section's width is \(want)")
                }
            }
            // One right edge for every button, dropdown and switch row in the window. A row with
            // two buttons (Check Again next to Disconnect) has its last one on the edge, and
            // the other 8 points to its left.
            guard let edge = dropdowns.values.first?.maxX else { continue }
            for (probe, f) in buttons.merging(dropdowns, uniquingKeysWith: { a, _ in a }) {
                if probe.contains(": Check Again ["), let partner = buttons[probe.replacingOccurrences(of: ": Check Again [", with: ": Disconnect [")] {
                    #expect(abs(partner.minX - f.maxX - 8) <= 0.5, "Settings (\(name)): \(probe) ends at x \(f.maxX), Disconnect starts at \(partner.minX)")
                    #expect(abs(partner.midY - f.midY) <= 0.5)
                    continue
                }
                #expect(abs(f.maxX - edge) <= 1, "Settings (\(name)): \(probe) ends at x \(f.maxX), the dropdowns at \(edge)")
            }
            // The switches themselves, not their rows.
            let switches = r.frames.filter { $0.key.hasPrefix("settings: switch ") }
            #expect(switches.count == 5, "Settings (\(name)) has the switches \(switches.keys.sorted())")
            for (probe, f) in switches {
                #expect(abs(f.maxX - edge) <= 1.5, "Settings (\(name)): \(probe) ends at x \(f.maxX), the dropdowns at \(edge)")
                #expect(f.width >= 20 && f.width <= 60, "Settings (\(name)): \(probe) is \(f.width) wide")
            }
            if name == "codex not watched" {
                #expect(buttons["settings: button tools: Check Again [Codex]"] != nil && buttons["settings: button tools: Disconnect [Codex]"] != nil)
            }
        }
        // Each width: on the grid, and wide enough for every title its section shows.
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        for (section, width) in WindowSizes.settingsButtonWidths {
            #expect(Int(width) % 8 == 0, "the \(section) buttons are \(width) wide, off the 8-point grid")
            let shown = titles[section] ?? []
            #expect(!shown.isEmpty, "no state showed a button in the section \(section)")
            let longest = shown.map { NSAttributedString(string: $0, attributes: [.font: font]).size().width }.max() ?? 0
            #expect(width >= longest + 20, "the \(section) buttons are \(width) wide, but the longest title needs \(longest) plus the bezel")
            #expect(width <= longest + 20 + 24, "the \(section) buttons are \(width) wide for a longest title of \(longest)")
        }
        #expect(titles["tools"] == ["Connect", "Disconnect", "Disconnect…", "Update Connection", "Check Again"])
        #expect(titles["about"] == ["Releases", "Support Wiggleroom…", "Help and Source Code"])
        #expect(titles["general"] == ["Show How…", "Quit Wiggleroom"])
        #expect(titles["data"] == ["Reveal in Finder", "Delete…"])
        #expect(titles["alerts"] == ["Open Settings"])
    }

    // MARK: The window's size

    /// 500 points wide. As tall as its content, up to the limit, and then it scrolls.
    @Test(arguments: schemes, [false, true])
    func theWindowIsCompactAndFitsItsContent(dark: Bool, legacyScrollers: Bool) {
        #expect(WindowSizes.settings.width == 500)
        #expect(WindowSizes.settings.height <= 680 && WindowSizes.settings.height >= 480 && Int(WindowSizes.settings.height) % 8 == 0)
        for (name, model) in Self.states() {
            // The real window: every state has more to show than the limit, so it is exactly the limit.
            let r = settings(model, dark: dark, legacyScrollers: legacyScrollers)
            #expect(r.contentSize.width == WindowSizes.settings.width, "Settings (\(name)) is \(r.contentSize.width) wide")
            #expect(abs(r.contentSize.height - WindowSizes.settings.height) <= 0.5, "Settings (\(name)) is \(r.contentSize.height) tall, the limit is \(WindowSizes.settings.height)")
            // With room to spare the window is as tall as its content: nothing is cut off, and
            // there is no empty space under the last line.
            let roomy = settings(model, dark: dark, legacyScrollers: legacyScrollers, maxHeight: 4000)
            #expect(roomy.contentSize.width == WindowSizes.settings.width)
            #expect(roomy.contentSize.height > WindowSizes.settings.height && roomy.contentSize.height < 3000,
                    "Settings (\(name)) with room to spare is \(roomy.contentSize.height) tall")
            if let last = roomy.frames["settings: disclaimer"], let first = roomy.frames["settings: label Claude Code"] {
                #expect(last.maxY <= roomy.contentSize.height + 0.5, "Settings (\(name)): the last line ends at y \(last.maxY) in a window \(roomy.contentSize.height) tall")
                let below = roomy.contentSize.height - last.maxY
                #expect(below >= 8 && below <= 40, "Settings (\(name)): \(below) points of space under the last line")
                #expect(first.minY >= 8 && first.minY <= 80)
            } else {
                Issue.record("Settings (\(name)) lacks the first or last probe")
            }
            for (probe, f) in roomy.frames where probe.hasPrefix("settings: ") {
                #expect(f.maxY <= roomy.contentSize.height + 0.5 && f.minY >= -0.5, "Settings (\(name)): \(probe) is outside the window (y \(f.minY)...\(f.maxY))")
            }
            #expect(WindowHarness.overflows(roomy).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(roomy))")
        }
        // A smaller limit is kept too.
        let small = settings(PreviewStates.threeTools(), dark: dark, legacyScrollers: legacyScrollers, maxHeight: 400)
        #expect(abs(small.contentSize.height - 400) <= 0.5, "with a limit of 400 the window is \(small.contentSize.height) tall")
    }

    // MARK: What moved

    /// The Status card is gone: each tool's row carries its status line, and the "isn't signed"
    /// note is one footer line in Tools, only in an unsigned copy.
    @Test(arguments: schemes)
    func toolsRowsCarryTheStatusAndTheUnsignedNoteShowsOnlyWhenItApplies(dark: Bool) throws {
        let three = settings(PreviewStates.threeTools(), dark: dark)
        for tool in ["Claude Code", "Codex", "Grok"] {
            let label = try #require(three.frames["settings: label \(tool)"]), status = try #require(three.frames["settings: caption \(tool) 0"], "the \(tool) row has no status line")
            let button = try #require(three.frames["settings: button tools: Disconnect\(tool == "Claude Code" ? "…" : "") [\(tool)]"], "the \(tool) row has no button beside it")
            #expect(button.minY < status.maxY && button.maxY > label.minY, "the \(tool) button isn't beside its row")
            #expect(status.minY >= label.maxY - 1 && status.minY <= label.maxY + 6, "the \(tool) status line isn't right under its name")
            #expect(button.minX >= status.maxX, "the \(tool) button overlaps its status line")
        }
        #expect(three.frames["settings: unsigned note"] == nil, "a signed copy shows the unsigned note")
        let unsigned = PreviewStates.models().first { $0.0 == "unsigned-alerts-off" }!.1
        #expect(!unsigned.canShareWithWidget)
        let u = settings(unsigned, dark: dark)
        let note = try #require(u.frames["settings: unsigned note"], "an unsigned copy doesn't say so")
        let grok = try #require(u.frames["settings: Grok row"]), alerts = try #require(u.frames["settings: label alerts"])
        #expect(note.minY >= grok.maxY && note.maxY <= alerts.minY, "the unsigned note isn't in the Tools footer")
        // The words on the rows are the tested ones.
        let source = try Self.source
        // (0.3.1: each row comes from `ToolStatusLine.row`, with the tool's numbers.)
        #expect(source.contains("ToolStatusLine.row(tool: .codex, status: model.codexStatusText, display: numbers(.codex))"))
        #expect(source.contains("ToolStatusLine.row(tool: .grok, status: model.grokStatusText, display: numbers(.grok))"))
        #expect(source.contains("ToolStatusLine.claudeCode(model.connection, elsewhere: model.connectedElsewhere)"))
        #expect(!source.contains("\"Status\""))
    }

    /// Something that needs a click keeps its orange status line: a settings file that can't
    /// be read, and a connection to a copy of Wiggleroom somewhere else. Nothing else is orange.
    @Test(arguments: schemes)
    func aStatusThatNeedsAttentionIsMarked(dark: Bool) {
        let moved = PreviewStates.threeTools(); moved.connectedElsewhere = true
        let broken = PreviewWindowModel(connection: .unreadable(.notJSON("zz-invented")), display: nil)
        for (name, model) in [("app moved", moved), ("settings unreadable", broken)] {
            let r = settings(model, dark: dark)
            #expect(r.frames["settings: warning Claude Code"] != nil, "Settings (\(name)) doesn't mark Claude Code's status")
            #expect(r.frames["settings: warning Codex"] == nil && r.frames["settings: warning Grok"] == nil)
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
        }
        for (name, model) in Self.states() where name != "app moved" {
            let r = settings(model, dark: dark)
            #expect(!r.frames.keys.contains { $0.hasPrefix("settings: warning ") }, "Settings (\(name)) marks \(r.frames.keys.filter { $0.hasPrefix("settings: warning ") })")
            #expect(r.frames["settings: caption Claude Code 0"] != nil)
        }
    }

    /// The green checkmark is back in front of "Connected" (Dec 12): on each connected tool's
    /// status line, at the labels' edge, and on no other status.
    @Test(arguments: schemes)
    func aConnectedToolHasTheCheckmarkBeforeItsStatus(dark: Bool) throws {
        let three = settings(PreviewStates.threeTools(), dark: dark)
        for tool in ["Claude Code", "Codex", "Grok"] {
            let mark = try #require(three.frames["settings: connected mark \(tool)"], "the \(tool) row has no checkmark")
            let status = try #require(three.frames["settings: caption \(tool) 0"]), label = try #require(three.frames["settings: label \(tool)"])
            #expect(mark == status, "the checkmark isn't part of the \(tool) status line")
            #expect(abs(status.minX - label.minX) <= 0.5)
        }
        let none = settings(PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil), dark: dark)
        #expect(!none.frames.keys.contains { $0.hasPrefix("settings: connected mark ") })
        // Connected, but something needs a click: no checkmark on that row, the others keep theirs.
        let moved = PreviewStates.threeTools(); moved.connectedElsewhere = true
        let lost = PreviewStates.threeTools(); lost.codexWatching = false; lost.codexStatusText = "Connected, but not watching. Click Check Again."
        let waiting = PreviewStates.threeTools(grok: nil)
        for (name, model, without) in [("app moved", moved, "Claude Code"), ("codex not watched", lost, "Codex"), ("grok waiting", waiting, "Grok")] {
            let r = settings(model, dark: dark)
            let marked = Set(r.frames.keys.filter { $0.hasPrefix("settings: connected mark ") }.map { String($0.dropFirst("settings: connected mark ".count)) })
            #expect(marked == Set(["Claude Code", "Codex", "Grok"]).subtracting([without]), "Settings (\(name)) marks \(marked.sorted())")
        }
        let source = try Self.source
        #expect(source.contains("Image(systemName: \"checkmark.circle.fill\")") && source.contains(".foregroundStyle(.green)"))
        // (0.3.1: the rule is `ToolStatusLine.row`, which also needs current numbers.)
        #expect(source.components(separatedBy: "ToolStatusLine.row(tool: ").count == 4, "each of the three rows asks the tested rule")
    }

    /// The Tools footer is short (Dec 12): one line saying what Wiggleroom reads, with a Details
    /// link to the privacy page, and the unsigned note only in an unsigned copy.
    @Test(arguments: schemes, [false, true])
    func theToolsFooterIsTwoShortLinesAtMost(dark: Bool, legacyScrollers: Bool) throws {
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark, legacyScrollers: legacyScrollers)
            let line = try #require(r.frames["settings: tools footer line"], "Settings (\(name)) has no Tools footer line")
            let grok = try #require(r.frames["settings: Grok row"]), alerts = try #require(r.frames["settings: label alerts"])
            #expect(line.height <= 18, "Settings (\(name)): the footer line is \(line.height) tall, more than one line")
            #expect(line.minY >= grok.maxY && line.maxY <= alerts.minY)
            let note = r.frames["settings: unsigned note"]
            #expect((note != nil) == !model.canShareWithWidget, "Settings (\(name)): the unsigned note \(note == nil ? "is missing" : "shows in a signed copy")")
            // From the last row to the next section: the footer's own lines and nothing more.
            let lines = [note, line].compactMap { $0 } + r.frames.filter { $0.key.hasPrefix("settings: watcher line ") }.values
            let text = lines.map(\.height).reduce(0, +)
            let top = lines.map(\.minY).min() ?? 0, bottom = lines.map(\.maxY).max() ?? 0
            #expect(bottom - top <= text + CGFloat(lines.count - 1) * 6 + 0.5, "Settings (\(name)): something else is in the Tools footer (\(bottom - top) points for \(text) of text)")
            // Nothing follows the line: Alerts starts as soon after it as General starts after
            // the Menu bar section's footer.
            let keys = try #require(r.frames["settings: menu bar keys note"]), login = try #require(r.frames["settings: label open at login"])
            #expect(abs((alerts.minY - line.maxY) - (login.minY - keys.maxY)) <= 1,
                    "Settings (\(name)): \(alerts.minY - line.maxY) points from the Tools footer to Alerts, \(login.minY - keys.maxY) after the Menu bar footer")
            if let note { #expect(note.height <= 34 && note.maxY <= line.minY + 0.5, "Settings (\(name)): the unsigned note is \(note.height) tall") }
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
        }
        let source = try Self.source
        #expect(source.contains("Text(.init(AppLinks.toolsFooterMarkdown))"))
        for gone in ["More tools:", "See which are coming", "newest session log", "Grok Bot keeps on this Mac", "TOOLS.md"] {
            #expect(!source.contains(gone), "Settings still says: \(gone)")
        }
    }

    /// A menu bar pick that isn't connected: one caption line under its row, and only then.
    @Test(arguments: schemes)
    func aPickThatIsNotConnectedGetsACaptionUnderItsRow(dark: Bool) throws {
        let gone = PreviewStates.threeTools(); gone.grokConnected = false; gone.grokStatusText = "Not connected"; gone.menuBarChoice = .tool(.grok)
        let r = settings(gone, dark: dark)
        let caption = try #require(r.frames["settings: caption menu bar left 0"], "no caption under the row")
        let label = try #require(r.frames["settings: label menu bar left"])
        #expect(caption.minY >= label.maxY - 1 && caption.minY <= label.maxY + 6)
        #expect(r.frames["settings: caption menu bar left 1"] == nil, "more than one caption line")
        let fine = settings(PreviewStates.threeTools(), dark: dark)
        #expect(fine.frames["settings: caption menu bar left 0"] == nil)
        // Two numbers, the right pick gone: the caption is under Right only.
        let two = PreviewStates.threeTools(); two.grokConnected = false; two.grokStatusText = "Not connected"
        two.menuBarChoice = .tool(.claudeCode); two.menuBarRight = .tool(.grok)
        let t = settings(two, dark: dark)
        #expect(t.frames["settings: caption menu bar right 0"] != nil && t.frames["settings: caption menu bar left 0"] == nil)
        let source = try Self.source
        #expect(source.contains("model.menuBarSetup.notConnectedCaption(side: side, connected: model.connectedTools)"))
    }
}
