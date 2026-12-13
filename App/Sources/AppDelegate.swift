import AppKit
import WiggleroomCore
import WiggleroomWindows
import SwiftUI

/// Wiggleroom runs in the background (no Dock icon). Opening the app again shows Settings.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var menuBar: MenuBarController?
    private var settingsWindow: NSWindow?
    private var setupWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        let mb = MenuBarController(model: model, openSettings: { [weak self] in self?.showSettings() })
        menuBar = mb
        mb.setVisible(model.showMenuBar)
        model.onMenuBarChange = { [weak mb] on in mb?.setVisible(on) }
        if !model.setupDone {
            showSetup()
        } else if model.connectedElsewhere {
            // The app was moved since connecting; Settings explains and offers to update.
            showSettings()
        }
    }

    /// Double-clicking Wiggleroom while it's running opens Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func showSettings() {
        model.refreshConnection()
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: "Wiggleroom Settings", root: SettingsView(model: model, openSetup: { [weak self] in self?.showSetup() }))
        }
        present(settingsWindow)
    }

    func showSetup() {
        if setupWindow == nil {
            setupWindow = makeWindow(title: "Set Up Wiggleroom", root: SetupView(model: model, done: { [weak self] in
                self?.setupWindow?.close()
            }))
        }
        present(setupWindow)
    }

    private func makeWindow<V: View>(title: String, root: V) -> NSWindow {
        let w = WindowFactory.makeWindow(title: title, root: root)
        // With VoiceOver on, the keyboard focus may follow VoiceOver's cursor (0.3.1).
        (w as? QuietFocusWindow)?.voiceOver = { NSWorkspace.shared.isVoiceOverEnabled }
        return w
    }

    /// Nothing takes the keyboard focus as a window opens (0.3.1): the window forgets any key
    /// pressed in it earlier, and whatever macOS still put the focus on is taken off again.
    private func present(_ w: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        (w as? QuietFocusWindow)?.forgetInput()
        w?.makeKeyAndOrderFront(nil)
        PopoverFocus.didOpen(w)
    }
}
