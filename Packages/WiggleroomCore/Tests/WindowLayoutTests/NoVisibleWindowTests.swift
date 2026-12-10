import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomWindows

/// The screen guard itself (ScreenGuard.swift): it really blocks, it really records, and the
/// check the `.noVisibleWindows` trait runs really reports what it recorded.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct ScreenGuardTests {
    /// A window nobody could see even if a call slipped through: one point, no title bar, clear.
    func tinyWindow() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 1, height: 1), styleMask: [.borderless], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        w.alphaValue = 0
        return w
    }

    @Test func theGuardReplacedEveryCallItNames() {
        ScreenGuard.install()
        #expect(ScreenGuard.missing.isEmpty, "AppKit no longer has: \(ScreenGuard.missing)")
    }

    @Test(.disabled(if: ScreenGuard.visibleTestsAllowed, "the guard lets calls through in opt-in runs"))
    func everyWayToShowAWindowIsBlockedAndWrittenDown() {
        let w = tinyWindow()
        let ways: [(String, (NSWindow) -> Void)] = [
            ("orderFront", { $0.orderFront(nil) }),
            ("orderBack", { $0.orderBack(nil) }),
            ("orderFrontRegardless", { $0.orderFrontRegardless() }),
            ("makeKeyAndOrderFront", { $0.makeKeyAndOrderFront(nil) }),
            ("order(_:relativeTo:)", { $0.order(.above, relativeTo: 0) }),
            ("setIsVisible", { $0.setIsVisible(true) }),
        ]
        for (name, show) in ways {
            let caught = ScreenGuard.blocked { show(w) }
            #expect(caught.contains { $0.hasPrefix(name) }, "\(name) wasn't written down: \(caught)")
            #expect(!w.isVisible, "\(name) showed the window")
        }
        // Hiding is never blocked.
        #expect(ScreenGuard.blocked { w.orderOut(nil); w.setIsVisible(false); w.order(.out, relativeTo: 0) }.isEmpty)
    }

    @Test(.disabled(if: ScreenGuard.visibleTestsAllowed, "the guard lets calls through in opt-in runs"))
    func showingAPopoverOrTakingFocusIsBlockedAndWrittenDown() {
        let w = tinyWindow()
        let anchor = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        w.contentView?.addSubview(anchor)
        let p = NSPopover()
        p.contentViewController = NSHostingController(rootView: Text("x"))
        let popover = ScreenGuard.blocked { p.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY) }
        #expect(popover.count == 1 && popover[0].hasPrefix("show(relativeTo:"), "\(popover)")
        #expect(!p.isShown)
        let focus = ScreenGuard.blocked {
            NSApplication.shared.activate(ignoringOtherApps: true)
            NSApplication.shared.activate()
        }
        #expect(focus.count == 2, "\(focus)")
        #expect(!NSApplication.shared.isActive)
    }

    /// What the trait checks after each test: a blocked call since the mark is a problem.
    @Test(.disabled(if: ScreenGuard.visibleTestsAllowed, "the guard lets calls through in opt-in runs"))
    func aTestThatShowsAWindowIsReported() {
        ScreenGuard.install()
        let w = tinyWindow()
        let mark = ScreenGuard.attempts.count
        #expect(ScreenGuard.problems(since: mark).isEmpty)
        var seen: [String] = []
        let caught = ScreenGuard.blocked {
            w.orderFrontRegardless()
            seen = ScreenGuard.problems(since: mark)
        }
        #expect(seen == ["orderFrontRegardless on NSWindow"])
        #expect(caught == seen)
        #expect(ScreenGuard.problems(since: mark).isEmpty, "the planted attempt should be taken off the list")
    }

    /// The real harness, on the real windows and the popover: nothing is shown or asked to show.
    @Test(.disabled(if: ScreenGuard.visibleTestsAllowed, "the guard lets calls through in opt-in runs"))
    func theHarnessDrawsEveryWindowWithoutShowingOne() {
        ScreenGuard.install()
        let mark = ScreenGuard.attempts.count
        let model = PreviewStates.threeTools()
        for dark in [false, true] {
            let setup = WindowHarness.window(SetupView(model: model, sample: PreviewStates.bothLimits, done: {}), title: "Set Up Wiggleroom", dark: dark)
            let settings = WindowHarness.window(SettingsView(model: model, openSetup: {}), title: "Wiggleroom Settings", dark: dark, legacyScrollers: true)
            let popover = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
            for (name, r) in [("setup", setup), ("settings", settings), ("popover", popover)] {
                #expect(r.image != nil && r.contentSize.width > 100 && !r.frames.isEmpty, "\(name) wasn't laid out or drawn offscreen")
                #expect(Self.inkedShare(r.image) > 0.01, "the \(name) picture is blank")
            }
        }
        #expect(ScreenGuard.problems(since: mark) == [])
        #expect(WindowHarness.shownWindows == 0, "the harness says it showed \(WindowHarness.shownWindows) window(s)")
    }

    /// The share of pixels that differ from the picture's top left corner: 0 for a blank picture.
    static func inkedShare(_ rep: NSBitmapImageRep?) -> Double {
        guard let rep, rep.pixelsWide > 0, rep.pixelsHigh > 0, let corner = rep.colorAt(x: 2, y: rep.pixelsHigh - 3) else { return 0 }
        var different = 0, total = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 4) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 4) {
                total += 1
                guard let c = rep.colorAt(x: x, y: y) else { continue }
                if abs(c.redComponent - corner.redComponent) + abs(c.greenComponent - corner.greenComponent) + abs(c.blueComponent - corner.blueComponent) > 0.08 { different += 1 }
            }
        }
        return total == 0 ? 0 : Double(different) / Double(total)
    }
}

/// A scan of the code that tests and renders run: none of it may call anything that shows a
/// window or takes focus. The app's own folder is not scanned (showing windows is its job).
@Suite struct NoWindowCodeTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static let forbidden = [
        "orderFront", "orderBack(", "makeKeyAndOrderFront", "makeKey()", ".order(", "setIsVisible(",
        ".show(relativeTo", "showWindow(", "activate(", "runModal", "beginSheet", "NSWorkspace",
    ]

    /// Files that may name those calls, and why.
    static let allowed = [
        "ScreenGuard.swift",            // replaces them, so it has to name them
        "NoVisibleWindowTests.swift",   // calls them to prove they are blocked
        "VisibleWindowTests.swift",     // the opt-in tests; checked separately below
        "WindowFactory.swift",          // one opt-in function; checked separately below
    ]

    static func files() -> [URL] {
        var out: [URL] = []
        for f in ["Packages/WiggleroomCore/Sources/WiggleroomCore", "Packages/WiggleroomCore/Sources/WiggleroomUI",
                  "Packages/WiggleroomCore/Sources/WiggleroomWindows", "Packages/WiggleroomCore/Tests", "tools"] {
            guard let e = FileManager.default.enumerator(at: repoRoot.appendingPathComponent(f), includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" { out.append(url) }
        }
        return out
    }

    static func hits(in files: [URL], allowed: [String]) -> [String] {
        var found: [String] = []
        for file in files where !allowed.contains(file.lastPathComponent) {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for word in forbidden where text.contains(word) { found.append("\(file.lastPathComponent): \(word)") }
        }
        return found
    }

    @Test func noTestOrRenderCodeShowsAWindow() {
        let files = Self.files()
        #expect(files.count >= 40, "the scan found only \(files.count) files; is the folder layout right?")
        for name in ["WindowLayoutTests.swift", "PopoverView.swift", "main.swift"] {
            #expect(files.contains { $0.lastPathComponent == name }, "the scan missed \(name)")
        }
        #expect(Self.hits(in: files, allowed: Self.allowed) == [])
    }

    /// The harness may show something in exactly one function, and that function refuses to
    /// unless the opt-in variable is set.
    @Test func theOnlyVisiblePathInTheHarnessIsOptIn() throws {
        let file = try #require(Self.files().first { $0.lastPathComponent == "WindowFactory.swift" })
        let text = try String(contentsOf: file, encoding: .utf8)
        let marker = "// MARK: Opt-in: a really visible popover"
        let parts = text.components(separatedBy: marker)
        #expect(parts.count == 2, "WindowFactory.swift should have exactly one opt-in part")
        guard parts.count == 2 else { return }
        // Before the marker: what the app and every default test use. Only the app's own
        // popover factory is there, and it shows nothing by itself.
        #expect(Self.forbidden.filter { parts[0].contains($0) } == [], "the default harness names a window-showing call")
        #expect(parts[1].contains("guard visibleWindowsAllowed else { return nil }"), "the visible path must refuse without the opt-in variable")
        #expect(text.contains("\"\(ScreenGuard.optInVariable)\""), "the harness and the guard must use the same variable")
    }

    /// Every opt-in test is switched off unless the variable is set.
    @Test func everyVisibleWindowTestIsOptIn() throws {
        let file = try #require(Self.files().first { $0.lastPathComponent == "VisibleWindowTests.swift" })
        let text = try String(contentsOf: file, encoding: .utf8)
        let tests = text.components(separatedBy: "@Test").count - 1
        let gated = text.components(separatedBy: "@Test(.enabled(if: ScreenGuard.visibleTestsAllowed").count - 1
        #expect(tests >= 1 && tests == gated, "\(tests) tests, \(gated) of them opt-in")
    }

    /// Proves the scan can fail (W17): a planted file that orders a window front is caught.
    @Test func theScanCatchesAPlantedWindow() throws {
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WIGGLEROOM_TEST_TMP"] ?? NSTemporaryDirectory(), isDirectory: true)
        let dir = root.appendingPathComponent("wr-window-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let planted = dir.appendingPathComponent("Planted.swift")
        try "w.orderFrontRegardless(); NSApp.activate(ignoringOtherApps: true)".write(to: planted, atomically: false, encoding: .utf8)
        #expect(Self.hits(in: [planted], allowed: Self.allowed) == ["Planted.swift: orderFront", "Planted.swift: activate("])
        // An allowed name only helps the file that really has it.
        #expect(Self.hits(in: [planted], allowed: ["Planted.swift"]) == [])
    }
}
