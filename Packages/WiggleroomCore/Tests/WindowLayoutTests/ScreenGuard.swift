import AppKit
import Foundation
import Testing

// 0.3.0, Phase 2: no test may put a window on the screen or take focus.
// In Phase 1 the layout tests flashed the setup and Settings windows on the real screen: the
// harness moved each window far off screen and then ordered it to the front.
//
// The guard below replaces every AppKit call that can show a window or take focus. In a default
// test run it blocks the call (so nothing can appear even if a test gets it wrong) and writes it
// down, and the `.noVisibleWindows` trait then fails that test. Tests that really need a visible
// window are opt-in: they run only with WIGGLEROOM_VISIBLE_WINDOW_TESTS=1, which also lets the
// calls through. That variable is never set by default or on CI.

@MainActor
enum ScreenGuard {
    nonisolated static let optInVariable = "WIGGLEROOM_VISIBLE_WINDOW_TESTS"

    /// True only when the person running the tests asked for visible windows.
    nonisolated static var visibleTestsAllowed: Bool {
        ProcessInfo.processInfo.environment[optInVariable] == "1"
    }

    /// Every blocked attempt to show a window or take focus, in order.
    private(set) static var attempts: [String] = []
    private static var installed = false
    /// How many tests are running inside the trait right now (the trait's own proof that it runs).
    static var activeScopes = 0

    /// Called by the replaced AppKit methods. True lets the real call go ahead.
    static func allow(_ what: String, _ who: AnyObject) -> Bool {
        if visibleTestsAllowed { return true }
        attempts.append("\(what) on \(type(of: who))")
        return false
    }

    /// What went wrong since `mark`: blocked calls, and any window that is visible right now.
    static func problems(since mark: Int) -> [String] {
        var out = Array(attempts.dropFirst(mark))
        for w in NSApplication.shared.windows where w.isVisible {
            out.append("a \(type(of: w)) is visible (\(Int(w.frame.width)) x \(Int(w.frame.height)))")
        }
        return out
    }

    /// Runs `body`, which is expected to try to show something, and hands back what was blocked.
    /// The attempts are taken off the list, so the test that planted them doesn't fail for them.
    static func blocked(_ body: () -> Void) -> [String] {
        install()
        let mark = attempts.count
        body()
        let caught = Array(attempts.dropFirst(mark))
        attempts.removeLast(caught.count)
        return caught
    }

    static func install() {
        guard !installed else { return }
        installed = true
        _ = NSApplication.shared
        swap(NSWindow.self, #selector(NSWindow.orderFront(_:)), #selector(NSWindow.wrGuard_orderFront(_:)))
        swap(NSWindow.self, #selector(NSWindow.orderBack(_:)), #selector(NSWindow.wrGuard_orderBack(_:)))
        swap(NSWindow.self, #selector(NSWindow.orderFrontRegardless), #selector(NSWindow.wrGuard_orderFrontRegardless))
        swap(NSWindow.self, #selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.wrGuard_makeKeyAndOrderFront(_:)))
        swap(NSWindow.self, #selector(NSWindow.order(_:relativeTo:)), #selector(NSWindow.wrGuard_order(_:relativeTo:)))
        swap(NSWindow.self, NSSelectorFromString("setIsVisible:"), #selector(NSWindow.wrGuard_setIsVisible(_:)))
        swap(NSPopover.self, #selector(NSPopover.show(relativeTo:of:preferredEdge:)), #selector(NSPopover.wrGuard_show(relativeTo:of:preferredEdge:)))
        swap(NSApplication.self, #selector(NSApplication.activate(ignoringOtherApps:)), #selector(NSApplication.wrGuard_activate(ignoringOtherApps:)))
        swap(NSApplication.self, NSSelectorFromString("activate"), #selector(NSApplication.wrGuard_activatePlain))
        swap(NSApplication.self, #selector(NSApplication.runModal(for:)), #selector(NSApplication.wrGuard_runModal(for:)))
    }

    /// Selectors the guard could not replace (a renamed AppKit method). The guard's own test fails on any.
    private(set) static var missing: [String] = []

    private static func swap(_ cls: AnyClass, _ original: Selector, _ replacement: Selector) {
        guard let a = class_getInstanceMethod(cls, original), let b = class_getInstanceMethod(cls, replacement) else {
            missing.append("\(cls) \(original)")
            return
        }
        method_exchangeImplementations(a, b)
    }
}

// After the swap, calling `wrGuard_x` inside `wrGuard_x` runs AppKit's original method.
extension NSWindow {
    @objc dynamic func wrGuard_orderFront(_ sender: Any?) {
        if ScreenGuard.allow("orderFront", self) { wrGuard_orderFront(sender) }
    }
    @objc dynamic func wrGuard_orderBack(_ sender: Any?) {
        if ScreenGuard.allow("orderBack", self) { wrGuard_orderBack(sender) }
    }
    @objc dynamic func wrGuard_orderFrontRegardless() {
        if ScreenGuard.allow("orderFrontRegardless", self) { wrGuard_orderFrontRegardless() }
    }
    @objc dynamic func wrGuard_makeKeyAndOrderFront(_ sender: Any?) {
        if ScreenGuard.allow("makeKeyAndOrderFront", self) { wrGuard_makeKeyAndOrderFront(sender) }
    }
    @objc dynamic func wrGuard_order(_ place: NSWindow.OrderingMode, relativeTo other: Int) {
        // Ordering a window out hides it, which is always fine.
        if place == .out || ScreenGuard.allow("order(_:relativeTo:)", self) { wrGuard_order(place, relativeTo: other) }
    }
    @objc dynamic func wrGuard_setIsVisible(_ visible: Bool) {
        if !visible || ScreenGuard.allow("setIsVisible", self) { wrGuard_setIsVisible(visible) }
    }
}

extension NSPopover {
    @objc dynamic func wrGuard_show(relativeTo rect: NSRect, of view: NSView, preferredEdge: NSRectEdge) {
        if ScreenGuard.allow("show(relativeTo:of:preferredEdge:)", self) { wrGuard_show(relativeTo: rect, of: view, preferredEdge: preferredEdge) }
    }
}

extension NSApplication {
    @objc dynamic func wrGuard_activate(ignoringOtherApps flag: Bool) {
        if ScreenGuard.allow("activate(ignoringOtherApps:)", self) { wrGuard_activate(ignoringOtherApps: flag) }
    }
    @objc dynamic func wrGuard_activatePlain() {
        if ScreenGuard.allow("activate", self) { wrGuard_activatePlain() }
    }
    @objc dynamic func wrGuard_runModal(for window: NSWindow) -> NSApplication.ModalResponse {
        ScreenGuard.allow("runModal(for:)", self) ? wrGuard_runModal(for: window) : .abort
    }
}

/// Put on every suite that touches AppKit or SwiftUI: each of its tests fails if it tried to show
/// a window or take focus, or left a window visible.
struct NoVisibleWindows: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        let mark = await MainActor.run { () -> Int in
            ScreenGuard.install()
            ScreenGuard.activeScopes += 1
            return ScreenGuard.attempts.count
        }
        do {
            try await function()
        } catch {
            await MainActor.run { ScreenGuard.activeScopes -= 1 }
            throw error
        }
        let problems = await MainActor.run { () -> [String] in
            ScreenGuard.activeScopes -= 1
            return ScreenGuard.problems(since: mark)
        }
        guard !ScreenGuard.visibleTestsAllowed else { return }
        #expect(problems.isEmpty, "this test tried to put a window on the screen or take focus: \(problems)")
    }
}

extension Trait where Self == NoVisibleWindows {
    static var noVisibleWindows: Self { Self() }
}
