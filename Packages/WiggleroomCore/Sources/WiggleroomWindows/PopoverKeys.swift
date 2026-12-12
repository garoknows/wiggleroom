import AppKit
import WiggleroomCore

/// What a key press in the menu bar popover does (0.3.0).
public enum PopoverKeyAction: Equatable, Sendable {
    /// Move one side's pick to the next choice (or the one before).
    case step(MenuBarSide, forward: Bool)
    case settings
    case checkAgain
    case quit
    case close
}

/// The popover's keys, as a table that can be tested without the app:
/// - Tab and the Down arrow move the menu bar's pick to the next choice, Shift-Tab and the Up
///   arrow to the one before. With Option held they move the right number instead.
/// - Command-comma opens Settings, Command-R checks every tool again, Command-Q quits and
///   Escape closes the popover. These are the standard macOS keys where there is one.
/// Tab no longer walks the keyboard focus through the controls, which is why each of the
/// other controls has a key of its own.
@MainActor
public enum PopoverKeys {
    public static let settingsHelp = "Settings (\u{2318},)"
    public static let quitHelp = "Quit Wiggleroom (\u{2318}Q)"
    public static let checkAgainHelp = "Check Again (\u{2318}R)"

    static let tab: UInt16 = 48
    static let escape: UInt16 = 53
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126

    /// `characters` are the key's characters without modifiers (so Command-R is "r" on every
    /// keyboard layout, wherever the R key sits). Nil for a key the popover leaves alone.
    public static func action(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags) -> PopoverKeyAction? {
        // Arrow keys always carry the "function" and "number pad" marks, and Caps Lock may be on.
        let held = modifiers.intersection([.command, .option, .control, .shift])
        switch keyCode {
        case tab where held.isSubset(of: [.shift, .option]):
            return .step(held.contains(.option) ? .right : .left, forward: !held.contains(.shift))
        case downArrow where held.isSubset(of: [.option]):
            return .step(held.contains(.option) ? .right : .left, forward: true)
        case upArrow where held.isSubset(of: [.option]):
            return .step(held.contains(.option) ? .right : .left, forward: false)
        case escape where held.isEmpty:
            return .close
        default:
            break
        }
        guard held == [.command] else { return nil }
        switch characters?.lowercased() {
        case ",": return .settings
        case "r": return .checkAgain
        case "q": return .quit
        default: return nil
        }
    }

    /// Does what the key asks, on the same model the popover draws from. `announce` gets the
    /// line VoiceOver should say after a press that changed the menu bar.
    public static func perform<Model: WindowModel>(_ action: PopoverKeyAction, on model: Model, openSettings: () -> Void, close: () -> Void,
                                                   announce: (String) -> Void) {
        switch action {
        case .step(let side, let forward):
            if let said = model.stepMenuBar(side: side, forward: forward) { announce(said) }
        case .settings: openSettings()
        case .checkAgain: model.checkAgain()
        case .quit: model.quit()
        case .close: close()
        }
    }

    /// Asks VoiceOver to say a line now ("Menu bar: Grok, 61 percent"). Does nothing when
    /// VoiceOver is off.
    public static func announce(_ text: String, from window: NSWindow?) {
        guard let window else { return }
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
