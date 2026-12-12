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

    /// True when a row's status line gets the green checkmark in front: plain "Connected".
    public static func showsCheckmark(status: String) -> Bool { status == "Connected" }

    /// Shown for Claude Code while it is connected and nothing has arrived yet.
    public static let claudeCodeWaiting = "No numbers from Claude Code yet. They arrive with your next Claude Code reply."
}

extension MenuBarSetup {
    /// Settings' one caption line under a menu bar dropdown whose pick is a tool that isn't
    /// connected ("Grok isn't connected"). Nil for a connected tool and for "Highest of my tools".
    public func notConnectedCaption(side: MenuBarSide, connected: [Tool]) -> String? {
        guard let tool = choice(side)?.tool, !connected.contains(tool) else { return nil }
        return "\(tool.displayName) isn't connected"
    }
}
