import Foundation

/// The words of one tool's row in Settings > Tools (0.3.0): a status line such as
/// "Connected · As of 2:41 PM", then any longer notes, each on its own line.
public enum ToolStatusLine {
    /// The two statuses short enough to share a line with the time of the last numbers.
    static let short = ["Connected", "Not connected"]

    /// `status` is the tool's status text, `asOf` its numbers' "As of 2:41 PM" (nil with no
    /// numbers) and `notes` whatever else the row has to say. A short status and the time
    /// share the first line; a status that is a sentence keeps its line to itself.
    public static func lines(status: String, asOf: String?, notes: [String] = []) -> [String] {
        var out: [String]
        if let asOf {
            out = short.contains(status) ? ["\(status) · \(asOf)"] : [status, asOf]
        } else {
            out = [status]
        }
        return out + notes.filter { !$0.isEmpty }
    }

    /// Claude Code's status and the note that goes with it, from its settings file.
    public static func claudeCode(_ connection: ClaudeSettingsEditor.Status, elsewhere: Bool) -> (status: String, note: String?) {
        switch connection {
        case .connected(let command):
            if elsewhere { return ("Connected, but to a copy of Wiggleroom in another place. Click Update Connection.", nil) }
            return ("Connected", command.previous == nil ? nil : "Your own status line still runs after Wiggleroom.")
        case .notConnected(let other):
            return ("Not connected", other ? "You have your own status line; Wiggleroom will keep it working." : nil)
        case .noSettingsFile:
            return ("Not connected", "Claude Code has no settings file yet; Wiggleroom will create one.")
        case .unreadable(let reason):
            return (reason.message, nil)
        }
    }

    /// One tool's row in Settings > Tools, ready to draw (0.3.1).
    public struct Row: Equatable, Sendable {
        /// The status line first, then the notes.
        public var lines: [String]
        /// True puts the green checkmark in front of the status line.
        public var checkmark: Bool
        /// True draws the status line in orange.
        public var warning: Bool
    }

    /// The row for one tool, showing the same state as the popover (0.3.1). `status` is the
    /// tool's status text and `display` its numbers (nil with none).
    /// - Plainly connected with current numbers: the green checkmark, "Connected · As of 2:41 PM".
    /// - Connected, but its numbers are older than its last reset: no checkmark, and the
    ///   popover row's own words in orange, "No new numbers since Nov 12".
    /// - Connected and waiting for its first numbers: no checkmark, and the popover's note in
    ///   orange, "Connected. Your numbers appear after Codex's next reply."
    /// - Anything else (not connected, or a status that is a sentence): as before. It is orange
    ///   only when the caller says the row needs a click (`needsAttention`).
    public static func row(tool: Tool, status: String, display: UsageDisplay?, notes: [String] = [], needsAttention: Bool = false) -> Row {
        let more = notes.filter { !$0.isEmpty }
        let waiting = "Connected. \(tool.waitingNote)"
        // Waiting for its first numbers, whichever way the status says it.
        if display == nil, status == "Connected" || status == waiting {
            return Row(lines: [waiting] + more, checkmark: false, warning: true)
        }
        // Only plain "Connected" can get the checkmark.
        guard status == "Connected", let display else {
            return Row(lines: lines(status: status, asOf: display?.asOfText, notes: notes), checkmark: false, warning: needsAttention)
        }
        let shown = ToolDisplay(tool: tool, display: display)
        if let stale = shown.staleNote { return Row(lines: [stale] + more, checkmark: false, warning: true) }
        // Numbers, but no limit to show a percent for: say when they were read, without the checkmark.
        guard shown.hasCurrentNumbers else { return Row(lines: lines(status: "Connected", asOf: display.asOfText, notes: notes), checkmark: false, warning: false) }
        return Row(lines: lines(status: "Connected", asOf: display.asOfText, notes: notes), checkmark: true, warning: false)
    }
}

extension MenuBarSetup {
    /// Settings' one caption line under a menu bar dropdown whose pick is a tool that isn't
    /// connected ("Grok isn't connected"). Nil for a connected tool and for "Highest of my tools".
    public func notConnectedCaption(side: MenuBarSide, connected: [Tool]) -> String? {
        guard let tool = choice(side)?.tool, !connected.contains(tool) else { return nil }
        return "\(tool.displayName) isn't connected"
    }
}
