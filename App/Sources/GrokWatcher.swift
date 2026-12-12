import AppKit
import CoreServices
import Foundation
import WiggleroomCore

/// Watches Grok Bot's cache folder for changes, using macOS file system events: no polling loop,
/// nothing written, nothing opened here, and no file name is ever looked at (the event's paths
/// are ignored). Each change just asks the app to run the Grok reader again, which opens only
/// the weekly-usage cache. Like the Codex watcher, it checks itself every minute and after
/// sleep, wake and user switching, and starts over if anything went wrong (lesson 13); the
/// minute check also re-reads, as a safety net.
@MainActor
final class GrokWatcher {
    enum State: Equatable {
        case stopped
        case watching
        /// Grok Bot isn't installed (yet). The minute check keeps looking for it.
        case waitingForGrok
    }

    private(set) var state: State = .stopped { didSet { if state != oldValue { onState?(state) } } }
    var onChange: (() -> Void)?
    var onState: ((State) -> Void)?

    private let paths: GrokBotPaths
    private var stream: FSEventStreamRef?
    private var watchedPath: String?
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    init(paths: GrokBotPaths) { self.paths = paths }

    func start() {
        guard timer == nil else { return }
        arm()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkHealth()
                self?.onChange?()
            }
        }
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.arm()
                    self?.onChange?()
                }
            })
        }
    }

    func stop() {
        tearDown()
        timer?.invalidate()
        timer = nil
        pending?.cancel()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        state = .stopped
    }

    /// The deepest folder that exists: the cache folder, or Grok Bot's folder until it creates it.
    private func target() -> String? {
        var isDir: ObjCBool = false
        for url in [paths.cacheFolder, paths.appFolder] {
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue { return url.path }
        }
        return nil
    }

    func arm() {
        tearDown()
        guard let path = target() else { state = .waitingForGrok; return }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<GrokWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.scheduleChange() }
        }
        // Folder-level events only: which file changed is never asked for.
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagNoDefer)
        guard let s = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0, flags) else {
            state = .waitingForGrok
            return
        }
        FSEventStreamSetDispatchQueue(s, DispatchQueue.main)
        guard FSEventStreamStart(s) else {
            FSEventStreamInvalidate(s)
            FSEventStreamRelease(s)
            state = .waitingForGrok
            return
        }
        stream = s
        watchedPath = path
        state = .watching
    }

    private func tearDown() {
        if let s = stream {
            FSEventStreamStop(s)
            FSEventStreamInvalidate(s)
            FSEventStreamRelease(s)
        }
        stream = nil
        watchedPath = nil
    }

    /// Grok Bot rewrites several files at once; many changes in a row become one re-read.
    private func scheduleChange() {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.onChange?() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    /// Starts over if the watch was lost, or if a better folder to watch has appeared.
    func checkHealth() {
        if stream == nil || target() != watchedPath { arm() }
    }
}
