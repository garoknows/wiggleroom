import AppKit

/// A window in which nothing takes the keyboard focus by itself (0.3.1). The setup window and
/// the Settings window are built as this.
///
/// The bug this fixes: with "Keyboard navigation" switched on in System Settings, macOS gives
/// the keyboard focus to a window's first control as it opens. In Settings that was Claude
/// Code's "Disconnect…" button, which showed a focus ring before any key was pressed, so Space
/// or Return would have pressed it.
///
/// The rule, the same one the menu bar's list follows: a control may take the keyboard focus
/// only because of a key press or a click made in this window. The window remembers the last
/// such event it was sent, and gives the focus to a control only when that event is recent.
/// Opening the window is neither (the click or the Command-comma that opened it went to another
/// window), so nothing has the focus then, and no control has a ring.
/// Tab still walks the controls, and a click can still select the text of a caption.
@MainActor
public final class QuietFocusWindow: NSWindow {
    /// How old the last key press or click may be and still count as "this press" (seconds).
    /// SwiftUI may move the focus a moment after the event itself was handled.
    public static let recentInput: TimeInterval = 1

    /// The clock. The tests put their own here.
    public var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    /// Whether VoiceOver is on. With VoiceOver, the keyboard focus may follow VoiceOver's
    /// cursor, which sends the window no key press, so the window lets the focus move then.
    /// The app gives the window the system's answer (`AppDelegate`); the tests give their own.
    public var voiceOver: () -> Bool = { false }

    private var lastInput: (type: NSEvent.EventType, time: TimeInterval)?
    /// True while the window is handling an event it was sent.
    private var handling = false

    /// Whether an event of this type, this many seconds old, lets a control take the focus:
    /// a key going down or a mouse button, pressed just now. Nothing else does, and no event
    /// at all doesn't.
    public static func mayGiveFocus(_ type: NSEvent.EventType?, age: TimeInterval) -> Bool {
        guard let type, age >= 0, age <= recentInput else { return false }
        switch type {
        case .keyDown, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp: return true
        default: return false
        }
    }

    /// Remembers a key press or a click made in this window. `sendEvent` calls it for every
    /// event the window is sent; other kinds of event are not remembered.
    public func noteInput(_ event: NSEvent) {
        guard Self.mayGiveFocus(event.type, age: 0) else { return }
        lastInput = (event.type, uptime())
    }

    /// Forgets the last key press or click. Called when the window becomes the key window and
    /// when it closes, so a key pressed in it just before can't let macOS hand out the focus
    /// at the next opening.
    public func forgetInput() {
        lastInput = nil
    }

    public override func sendEvent(_ event: NSEvent) {
        noteInput(event)
        let before = handling
        handling = true
        defer { handling = before }
        super.sendEvent(event)
    }

    /// (A click into the window from another app makes it the key window while that click is
    /// being handled: that click is kept, so it can still select a caption's text.)
    public override func becomeKey() {
        if !handling { forgetInput() }
        super.becomeKey()
    }

    public override func close() {
        forgetInput()
        super.close()
    }

    /// Taking the focus off (nil, or the window itself) is always allowed. Giving it to a
    /// control needs a recent key press or click in this window, or VoiceOver being on.
    public override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        guard let responder, responder !== self, !voiceOver() else { return super.makeFirstResponder(responder) }
        guard Self.mayGiveFocus(lastInput?.type, age: lastInput.map { uptime() - $0.time } ?? 0) else { return false }
        return super.makeFirstResponder(responder)
    }
}
