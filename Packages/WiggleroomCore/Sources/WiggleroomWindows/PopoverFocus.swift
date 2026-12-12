import AppKit
import SwiftUI

/// Keeps the keyboard focus ring off the popover's marks unless the keyboard put it there (0.3.0).
///
/// The bug this fixes: with "Keyboard navigation" switched on in System Settings, macOS gives
/// the keyboard focus to the first control of a window when it opens. In the popover that is
/// the top row's mark, which then showed a square blue focus ring before any key was pressed.
@MainActor
public enum PopoverFocus {
    /// The event being handled right now. The tests put their own here.
    public static var currentEvent: () -> NSEvent? = { NSApp.currentEvent }

    /// How old a click may be and still count as "this press" (seconds).
    public static let recentClick: TimeInterval = 1

    /// True for a click with the mouse or trackpad that is happening now. A key press (Space on
    /// a mark) is not, and neither is an old click: the app's current event is simply the last
    /// one it handled, so a click from a while ago is still there when VoiceOver presses a mark.
    /// Those leave the focus where the user put it.
    public static func isPointer(_ event: NSEvent?, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard let event, abs(now - event.timestamp) <= recentClick else { return false }
        switch event.type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp: return true
        default: return false
        }
    }

    /// True while a key press is being handled (Tab moving the focus, Space pressing a mark).
    /// A mark may take the keyboard focus only then: a focus that macOS hands out by itself,
    /// when the popover opens or a moment later, is given back (see `PopoverCards`).
    public static func isKeyboard(_ event: NSEvent?, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard let event, abs(now - event.timestamp) <= recentClick else { return false }
        return event.type == .keyDown || event.type == .keyUp
    }

    /// Call right after the popover is shown: takes the keyboard focus off whatever macOS put
    /// it on, so no mark has a focus ring before a key is pressed. The control macOS chose is
    /// remembered as the window's starting place for the keyboard. (Since Tab switches the menu
    /// bar's pick in the app, no key press moves the focus onto a mark there any more.)
    /// macOS may hand out the focus a moment after the popover is shown, so this looks once
    /// more on the next turn of the main queue.
    /// Does nothing when macOS gave the focus to no control (Keyboard navigation off).
    public static func didOpen(_ window: NSWindow?) {
        guard let window else { return }
        clear(window)
        DispatchQueue.main.async { [weak window] in
            MainActor.assumeIsolated { if let window { clear(window) } }
        }
    }

    /// Takes the keyboard focus off the popover's controls, and remembers where it was as the
    /// place the Tab key starts. The popover calls this when a mark got the focus without a key
    /// press, and after a click with the pointer. False when there was nothing to give back.
    @discardableResult
    public static func giveBack(in window: NSWindow?) -> Bool {
        guard let window else { return false }
        return clear(window)
    }

    @discardableResult
    private static func clear(_ window: NSWindow) -> Bool {
        guard let chosen = window.firstResponder as? NSView else { return false }
        // Always the control that has the focus now: the rows may have changed order since the last opening.
        window.initialFirstResponder = chosen
        return window.makeFirstResponder(nil)
    }
}

/// Lets the popover's SwiftUI content find the window it is in (to hand the keyboard focus back
/// through it). An empty, invisible view that takes no room and no focus.
@MainActor
final class WindowAnchor {
    weak var view: NSView?
    var window: NSWindow? { view?.window }
}

struct WindowAnchorView: NSViewRepresentable {
    let anchor: WindowAnchor

    func makeNSView(context: Context) -> NSView {
        let v = NSView(frame: .zero)
        anchor.view = v
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}
