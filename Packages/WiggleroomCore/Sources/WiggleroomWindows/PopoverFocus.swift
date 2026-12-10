import AppKit

/// Keeps the keyboard focus ring off the popover's marks unless the keyboard put it there (0.3.0).
///
/// The bug this fixes: with "Keyboard navigation" switched on in System Settings, macOS gives
/// the keyboard focus to the first control of a window when it opens. In the popover that is
/// the top row's mark, which then showed a square blue focus ring before any key was pressed.
@MainActor
public enum PopoverFocus {
    /// The event being handled right now. The tests put their own here.
    public static var currentEvent: () -> NSEvent? = { NSApp.currentEvent }

    /// True for a click with the mouse or trackpad. A key press (Space on a mark) and no event
    /// at all (VoiceOver pressing a mark) are not: they leave the focus where the user put it.
    public static func isPointer(_ event: NSEvent?) -> Bool {
        switch event?.type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp: true
        default: false
        }
    }

    /// Call right after the popover is shown: takes the keyboard focus off whatever macOS put
    /// it on, so no mark has a focus ring before a key is pressed. The control macOS chose is
    /// remembered as the place the Tab key starts, so keyboard use is unchanged from there.
    /// Does nothing when macOS gave the focus to no control (Keyboard navigation off).
    public static func didOpen(_ window: NSWindow?) {
        guard let window, let chosen = window.firstResponder as? NSView else { return }
        if window.initialFirstResponder == nil { window.initialFirstResponder = chosen }
        window.makeFirstResponder(nil)
    }
}
