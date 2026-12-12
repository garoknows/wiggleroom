import Foundation
import Testing
@testable import WiggleroomCore

/// 0.3: the menu bar shows the tool you pick (PRD section 4).
@Suite struct MenuBarChoiceTests {
    let now = date(2027, 1, 14, 14, 45, tz: vegas)
    var ctx: DisplayContext { DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour) }

    /// A tool with a weekly limit at `week` percent. `week` nil: no limits at all.
    /// `resetPassed`: its week already reset, so it has a row but no percent ("Waiting").
    func tool(_ t: Tool, week: Double?, resetPassed: Bool = false) -> ToolDisplay {
        var limits: [LimitWindow] = []
        if let week {
            limits.append(LimitWindow(id: "seven_day", usedPercent: week, resetsAt: now.addingTimeInterval(resetPassed ? -600 : 4 * 86400)))
        }
        return ToolDisplay(tool: t, display: UsageFormatter.display(UsageSnapshot(updatedAt: now.addingTimeInterval(-900), limits: limits), context: ctx))
    }

    // MARK: The list

    @Test func theChoicesAreBuiltFromTheToolList() {
        #expect(MenuBarChoice.allCases == [.highest] + Tool.allCases.map { MenuBarChoice.tool($0) })
        #expect(MenuBarChoice.allCases.count == Tool.allCases.count + 1)
        #expect(MenuBarChoice.allCases.map(\.title) == ["Highest of my tools", "Claude Code", "Codex", "Grok"])
        #expect(MenuBarChoice.default == .highest)
        #expect(MenuBarChoice.highest.tool == nil && MenuBarChoice.tool(.grok).tool == .grok)
    }

    @Test func toolsThatAreNotConnectedAreGreyedAndKeepTheirNames() {
        let one = MenuBarChoice.options(connected: [.claudeCode])
        #expect(one.map(\.title) == ["Highest of my tools", "Claude Code", "Codex", "Grok"])
        #expect(one.map(\.enabled) == [true, true, false, false])
        #expect(one.map(\.choice) == MenuBarChoice.allCases)
        let all = MenuBarChoice.options(connected: [.grok, .codex, .claudeCode])
        #expect(all.map(\.title) == ["Highest of my tools", "Claude Code", "Codex", "Grok"])
        #expect(all.map(\.enabled) == [true, true, true, true])
        // Nothing connected yet: "Highest of my tools" can still be chosen, no tool can.
        let none = MenuBarChoice.options(connected: [])
        #expect(none.map(\.enabled) == [true, false, false, false])
        // The names carry no "(not connected)" (0.3.0): Settings says so under the row instead.
        #expect(none.map(\.title) == MenuBarChoice.allCases.map(\.title))
        // One option per choice, each with its own id (the picker needs that).
        #expect(Set(all.map(\.id)).count == all.count)
    }

    // MARK: Remembered across relaunches

    @Test func theSavedValueBringsBackTheSameChoice() {
        for choice in MenuBarChoice.allCases {
            #expect(MenuBarChoice.stored(choice.rawValue) == choice, "\(choice) was saved as \(choice.rawValue)")
        }
        // The words 0.2 saved still mean the same thing, so an upgrade keeps the choice.
        #expect(MenuBarChoice.stored("highest") == .highest)
        #expect(MenuBarChoice.stored("claude-code") == .tool(.claudeCode))
        #expect(MenuBarChoice.stored("codex") == .tool(.codex))
        #expect(MenuBarChoice.stored("grok") == .tool(.grok))
        #expect(MenuBarChoice.tool(.grok).rawValue == "grok" && MenuBarChoice.highest.rawValue == "highest")
    }

    @Test func aToolThisVersionDoesNotHaveFallsBackToHighest() {
        // Saved by a version that had another tool, or damaged, or never saved.
        for raw in ["gemini-cli", "copilot", "", "Codex", "CLAUDE-CODE", " grok", "tool(grok)", "0"] {
            #expect(MenuBarChoice.stored(raw) == .highest, "\"\(raw)\" should fall back to Highest of my tools")
            #expect(MenuBarChoice(rawValue: raw) == nil)
        }
        #expect(MenuBarChoice.stored(nil) == .highest)
    }

    // MARK: The selection always wins

    /// Every way a pinned tool can be without a number.
    enum Missing: CaseIterable { case notConnected, connectedNoFile, noLimits, weekResetPassed }

    /// PRD section 4.3: a pinned tool never falls back to a different tool. For every tool,
    /// every way of having no number, and every mix of other tools with numbers, the menu bar
    /// shows an empty gauge and a dash, names only the pinned tool, and shows no percent at all.
    @Test func aPinnedToolNeverFallsBackToAnotherTool() {
        let percents: [Tool: Double] = [.claudeCode: 91.2, .codex: 64, .grok: 37.5]
        var checked = 0
        for pinned in Tool.allCases {
            let others = Tool.allCases.filter { $0 != pinned }
            // Every subset of the other tools has numbers (including none of them).
            for mask in 0..<(1 << others.count) {
                let withNumbers = others.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
                for missing in Missing.allCases {
                    var tools = withNumbers.map { tool($0, week: percents[$0]!) }
                    var connected = withNumbers
                    switch missing {
                    case .notConnected: break
                    case .connectedNoFile: connected.append(pinned)
                    case .noLimits: connected.append(pinned); tools.append(tool(pinned, week: nil))
                    case .weekResetPassed: connected.append(pinned); tools.append(tool(pinned, week: 88, resetPassed: true))
                    }
                    let what = "\(pinned) pinned, \(missing), others with numbers: \(withNumbers)"
                    let choice = MenuBarChoice.tool(pinned)
                    let state = MenuBarState.make(choice: choice, tools: tools, connected: connected)
                    #expect(state.tool == nil, "\(what): the menu bar shows \(String(describing: state.tool))'s number")
                    #expect(state.title == " \u{2013}", "\(what): the title is \"\(state.title)\"")
                    #expect(state.gaugeFraction == 0, "\(what): the gauge is \(state.gaugeFraction) full")
                    #expect(state.tooltip.contains(pinned.displayName), "\(what): the tooltip is \"\(state.tooltip)\"")
                    for other in others {
                        #expect(!state.tooltip.contains(other.displayName), "\(what): the tooltip names \(other.displayName): \"\(state.tooltip)\"")
                    }
                    #expect(!(state.title + state.tooltip).contains { $0.isNumber || $0 == "%" }, "\(what): a number is shown: \"\(state.title)\" \"\(state.tooltip)\"")
                    // The same rule one level down: the pick is the pinned tool or nothing.
                    let pick = choice.pick(from: tools)
                    #expect(pick == nil || pick?.tool == pinned, "\(what): picked \(String(describing: pick?.tool))")
                    // The popover: a pinned tool that is connected is the top block, with or
                    // without numbers, and the pin can always be undone there.
                    let plan = choice.popoverPlan(tools: tools, waiting: connected.filter { c in !tools.contains { $0.tool == c } })
                    #expect(plan.showsPicker, "\(what): a pin must always be undoable from the popover")
                    switch missing {
                    case .notConnected: #expect(plan.pinnedWaiting == nil && !plan.tools.contains { $0.tool == pinned }, "\(what): \(plan)")
                    case .connectedNoFile: #expect(plan.pinnedWaiting == pinned, "\(what): the top block is \(String(describing: plan.pinnedWaiting))")
                    case .noLimits, .weekResetPassed: #expect(plan.pinnedWaiting == nil && plan.tools.first?.tool == pinned, "\(what): the top row is \(String(describing: plan.tools.first?.tool))")
                    }
                    checked += 1
                }
            }
        }
        #expect(checked == 3 * 4 * 4)   // 3 tools pinned x 4 mixes of the other two x 4 ways of having no number
    }

    /// With numbers, the pinned tool's own percent shows, however high the others are.
    @Test func aPinnedToolShowsItsOwnNumberEvenWhenOthersAreHigher() {
        let tools = [tool(.claudeCode, week: 91.2), tool(.codex, week: 64), tool(.grok, week: 3.1)]
        for (pinned, title, fraction) in [(Tool.grok, " 4%", 0.031), (.codex, " 64%", 0.64), (.claudeCode, " 92%", 0.912)] {
            for order in [tools, tools.reversed()] {
                let state = MenuBarState.make(choice: .tool(pinned), tools: order, connected: Tool.allCases)
                #expect(state.tool == pinned)
                #expect(state.title == title)
                #expect(abs(state.gaugeFraction - fraction) < 0.0001)
                #expect(state.tooltip == "Wiggleroom: \(pinned.displayName), This week \(title.dropFirst()) used")
            }
        }
    }

    /// Only "Highest of my tools" picks a tool by itself.
    @Test func highestStillPicksTheHighestTool() {
        let tools = [tool(.claudeCode, week: 41), tool(.codex, week: 64), tool(.grok, week: 27)]
        let state = MenuBarState.make(choice: .highest, tools: tools, connected: Tool.allCases)
        #expect(state.tool == .codex && state.title == " 64%" && abs(state.gaugeFraction - 0.64) < 0.0001)
        #expect(state.tooltip == "Wiggleroom: Codex, This week 64% used")
        // A tool whose week reset (no percent) never wins while another has a number.
        let reset = MenuBarState.make(choice: .highest, tools: [tool(.codex, week: 99, resetPassed: true), tool(.grok, week: 27)], connected: [.codex, .grok])
        #expect(reset.tool == .grok && reset.title == " 27%")
        // Nothing has numbers: blank, as in 0.2 (the dash is for a tool the user picked).
        let none = MenuBarState.make(choice: .highest, tools: [], connected: [.claudeCode])
        #expect(none == MenuBarState(title: "", tooltip: "Wiggleroom: no numbers yet", gaugeFraction: 0, tool: nil))
        let onlyReset = MenuBarState.make(choice: .highest, tools: [tool(.codex, week: 99, resetPassed: true)], connected: [.codex])
        #expect(onlyReset.tool == nil && onlyReset.title == "" && onlyReset.gaugeFraction == 0)
    }

    @Test func theEmptyStatesTooltipSaysWhy() {
        let others = [tool(.claudeCode, week: 41)]
        #expect(MenuBarState.make(choice: .tool(.grok), tools: others, connected: [.claudeCode, .grok]).tooltip
                == "Wiggleroom: Grok has no numbers yet")
        #expect(MenuBarState.make(choice: .tool(.codex), tools: others, connected: [.claudeCode, .codex]).tooltip
                == "Wiggleroom: Codex has no numbers yet")
        #expect(MenuBarState.make(choice: .tool(.codex), tools: others, connected: [.claudeCode]).tooltip
                == "Wiggleroom: Codex isn't connected")
        #expect(MenuBarState.make(choice: .tool(.codex), tools: others + [tool(.codex, week: 70, resetPassed: true)], connected: [.claudeCode, .codex]).tooltip
                == "Wiggleroom: Codex is waiting for new numbers")
        #expect(MenuBarState.dash == " \u{2013}")
    }

    // MARK: The popover

    @Test func thePinnedToolIsTheTopRowEvenWhileItWaits() {
        let claude = tool(.claudeCode, week: 41), codex = tool(.codex, week: 64)
        // Grok pinned, connected, no numbers: Grok's waiting block is on top.
        let waiting = MenuBarChoice.tool(.grok).popoverPlan(tools: [claude, codex], waiting: [.grok])
        #expect(waiting.pinnedWaiting == .grok)
        #expect(waiting.tools.map(\.tool) == [.codex, .claudeCode])   // the rest keep the Highest order
        #expect(waiting.waiting == [])
        // Codex pinned and waiting, Grok waiting too: only the pinned one moves up.
        let two = MenuBarChoice.tool(.codex).popoverPlan(tools: [claude], waiting: [.codex, .grok])
        #expect(two.pinnedWaiting == .codex && two.tools.map(\.tool) == [.claudeCode] && two.waiting == [.grok])
        // Pinned with numbers: first among the tools, nothing lifted from the waiting ones.
        let numbers = MenuBarChoice.tool(.claudeCode).popoverPlan(tools: [codex, claude], waiting: [.grok])
        #expect(numbers.pinnedWaiting == nil && numbers.tools.map(\.tool) == [.claudeCode, .codex] && numbers.waiting == [.grok])
        // Highest: nothing is lifted, the highest tool is first.
        let auto = MenuBarChoice.highest.popoverPlan(tools: [claude, codex], waiting: [.grok])
        #expect(auto.pinnedWaiting == nil && auto.tools.map(\.tool) == [.codex, .claudeCode] && auto.waiting == [.grok])
        // Pinned but not connected at all: it has no row, and nothing else takes its place on top by a mark.
        let gone = MenuBarChoice.tool(.grok).popoverPlan(tools: [claude, codex], waiting: [])
        #expect(gone.pinnedWaiting == nil && gone.tools.map(\.tool) == [.codex, .claudeCode])
        // No tool is ever lost or doubled.
        for choice in MenuBarChoice.allCases {
            let plan = choice.popoverPlan(tools: [claude], waiting: [.codex, .grok])
            let all = (plan.pinnedWaiting.map { [$0] } ?? []) + plan.tools.map(\.tool) + plan.waiting
            #expect(all.sorted { $0.rawValue < $1.rawValue } == Tool.allCases.sorted { $0.rawValue < $1.rawValue }, "\(choice): \(all)")
        }
    }

    @Test func thePopoverOffersThePickWithTwoToolsOrAPin() {
        let claude = tool(.claudeCode, week: 41), codex = tool(.codex, week: 64)
        // One connected tool and nothing pinned: the popover stays as it was in 0.2.
        #expect(!MenuBarChoice.highest.popoverPlan(tools: [claude], waiting: []).showsPicker)
        #expect(!MenuBarChoice.highest.popoverPlan(tools: [], waiting: [.grok]).showsPicker)
        #expect(!MenuBarChoice.highest.popoverPlan(tools: [], waiting: []).showsPicker)
        // Two connected tools, with or without numbers.
        #expect(MenuBarChoice.highest.popoverPlan(tools: [claude, codex], waiting: []).showsPicker)
        #expect(MenuBarChoice.highest.popoverPlan(tools: [claude], waiting: [.grok]).showsPicker)
        // A pin can always be undone from the popover, even with one tool or a tool that's gone.
        #expect(MenuBarChoice.tool(.claudeCode).popoverPlan(tools: [claude], waiting: []).showsPicker)
        #expect(MenuBarChoice.tool(.grok).popoverPlan(tools: [claude], waiting: []).showsPicker)
        #expect(MenuBarChoice.tool(.grok).popoverPlan(tools: [], waiting: []).showsPicker)
    }

    /// Pinned to a tool that isn't connected: no row can carry the checkmark, so one line says so.
    @Test func thePopoverSaysWhenThePinnedToolIsNotConnected() {
        #expect(MenuBarChoice.tool(.grok).notConnectedNote(connected: [.claudeCode, .codex])
                == "The menu bar is set to Grok, which isn't connected.")
        #expect(MenuBarChoice.tool(.codex).notConnectedNote(connected: [])
                == "The menu bar is set to Codex, which isn't connected.")
        // Connected (with or without numbers), or nothing pinned: no note.
        #expect(MenuBarChoice.tool(.grok).notConnectedNote(connected: [.grok]) == nil)
        #expect(MenuBarChoice.highest.notConnectedNote(connected: []) == nil)
        #expect(MenuBarChoice.highest.notConnectedNote(connected: Tool.allCases) == nil)
    }

    @Test func voiceOverSaysWhatAMarkDoes() {
        #expect(MenuBarChoice.pickLabel(tool: .grok, selected: false) == "Show Grok in the menu bar")
        #expect(MenuBarChoice.pickLabel(tool: .claudeCode, selected: false) == "Show Claude Code in the menu bar")
        for t in Tool.allCases {
            #expect(MenuBarChoice.pickLabel(tool: t, selected: true) == "Shown in the menu bar")
            #expect(MenuBarChoice.pickLabel(tool: t, selected: false) == "Show \(t.displayName) in the menu bar")
        }
        #expect(MenuBarChoice.highestLabel(selected: false) == "Show the highest of my tools in the menu bar")
        #expect(MenuBarChoice.highestLabel(selected: true) == "Highest of my tools, shown in the menu bar")
    }
}
