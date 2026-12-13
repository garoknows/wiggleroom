import AppKit
import Combine
import WiggleroomCore
import WiggleroomWindows
import WiggleroomUI
import SwiftUI

/// The optional menu bar item (off by default): the squiggle and the weekly percent, or two
/// percents with the squiggle between them. Clicking it opens a popover with every tool's
/// limits with a Menu Bar pill each, Settings… and Quit. In the popover, Tab switches the menu
/// bar's tool, and the arrow keys with Space or Return turn a pill on or off (`PopoverKeys`).
@MainActor
final class MenuBarController {
    private let model: AppModel
    private let openSettings: () -> Void
    private var item: NSStatusItem?
    private var popover = NSPopover()
    private var cancellables: Set<AnyCancellable> = []
    private var keyMonitor: Any?

    init(model: AppModel, openSettings: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
        popover = WindowFactory.makePopover(root: PopoverView(model: model, openSettings: { [weak self] in
            self?.popover.performClose(nil)
            openSettings()
        }))
        model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.updateButton() } }
        }.store(in: &cancellables)
        // Key presses while the popover is open: Tab switches the menu bar's tool, the arrows and
        // Space or Return work the pills, and Settings, Check Again, Quit and closing have keys
        // of their own (PopoverKeys).
        // Only the plain values of the event cross into the main actor.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // (The typed characters, so Command-R is found by its letter on layouts such as Dvorak.)
            let code = event.keyCode, characters = event.characters ?? event.charactersIgnoringModifiers, flags = event.modifierFlags.rawValue
            let window = event.windowNumber, isRepeat = event.isARepeat
            let handled = MainActor.assumeIsolated {
                self?.handleKey(code: code, characters: characters, flags: NSEvent.ModifierFlags(rawValue: flags), windowNumber: window, isRepeat: isRepeat) ?? false
            }
            return handled ? nil : event
        }
    }

    /// True when the key was one of the popover's and has been dealt with.
    private func handleKey(code: UInt16, characters: String?, flags: NSEvent.ModifierFlags, windowNumber: Int, isRepeat: Bool) -> Bool {
        guard popover.isShown, let window = popover.contentViewController?.view.window, window.windowNumber == windowNumber,
              let action = PopoverKeys.action(keyCode: code, characters: characters, modifiers: flags) else { return false }
        // A held-down Command-R or Command-Q acts once, not at the keyboard's repeat rate.
        if isRepeat, !PopoverKeys.repeats(action) { return true }
        PopoverKeys.perform(action, on: model,
                            openSettings: { [weak self] in self?.popover.performClose(nil); self?.openSettings() },
                            close: { [weak self] in self?.popover.performClose(nil) },
                            announce: { PopoverKeys.announce($0, from: window) })
        return true
    }

    func setVisible(_ visible: Bool) {
        if visible, item == nil {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            i.button?.target = self
            i.button?.action = #selector(toggle)
            i.button?.imagePosition = .imageOnly
            item = i
            updateButton()
        } else if !visible, let i = item {
            popover.performClose(nil)
            NSStatusBar.system.removeStatusItem(i)
            item = nil
        }
    }

    private func updateButton() {
        guard let button = item?.button else { return }
        // One tested function decides everything shown here (MenuBarState): a pick without
        // numbers gets a dash, never another tool's percent. That holds for each side by itself.
        let state = MenuBarState.make(setup: model.menuBarSetup, tools: model.toolDisplays, connected: model.connectedTools)
        // The whole item is one picture of a fixed width for the mode (0.3.1): one number or
        // two. It has no title, so its width never follows its text, and the icons beside it
        // and the popover's arrow hold still as Tab goes through the tools.
        button.image = MenuBarArt.item(left: state.left, right: state.right)
        button.imagePosition = .imageOnly
        button.title = ""
        button.toolTip = state.tooltip
        button.setAccessibilityLabel(state.tooltip)
    }

    @objc private func toggle() {
        guard let button = item?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            model.refresh()
            model.refreshGrok()   // cheap (one small file), so the popover never opens on old Grok numbers
            // The picked row goes to the top now; while the popover is open the rows hold still.
            model.popoverWillOpen()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            // No focus ring on the top row's mark just because the popover opened (0.3.0).
            PopoverFocus.didOpen(popover.contentViewController?.view.window)
        }
    }
}
