import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

// Lesson 26: every window and the popover are opened offscreen at their real size, exactly as
// the app opens them (WindowFactory), and nothing may be wider than what can be seen.
// Wiggleroom 0.1.0's setup window failed this: its content was laid out 756 points wide in a
// 620-point window, so 68 points were cut off each side.

@MainActor
@Suite(.serialized, .noVisibleWindows) struct WindowLayoutTests {
    nonisolated static let schemes = [false, true]   // light, dark

    @Test(arguments: schemes, [false, true])
    func setupWindowFitsItsWindow(dark: Bool, legacyScrollers: Bool) {
        // The states include the longest Connect message (a long file path) and the unsigned note.
        // (Larger Dynamic Type sizes don't change these macOS windows: measured identical.)
        for (state, model) in PreviewStates.models() {
            let r = WindowHarness.window(SetupView(model: model, sample: PreviewStates.bothLimits, done: {}),
                                         dark: dark, legacyScrollers: legacyScrollers)
            #expect(r.contentSize.width == WindowSizes.setup.width, "setup (\(state)) window is \(r.contentSize.width) wide")
            #expect(r.frames["setup: content"] != nil, "the setup content probe never reported")
            #expect(WindowHarness.overflows(r).isEmpty, "setup (\(state)): \(WindowHarness.overflows(r))")
        }
    }

    /// Each picture is laid out (not only drawn) no wider than the room it's given: the width of
    /// the content, which is less when scroll bars take space.
    @Test func setupPicturesAreLaidOutInsideTheContent() {
        let r = WindowHarness.window(SetupView(model: PreviewWindowModel(), sample: PreviewStates.bothLimits, done: {}), dark: false)
        guard let room = r.frames["setup: content"] else { Issue.record("the setup content probe never reported"); return }
        for n in 1...3 {
            // Where the picture is laid out, and where it is actually drawn after scaling.
            for name in ["setup: picture \(n)", "setup: picture \(n) drawn"] {
                let f = r.frames[name]
                #expect(f != nil, "\(name) probe never reported")
                if let f {
                    #expect(f.minX >= room.minX - 0.5 && f.maxX <= room.maxX + 0.5,
                            "\(name) spans x \(f.minX)...\(f.maxX); the content spans \(room.minX)...\(room.maxX)")
                }
            }
        }
        // The widest picture (700 points) is scaled down to fill the room exactly, not cut off.
        let laidOut = r.frames["setup: picture 3"]?.width ?? 0
        let drawn = r.frames["setup: picture 3 drawn"]?.width ?? 0
        #expect(abs(drawn - laidOut) < 1 && abs(laidOut - room.width) < 1,
                "picture 3 is laid out \(laidOut) wide and drawn \(drawn) wide; the content is \(room.width) wide (window \(r.contentSize.width), visible \(r.visibleWidth))")
    }

}

// 0.3: Grok as the third tool in the popover and in Settings > Tools.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct GrokLayoutTests {
    nonisolated static let schemes = [false, true]   // light, dark

    @Test func thePreviewModelCountsGrokAsATool() {
        let three = PreviewStates.threeTools()
        #expect(Set(three.toolDisplays.map(\.tool)) == [.claudeCode, .codex, .grok])
        #expect(three.connectedTools == [.claudeCode, .codex, .grok])
        #expect(three.watcherLines == [WatcherLine(text: "Watching Claude Code, Codex and Grok", ok: true)])
        // Connected, no numbers yet: a connected tool, but not one with numbers.
        let waiting = PreviewStates.threeTools(grok: nil)
        #expect(Set(waiting.toolDisplays.map(\.tool)) == [.claudeCode, .codex])
        #expect(waiting.connectedTools == [.claudeCode, .codex, .grok])
        // Not connected: Grok appears nowhere.
        let two = PreviewStates.threeTools()
        two.grokConnected = false
        #expect(Set(two.toolDisplays.map(\.tool)) == [.claudeCode, .codex])
        #expect(two.connectedTools == [.claudeCode, .codex])
        #expect(two.watcherLines == [WatcherLine(text: "Watching Claude Code and Codex", ok: true)])
        // Connected but its folder can't be watched: the footer says so.
        let lost = PreviewStates.threeTools()
        lost.grokWatching = false
        #expect(lost.watcherLines == [WatcherLine(text: "Not watching Grok: \(WatcherSummary.folderMissing)", ok: false),
                                      WatcherLine(text: "Watching Claude Code and Codex", ok: true)])
    }

}
