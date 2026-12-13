import Foundation

// 0.3.0: Tab switches the menu bar's pick, and the menu bar can show two numbers.

/// Which of the menu bar's numbers a key press or a pick changes.
public enum MenuBarSide: String, Sendable, CaseIterable {
    case left, right
}

/// What the menu bar shows: one pick, or a left and a right pick (two numbers).
/// The two sides never hold the same pick.
public struct MenuBarSetup: Equatable, Sendable {
    public var left: MenuBarChoice
    /// Nil when the menu bar shows one number.
    public var right: MenuBarChoice?

    public init(left: MenuBarChoice = .default, right: MenuBarChoice? = nil) {
        self.left = left
        self.right = right
    }

    public var showsTwo: Bool { right != nil }

    public func choice(_ side: MenuBarSide) -> MenuBarChoice? {
        side == .left ? left : right
    }

    /// The side a pick is on, or nil when it is on neither.
    public func side(of choice: MenuBarChoice) -> MenuBarSide? {
        if choice == left { return .left }
        if choice == right { return .right }
        return nil
    }

    /// The saved setup. `left` is the value 0.2 and 0.3 already saved ("Menu bar shows").
    /// No saved right side means one number. A right side this version doesn't know, or one
    /// equal to the left, is replaced, so the two sides never hold the same pick.
    public static func stored(left: String?, right: String?) -> MenuBarSetup {
        let l = MenuBarChoice.stored(left)
        guard let right else { return MenuBarSetup(left: l) }
        if let r = MenuBarChoice(rawValue: right), r != l { return MenuBarSetup(left: l, right: r) }
        return MenuBarSetup(left: l, right: defaultRight(left: l, connected: []))
    }

    /// What is saved for the right side: nothing at all with one number.
    public var savedRight: String? { right?.rawValue }

    /// The right side a switch to two numbers starts with: the first connected tool that isn't
    /// on the left, else "Highest of my tools", else the first tool that isn't on the left.
    public static func defaultRight(left: MenuBarChoice, connected: [Tool]) -> MenuBarChoice {
        if let tool = Tool.allCases.first(where: { connected.contains($0) && MenuBarChoice.tool($0) != left }) { return .tool(tool) }
        if left != .highest { return .highest }
        return .tool(Tool.allCases.first { MenuBarChoice.tool($0) != left } ?? Tool.allCases[0])
    }

    /// A pick for one side. Picking what the other side shows swaps the two, so the same pick
    /// is never on both. With one number there is no right side to pick for.
    public func picking(_ choice: MenuBarChoice, side: MenuBarSide) -> MenuBarSetup {
        guard let right else {
            return side == .left ? MenuBarSetup(left: choice) : self
        }
        switch side {
        case .left: return MenuBarSetup(left: choice, right: choice == right ? left : right)
        case .right: return MenuBarSetup(left: choice == left ? right : left, right: choice)
        }
    }

    /// Back to one number: the right side is dropped, not kept for later.
    public func showingOne() -> MenuBarSetup {
        MenuBarSetup(left: left)
    }

    public func showingTwo(connected: [Tool]) -> MenuBarSetup {
        right == nil ? MenuBarSetup(left: left, right: Self.defaultRight(left: left, connected: connected)) : self
    }

    /// The Left or Right list in Settings: every choice, with the other side's pick greyed
    /// ("Grok (on the right)") and tools that aren't connected greyed as before.
    public static func options(side: MenuBarSide, setup: MenuBarSetup, connected: [Tool]) -> [MenuBarOption] {
        let other = side == .left ? setup.right : setup.left
        return MenuBarChoice.options(connected: connected).map { option in
            guard setup.showsTwo, option.choice == other else { return option }
            return MenuBarOption(choice: option.choice, title: "\(option.choice.title) (on the \(side == .left ? "right" : "left"))", enabled: false)
        }
    }
}

extension MenuBarSetup {
    /// The popover's notes for picks whose tool isn't connected (such a side shows a dash and
    /// no row carries its mark). One number keeps 0.3's wording; two numbers say which side.
    public func notConnectedNotes(connected: [Tool]) -> [String] {
        guard let right else { return left.notConnectedNote(connected: connected).map { [$0] } ?? [] }
        return [(MenuBarSide.left, left), (.right, right)].compactMap { side, choice in
            guard let tool = choice.tool, !connected.contains(tool) else { return nil }
            return "The menu bar's \(side.rawValue) number is set to \(tool.displayName), which isn't connected."
        }
    }
}

/// The order the Tab key goes through, and one step along it.
public enum MenuBarCycle {
    /// The fixed order: "Highest of my tools" (when the popover offers it), then Claude Code,
    /// Codex and Grok. Tools that aren't connected are left out. It is not the on-screen order.
    public static func choices(offersHighest: Bool, connected: [Tool]) -> [MenuBarChoice] {
        (offersHighest ? [MenuBarChoice.highest] : []) + Tool.allCases.filter(connected.contains).map(MenuBarChoice.tool)
    }

    /// The stops the Tab key makes (0.3.1): the same fixed order, without any choice that would
    /// show a dash. `tools` are the tools that have numbers. A connected tool that is waiting
    /// for its first numbers, or whose numbers are older than its last reset, is left out, the
    /// same way a tool that isn't connected is. So is "Highest of my tools" when no tool has a
    /// number to show.
    public static func choices(offersHighest: Bool, connected: [Tool], tools: [ToolDisplay]) -> [MenuBarChoice] {
        choices(offersHighest: offersHighest, connected: connected).filter { choice in
            MenuBarState.make(choice: choice, tools: tools, connected: connected).tool != nil
        }
    }

    /// One press (0.3.1): like `step(_:side:forward:offersHighest:connected:)`, but it only
    /// stops on choices that have a number to show. A pick that sits on a tool without current
    /// numbers (a click can still put it there) moves on to its neighbor. Nil when there is
    /// nowhere else to go.
    public static func step(_ setup: MenuBarSetup, side: MenuBarSide, forward: Bool, offersHighest: Bool, connected: [Tool], tools: [ToolDisplay]) -> MenuBarSetup? {
        guard Set(connected).count >= 2, let current = setup.choice(side) else { return nil }
        let other = side == .left ? setup.right : setup.left
        let allowed = choices(offersHighest: offersHighest, connected: connected, tools: tools).filter { $0 != other }
        let order = MenuBarChoice.allCases
        guard let start = order.firstIndex(of: current) else { return nil }
        for offset in 1..<order.count {
            let candidate = order[((start + (forward ? offset : -offset)) % order.count + order.count) % order.count]
            if allowed.contains(candidate) { return setup.picking(candidate, side: side) }
        }
        return nil
    }

    /// One press: the next choice for `side` (the one before it when `forward` is false),
    /// wrapping around and skipping whatever the other side shows. Nil when there is nowhere to
    /// go: fewer than two connected tools, or no right side to change.
    public static func step(_ setup: MenuBarSetup, side: MenuBarSide, forward: Bool, offersHighest: Bool, connected: [Tool]) -> MenuBarSetup? {
        guard Set(connected).count >= 2, let current = setup.choice(side) else { return nil }
        let other = side == .left ? setup.right : setup.left
        let allowed = choices(offersHighest: offersHighest, connected: connected).filter { $0 != other }
        // Walk the whole fixed order from the current pick, so a pick on a tool that is no
        // longer connected still moves on to its neighbor.
        let order = MenuBarChoice.allCases
        guard let start = order.firstIndex(of: current) else { return nil }
        for offset in 1..<order.count {
            let candidate = order[((start + (forward ? offset : -offset)) % order.count + order.count) % order.count]
            if allowed.contains(candidate) { return setup.picking(candidate, side: side) }
        }
        return nil
    }
}

extension MenuBarState {
    /// What one side shows without numbers.
    public static let sideDash = "\u{2013}"
    /// The squiggle's stand-in wherever the two numbers are written as text.
    public static let divider = "\u{2307}"

    /// One side's pick, worked out by itself. A pinned tool is never replaced by another one.
    struct Side {
        /// "28%" or the dash.
        var text: String
        /// "Claude Code 28 percent", "Grok has no numbers yet", "no numbers yet".
        var spoken: String
    }

    static func side(_ choice: MenuBarChoice, tools: [ToolDisplay], connected: [Tool]) -> Side {
        // The same function as one number, so both follow one rule.
        let one = make(choice: choice, tools: tools, connected: connected)
        let shown = one.title.trimmingCharacters(in: .whitespaces)
        if let tool = one.tool, shown.hasSuffix("%") {
            return Side(text: shown, spoken: "\(tool.displayName) \(shown.dropLast()) percent")
        }
        // No percent: the tooltip already says why ("Wiggleroom: Grok has no numbers yet").
        return Side(text: sideDash, spoken: String(one.tooltip.dropFirst("Wiggleroom: ".count)))
    }

    /// Everything the menu bar item shows for one or two numbers. With one number this is
    /// exactly `make(choice:)`. With two, both numbers are drawn in the picture (`left`, the
    /// squiggle, `right`), so `title` is empty, and each side follows the one-number rule by
    /// itself: a side whose tool has no numbers shows a dash, never another tool's percent.
    public static func make(setup: MenuBarSetup, tools: [ToolDisplay], connected: [Tool]) -> MenuBarState {
        var state = make(choice: setup.left, tools: tools, connected: connected)
        state.left = state.title.trimmingCharacters(in: .whitespaces)
        guard let right = setup.right else { return state }
        let l = side(setup.left, tools: tools, connected: connected)
        let r = side(right, tools: tools, connected: connected)
        state.title = ""
        state.left = l.text
        state.right = r.text
        state.tooltip = "Wiggleroom: \(l.spoken), \(r.spoken)"
        return state
    }

    /// "28% ⌇ 61%", or just "28%" with one number.
    public var text: String {
        right.map { "\(left) \(Self.divider) \($0)" } ?? left
    }
}

/// What VoiceOver says after a key press changed the menu bar: "Menu bar: Grok, 61 percent".
public enum MenuBarAnnouncement {
    public static func text(setup: MenuBarSetup, side: MenuBarSide, tools: [ToolDisplay], connected: [Tool]) -> String {
        let lead = setup.showsTwo ? "Menu bar, \(side.rawValue): " : "Menu bar: "
        guard let choice = setup.choice(side) else { return lead + "one number" }
        let state = MenuBarState.make(choice: choice, tools: tools, connected: connected)
        let shown = state.title.trimmingCharacters(in: .whitespaces)
        let number: String
        if state.tool != nil, shown.hasSuffix("%") {
            number = "\(shown.dropLast()) percent"
        } else if let tool = choice.tool, !connected.contains(tool) {
            number = "not connected"
        } else if state.tooltip.hasSuffix("is waiting for new numbers") {
            number = "waiting for new numbers"
        } else {
            number = "no numbers yet"
        }
        switch choice {
        case .tool(let tool): return lead + "\(tool.displayName), \(number)"
        case .highest: return lead + ([choice.title] + (state.tool.map { [$0.displayName] } ?? []) + [number]).joined(separator: ", ")
        }
    }
}

extension MenuBarChoice {
    /// The popover's blocks (0.3.0). `order` is the pick the rows were ordered by when the
    /// popover opened: the rows hold still while it is open, whatever is picked meanwhile.
    /// Nil orders by the pick itself, as before. `right` is the right side's pick, if any.
    public func popoverPlan(tools: [ToolDisplay], waiting: [Tool], orderedBy order: MenuBarChoice?, right: MenuBarChoice?) -> PopoverPlan {
        var plan = (order ?? self).popoverPlan(tools: tools, waiting: waiting)
        let pinned = self != .highest || (right != nil && right != .highest)
        plan.showsPicker = pinned || tools.count + waiting.count >= 2
        return plan
    }

    /// The same, holding the rows where they were when the popover opened. `rows` are the
    /// tools with numbers in the order they had then: new numbers arriving while the popover is
    /// open don't move them. A tool that only got numbers meanwhile comes after them. An empty
    /// list (the next opening, the renders) orders afresh.
    public func popoverPlan(tools: [ToolDisplay], waiting: [Tool], orderedBy order: MenuBarChoice?, right: MenuBarChoice?, rows: [Tool]) -> PopoverPlan {
        var plan = popoverPlan(tools: tools, waiting: waiting, orderedBy: order, right: right)
        guard !rows.isEmpty else { return plan }
        let place = { (t: ToolDisplay) in rows.firstIndex(of: t.tool) ?? Int.max }
        // (A stable sort by hand: tools that weren't there keep their own order at the end.)
        plan.tools = plan.tools.enumerated().sorted { a, b in
            place(a.element) != place(b.element) ? place(a.element) < place(b.element) : a.offset < b.offset
        }.map(\.element)
        return plan
    }

    /// The marks' help tag about Tab, or nil where Tab does nothing (fewer than two connected tools).
    public static func tabHelp(two: Bool, connected: [Tool]) -> String? {
        Set(connected).count >= 2 ? tabHelp(two: two) : nil
    }

    /// The marks' help tag about Tab (0.3.1), or nil where a press would change nothing: Tab
    /// skips tools without current numbers, so there may be nowhere to go even with two or
    /// more tools connected.
    public static func tabHelp(setup: MenuBarSetup, offersHighest: Bool, connected: [Tool], tools: [ToolDisplay]) -> String? {
        let moves = MenuBarCycle.step(setup, side: .left, forward: true, offersHighest: offersHighest, connected: connected, tools: tools) != nil
        return moves ? tabHelp(two: setup.showsTwo) : nil
    }

    /// What VoiceOver says for a mark in the popover, with one number or two.
    public static func pickLabel(choice: MenuBarChoice, setup: MenuBarSetup) -> String {
        guard setup.showsTwo else {
            switch choice {
            case .highest: return highestLabel(selected: setup.left == .highest)
            case .tool(let tool): return pickLabel(tool: tool, selected: setup.left == choice)
            }
        }
        let side = setup.side(of: choice)
        switch choice {
        case .highest:
            return side.map { "Highest of my tools, shown on the \($0.rawValue) of the menu bar" } ?? "Show the highest of my tools on the left of the menu bar"
        case .tool(let tool):
            return side.map { "Shown on the \($0.rawValue) of the menu bar" } ?? "Show \(tool.displayName) on the left of the menu bar"
        }
    }

    /// Settings > Menu bar: the note about the keys. Tab only stops on tools that have a
    /// number to show (0.3.1), so the note says so instead of promising a switch whenever two
    /// tools are connected.
    public static func keysNote(two: Bool) -> String {
        two ? "The squiggle sits between the two numbers. In the menu bar's list, Tab or the arrow keys switch the left number between the tools that have numbers, and Option-Tab switches the right one."
            : "In the menu bar's list, Tab or the arrow keys switch between the tools that have numbers right away."
    }

    /// The marks' help tag: what the Tab key does in the popover.
    public static func tabHelp(two: Bool) -> String {
        two ? "Tab or the arrow keys switch the left number. Option-Tab switches the right one."
            : "Tab or the arrow keys switch the menu bar's tool."
    }
}

/// The two web addresses Wiggleroom can open, in the user's browser and only from Settings.
/// Fixed text with nothing added: no tracking parameters. Wiggleroom itself never connects.
public enum AppLinks {
    public static let sponsors = "https://github.com/sponsors/garoknows"
    public static let releases = "https://github.com/garoknows/wiggleroom/releases"
    /// How Homebrew users get a new version.
    public static let updateCommand = "brew upgrade --cask wiggleroom"
    /// Settings' line for people who downloaded the DMG, as plain text and with the link.
    public static let updateLine = "Get new versions with `\(updateCommand)`, or from the Releases page."
    public static let updateLineMarkdown = "Get new versions with `\(updateCommand)`, or from the [Releases](\(releases)) page."
    public static let supportTitle = "Support Wiggleroom"
    /// Settings > About: the Support row's caption and its button.
    public static let supportCaption = "Free and open source. Sponsoring helps keep it going."
    public static let supportButton = "Support Wiggleroom…"
    public static let help = "https://github.com/garoknows/wiggleroom"
    public static let privacy = "https://github.com/garoknows/wiggleroom/blob/main/docs/PRIVACY.md"
    /// Settings > Tools: the one line under the rows, as plain text and with its link.
    public static let toolsFooter = "Wiggleroom reads only usage numbers that each tool saves on your Mac. Details"
    public static let toolsFooterMarkdown = "Wiggleroom reads only usage numbers that each tool saves on your Mac. [Details](\(privacy))"
    /// The same words as Tracker for GitHub's Support section.
    public static let supportNote = "Wiggleroom is free and open source. If it's useful to you, you can sponsor its development."
}
