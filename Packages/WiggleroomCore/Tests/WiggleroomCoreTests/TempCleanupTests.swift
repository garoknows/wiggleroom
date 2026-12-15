import Foundation
import Testing
@testable import WiggleroomCore

/// 1.0.1: tests clean up after themselves. Several tests make a stand-in "Wiggleroom.app" in a
/// temp folder. macOS registers any app it finds on the disk, so a leftover copy can show up as
/// a duplicate widget. Every temp folder is deleted when its test ends, pass or fail, and
/// `scripts/check-test-leftovers.sh` fails a test run that leaves an app behind.
@Suite(.cleansUpTempFolders) struct TempCleanupTests {
    final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var value: URL?
        var url: URL? {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    /// What the tests make: a temp home with a stand-in Wiggleroom.app in it.
    static func plantApp() throws -> URL {
        let home = makeTempHome()
        let program = home.appendingPathComponent("Wiggleroom.app/Contents/MacOS/zz-invented-program")
        try FileManager.default.createDirectory(at: program.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: program)
        return home
    }

    static func exists(_ url: URL?) -> Bool { url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    @Test func aPassingTestsFoldersAreDeleted() async throws {
        let box = Box()
        try await TempFolders.cleaningUp {
            box.url = try Self.plantApp()
            #expect(Self.exists(box.url?.appendingPathComponent("Wiggleroom.app")), "the stand-in app was never made")
        }
        #expect(box.url != nil && !Self.exists(box.url), "a test that passed left its temp folder behind")
    }

    @Test func aFailingTestsFoldersAreDeletedToo() async {
        struct InventedFailure: Error {}
        let box = Box()
        await #expect(throws: InventedFailure.self) {
            try await TempFolders.cleaningUp {
                box.url = try Self.plantApp()
                throw InventedFailure()
            }
        }
        #expect(box.url != nil && !Self.exists(box.url), "a test that threw left its temp folder behind")
    }

    /// Two folders in one test, one of them holding a read-only folder: both go.
    @Test func everyFolderOfATestIsDeleted() async throws {
        let a = Box(), b = Box()
        try await TempFolders.cleaningUp {
            a.url = try Self.plantApp()
            b.url = makeTempFolder(prefix: "zz-invented")
            let locked = try #require(b.url).appendingPathComponent("locked", isDirectory: true)
            try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: locked.appendingPathComponent("file"))
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        }
        #expect(a.url != nil && b.url != nil && !Self.exists(a.url) && !Self.exists(b.url))
    }

    /// From the review: the cleanup changes nothing outside the test's own folders, not even
    /// through a link. (Its second try opens up read-only folders; a link is never followed.)
    @Test func theCleanupLeavesWhatALinkPointsTo() async throws {
        func mode(_ url: URL) -> Int? { (try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int }
        let outside = makeTempFolder(prefix: "zz-invented-outside")
        let file = outside.appendingPathComponent("file")
        try Data("keep me".utf8).write(to: file)
        let folder = outside.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: file.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let box = Box()
        try await TempFolders.cleaningUp {
            let home = makeTempHome()
            box.url = home
            try FileManager.default.createSymbolicLink(at: home.appendingPathComponent("link-to-file"), withDestinationURL: file)
            try FileManager.default.createSymbolicLink(at: home.appendingPathComponent("link-to-folder"), withDestinationURL: folder)
            // A read-only folder, so the first delete fails and the second try runs.
            let locked = home.appendingPathComponent("locked", isDirectory: true)
            try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: locked.appendingPathComponent("file"))
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        }
        #expect(box.url != nil && !Self.exists(box.url), "the test's own folder wasn't deleted")
        #expect(FileManager.default.contents(atPath: file.path) == Data("keep me".utf8))
        #expect(mode(file) == 0o400 && mode(folder) == 0o500, "what the links point to was changed: file \(String(mode(file) ?? -1, radix: 8)), folder \(String(mode(folder) ?? -1, radix: 8))")
    }

    /// The trait really wraps this suite's tests: a folder made here is collected for deletion.
    @Test func theTraitCollectsThisTestsFolders() throws {
        let folders = try #require(TempFolders.current, "this suite's tests don't run inside the cleanup")
        let home = makeTempHome()
        #expect(folders.removeAll().isEmpty)
        #expect(!Self.exists(home), "the collected folder wasn't deleted")
    }

    /// A folder made where nothing will delete it fails its test, so a new suite can't forget the trait.
    @Test func aFolderMadeOutsideTheCleanupFailsItsTest() {
        let box = Box()
        withKnownIssue {
            TempFolders.$current.withValue(nil) { box.url = makeTempHome() }
        }
        #expect(Self.exists(box.url))
        if let url = box.url { try? FileManager.default.removeItem(at: url) }
    }

    /// Test folders are made in one place per test target, so none can skip the cleanup.
    @Test func everyTempFolderGoesThroughTheHelpers() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        // Each test target has its own helper (under SwiftPM they are separate modules).
        let allowed = ["TestSupport.swift", "StatuslineEndToEndTests.swift", "TempCleanupTests.swift"]
        // The window tests make two folders, each deleted where it is made.
        let deletesItsOwn = ["WidgetTests.swift", "NoVisibleWindowTests.swift"]
        var read = 0
        let e = try #require(FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil))
        for case let url as URL in e where url.pathExtension == "swift" {
            read += 1
            guard !allowed.contains(url.lastPathComponent) else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            if deletesItsOwn.contains(url.lastPathComponent) {
                let made = text.components(separatedBy: "WIGGLEROOM_TEST_TMP").count - 1
                let deleted = text.components(separatedBy: "defer { try? FileManager.default.removeItem(at: ").count - 1
                #expect(made == 1 && deleted == 1, "\(url.lastPathComponent) makes \(made) temp folders and deletes \(deleted)")
                continue
            }
            for word in ["NSTemporaryDirectory", "temporaryDirectory", "WIGGLEROOM_TEST_TMP", "testTempRoot()"] {
                #expect(!text.contains(word), "\(url.lastPathComponent) finds the temp folder by itself (\(word)); use makeTempFolder or makeTempHome")
            }
        }
        #expect(read >= 30, "only \(read) test files were read")
    }

    /// Every way the tests run ends with the check for leftover apps, and the check has its own test.
    @Test func everyTestRunIsCheckedForLeftoverApps() throws {
        func text(_ path: String) throws -> String { try String(contentsOf: NoNetworkTests.repoRoot.appendingPathComponent(path), encoding: .utf8) }
        let direct = try text("Packages/WiggleroomCore/run-tests-direct.sh")
        #expect(direct.contains("scripts/check-test-leftovers.sh\" \"$TMPDIR\" || { [ \"$STATUS\" -ne 0 ] || STATUS=1; }"), "the direct test script doesn't fail on a leftover app")
        // A failed test run still fails the script, whatever the leftover check says.
        #expect(direct.contains("\"$B/wiggleroom-core-tests\" \"$@\" || STATUS=$?") && direct.hasSuffix("exit \"$STATUS\"\n"), "the direct test script can lose the tests' result")
        for workflow in [".github/workflows/ci.yml", ".github/workflows/release.yml"] {
            let yml = try text(workflow)
            let test = try #require(yml.range(of: "run: swift test -c release --package-path Packages/WiggleroomCore"), "\(workflow) has no test step")
            let check = try #require(yml.range(of: "run: scripts/check-test-leftovers.sh \"$WIGGLEROOM_TEST_TMP\""), "\(workflow) doesn't check for leftover apps")
            #expect(test.upperBound < check.lowerBound, "\(workflow) checks for leftovers before the tests have run")
            // The tests and the check are given the same folder, one that is the tests' alone.
            #expect(yml.components(separatedBy: "WIGGLEROOM_TEST_TMP: ${{ runner.temp }}/wiggleroom-test-tmp").count - 1 == 2, "\(workflow) doesn't give the tests and the check one temp folder of their own")
            let step = yml[test.lowerBound...].prefix(60)
            #expect(String(yml[..<test.lowerBound]).hasSuffix("WIGGLEROOM_TEST_TMP: ${{ runner.temp }}/wiggleroom-test-tmp\n        "), "\(workflow): the test step itself isn't given the folder (\(step))")
        }
        #expect(try text(".github/workflows/ci.yml").contains("scripts/test-check-test-leftovers.sh"), "CI doesn't run the leftover check's own test")
    }
}
