import Foundation

/// The one rule for when Wiggleroom draws a tool's reading as a warning (orange): only when the
/// tool has no current numbers. That is a tool still waiting for its first numbers, or one whose
/// limit has reset since it last reported. A reading that is merely old, with its limit not yet
/// reset, is no warning: its percent is still true.
///
/// The popover's rows, the widgets' "As of" time and the widgets' All tools line all ask here
/// (1.0.1), so they can't disagree. Until 1.0.1 the widgets turned the time amber after 30 minutes.
public enum NumbersWarning {
    public static func applies(to display: UsageDisplay?) -> Bool {
        !(display?.hasCurrentNumbers ?? false)
    }

    /// What VoiceOver adds to an "As of" time that is drawn as a warning. It is joined to that
    /// one time, so in a line with several tools it can't sound as if it covers the others.
    public static let spokenNote = "which may be out of date"

    /// What VoiceOver reads for a widget's "As of" time: the time, and the note only with a warning.
    public static func spokenAsOf(_ display: UsageDisplay) -> String {
        applies(to: display) ? "\(display.asOfText), \(spokenNote)" : display.asOfText
    }
}

extension UsageDisplay {
    /// True when the row the menu bar and the small widget show has a percent: the weekly limit
    /// (or the first one) has numbers, and that limit hasn't reset since they were read.
    public var hasCurrentNumbers: Bool { primary?.percent != nil }
}
