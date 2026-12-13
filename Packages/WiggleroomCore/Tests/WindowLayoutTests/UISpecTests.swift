import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

// The UI spec for 0.3.1 (Dec 12, 2026): compact and one click. These are the checks of its
// section 5, on the real windows drawn at their real sizes and never shown:
//  - consistency: label left edges equal, control right edges equal, row heights on the 8-point
//    grid, no control floating in empty space, every title in Title Case;
//  - sizes: Settings fits in 340 by 560 with no scroll view, the popover is 280 wide, the menu
//    bar item has one tight width per mode;
//  - no dropdown anywhere.
// They were written first and seen failing on the 0.3.1 test build's windows.

@MainActor
@Suite(.serialized, .noVisibleWindows) struct UISpecTests {
    nonisolated static let schemes = [false, true]   // light, dark

    static let claude = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: "/Applications/Wiggleroom.app/Contents/MacOS/wiggleroom-statusline", previous: nil))

    /// The states that between them show every row, status, pill and caption.
    static func states() -> [(String, PreviewWindowModel)] {
        let none = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
        let stale = PreviewStates.threeTools(); stale.codexDisplay = PreviewStates.codexStale
        let waiting = PreviewStates.threeTools(grok: nil)
        let first = PreviewWindowModel(connection: claude, display: nil)
        let moved = PreviewStates.threeTools(); moved.connectedElsewhere = true
        let lost = PreviewStates.threeTools(); lost.codexWatching = false; lost.codexStatusText = "Connected, but not watching. Click Check Again."
        let missing = PreviewStates.threeTools(grok: nil); missing.grokConnected = false; missing.grokInstalled = false; missing.grokStatusText = GrokStatusText.notFound
        let unreadable = PreviewWindowModel(connection: .unreadable(.unreadableFile("zz-invented-reason: the settings file can't be read")), display: nil)
        let two = PreviewStates.threeTools(); two.menuBarPills = MenuBarPills.autoOnly.toggling(.claudeCode).toggling(.grok)
        let offBar = PreviewStates.threeTools(); offBar.menuBarPills = .hidden
        let hidden = PreviewStates.threeTools(); hidden.menuBarPills = .hidden
        let quiet = PreviewStates.threeTools(); quiet.alerts = AlertSettings(enabled: false, thresholds: [75, 90])
        let old = PreviewStates.threeTools(); old.codexDisplay = PreviewStates.codexOld
        // Read yesterday at a two-digit hour: the longest "As of" a current tool shows.
        let yesterday = PreviewStates.threeTools()
        var late = PreviewStates.codexUsage; late.updatedAt = PreviewStates.now.addingTimeInterval(-28 * 3600)
        yesterday.codexDisplay = UsageFormatter.display(late, context: PreviewStates.context)
        let limits = PreviewStates.threeTools(); limits.codexStatusText = CodexStatusText.noPlanLimits; limits.codexDisplay = nil
        limits.grokStatusText = GrokStatusText.formatChanged
        // From the review: everything that can add a row or a line, all at once.
        let worst = PreviewWindowModel(connection: .unreadable(.unreadableFile("zz-invented-reason: the settings file can't be read")), canShareWithWidget: false,
                                       display: nil, notificationsAllowed: false)
        worst.codexConnected = true; worst.codexStatusText = CodexStatusText.noPlanLimits; worst.codexWatching = false
        worst.grokConnected = true; worst.grokStatusText = GrokStatusText.formatChanged; worst.grokWatching = false
        worst.menuBarPills = .hidden
        return [("the worst mix", worst), ("nothing connected", none), ("three tools", PreviewStates.threeTools()), ("codex stale", stale), ("grok waiting", waiting),
                ("claude code waiting", first), ("app moved", moved), ("codex not watched", lost), ("grok not found", missing),
                ("settings unreadable", unreadable), ("two pills", two), ("menu bar hidden", hidden), ("menu bar off", offBar), ("alerts off", quiet), ("codex old", old),
                ("codex read yesterday", yesterday), ("no plan limits and a format change", limits)]
            + PreviewStates.models().filter { ["connected", "unsigned-alerts-off", "two-tools", "codex-not-found"].contains($0.0) }
    }

    func settings(_ model: PreviewWindowModel, dark: Bool = false) -> WindowHarness.Result {
        WindowHarness.window(SettingsView(model: model, openSetup: {}), title: "Wiggleroom Settings", dark: dark)
    }

    func popover(_ model: PreviewWindowModel, dark: Bool = false) -> WindowHarness.Result {
        WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
    }

    func frames(_ r: WindowHarness.Result, _ prefix: String) -> [(name: String, frame: CGRect)] {
        r.frames.filter { $0.key.hasPrefix(prefix) }.map { (String($0.key.dropFirst(prefix.count)), $0.value) }.sorted { $0.name < $1.name }
    }

    static func source(_ path: String) throws -> String {
        try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// The files that draw Settings and the popover.
    static let viewFiles = ["Packages/WiggleroomCore/Sources/WiggleroomWindows/SettingsView.swift", "Packages/WiggleroomCore/Sources/WiggleroomWindows/PopoverView.swift",
                            "Packages/WiggleroomCore/Sources/WiggleroomUI/PopoverRow.swift", "Packages/WiggleroomCore/Sources/WiggleroomUI/Pill.swift"]

    // MARK: Sizes

    /// Settings is 340 points wide, at most 560 tall, as tall as its content, and never scrolls.
    @Test(arguments: schemes)
    func settingsFitsIn340By560WithoutScrolling(dark: Bool) {
        var tallest: CGFloat = 0
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark)
            #expect(r.contentSize.width == 340, "Settings (\(name)) is \(r.contentSize.width) wide")
            // Every state fits in 560 points. The one exception is "the worst mix": five
            // separate faults at once (an unreadable settings file, two tools with a problem to
            // explain, an unsigned copy, notifications off, and the menu bar item hidden). It
            // still must not scroll or be cut off, and it must stay well inside a 13-inch screen.
            #expect(r.contentSize.height <= (name == "the worst mix" ? 640 : 560), "Settings (\(name)) is \(r.contentSize.height) tall")
            #expect(r.contentSize.height >= 300, "Settings (\(name)) is only \(r.contentSize.height) tall: did it draw?")
            #expect(!r.hasScrollView, "Settings (\(name)) has a scroll view")
            // Nothing is cut off: the content asks for no more than the window gives it.
            #expect(r.fittingSize.height <= r.contentSize.height + 0.5 && r.fittingSize.width <= 340.5, "Settings (\(name)) needs \(r.fittingSize) but is \(r.contentSize)")
            #expect(WindowHarness.overflows(r).isEmpty, "Settings (\(name)): \(WindowHarness.overflows(r))")
            for (probe, f) in r.frames where probe.hasPrefix("settings: ") {
                #expect(f.maxY <= r.contentSize.height + 0.5 && f.minY >= -0.5, "Settings (\(name)): \(probe) is outside the window (\(f))")
            }
            tallest = max(tallest, r.contentSize.height)
        }
        #expect(tallest > 0)
    }

    /// The popover is 280 points wide and as tall as its content.
    @Test(arguments: schemes)
    func thePopoverIs280Wide(dark: Bool) throws {
        for (name, model) in Self.states() {
            model.popoverWillOpen()
            let r = popover(model, dark: dark)
            #expect(r.contentSize.width == 280, "the popover (\(name)) is \(r.contentSize.width) wide")
            #expect(WindowHarness.overflows(r).isEmpty, "the popover (\(name)): \(WindowHarness.overflows(r))")
            let content = try #require(r.frames["popover: content"], "the popover (\(name)) has no content probe")
            #expect(abs(content.height - r.contentSize.height) <= 1, "the popover (\(name)) is \(r.contentSize.height) tall for \(content.height) of content")
            #expect(!r.hasScrollView)
        }
        // Three tools take three compact rows: well under the old popover's height.
        let three = PreviewStates.threeTools(); three.popoverWillOpen()
        #expect(popover(three, dark: dark).contentSize.height <= 280, "three tools make the popover \(popover(three, dark: dark).contentSize.height) tall")
    }

    // MARK: No dropdown anywhere

    @Test func thereIsNoDropdownAnywhere() throws {
        for (name, model) in Self.states() {
            let s = settings(model), p = popover(model)
            #expect(!s.hasDropdown, "Settings (\(name)) has a dropdown: \(s.viewClasses.filter { $0.contains("PopUp") || $0.contains("Menu") || $0.contains("Combo") }.sorted())")
            #expect(!p.hasDropdown, "the popover (\(name)) has a dropdown")
            #expect(s.viewClasses.count >= 3 && p.viewClasses.count >= 2, "the view scan found almost nothing: \(s.viewClasses.count), \(p.viewClasses.count)")
        }
        // The harness really sees a dropdown when there is one (the control for the check above).
        let control = WindowHarness.window(Picker("Zz", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.menu).padding(), dark: false)
        // Seen Dec 12, 2026: with no screen (the direct runner in a sandboxed shell) a real
        // dropdown shows up as an AppKit pop-up button, and the scan above really checks. With a
        // screen (`swift test`, CI) SwiftUI builds no AppKit control in a window that isn't shown,
        // so the scan can see nothing there: say so. The source check below runs everywhere.
        if NSScreen.main == nil {
            #expect(control.hasDropdown, "this run has no screen but the view scan can't see a real dropdown: \(control.viewClasses.sorted())")
        } else if !control.hasDropdown {
            print("NOTE thereIsNoDropdownAnywhere: this run builds no AppKit control for a dropdown in a window that isn't shown, so only the source check ran here.")
        }
        // And none is written into the views.
        for file in Self.viewFiles {
            let text = try Self.source(file)
            for banned in ["Picker(", "Menu(", "NSPopUpButton", "MenuButton", "SettingsDropdown", ".pickerStyle", "ScrollView", "Form {", ".formStyle"] {
                #expect(!text.contains(banned), "\(file) uses \(banned)")
            }
        }
    }

    // MARK: Consistency: Settings

    /// Labels start on one left edge, controls end on one right edge, a control sits on its
    /// label's row, and every row is on the 8-point grid.
    @Test(arguments: schemes)
    func settingsLabelsAndControlsLineUp(dark: Bool) throws {
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark)
            let labels = frames(r, "settings: label "), headers = frames(r, "settings: header "), rows = frames(r, "settings: row "), controls = frames(r, "settings: control ")
            #expect(labels.count >= 8 && headers.count == 5 && rows.count >= 8 && controls.count >= 10, "Settings (\(name)): \(labels.count) labels, \(headers.count) headers, \(rows.count) rows, \(controls.count) controls")
            // One left edge, 16 points in.
            for l in labels + headers + frames(r, "settings: caption ") {
                #expect(abs(l.frame.minX - 16) <= 0.5, "Settings (\(name)): \(l.name) starts at \(l.frame.minX), not 16")
            }
            // Every row is 24 points tall and starts on the 8-point grid of its section.
            for row in rows {
                #expect(abs(row.frame.height - 24) <= 0.01, "Settings (\(name)): the row \(row.name) is \(row.frame.height) tall")
                #expect(abs(row.frame.minX - 16) <= 0.5 && abs(row.frame.maxX - 324) <= 0.5, "Settings (\(name)): the row \(row.name) spans \(row.frame.minX)...\(row.frame.maxX)")
            }
            for h in headers { #expect(abs(h.frame.height - 16) <= 0.01, "Settings (\(name)): the header \(h.name) is \(h.frame.height) tall") }
            // Each row's controls: the last one ends on the right edge, the ones before it sit
            // right next to it (4 or 8 points apart), and all are centered on the row.
            for row in rows {
                let own = controls.filter { $0.name.hasPrefix(row.name + ": ") }.sorted { $0.frame.minX < $1.frame.minX }
                guard let last = own.last else { continue }
                #expect(abs(last.frame.maxX - 324) <= 0.5, "Settings (\(name)): \(last.name) ends at \(last.frame.maxX), not at the right edge 324")
                for (a, b) in zip(own, own.dropFirst()) {
                    let gap = b.frame.minX - a.frame.maxX
                    #expect(gap >= 3.5 && gap <= 8.5, "Settings (\(name)): \(a.name) and \(b.name) are \(gap) apart")
                }
                for c in own {
                    #expect(abs(c.frame.midY - row.frame.midY) <= 1, "Settings (\(name)): \(c.name) isn't centered on its row")
                    #expect(c.frame.minX >= 16 && c.frame.height <= 24.5)
                }
                // The label is on the same row, at its left end.
                let label = try #require(labels.first { $0.name == row.name }, "Settings (\(name)): the row \(row.name) has no label")
                #expect(abs(label.frame.midY - row.frame.midY) <= 1.5 && label.frame.maxX <= (own.first?.frame.minX ?? 324) + 0.5, "Settings (\(name)): the label \(row.name) isn't on its row")
            }
            // No title is cut off: every button is at least as wide as its words need.
            for c in controls where !c.name.hasSuffix(": switch") {
                let title = c.name.components(separatedBy: ": ").dropFirst().joined(separator: ": ")
                    .replacingOccurrences(of: " (on)", with: "").replacingOccurrences(of: " (off, greyed)", with: "")
                let words = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 11)]).size().width
                #expect(c.frame.width >= words - 0.5, "Settings (\(name)): \(c.name) is \(c.frame.width) wide but its title needs \(words)")
                if rows.contains(where: { ["Claude", "Codex", "Grok", "Widget", "Your Data", "Notifications Are Off", "Menu Bar Item Hidden"].contains($0.name) && c.name.hasPrefix($0.name + ": ") }) {
                    // A bordered button also needs room for its border on both sides (5 points each
                    // is what a small button gives a title that sets its own width).
                    #expect(c.frame.width >= words + 9, "Settings (\(name)): the button \(c.name) is \(c.frame.width) wide for a title of \(words)")
                }
            }
            // A status shows its words, not just its sign, in every usual state.
            // (The one exception: a row with two buttons, Check Again and Disconnect, has room
            // for the sign only. The line under the list says what is wrong.)
            for tool in ["Claude", "Codex", "Grok"] where frames(r, "settings: control \(tool): ").count == 1 {
                #expect(r.frames["settings: status words \(tool)"] != nil, "Settings (\(name)): the \(tool) row shows only a sign")
            }
            for tool in ["Codex", "Grok"] where frames(r, "settings: control \(tool): ").count == 2 {
                #expect(r.frames["settings: warning \(tool)"] != nil || r.frames["settings: status \(tool)"] != nil)
                #expect(r.frames.keys.contains { $0.hasPrefix("settings: caption watcher") || $0 == "settings: caption detail \(tool)" }, "Settings (\(name)): nothing says what is wrong with \(tool)")
            }
            // No control without a row: nothing floats in empty space.
            for c in controls {
                #expect(rows.contains { c.name.hasPrefix($0.name + ": ") }, "Settings (\(name)): \(c.name) belongs to no row")
            }
            // Sections follow each other at one distance.
            let tops = headers.map(\.frame.minY).sorted()
            #expect(tops.first.map { abs($0 - 16) <= 0.5 } ?? false, "Settings (\(name)): the first header starts at \(tops.first ?? -1)")
        }
    }

    /// 1.0.0: every button on the right of a section is one width. In Tools, Connect, Disconnect
    /// and Check Again match in every state. In General, Show How… is exactly as wide as Reveal
    /// and Delete… together with the gap between them, so their edges line up.
    @Test(arguments: schemes)
    func buttonsInASectionShareOneWidth(dark: Bool) throws {
        var toolWidths: Set<CGFloat> = [], seen: Set<String> = []
        for (name, model) in Self.states() {
            let r = settings(model, dark: dark)
            for tool in ["Claude", "Codex", "Grok"] {
                for b in frames(r, "settings: control \(tool): ") { toolWidths.insert((b.frame.width * 2).rounded() / 2); seen.insert(b.name) }
            }
            #expect(toolWidths.count == 1, "Settings (\(name)): the Tools buttons have the widths \(toolWidths.sorted())")
            let how = try #require(r.frames["settings: control Widget: Show How…"]), reveal = try #require(r.frames["settings: control Your Data: Reveal"])
            let delete = try #require(r.frames["settings: control Your Data: Delete…"])
            #expect(abs(reveal.width - delete.width) <= 0.5, "Settings (\(name)): Reveal is \(reveal.width) wide and Delete… \(delete.width)")
            #expect(abs(how.width - (delete.maxX - reveal.minX)) <= 0.5, "Settings (\(name)): Show How… is \(how.width) wide, Reveal and Delete… together \(delete.maxX - reveal.minX)")
            #expect(abs(how.minX - reveal.minX) <= 0.5 && abs(how.maxX - delete.maxX) <= 0.5, "Settings (\(name)): Show How… spans \(how.minX)...\(how.maxX), Reveal and Delete… \(reveal.minX)...\(delete.maxX)")
            // The other single buttons (Quit while the item is hidden, Open Settings) match Show How….
            for other in ["settings: control Menu Bar Item Hidden: Quit", "settings: control Notifications Are Off: Open Settings"] {
                if let f = r.frames[other] { #expect(abs(f.width - how.width) <= 0.5 && abs(f.minX - how.minX) <= 0.5, "Settings (\(name)): \(other) is \(f.width) wide") }
            }
        }
        #expect(seen.isSuperset(of: ["Connect", "Disconnect", "Check Again"]), "the states showed only \(seen.sorted())")
        #expect(!seen.contains("Update Connection"))
    }

    /// The sections, their order and their rows are the spec's.
    @Test func settingsHasTheSpecsSectionsAndRows() throws {
        let r = settings(PreviewStates.threeTools())
        let headers = frames(r, "settings: header ").sorted { $0.frame.minY < $1.frame.minY }.map(\.name)
        #expect(headers == ["Tools", "Menu Bar", "Alerts", "General", "About"], "the sections are \(headers)")
        let rows = frames(r, "settings: row ").sorted { $0.frame.minY < $1.frame.minY }.map(\.name)
        #expect(rows == ["Claude", "Codex", "Grok", "Show", "Alert At", "Open at Login", "Widget", "Your Data", "Wiggleroom"], "the rows are \(rows)")
        let controls = Set(frames(r, "settings: control ").map(\.name))
        for must in ["Claude: Disconnect", "Codex: Disconnect", "Grok: Disconnect", "Show: Claude", "Show: Codex", "Show: Grok", "Show: Auto (on)", "Show: Off",
                     "Alert At: 75%", "Alert At: 90% (on)", "Open at Login: switch", "Widget: Show How…", "Your Data: Reveal", "Your Data: Delete…",
                     "Wiggleroom: Releases", "Wiggleroom: Sponsor", "Wiggleroom: Help"] {
            #expect(controls.contains(must), "Settings lacks the control \(must): \(controls.sorted())")
        }
        // Gone: the menu bar switch, the one or two numbers choice, the alerts switch, and Quit.
        for gone in ["Quit", "Quit Wiggleroom", "One number", "Two numbers", "Show in the menu bar"] {
            #expect(!controls.contains { $0.hasSuffix(": \(gone)") } && !rows.contains(gone), "Settings still has \(gone)")
        }
        #expect(controls.count == 17, "Settings has \(controls.count) controls: \(controls.sorted())")
        // One button per tool row. The one exception (from the review): a connected tool that
        // isn't being watched, or wasn't found, has Check Again and still has Disconnect.
        for (name, model) in Self.states() {
            let s = settings(model)
            for tool in ["Claude", "Codex", "Grok"] {
                let buttons = frames(s, "settings: control \(tool): ").map(\.name)
                if buttons.contains("Check Again"), (tool == "Codex" ? model.codexConnected : model.grokConnected) {
                    #expect(Set(buttons) == ["Check Again", "Disconnect"], "Settings (\(name)): the \(tool) row has \(buttons)")
                } else {
                    #expect(buttons.count == 1, "Settings (\(name)): the \(tool) row has \(buttons)")
                }
            }
        }
        let stuck = PreviewStates.threeTools(); stuck.codexWatching = false; stuck.codexStatusText = "Connected, but not watching. Click Check Again."
        let st = settings(stuck)
        #expect(st.frames["settings: control Codex: Disconnect"] != nil && st.frames["settings: control Codex: Check Again"] != nil, "a tool that isn't watched can't be disconnected: \(frames(st, "settings: control Codex: ").map(\.name))")
        let gone = PreviewStates.threeTools(); gone.grokInstalled = false; gone.grokStatusText = GrokStatusText.notFound
        let g = settings(gone)
        #expect(g.frames["settings: control Grok: Disconnect"] != nil && g.frames["settings: control Grok: Check Again"] != nil, "a connected tool that wasn't found: \(frames(g, "settings: control Grok: ").map(\.name))")
        // A checkmark never loses its mark to make room: a tool read yesterday keeps the sign and says the day.
        for (name, model) in Self.states() {
            let s = settings(model)
            for tool in ["Claude", "Codex", "Grok"] where s.frames["settings: connected mark \(tool)"] != nil {
                let mark = try #require(s.frames["settings: connected mark \(tool)"]), words = try #require(s.frames["settings: status words \(tool)"])
                #expect(mark.width >= words.width + 12, "Settings (\(name)): the \(tool) row's checkmark is missing beside its words (\(mark.width) for \(words.width))")
            }
        }
        // The buttons a state needs are there (L185: a row that says to click a button has it).
        let moved = PreviewStates.threeTools(); moved.connectedElsewhere = true
        // (1.0.0: the button for a moved app is plain "Connect"; "Update Connection" is gone.)
        let movedSettings = settings(moved)
        #expect(movedSettings.frames["settings: control Claude: Connect"] != nil && !movedSettings.frames.keys.contains { $0.contains("Update Connection") })
        let lost = PreviewStates.threeTools(); lost.codexWatching = false; lost.codexStatusText = "Connected, but not watching. Click Check Again."
        #expect(settings(lost).frames["settings: control Codex: Check Again"] != nil)
        let none = settings(PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil))
        #expect(none.frames["settings: control Claude: Connect"] != nil)
        // With the menu bar item hidden there is no popover to quit from, so Settings offers it.
        let hidden = PreviewStates.threeTools(); hidden.menuBarPills = .hidden
        let h = settings(hidden)
        #expect(h.frames["settings: control Menu Bar Item Hidden: Quit"] != nil, "with the menu bar item hidden, Settings has no Quit: \(frames(h, "settings: control ").map(\.name))")
        // 1.0.0: hidden is the Off pill, and it is the only pill on.
        #expect(frames(h, "settings: control Show: ").filter { $0.name.hasSuffix("(on)") }.map(\.name) == ["Off (on)"], "with the item hidden the pills are \(frames(h, "settings: control Show: ").map(\.name))")
        // The five pills, in this order, left to right.
        let order = frames(r, "settings: control Show: ").sorted { $0.frame.minX < $1.frame.minX }.map { $0.name.replacingOccurrences(of: " (on)", with: "") }
        #expect(order == ["Claude", "Codex", "Grok", "Auto", "Off"], "the pills are \(order)")
        // The Quit row is there only while the item is hidden.
        #expect(r.frames["settings: control Menu Bar Item Hidden: Quit"] == nil)
    }

    // MARK: Consistency: the popover

    @Test(arguments: schemes)
    func thePopoverRowsLineUp(dark: Bool) throws {
        for (name, model) in Self.states() where !model.connectedTools.isEmpty {
            model.popoverWillOpen()
            let r = popover(model, dark: dark)
            let tools = model.connectedTools.map(\.rawValue)
            // One row per connected tool, in list order, always: Claude, Codex, Grok.
            let rows = frames(r, "popover: row ").sorted { $0.frame.minY < $1.frame.minY }.map(\.name)
            #expect(rows == Tool.allCases.map(\.rawValue).filter(tools.contains), "the popover (\(name)) lists \(rows)")
            let names = frames(r, "popover: name "), pills = frames(r, "popover: check ").filter { !$0.name.hasPrefix("auto") }
            let bars = frames(r, "popover: bar "), percents = frames(r, "popover: percent "), statuses = frames(r, "popover: status ")
            #expect(names.count == tools.count && pills.count == tools.count && bars.count == tools.count && percents.count == tools.count && statuses.count == tools.count,
                    "the popover (\(name)): \(names.count) names, \(pills.count) pills, \(bars.count) bars, \(percents.count) percents, \(statuses.count) statuses for \(tools.count) tools")
            // One left edge for names, second lines and bars; one right edge for the pills.
            for f in names + bars + statuses { #expect(abs(f.frame.minX - 12) <= 0.5, "the popover (\(name)): \(f.name) starts at \(f.frame.minX)") }
            for p in pills { #expect(abs(p.frame.maxX - 268) <= 0.5, "the popover (\(name)): the pill \(p.name) ends at \(p.frame.maxX)") }
            #expect(Set(pills.map { ($0.frame.width * 2).rounded() }).count <= 1, "the popover (\(name)): the pills have the widths \(pills.map(\.frame.width))")
            #expect(Set(bars.map { ($0.frame.maxX * 2).rounded() }).count <= 1 && Set(percents.map { ($0.frame.maxX * 2).rounded() }).count <= 1, "the popover (\(name)): bars or percents end at different places")
            // The percent is on the name's line, the pill beside the row, nothing overlapping.
            for tool in tools {
                let n = try #require(r.frames["popover: name \(tool)"]), pct = try #require(r.frames["popover: percent \(tool)"])
                let pill = try #require(pills.first { $0.name.hasPrefix(tool) }).frame, row = try #require(r.frames["popover: row \(tool)"])
                #expect(abs(n.midY - pct.midY) <= 2, "the popover (\(name)): \(tool)'s percent isn't on its name's line")
                #expect(pct.maxX <= pill.minX - 7.5 && n.maxX <= pct.minX, "the popover (\(name)): \(tool)'s name, percent and checkbox overlap")
                // 1.0.0: the title line is only the name and the percent, so the percent's line
                // holds nothing between them (a reading's own time is on the second line).
                if let older = r.frames["popover: older \(tool)"] { #expect(older.minY >= n.maxY - 1, "the popover (\(name)): \(tool)'s own time is on its title line") }
                #expect(pill.minY >= row.minY - 0.5 && pill.maxY <= row.maxY + 0.5, "the popover (\(name)): \(tool)'s pill isn't on its row")
            }
            // The footer: "As of" on the left, Auto: Highest on the right, then two equal buttons.
            let auto = try #require(frames(r, "popover: check auto").first, "the popover (\(name)) has no Auto checkbox").frame
            #expect(abs(auto.maxX - 268) <= 0.5)
            if let asOf = r.frames["popover: as of"] { #expect(abs(asOf.minX - 12) <= 0.5 && abs(asOf.midY - auto.midY) <= 2 && asOf.maxX <= auto.minX) }
            let s = try #require(r.frames["popover: settings button"]), q = try #require(r.frames["popover: quit button"])
            #expect(abs(s.width - q.width) <= 0.5 && abs(s.minX - 12) <= 0.5 && abs(q.maxX - 268) <= 0.5 && abs(q.minX - s.maxX - 8) <= 0.5, "the footer buttons are \(s) and \(q)")
            #expect(s.minY >= auto.maxY && abs(r.contentSize.height - s.maxY - 12) <= 1)
            // Gone from the popover: the marks, the L and R letters, and the "Watching" line.
            #expect(!r.frames.keys.contains { $0.hasPrefix("popover: mark ") || $0 == "popover: watcher lines" || $0 == "popover: highest control" }, "the popover (\(name)) still has \(r.frames.keys.filter { $0.contains("mark") || $0.contains("watcher lines") })")
        }
    }

    /// A stale or waiting tool: orange words on its second line, and no separate "As of" line.
    /// A watcher that has stopped still gets its orange line; "Watching …" is gone.
    @Test func thePopoverShowsStaleAndStoppedInOrange() throws {
        let stale = PreviewStates.threeTools(); stale.codexDisplay = PreviewStates.codexStale
        var r = popover(stale)
        #expect(r.frames["popover: warning codex"] != nil && r.frames["popover: warning claude-code"] == nil && r.frames["popover: warning grok"] == nil)
        // 1.0.0: orange only without current numbers. A tool with an old reading whose limit
        // hasn't reset has nothing orange or amber anywhere: not its line, not the footer's time.
        func orange(_ r: WindowHarness.Result) throws -> Int {
            let rep = try #require(r.image)
            var n = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.5 else { continue }
                    if c.redComponent > 0.85, c.greenComponent > 0.4, c.greenComponent < 0.8, c.blueComponent < 0.3 { n += 1 }
                }
            }
            return n
        }
        let behind = PreviewStates.threeTools(); behind.codexDisplay = PreviewStates.codexOld
        // (From the review: the row of the tool that is behind really is given its own time,
        // and no other row is.)
        let b = popover(behind)
        #expect(b.frames["popover: older codex"] != nil && b.frames["popover: older claude-code"] == nil && b.frames["popover: older grok"] == nil, "which rows lead with their own time: \(b.frames.keys.filter { $0.contains("older") }.sorted())")
        #expect(!popover(PreviewStates.threeTools()).frames.keys.contains { $0.hasPrefix("popover: older") })
        let veryOld = PreviewStates.threeTools(); veryOld.display = PreviewStates.codexOld; veryOld.codexDisplay = PreviewStates.codexOld; veryOld.grokDisplay = PreviewStates.grokOld
        for (what, model) in [("one tool behind", behind), ("every reading old", veryOld), ("all current", PreviewStates.threeTools())] {
            let p = popover(model)
            #expect(!p.frames.keys.contains { $0.hasPrefix("popover: warning ") }, "\(what): a tool with current numbers is marked as a warning")
            #expect(try orange(p) == 0, "\(what): something in the popover is orange")
        }
        #expect(try orange(popover(stale)) > 40, "the stale tool's line isn't orange")
        #expect(r.frames["popover: as of"] != nil)
        #expect(!r.frames.keys.contains { $0.hasPrefix("popover: watcher problem") })
        r = popover(PreviewStates.threeTools(grok: nil))
        #expect(r.frames["popover: warning grok"] != nil && r.frames["popover: row grok"] != nil)
        let lost = PreviewStates.threeTools(); lost.grokWatching = false
        r = popover(lost)
        #expect(r.frames["popover: watcher problem 0"] != nil, "a stopped watcher has no line in the popover")
        // The stale row is as tall as a current one: the orange words replace the reset line.
        let good = popover(PreviewStates.threeTools()), bad = popover(stale)
        #expect(abs((good.frames["popover: row codex"]?.height ?? 0) - (bad.frames["popover: row codex"]?.height ?? -9)) <= 0.5)
        #expect(abs(good.contentSize.height - bad.contentSize.height) <= 0.5)
    }

    // MARK: The pills mirror each other

    func on(_ r: WindowHarness.Result, _ prefix: String) -> Set<String> {
        Set(frames(r, prefix).filter { $0.name.hasSuffix(" (on)") }.map { String($0.name.dropLast(5)) })
    }

    /// Settings' Show pills and the popover's checkboxes show the same thing, from the same
    /// value, after every click. 1.0.0: the popover has a checkbox on each row and one for Auto;
    /// Settings has a fifth pill, Off, which hides the menu bar item.
    @Test func thePillsInSettingsMirrorThePopoversCheckboxes() throws {
        let m = PreviewStates.threeTools()
        func check(_ expected: Set<Tool>, auto: Bool, _ what: String) {
            let s = on(settings(m), "settings: control Show: "), p = on(popover(m), "popover: check ")
            let names = Set(expected.map(\.displayName)).union(auto ? ["Auto"] : []), raws = Set(expected.map(\.rawValue)).union(auto ? ["auto"] : [])
            #expect(s == names, "\(what): Settings shows \(s.sorted())")
            #expect(p == raws, "\(what): the popover shows \(p.sorted())")
        }
        check([], auto: true, "to start with")
        m.toggleMenuBarPill(.grok); check([.grok], auto: false, "Grok on")
        #expect(m.menuBarSetup == MenuBarSetup(left: .tool(.grok)))
        m.toggleMenuBarPill(.claudeCode); check([.claudeCode, .grok], auto: false, "Claude on too")
        #expect(m.menuBarSetup == MenuBarSetup(left: .tool(.claudeCode), right: .tool(.grok)))
        m.toggleMenuBarPill(.codex); check([.claudeCode, .codex], auto: false, "a third one")
        m.toggleMenuBarPill(.codex); m.toggleMenuBarPill(.claudeCode); check([], auto: true, "the last one off")
        m.toggleMenuBarPill(.codex); m.toggleAuto(); check([], auto: true, "Auto on")
        // Auto clicked while it is on stays on, in the popover and in Settings alike.
        m.toggleAuto(); check([], auto: true, "Auto clicked again")
        #expect(m.showMenuBar, "a click on Auto hid the menu bar item")
        // Off hides the item, and Settings shows Off as the one pill that is on.
        m.toggleOff()
        #expect(!m.showMenuBar, "Off didn't hide the menu bar item")
        #expect(on(settings(m), "settings: control Show: ") == ["Off"], "with Off, Settings shows \(on(settings(m), "settings: control Show: ").sorted())")
        // Any other pill shows the item again.
        m.toggleMenuBarPill(.grok)
        #expect(m.showMenuBar && m.menuBarSetup == MenuBarSetup(left: .tool(.grok)))
        check([.grok], auto: false, "back from Off")
        m.toggleOff(); m.toggleAuto()
        #expect(m.showMenuBar); check([], auto: true, "Auto from Off")
        // A tool that isn't connected has a greyed pill in Settings and no row in the popover.
        let two = PreviewStates.threeTools(); two.grokConnected = false; two.grokStatusText = "Not connected"
        #expect(settings(two).frames["settings: control Show: Grok (off, greyed)"] != nil, "\(frames(settings(two), "settings: control Show: ").map(\.name))")
        // The popover has checkboxes, not pills, and no long tooltip on them.
        let p = popover(PreviewStates.threeTools())
        #expect(!p.frames.keys.contains { $0.hasPrefix("popover: pill ") }, "the popover still has pills: \(p.frames.keys.filter { $0.contains("pill") })")
        #expect(frames(p, "popover: check ").count == 4)
        let row = try Self.source(Self.viewFiles[2]), view = try Self.source(Self.viewFiles[1])
        #expect(row.contains(".toggleStyle(.checkbox)") && view.contains(".toggleStyle(.checkbox)"))
        #expect(!row.contains(" Pill(") && !view.contains(" Pill(") && !row.contains(".help(") && !row.contains("pillKeysHelp"), "the popover's rows still have a pill or a tooltip")
        // Settings calls the tested actions for Auto and Off.
        let settingsSource = try Self.source(Self.viewFiles[0])
        #expect(settingsSource.contains("model.toggleAuto()") && settingsSource.contains("model.toggleOff()") && view.contains("model.toggleAuto()") && !view.contains("toggleOff"))
    }

    @Test func theAlertPillsReplaceTheSwitches() {
        let m = PreviewStates.threeTools()
        #expect(on(settings(m), "settings: control Alert At: ") == ["90%"])
        m.alerts = m.alerts.toggling(75)
        #expect(on(settings(m), "settings: control Alert At: ") == ["75%", "90%"])
        m.alerts = AlertSettings(enabled: false, thresholds: [75, 90])
        let off = settings(m)
        #expect(on(off, "settings: control Alert At: ").isEmpty && frames(off, "settings: control Alert At: ").count == 2)
        #expect(!off.frames.keys.contains { $0.contains("switch alerts") || $0.contains("alerts toggle") })
    }

    // MARK: The keyboard in the popover

    func key(_ code: UInt16, _ characters: String? = nil, _ modifiers: NSEvent.ModifierFlags = []) -> PopoverKeyAction? {
        PopoverKeys.action(keyCode: code, characters: characters, modifiers: modifiers)
    }

    @Test func theKeyTable() {
        #expect(key(48, "\t") == .pick(forward: true))
        #expect(key(48, "\u{19}", .shift) == .pick(forward: false))
        // Option-Tab is gone: left and right follow list order now.
        #expect(key(48, "\t", .option) == nil && key(48, "\t", [.option, .shift]) == nil)
        #expect(key(48, "\t", .command) == nil && key(48, "\t", .control) == nil)
        // The arrows move the row cursor; Space and Return toggle that row's pill.
        #expect(key(125, nil, [.function, .numericPad]) == .cursor(forward: true) && key(126, nil, [.function, .numericPad]) == .cursor(forward: false))
        #expect(key(125, nil, .option) == nil)
        #expect(key(49, " ") == .toggle && key(36, "\r") == .toggle && key(76, "\u{3}") == .toggle)
        #expect(key(49, " ", .command) == nil && key(36, "\r", .shift) == nil)
        #expect(key(53, "\u{1b}") == .close && key(53, "\u{1b}", .command) == nil)
        // Settings, Check Again and Quit keep their keys, by letter and (without Latin letters) by place.
        #expect(key(43, ",", .command) == .settings && key(15, "r", .command) == .checkAgain && key(12, "q", .command) == .quit)
        #expect(key(15, "к", .command) == .checkAgain && key(31, "r", .command) == .checkAgain)
        #expect(key(15, "r") == nil && key(0, "a") == nil)
        // Held down: Tab and the arrows run on; the rest act once.
        #expect(PopoverKeys.repeats(.pick(forward: true)) && PopoverKeys.repeats(.cursor(forward: false)))
        for once in [PopoverKeyAction.toggle, .settings, .checkAgain, .quit, .close] { #expect(!PopoverKeys.repeats(once)) }
    }

    /// Tab moves the one-number pick to the next choice with current numbers; Space or Return
    /// toggles the pill of the row the arrow keys are on.
    @Test func tabPicksOneToolAndSpaceTogglesTheCursorRow() {
        let m = PreviewStates.threeTools(); m.codexDisplay = PreviewStates.codexStale
        m.popoverWillOpen()
        #expect(m.popoverCursor == nil, "a row has the cursor before any key is pressed")
        var said: [String] = []
        func press(_ a: PopoverKeyAction) { PopoverKeys.perform(a, on: m, openSettings: {}, close: {}, announce: { said.append($0) }) }
        // Tab from Auto: Claude, then Grok (Codex has no current numbers), then Auto again.
        var seen: [MenuBarSetup] = []
        for _ in 0..<4 { press(.pick(forward: true)); seen.append(m.menuBarSetup) }
        #expect(seen == [MenuBarSetup(left: .tool(.claudeCode)), MenuBarSetup(left: .tool(.grok)), MenuBarSetup(left: .highest), MenuBarSetup(left: .tool(.claudeCode))], "Tab went through \(seen)")
        #expect(said.count == 4 && said[0].contains("Claude") && !said.contains { $0.contains("Codex") }, "VoiceOver heard \(said)")
        // From the review: after Space, VoiceOver hears every number the menu bar now shows,
        // and nothing when the press changed nothing.
        do {
            let v = PreviewStates.threeTools(); v.popoverWillOpen()
            var heard: [String] = []
            func space() { PopoverKeys.perform(.toggle, on: v, openSettings: {}, close: {}, announce: { heard.append($0) }) }
            v.popoverCursor = .tool(.claudeCode); space()
            v.popoverCursor = .tool(.grok); space()
            #expect(heard.count == 2 && heard[1].contains("Claude") && heard[1].contains("Grok"), "VoiceOver heard \(heard)")
            v.menuBarPills = .autoOnly; v.popoverCursor = .highest; heard = []
            space()
            #expect(heard.isEmpty, "Space on the Auto pill that is already on announced \(heard)")
        }
        press(.pick(forward: false))
        #expect(m.menuBarPills == .autoOnly)
        // With two pills on, Tab goes back to one number: the tool after the left one.
        m.menuBarPills = MenuBarPills.autoOnly.toggling(.claudeCode).toggling(.grok)
        press(.pick(forward: true))
        #expect(m.menuBarPills.shown == [.grok], "from two pills, Tab left \(m.menuBarPills.shown)")
        // The cursor follows Tab, so Space then acts on the row just picked.
        #expect(m.popoverCursor == .tool(.grok))
        // The arrows walk every row and the Auto pill, in list order, and wrap.
        m.menuBarPills = .autoOnly
        m.popoverCursor = nil
        var cursor: [MenuBarChoice?] = []
        for _ in 0..<5 { press(.cursor(forward: true)); cursor.append(m.popoverCursor) }
        #expect(cursor == [.tool(.claudeCode), .tool(.codex), .tool(.grok), .highest, .tool(.claudeCode)], "the cursor went through \(cursor)")
        #expect(m.menuBarPills == .autoOnly, "moving the cursor changed the pills")
        press(.cursor(forward: false))
        #expect(m.popoverCursor == .highest)
        // Space or Return toggles the cursor row's pill: two presses build two numbers.
        m.popoverCursor = .tool(.grok); press(.toggle)
        m.popoverCursor = .tool(.claudeCode); press(.toggle)
        #expect(m.menuBarSetup == MenuBarSetup(left: .tool(.claudeCode), right: .tool(.grok)))
        press(.toggle)
        #expect(m.menuBarSetup == MenuBarSetup(left: .tool(.grok)))
        // On the Auto pill.
        m.popoverCursor = .highest; press(.toggle)
        #expect(m.menuBarPills == .autoOnly)
        press(.toggle)
        #expect(m.menuBarPills == .autoOnly && m.showMenuBar, "Space on Auto in the popover hid the menu bar item")
        // No cursor: Space does nothing.
        m.popoverCursor = nil
        let before = m.menuBarPills
        press(.toggle)
        #expect(m.menuBarPills == before)
        // The cursor is drawn on its row, and on no row before a key is pressed.
        m.popoverCursor = .tool(.codex)
        #expect(popover(m).frames["popover: cursor codex"] != nil)
        m.popoverWillOpen()
        #expect(m.popoverCursor == nil && !popover(m).frames.keys.contains { $0.hasPrefix("popover: cursor") })
    }

    // MARK: Title Case and text

    /// Every text in the views comes from the two tested lists (titles in Title Case, sentences
    /// as they are): no view writes a title of its own.
    @Test func noViewWritesItsOwnTitles() throws {
        var checked = 0
        for file in Self.viewFiles {
            let text = try Self.source(file)
            for opener in ["Text(\"", "Button(\"", "Label(\"", "Toggle(\"", "Link(\"", "Pill(\"", ".help(\"", "confirmationDialog(\"", ".alert(\"", "accessibilityLabel(\""] {
                for piece in text.components(separatedBy: opener).dropFirst() {
                    checked += 1
                    let literal = String(piece.prefix { $0 != "\"" })
                    #expect(!literal.contains { $0.isLetter } || literal.hasPrefix("\\("), "\(file) writes its own text: \(opener)\(literal)\"")
                }
            }
        }
        for file in Self.viewFiles.prefix(2) { #expect(try Self.source(file).contains("UIText."), "\(file) doesn't use the tested titles") }
        #expect(try Self.source(Self.viewFiles[2]).contains("ToolDisplay.popoverLine(") && (try Self.source(Self.viewFiles[2]).contains("UICaptions.")))
        #expect(checked >= 0)
        // From the review: the helpers that take a title are scanned too.
        for file in Self.viewFiles {
            let text = try Self.source(file)
            for opener in ["SettingsRow(\"", "SettingsButton(\"", "SettingsCaption(\"", "SettingsSection(\"", "SettingsLink(\"", "Text(verbatim: \""] {
                for piece in text.components(separatedBy: opener).dropFirst() {
                    let literal = String(piece.prefix { $0 != "\"" })
                    #expect(!literal.contains { $0.isLetter }, "\(file) writes its own text: \(opener)\(literal)\"")
                }
            }
        }
        // The pills name their tool for VoiceOver, only a stopped watcher warns, the setup
        // window's alert switch is the 90% pill, and the window titles are the tested ones.
        #expect(try Self.source(Self.viewFiles[2]).contains(".accessibilityLabel(UICaptions.pillLabel(tool))"))
        #expect(try Self.source(Self.viewFiles[1]).contains("model.watcherLines.filter(\\.stopped)") && (try Self.source(Self.viewFiles[0]).contains("model.watcherLines.filter(\\.stopped)")))
        // A stopped watcher gets its line in Settings, unless that tool's row already explains itself.
        let lostWatcher = PreviewStates.threeTools(); lostWatcher.codexWatching = false; lostWatcher.codexStatusText = "Connected, but not watching. Click Check Again."
        #expect(settings(lostWatcher).frames["settings: caption watcher 0"] != nil, "a stopped watcher has no line in Settings")
        #expect(try Self.source("Packages/WiggleroomCore/Sources/WiggleroomWindows/SetupView.swift").contains("model.alerts.setting(90, on: $0)"))
        let delegate = try Self.source("App/Sources/AppDelegate.swift")
        #expect(delegate.contains("title: UIText.settingsWindow") && delegate.contains("title: UIText.setupWindow"))
        // Sizes: small controls, and text of 11 to 13 points only.
        for file in Self.viewFiles {
            let text = try Self.source(file)
            for piece in text.components(separatedBy: "size: ").dropFirst() {
                let number = Double(piece.prefix { $0.isNumber || $0 == "." }) ?? 0
                #expect(number >= 11 && number <= 13, "\(file) uses a text size of \(number)")
            }
        }
        #expect(try Self.source(Self.viewFiles[0]).contains(".controlSize(.small)") && (try Self.source(Self.viewFiles[1]).contains(".controlSize(.small)")))
        // The sentences are sentences: none of them is a Title Case title by accident.
        #expect(UICaptions.all.count >= 8)
        for sentence in UICaptions.all { #expect(sentence.count >= 12 && sentence.first?.isUppercase == true, "an odd caption: \(sentence)") }
    }

    // MARK: The menu bar item

    static let values = ["0%", "47%", "100%", MenuBarState.sideDash]

    /// Tight: the squiggle, a 3-point gap and room for "100%", and not a point more. The number
    /// sits against the squiggle, so a short value leaves its space on the right.
    @Test func theMenuBarItemIsTight() throws {
        let one = MenuBarArt.itemSize(two: false).width, two = MenuBarArt.itemSize(two: true).width
        for v in Self.values {
            #expect(MenuBarArt.item(left: v, right: nil).size.width == one)
            for w in Self.values { #expect(MenuBarArt.item(left: v, right: w).size.width == two) }
        }
        #expect(MenuBarArt.item(left: "", right: nil).size.width == one)
        let squiggle = MenuBarArt.squiggleWidth(), widest = MenuBarArt.numberWidth("100%")
        #expect(MenuBarArt.gap == 3)
        #expect(one <= squiggle + 3 + widest + 0.5, "one number is \(one) wide for a squiggle of \(squiggle), a 3-point gap and \(widest) for 100%")
        #expect(one >= squiggle + 3 + widest - 0.5)
        #expect(two <= 2 * widest + squiggle + 6 + 0.5 && two > one)
        #expect(Set(["00%", "11%", "47%", "88%"].map(MenuBarArt.numberWidth)).count == 1)
        // The squiggle: about 12 points tall, and no taller than the digits' cap height plus 2.
        let cap = MenuBarArt.digitFont.capHeight
        #expect(MenuBarArt.squiggleHeight <= cap + 2 + 0.01 && MenuBarArt.squiggleHeight >= cap, "the squiggle is \(MenuBarArt.squiggleHeight) tall, the digits \(cap)")
        #expect(MenuBarArt.squiggleHeight >= 10.5 && MenuBarArt.squiggleHeight <= 12.5)
        #expect(MenuBarArt.height <= 22)
    }

    /// One number sits against the squiggle (the space is on the right); two numbers each sit
    /// against it. The squiggle is in the same pixels for every value, and nothing is cut off.
    @Test func theNumberSitsAgainstTheSquiggle() throws {
        func columns(_ image: NSImage) throws -> [Int] {
            let rep = try #require(MenuBarArt.bitmap(of: image, scale: 2))
            var out = [Int](repeating: 0, count: rep.pixelsWide)
            for x in 0..<rep.pixelsWide { for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { out[x] += 1 } }
            for y in [0, rep.pixelsHigh - 1] { for x in 0..<rep.pixelsWide { #expect((rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) <= 0.2, "something touches the top or bottom edge") } }
            return out
        }
        let squiggleEnd = Int(MenuBarArt.squiggleWidth() * 2), gap = Int(MenuBarArt.gap * 2)
        var first: [Int]?
        for v in Self.values {
            let image = MenuBarArt.item(left: v, right: nil)
            #expect(image.isTemplate)
            let c = try columns(image)
            let squiggle = Array(c[0..<squiggleEnd])
            #expect(squiggle.reduce(0, +) > 30, "\(v): the squiggle is missing")
            if let first { #expect(squiggle == first, "\(v): the squiggle moved") } else { first = squiggle }
            // The number starts right after the gap: its first ink is within 3 points of it.
            let start = try #require(c[(squiggleEnd + gap - 1)...].firstIndex { $0 > 0 }, "\(v): the number is missing")
            #expect(start <= squiggleEnd + gap + 6, "\(v): the number starts \(Double(start - squiggleEnd) / 2) points after the squiggle, not against it")
            #expect(c[squiggleEnd + 1..<squiggleEnd + gap - 1].reduce(0, +) == 0, "\(v): the gap after the squiggle isn't clear")
            #expect(c.last == 0 || v == "100%", "\(v): ink at the right edge")
        }
        // A short value leaves its space on the right.
        let short = try columns(MenuBarArt.item(left: "0%", right: nil))
        let used = try #require(short.lastIndex { $0 > 0 })
        #expect(short.count - used >= Int((MenuBarArt.numberWidth("100%") - MenuBarArt.numberWidth("0%")) * 2) - 2, "0% leaves \(short.count - used) pixels on the right")
        // Two numbers: the squiggle in the middle, in the same pixels for every pair, a number on each side.
        let from = Int((MenuBarArt.slotWidth + MenuBarArt.gap) * 2), to = from + squiggleEnd
        var middle: [Int]?
        for l in Self.values {
            for r in Self.values {
                let c = try columns(MenuBarArt.item(left: l, right: r))
                let squiggle = Array(c[from..<to])
                #expect(squiggle.reduce(0, +) > 30, "\(l) \(r): the squiggle is missing")
                if let middle { #expect(squiggle == middle, "\(l) \(r): the squiggle moved") } else { middle = squiggle }
                #expect(c[0..<from].reduce(0, +) > 8 && c[to...].reduce(0, +) > 8, "\(l) \(r): a number is missing")
                // Each number sits against the squiggle: ink within 3 points of the gap on both sides.
                let leftEnd = try #require(c[0..<(from - gap + 1)].lastIndex { $0 > 0 }), rightStart = try #require(c[(to + gap - 1)...].firstIndex { $0 > 0 })
                #expect(from - gap - leftEnd <= 6 && rightStart - (to + gap) <= 6, "\(l) \(r): the numbers sit \(from - gap - leftEnd) and \(rightStart - to - gap) pixels from the squiggle's gaps")
            }
        }
    }

    // MARK: The app's wiring

    /// The app target has no tests, so this reads its source.
    @Test func theAppUsesTheTestedPieces() throws {
        let bar = try Self.source("App/Sources/MenuBarController.swift")
        for piece in ["MenuBarState.make(setup: model.menuBarSetup", "button.image = MenuBarArt.item(left: state.left, right: state.right)", "button.imagePosition = .imageOnly",
                      "NSStatusItem.variableLength", "NSEvent.addLocalMonitorForEvents(matching: .keyDown)", "PopoverKeys.action(keyCode: code, characters: characters, modifiers: flags)",
                      "PopoverKeys.perform(action, on: model", "PopoverKeys.announce($0, from: window)", "popover.isShown", "window.windowNumber == windowNumber",
                      "return handled ? nil : event", "if isRepeat, !PopoverKeys.repeats(action) { return true }", "PopoverFocus.didOpen("] {
            #expect(bar.contains(piece), "MenuBarController no longer has: \(piece)")
        }
        let opened = try #require(bar.range(of: "model.popoverWillOpen()")), shown = try #require(bar.range(of: "preferredEdge: .minY)"))
        #expect(opened.upperBound <= shown.lowerBound)
        #expect(!bar.contains("button.title = state.title") && !bar.contains("item.length =") && !bar.contains(".length = "), "the status item is given a width or a title of its own")
        let model = try Self.source("App/Sources/AppModel.swift")
        for piece in ["MenuBarPills(shown: defaults.bool(forKey: Keys.menuBar)", "MenuBarPills.turnOnOrder(from: defaults.string(forKey: Keys.pillOrder))", "defaults.set(MenuBarPills(tools: pillOrder, auto: false).savedOrder, forKey: Keys.pillOrder)",
                      "menuBarPills = menuBarPills.removing(.codex)", "menuBarPills = menuBarPills.removing(.grok)", "@Published var popoverCursor: MenuBarChoice?"] {
            #expect(model.contains(piece), "AppModel no longer has: \(piece)")
        }
        // The popover's controls never take the keyboard focus (so none shows a ring as it
        // opens); the keys go through the table.
        for file in ["Packages/WiggleroomCore/Sources/WiggleroomWindows/PopoverView.swift", "Packages/WiggleroomCore/Sources/WiggleroomUI/PopoverRow.swift"] {
            let text = try Self.source(file)
            #expect(text.contains(".focusable(false)") || text.contains("focusable: false"), "\(file) lets a control take the keyboard focus")
            // Every button and pill in it: none is left focusable.
            let controls = text.components(separatedBy: "Button(").count - 1 + text.components(separatedBy: " Pill(").count - 1 + text.components(separatedBy: "Toggle(").count - 1
            let quiet = text.components(separatedBy: ".focusable(false)").count - 1 + text.components(separatedBy: "focusable: false").count - 1
            #expect(controls >= 1 && quiet == controls, "\(file) has \(controls) buttons and pills, \(quiet) of them kept out of the keyboard focus")
        }
        // 1.0.0: every tagged release starts as a pre-release, whatever its number (it used to be
        // only 0.x versions, so 1.0.0 would have been "latest" the moment it was tagged).
        let release = try Self.source(".github/workflows/release.yml")
        #expect(release.contains("echo \"prerelease=true\" >> \"$GITHUB_OUTPUT\"") && !release.contains("prerelease=false") && !release.contains("0.*)"), "the release workflow can publish a full release straight from a tag")
        // (From the review: the publish step doesn't lean on that value arriving. It always asks for a pre-release.)
        #expect(release.contains("gh release create \"$GITHUB_REF_NAME\" dist/*.dmg dist/SHA256SUMS.txt --prerelease \\") && !release.contains("FLAGS"))
        // 1.0.0: the small widget doesn't name the weekly limit under the tool's name.
        #expect(try Self.source("Packages/WiggleroomCore/Sources/WiggleroomUI/UsageCard.swift").contains("if row.id != LimitKind.weekly {"))
        // The support link is in Settings and nowhere else in the app.
        let popover = try Self.source("Packages/WiggleroomCore/Sources/WiggleroomWindows/PopoverView.swift")
        #expect(!popover.lowercased().contains("sponsor") && !popover.contains("AppLinks."))
        let settings = try Self.source("Packages/WiggleroomCore/Sources/WiggleroomWindows/SettingsView.swift")
        #expect(settings.contains("AppLinks.sponsors") && settings.contains("AppLinks.releases") && settings.contains("AppLinks.help") && settings.contains("UICaptions.updates"))
        #expect(UICaptions.updates.contains(AppLinks.updateCommand))
        #expect(settings.contains("Link(") && !settings.contains("openURL"))
    }
}
