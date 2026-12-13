import AppKit
import WiggleroomCore

/// What a key press in the menu bar popover does (0.3.0).
public enum PopoverKeyAction: Equatable, Sendable {
    /// Tab: move the one-number pick to the next choice with current numbers (or the one before).
    case pick(forward: Bool)
    /// The arrow keys: move the row cursor down or up.
    case cursor(forward: Bool)
    /// Space or Return: toggle the pill of the row the cursor is on.
    case toggle
    case settings
    case checkAgain
    case quit
    case close
}

/// The popover's keys, as a table that can be tested without the app:
/// - Tab moves the menu bar's one-number pick to the next choice with current numbers, and
///   Shift-Tab to the one before.
/// - The Down and Up arrows move the row cursor; Space or Return turns that row's pill on or off.
/// - Command-comma opens Settings, Command-R checks every tool again, Command-Q quits and
///   Escape closes the popover. These are the standard macOS keys where there is one.
/// Tab no longer walks the keyboard focus through the controls, which is why each of the
/// other controls has a key of its own.
@MainActor
public enum PopoverKeys {
    public static let settingsHelp = UICaptions.settingsHelp
    public static let quitHelp = UICaptions.quitHelp
    public static let checkAgainHelp = UICaptions.checkAgainHelp

    static let tab: UInt16 = 48
    static let escape: UInt16 = 53
    static let space: UInt16 = 49
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126

    /// `characters` are the characters the key press types (so Command-R is "r" wherever the R
    /// key sits on a Latin layout such as Dvorak). Nil for a key the popover leaves alone.
    public static func action(keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags) -> PopoverKeyAction? {
        // Arrow keys always carry the "function" and "number pad" marks, and Caps Lock may be on.
        let held = modifiers.intersection([.command, .option, .control, .shift])
        switch keyCode {
        case tab where held.isSubset(of: [.shift]):
            return .pick(forward: !held.contains(.shift))
        case downArrow where held.isEmpty:
            return .cursor(forward: true)
        case upArrow where held.isEmpty:
            return .cursor(forward: false)
        case space where held.isEmpty, returnKey where held.isEmpty, enter where held.isEmpty:
            return .toggle
        case escape where held.isEmpty:
            return .close
        default:
            break
        }
        guard held == [.command] else { return nil }
        // The letter the key types decides. On a layout without Latin letters (Russian, Greek,
        // Hebrew) the key's place on the keyboard is used instead: where R, Q and comma sit on
        // a standard keyboard.
        let typed = characters?.lowercased()
        let latin = typed.map { !$0.isEmpty && $0.allSatisfy(\.isASCII) } ?? false
        switch latin ? typed : [43: ",", 15: "r", 12: "q"][Int(keyCode)] {
        case ",": return .settings
        case "r": return .checkAgain
        case "q": return .quit
        default: return nil
        }
    }

    /// Whether a held-down key may act again and again. Tab and the arrows may (holding Tab
    /// runs through the choices); Settings, Check Again, Quit and Escape act once.
    public static func repeats(_ action: PopoverKeyAction) -> Bool {
        switch action {
        case .pick, .cursor: return true
        default: return false
        }
    }

    /// Does what the key asks, on the same model the popover draws from. `announce` gets the
    /// line VoiceOver should say after a press that changed the menu bar.
    public static func perform<Model: WindowModel>(_ action: PopoverKeyAction, on model: Model, openSettings: () -> Void, close: () -> Void,
                                                   announce: (String) -> Void) {
        switch action {
        case .pick(let forward):
            if let said = model.stepPick(forward: forward) { announce(said) }
        case .cursor(let forward): model.moveCursor(forward: forward)
        case .toggle:
            if let said = model.toggleCursorPill() { announce(said) }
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
