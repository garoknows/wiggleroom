import Foundation
import Testing
@testable import WiggleroomCore

enum Fixture {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
    static func data(_ name: String) -> Data {
        // A missing fixture is a broken test, not an empty input.
        guard let d = FileManager.default.contents(atPath: folder.appendingPathComponent(name).path) else {
            fatalError("missing fixture \(name)")
        }
        return d
    }
}

/// Where tests may create files. The direct test runner points this at the build folder,
/// because a sandboxed shell can't write to the system temp folder.
func testTempRoot() -> URL {
    let path = ProcessInfo.processInfo.environment["WIGGLEROOM_TEST_TMP"] ?? NSTemporaryDirectory()
    return URL(fileURLWithPath: path, isDirectory: true)
}

/// The folders one test has made. They are deleted when the test ends, pass or fail (1.0.1).
/// Some hold a stand-in "Wiggleroom.app"; macOS registers any app it finds on the disk, and a
/// leftover copy can show up as a duplicate widget.
final class TempFolders: @unchecked Sendable {
    @TaskLocal static var current: TempFolders?

    private let lock = NSLock()
    private var made: [URL] = []

    func add(_ url: URL) { lock.withLock { made.append(url) } }

    /// Deletes every folder made so far. Hands back the ones that are still there.
    func removeAll() -> [URL] {
        let urls = lock.withLock { let all = made; made = []; return all }
        let fm = FileManager.default
        return urls.filter { url in
            if (try? fm.removeItem(at: url)) != nil { return false }
            // A test may have left a folder read-only: open the folders up and try once more.
            // Links are left alone: chmod would change what they point to, outside this folder.
            if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.isSymbolicLinkKey]) {
                for case let item as URL in e where (try? item.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink != true {
                    chmod(item.path, 0o700)
                }
            }
            chmod(url.path, 0o700)
            try? fm.removeItem(at: url)
            return fm.fileExists(atPath: url.path)
        }
    }

    /// Deletes everything and fails the test for any folder that couldn't be deleted.
    func reportLeftovers() {
        for left in removeAll() {
            Issue.record("a temp folder couldn't be deleted when its test ended: \(left.lastPathComponent)")
        }
    }

    /// Runs `body`; every folder it makes with `makeTempFolder` is deleted when it ends,
    /// whether it returns or throws.
    static func cleaningUp(_ body: @Sendable () async throws -> Void) async throws {
        let folders = TempFolders()
        do {
            try await $current.withValue(folders) { try await body() }
        } catch {
            folders.reportLeftovers()
            throw error
        }
        folders.reportLeftovers()
    }
}

/// Put on every suite that makes temp folders: `@Suite(.cleansUpTempFolders)`.
struct TempCleanupTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await TempFolders.cleaningUp(function)
    }
}

extension Trait where Self == TempCleanupTrait {
    static var cleansUpTempFolders: Self { Self() }
}

/// A fresh, empty folder under the tests' temp root, deleted when the test that made it ends.
func makeTempFolder(prefix: String) -> URL {
    let base = testTempRoot()
        .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    if let folders = TempFolders.current {
        folders.add(base)
    } else {
        Issue.record("a temp folder was made where nothing will delete it. Put .cleansUpTempFolders on the test's suite.")
    }
    return base
}

/// A fresh, empty folder that stands in for a home folder. Never the real one.
func makeTempHome() -> URL { makeTempFolder(prefix: "wiggleroom-tests") }

/// A date from local wall-clock parts in a given time zone.
func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0, tz: String) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: tz)!
    return c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}

let vegas = "America/Los_Angeles"   // Las Vegas uses Pacific time
let tokyo = "Asia/Tokyo"
let utc = "UTC"
