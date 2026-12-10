import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// Tests that put a real popover on the screen list (far off screen). They are skipped by default
/// and on CI. To run them on purpose:
///   WIGGLEROOM_VISIBLE_WINDOW_TESTS=1 swift test --package-path Packages/WiggleroomCore --filter VisibleWindowTests
/// Every test in this file must start with the same opt-in condition (NoWindowCodeTests checks it).
@MainActor
@Suite(.serialized, .noVisibleWindows) struct VisibleWindowTests {
    /// AppKit's real popover takes its content's size: the same numbers the offscreen harness reports.
    @Test(.enabled(if: ScreenGuard.visibleTestsAllowed, "opt-in: set WIGGLEROOM_VISIBLE_WINDOW_TESTS=1"), arguments: [false, true])
    func theRealPopoverTakesItsContentsSize(dark: Bool) throws {
        for (name, model) in [("three-tools", PreviewStates.threeTools()), ("grok-waiting", PreviewStates.threeTools(grok: nil))] {
            let offscreen = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
            let shown = try #require(WindowHarness.visiblePopover(PopoverView(model: model, openSettings: {}), dark: dark))
            #expect(shown.contentSize.width == WindowSizes.popoverWidth, "\(name)")
            #expect(abs(shown.contentSize.height - offscreen.contentSize.height) <= 1,
                    "\(name): the real popover is \(shown.contentSize.height) tall, the offscreen one \(offscreen.contentSize.height)")
            #expect(WindowHarness.overflows(shown).isEmpty, "\(name): \(WindowHarness.overflows(shown))")
        }
    }
}
