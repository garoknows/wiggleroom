import Foundation
import Testing
@testable import WiggleroomCore

/// 1.0.1: the widgets follow the popover's rule. An "As of" time is orange only when its tool
/// has no current numbers (waiting, or its limit has reset since it last reported). A reading
/// that is merely old stays grey: the 30-minute amber rule is gone.
@Suite struct NumbersWarningTests {
    static let now = date(2027, 1, 14, 21, 31, tz: vegas)   // Thursday
    static var ctx: DisplayContext { DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour) }

    static func display(minutesOld: Double, resetInHours: Double?) -> UsageDisplay {
        let limits = resetInHours.map { [LimitWindow(id: "seven_day", usedPercent: 37, resetsAt: now.addingTimeInterval($0 * 3600))] } ?? []
        return UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-minutesOld * 60), limits: limits), context: ctx)
    }

    static func only(_ limit: LimitWindow, minutesOld: Double) -> UsageDisplay {
        UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-minutesOld * 60), limits: [limit]), context: ctx)
    }

    /// Every state a tool's reading can be in, and whether it is a warning.
    static let states: [(name: String, display: UsageDisplay?, warning: Bool)] = [
        ("read 2 minutes ago", display(minutesOld: 2, resetInHours: 96), false),
        ("read 29 minutes ago", display(minutesOld: 29, resetInHours: 96), false),
        ("read 31 minutes ago", display(minutesOld: 31, resetInHours: 96), false),
        ("read 45 minutes ago", display(minutesOld: 45, resetInHours: 96), false),
        ("read 7 hours ago", display(minutesOld: 7 * 60, resetInHours: 96), false),
        ("read 2 days ago, limit not reset", display(minutesOld: 2 * 1440, resetInHours: 96), false),
        ("limit reset since it last reported", display(minutesOld: 3 * 1440, resetInHours: -24), true),
        ("still replying, but the weekly limit is from before its reset", display(minutesOld: 1, resetInHours: -1), true),
        ("a reading with no limits", display(minutesOld: 2, resetInHours: nil), true),
        // From the review: a tool whose only limit is the 5-hour one, current and reset.
        ("only a 5-hour limit, read 50 minutes ago", only(LimitWindow(id: "five_hour", usedPercent: 37, resetsAt: now.addingTimeInterval(3600)), minutesOld: 50), false),
        ("only a 5-hour limit, reset since", only(LimitWindow(id: "five_hour", usedPercent: 37, resetsAt: now.addingTimeInterval(-3600)), minutesOld: 90), true),
        // Two limits: the weekly one decides, as in the menu bar.
        ("5-hour limit reset, weekly limit current", UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-6 * 3600), limits: [
            LimitWindow(id: "five_hour", usedPercent: 80, resetsAt: now.addingTimeInterval(-3600)),
            LimitWindow(id: "seven_day", usedPercent: 31, resetsAt: now.addingTimeInterval(2 * 86400))]), context: ctx), false),
        ("5-hour limit current, weekly limit reset", UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-60), limits: [
            LimitWindow(id: "five_hour", usedPercent: 12, resetsAt: now.addingTimeInterval(3600)),
            LimitWindow(id: "seven_day", usedPercent: 31, resetsAt: now.addingTimeInterval(-3600))]), context: ctx), true),
        ("no numbers yet", nil, true),
    ]

    @Test func orangeOnlyWithoutCurrentNumbers() {
        for s in Self.states {
            #expect(NumbersWarning.applies(to: s.display) == s.warning, "\(s.name): warning is \(NumbersWarning.applies(to: s.display))")
            if let d = s.display {
                #expect(d.hasCurrentNumbers == !s.warning, "\(s.name)")
                #expect(ToolDisplay(tool: .codex, display: d).hasCurrentNumbers == d.hasCurrentNumbers, "\(s.name): the tool and its reading disagree")
            }
        }
        // The list really covers both answers, and the ages on both sides of the old 30-minute mark.
        #expect(Self.states.filter(\.warning).count == 6 && Self.states.filter { !$0.warning }.count == 8)
    }

    /// The popover's second line, the one-tool widgets' "As of" and the All tools line give the
    /// same answer for the same reading, in every state.
    @Test func theWidgetAndThePopoverAgreeInEachState() throws {
        let fresh = ToolDisplay(tool: .claudeCode, display: Self.display(minutesOld: 2, resetInHours: 96))
        for s in Self.states {
            for older in [false, true] {
                let popover = ToolDisplay.popoverLine(tool: .codex, display: s.display, older: older).warning
                #expect(popover == s.warning, "\(s.name): the popover's line is \(popover ? "orange" : "grey")")
            }
            // (A tool with no reading at all has no "As of" in a widget: it shows the waiting card.)
            guard let display = s.display else { continue }
            let popover = ToolDisplay.popoverLine(tool: .codex, display: display, older: false).warning
            let codex = ToolDisplay(tool: .codex, display: display)
            // All tools, alone: the shared time is this tool's.
            let alone = WidgetAsOfLine.make([codex])
            #expect(alone.shared?.updatedAt == display.updatedAt && alone.older.isEmpty, "\(s.name), alone")
            #expect(alone.sharedWarning == popover, "\(s.name), alone: the widget's time is \(alone.sharedWarning ? "orange" : "grey")")
            // All tools, next to a tool read 2 minutes ago: the shared time is never orange, and
            // this tool's own part (when it has one) follows its own state.
            for tools in [[fresh, codex], [codex, fresh]] {
                let line = WidgetAsOfLine.make(tools)
                #expect(!line.sharedWarning, "\(s.name): the shared time is orange next to a tool with current numbers")
                #expect(line.shared.map { $0.hasCurrentNumbers } == true, "\(s.name): the shared time covers a tool without current numbers")
                if let own = line.older.first(where: { $0.tool == .codex }) {
                    #expect(own.warning == popover, "\(s.name): Codex's part of the line is \(own.warning ? "orange" : "grey")")
                } else {
                    // No part of its own: it is covered by the grey shared time, so it must be current.
                    #expect(!popover, "\(s.name): a tool without current numbers is covered by the grey shared time")
                }
                #expect(!line.older.contains { $0.tool == .claudeCode }, "\(s.name): the freshest tool got a part of its own")
            }
        }
    }

    /// The All tools line: which tools get a part of their own, and which of those are orange.
    @Test func theAllToolsLineMarksOnlyToolsWithoutCurrentNumbers() {
        let claude = ToolDisplay(tool: .claudeCode, display: Self.display(minutesOld: 2, resetInHours: 96))
        let behind = ToolDisplay(tool: .codex, display: Self.display(minutesOld: 70, resetInHours: 96))
        let reset = ToolDisplay(tool: .grok, display: Self.display(minutesOld: 3 * 1440, resetInHours: -24))
        let line = WidgetAsOfLine.make([claude, behind, reset])
        #expect(line.shared?.updatedAt == claude.display.updatedAt && !line.sharedWarning)
        #expect(line.older.map(\.tool) == [.codex, .grok])
        #expect(line.older.map(\.warning) == [false, true], "a tool that is only behind is grey, one whose limit has reset is orange: \(line.older.map(\.warning))")
        // Every reading old, none reset: one grey time, as in the popover's footer.
        let allOld = WidgetAsOfLine.make([ToolDisplay(tool: .claudeCode, display: Self.display(minutesOld: 120, resetInHours: 96)),
                                          ToolDisplay(tool: .codex, display: Self.display(minutesOld: 180, resetInHours: 96))])
        #expect(allOld.older.isEmpty && !allOld.sharedWarning && allOld.shared?.asOfText == "As of 6:31 PM")
        // No tool has current numbers: the one time there is to show is orange.
        let none = WidgetAsOfLine.make([reset, ToolDisplay(tool: .codex, display: Self.display(minutesOld: 3 * 1440 + 5, resetInHours: -20))])
        #expect(none.shared != nil && none.sharedWarning && none.older.allSatisfy(\.warning), "nobody has current numbers: \(none)")
        // A tool with current numbers that sits next to one without never shares its orange,
        // however fresh the other one's file is.
        let replying = ToolDisplay(tool: .codex, display: Self.display(minutesOld: 1, resetInHours: -1))
        let mixed = WidgetAsOfLine.make([ToolDisplay(tool: .claudeCode, display: behind.display), replying])
        #expect(mixed.shared?.updatedAt == behind.display.updatedAt && !mixed.sharedWarning, "the shared time must be the current tool's: \(mixed)")
        #expect(mixed.older == [WidgetAsOfLine.Older(tool: .codex, time: "9:30 PM", day: nil, warning: true)])
    }

    /// VoiceOver hears "may be out of date" exactly where the time is orange, and nowhere else.
    @Test func voiceOverHearsTheNoteOnlyWithAWarning() {
        for s in Self.states {
            guard let d = s.display else { continue }
            let spoken = NumbersWarning.spokenAsOf(d)
            #expect(spoken.hasPrefix(d.asOfText) && spoken.contains("out of date") == s.warning, "\(s.name): VoiceOver reads \(spoken)")
        }
        let claude = ToolDisplay(tool: .claudeCode, display: Self.display(minutesOld: 2, resetInHours: 96))
        let behind = ToolDisplay(tool: .codex, display: Self.display(minutesOld: 70, resetInHours: 96))
        let reset = ToolDisplay(tool: .grok, display: Self.display(minutesOld: 3 * 1440, resetInHours: -24))
        #expect(WidgetAsOfLine.make([claude, behind, reset]).spokenText
                == "As of 9:29 PM. Codex as of 8:21 PM. Grok as of Mon 9:31 PM, which may be out of date")
        #expect(WidgetAsOfLine.make([claude]).spokenText == "As of 9:29 PM")
        #expect(WidgetAsOfLine.make([reset]).spokenText == "As of Mon 9:31 PM, which may be out of date")
        // (From the review: the note belongs to one tool's part, so it can't sound as if it covers the others.)
        let two = WidgetAsOfLine.make([claude, reset, ToolDisplay(tool: .codex, display: Self.display(minutesOld: 3 * 1440, resetInHours: -24))]).spokenText
        #expect(two == "As of 9:29 PM. Grok as of Mon 9:31 PM, which may be out of date. Codex as of Mon 9:31 PM, which may be out of date")
        #expect(WidgetAsOfLine.make([]).spokenText == "")
    }

    /// No view decides its colour by the reading's age any more: they ask the one rule.
    @Test func noViewColoursByTheThirtyMinuteRule() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        var asked: [String] = []
        var files = 0
        for folder in ["WiggleroomCore", "WiggleroomUI", "WiggleroomWindows"] {
            for name in try FileManager.default.contentsOfDirectory(atPath: sources.appendingPathComponent(folder).path) where name.hasSuffix(".swift") {
                let text = try String(contentsOf: sources.appendingPathComponent(folder).appendingPathComponent(name), encoding: .utf8)
                files += 1
                for old in ["freshness == .fresh", "freshness != .fresh", "freshness == .stale", "freshness != .stale"] {
                    #expect(!text.contains(old), "\(name) still decides something by the 30-minute mark: \(old)")
                }
                if text.contains("NumbersWarning.applies(") { asked.append(name) }
            }
        }
        // (From the review: the app and the widget extension too.)
        let root = sources.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for folder in ["App/Sources", "Widgets/Sources"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path).filter { $0.hasSuffix(".swift") }
            #expect(!names.isEmpty, "no source files in \(folder)")
            for name in names {
                let text = try String(contentsOf: root.appendingPathComponent(folder).appendingPathComponent(name), encoding: .utf8)
                #expect(!text.contains("freshness") && !text.contains(".amber"), "\(folder)/\(name) picks a colour or reads a reading's age by itself")
            }
        }
        #expect(files > 20, "only \(files) source files were read")
        // The popover's line, the widgets' "As of" and the All tools line each ask the rule.
        #expect(asked.sorted() == ["Pills.swift", "Tools.swift", "UsageCard.swift"], "the rule is asked in: \(asked.sorted())")
    }
}
