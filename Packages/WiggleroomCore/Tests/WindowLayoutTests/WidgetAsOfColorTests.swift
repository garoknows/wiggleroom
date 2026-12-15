import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// 1.0.1: the widgets follow the popover's rule, on the drawn pictures. For the same reading
/// the widget's "As of" time and the popover's row are orange together or grey together:
/// orange only when the tool has no current numbers. The 30-minute amber rule is gone.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct WidgetAsOfColorTests {
    static let medium = CGSize(width: 332, height: 138)
    static let small = CGSize(width: 138, height: 138)

    static func reading(minutesOld: Double, resetInHours: Double) -> UsageDisplay {
        let now = PreviewStates.now
        return UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-minutesOld * 60), limits: [
            LimitWindow(id: LimitKind.weekly, usedPercent: 37, resetsAt: now.addingTimeInterval(resetInHours * 3600), label: "This week", windowMinutes: 10080),
        ]), context: PreviewStates.context)
    }

    /// Each state of a reading that a widget can draw, and whether it is a warning.
    static var states: [(name: String, display: UsageDisplay, warning: Bool)] {
        [("read 2 minutes ago", reading(minutesOld: 2, resetInHours: 96), false),
         ("read 45 minutes ago", reading(minutesOld: 45, resetInHours: 96), false),
         ("read 7 hours ago", reading(minutesOld: 7 * 60, resetInHours: 96), false),
         ("read 2 days ago, limit not reset", reading(minutesOld: 2 * 1440, resetInHours: 96), false),
         ("limit reset since it last reported", reading(minutesOld: 3 * 1440, resetInHours: -24), true),
         ("still replying, but the weekly limit is from before its reset", reading(minutesOld: 1, resetInHours: -1), true)]
    }

    /// How many pixels are the warning orange (the palette's amber).
    static func orange(_ r: WindowHarness.Result) throws -> Int {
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

    static func widget(_ content: WidgetContent, _ layout: CardLayout, dark: Bool) -> WindowHarness.Result {
        let size = layout == .small ? small : medium
        return WindowHarness.popover(WidgetCard(content: content, layout: layout, live: false).frame(width: size.width, height: size.height), dark: dark)
    }

    /// The orange counter can count: a bar at 80% is amber, one at 37% is not.
    @Test func theOrangeCounterSeesOrange() throws {
        let now = PreviewStates.now
        let high = UsageFormatter.display(UsageSnapshot(updatedAt: now, limits: [
            LimitWindow(id: LimitKind.weekly, usedPercent: 80, resetsAt: now.addingTimeInterval(86400), label: "This week", windowMinutes: 10080),
        ]), context: PreviewStates.context)
        #expect(try Self.orange(Self.widget(.tool(ToolDisplay(tool: .codex, display: high)), .small, dark: false)) > 50)
        #expect(try Self.orange(Self.widget(.tool(ToolDisplay(tool: .codex, display: Self.states[0].display)), .small, dark: false)) == 0)
    }

    /// One tool, small and medium: the "As of" time is orange only without current numbers.
    @Test(arguments: [false, true])
    func theOneToolWidgetsAsOfIsOrangeOnlyWithoutCurrentNumbers(dark: Bool) throws {
        for s in Self.states {
            let codex = ToolDisplay(tool: .codex, display: s.display)
            for layout in [CardLayout.small, .medium] {
                let r = Self.widget(.tool(codex), layout, dark: dark)
                let what = "\(s.name), \(layout), \(dark ? "dark" : "light")"
                #expect(r.frames["card: as of"] != nil, "\(what): no As of line was drawn: \(r.frames.keys.sorted())")
                #expect((r.frames["card: as of warning"] != nil) == s.warning, "\(what): the As of line is \(s.warning ? "not " : "")marked as a warning")
                // The small clock comes with the orange and never without it.
                #expect((r.frames["card: as of clock"] != nil) == s.warning, "\(what): the clock is \(s.warning ? "missing" : "shown")")
                let n = try Self.orange(r)
                #expect((n > 0) == s.warning, "\(what): \(n) orange pixels")
            }
        }
    }

    /// All tools, next to Claude read 4 minutes ago: the shared time stays grey; a tool that is
    /// only behind gets its own time in grey; a tool without current numbers gets it in orange.
    @Test(arguments: [false, true])
    func theAllToolsLineIsOrangeOnlyForAToolWithoutCurrentNumbers(dark: Bool) throws {
        let claude = ToolDisplay(tool: .claudeCode, display: PreviewStates.bothLimits)
        for s in Self.states {
            let codex = ToolDisplay(tool: .codex, display: s.display)
            let r = Self.widget(.all([claude, codex]), .medium, dark: dark)
            let what = "\(s.name), \(dark ? "dark" : "light")"
            #expect(r.frames["card: as of"] != nil && r.frames["card: as of warning"] == nil, "\(what): the shared time is missing or marked as a warning")
            let ownPart = ToolDisplay.asOfPlan([claude, codex]).separate.contains(.codex) || s.warning
            #expect((r.frames["widget: as of part codex"] != nil) == ownPart, "\(what): Codex's own part: \(r.frames.keys.filter { $0.contains("as of") }.sorted())")
            #expect((r.frames["widget: as of part warning codex"] != nil) == s.warning, "\(what): Codex's part is \(s.warning ? "not " : "")marked as a warning")
            #expect((r.frames["widget: as of part clock codex"] != nil) == s.warning, "\(what): the clock beside Codex's part is \(s.warning ? "missing" : "shown")")
            #expect(r.frames["card: as of clock"] == nil, "\(what): the grey shared time has a clock")
            #expect(r.frames["widget: as of part claude-code"] == nil)
            let n = try Self.orange(r)
            #expect((n > 0) == s.warning, "\(what): \(n) orange pixels")
        }
        // Nobody has current numbers: the one time there is to show is orange.
        let none = Self.widget(.all([ToolDisplay(tool: .claudeCode, display: Self.states[4].display), ToolDisplay(tool: .codex, display: Self.states[4].display)]), .medium, dark: dark)
        #expect(none.frames["card: as of warning"] != nil, "no tool has current numbers, and the time isn't marked as a warning")
        #expect(try Self.orange(none) > 0)
    }

    /// The widget and the popover, drawn from the same reading, agree in each state.
    @Test(arguments: [false, true])
    func theWidgetAndThePopoverAgreeOnTheDrawnPictures(dark: Bool) throws {
        var answers: Set<Bool> = []
        for s in Self.states {
            let model = PreviewStates.threeTools(); model.codexDisplay = s.display
            let popover = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
            let inPopover = popover.frames["popover: warning codex"] != nil
            #expect(popover.frames["popover: status codex"] != nil, "\(s.name): the popover drew no Codex row")
            let codex = ToolDisplay(tool: .codex, display: s.display)
            let small = Self.widget(.tool(codex), .small, dark: dark)
            let medium = Self.widget(.tool(codex), .medium, dark: dark)
            let all = Self.widget(.all([ToolDisplay(tool: .claudeCode, display: PreviewStates.bothLimits), codex]), .medium, dark: dark)
            let inWidgets = [small.frames["card: as of warning"] != nil, medium.frames["card: as of warning"] != nil, all.frames["widget: as of part warning codex"] != nil]
            #expect(inWidgets == [inPopover, inPopover, inPopover], "\(s.name): the popover's row is \(inPopover ? "orange" : "grey"), the small, medium and All tools widgets say \(inWidgets)")
            // And the colour that is really drawn.
            let drawn = try [popover, small, medium, all].map { try Self.orange($0) > 0 }
            #expect(drawn == [inPopover, inPopover, inPopover, inPopover], "\(s.name): orange is drawn in the popover and the three widgets: \(drawn)")
            #expect(inPopover == s.warning, "\(s.name)")
            answers.insert(inPopover)
        }
        #expect(answers == [true, false], "the states only ever gave one answer")
    }
}
