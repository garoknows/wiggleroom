import Darwin
import Foundation
import Testing
@testable import WiggleroomCore

/// The Grok reader, on invented cache folders only (never the real one). Each folder is built here
/// in a temporary home, in the shape Grok Bot uses: files named with the lowercase base32 form of
/// an internal name, plus `.blob`. The one whose decoded name ends in `.weekly-usage.cache`
/// holds the weekly percent, the reset and the time of the reading.
@Suite struct GrokBotCacheReaderTests {
    // Thursday Jan 14, 2027, 2:45 PM in Las Vegas (22:45 UTC).
    let now = date(2027, 1, 14, 14, 45, tz: vegas)

    // MARK: Invented names and files

    /// Unmistakably fake (L11). The real decoded names hold an account's sign-in ID in this place.
    static let fakeID = "FAKE-SIGNIN-ID-ZZ9-NOT-REAL"
    static let usageName = "invented-app.\(fakeID).weekly-usage.cache"

    /// The tests' own base32 (RFC 4648 alphabet, lowercase, no padding), written separately from
    /// the reader's decoder so each checks the other.
    static func base32(_ text: String) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
        var out = "", buffer = 0, bits = 0
        for byte in text.utf8 {
            buffer = (buffer << 8) | Int(byte); bits += 8
            while bits >= 5 { out.append(alphabet[(buffer >> (bits - 5)) & 31]); bits -= 5 }
        }
        if bits > 0 { out.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return out
    }

    static func ms(_ d: Date) -> String { String(Int64((d.timeIntervalSince1970 * 1000).rounded())) }

    /// A cache file in the shape Grok Bot writes, with fields Wiggleroom must ignore.
    static func cache(readAt: Date, percent: String? = "37.5", reset: String?, version: String = "3",
                      included: String = "true", extraUsage: String = "", extraTop: String = "") -> String {
        var usage = [#""admittedPastLimit":false"#, #""grokPlanLabel":"INVENTED-PLAN""#, #""hasNonZeroIncludedLimit":\#(included)"#,
                     #""isSandTrial":false"#, #""isTeamSeat":false"#, #""onDemand":{"limitCents":1237,"usedCents":563}"#,
                     #""readForTeamId":null"#, #""sendsOnOnDemand":false"#, #""wouldRefuseSend":false"#]
        if let percent { usage.append(#""percentUsed":\#(percent)"#) }
        if let reset { usage.append(#""nextResetMs":\#(reset)"#) }
        let expires = ms(readAt.addingTimeInterval(86400))
        return #"{"schemaVersion":\#(version),"value":{"expiresAtMs":\#(expires),"kind":"invented-kind","reading":{"readAtMs":\#(ms(readAt)),"usage":{\#(usage.joined(separator: ","))\#(extraUsage)}},"selectedTeamId":null}\#(extraTop)}"#
    }

    // MARK: Building a temporary Grok Bot folder

    struct GrokHome {
        let home: URL
        var paths: GrokBotPaths { GrokBotPaths(home: home) }

        init(installed: Bool = true, cacheFolder: Bool = true) {
            home = makeTempHome()
            if installed { try! FileManager.default.createDirectory(at: paths.appFolder, withIntermediateDirectories: true) }
            if installed && cacheFolder { try! FileManager.default.createDirectory(at: paths.cacheFolder, withIntermediateDirectories: true) }
        }

        /// Writes `text` under the encoded form of `decodedName`.
        @discardableResult
        func blob(_ decodedName: String, _ text: String, modified: Date? = nil, ext: String = ".blob", upper: Bool = false) -> URL {
            let stem = GrokBotCacheReaderTests.base32(decodedName)
            return file((upper ? stem.uppercased() : stem) + ext, text, modified: modified)
        }

        @discardableResult
        func file(_ name: String, _ text: String, modified: Date? = nil) -> URL {
            let url = paths.cacheFolder.appendingPathComponent(name)
            try! Data(text.utf8).write(to: url)
            chmod(url.path, 0o600)
            if let modified { try! FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path) }
            return url
        }
    }

    func read(_ h: GrokHome) -> GrokReading { GrokBotCacheReader.read(paths: h.paths, now: now) }

    /// A home with one good cache: read 4 minutes ago, 37.5% used, resets in 3 days.
    func goodHome(percent: String? = "37.5", version: String = "3") -> GrokHome {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-240), percent: percent,
                                          reset: Self.ms(now.addingTimeInterval(3 * 86400)), version: version))
        return h
    }

    // MARK: Installed or not

    @Test func notInstalled() {
        let r = read(GrokHome(installed: false))
        #expect(r.status == .notInstalled)
        #expect(r.usage == nil)
    }

    @Test func installedButNoCacheYet() {
        #expect(read(GrokHome(cacheFolder: false)).status == .waiting)
        #expect(read(GrokHome()).status == .waiting)   // an empty cache folder
        // Other files are there, but none is the weekly-usage cache.
        let h = GrokHome()
        h.blob("invented-app.\(Self.fakeID).conversation.one", #"{"schemaVersion":3,"text":"hello"}"#)
        h.file(".hidden-marker", "x")
        #expect(read(h).status == .waiting)
        #expect(read(h).usage == nil)
    }

    // MARK: Reading the numbers (D202 condition 2)

    @Test func readsThePercentTheResetAndTheReadingTime() throws {
        let h = GrokHome()
        let readAt = now.addingTimeInterval(-240)
        let reset = now.addingTimeInterval(3 * 86400 + 1234.567)
        // The file's own date is much newer than the reading: "As of" must use the reading time.
        h.blob(Self.usageName, Self.cache(readAt: readAt, reset: Self.ms(reset)), modified: now)
        let r = read(h)
        #expect(r.status == .ok)
        let u = try #require(r.usage)
        #expect(abs(u.updatedAt.timeIntervalSince(readAt)) < 0.01, "As of must be the cache's own reading time")
        #expect(u.limits.count == 1)
        let w = try #require(u.limit(LimitKind.weekly))
        #expect(w.usedPercent == 37.5)
        #expect(w.outOfRange == false)
        #expect(w.label == "This week")
        #expect(w.windowMinutes == 10080)
        #expect(try abs(#require(w.resetsAt).timeIntervalSince(reset)) < 0.01)
        #expect(SnapshotPolicy.isPlausible(u, now: now))
    }

    @Test func aFileWrittenLongAfterItsReadingKeepsTheReadingTime() throws {
        let h = GrokHome()
        let readAt = now.addingTimeInterval(-5 * 3600)
        h.blob(Self.usageName, Self.cache(readAt: readAt, reset: Self.ms(now.addingTimeInterval(86400))), modified: now.addingTimeInterval(-30))
        let u = try #require(read(h).usage)
        #expect(abs(u.updatedAt.timeIntervalSince(readAt)) < 0.01)
        let d = UsageFormatter.display(u, context: DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour))
        #expect(d.asOfText == "As of 9:45 AM")
        #expect(d.freshness == .stale)
    }

    @Test(arguments: [("0", 0.0, false), ("41", 41.0, false), ("99.96", 99.96, false), ("100", 100.0, false), ("140", 100.0, true), ("-3", 0.0, true)])
    func percentIsKeptOrClamped(value: String, expected: Double, clamped: Bool) throws {
        let w = try #require(read(goodHome(percent: value)).usage?.limit(LimitKind.weekly))
        #expect(w.usedPercent == expected)
        #expect(w.outOfRange == clamped)
    }

    // MARK: Finding the file by its name, in code only (D202 condition 1)

    @Test func nameMatching() {
        let good = Self.base32(Self.usageName)
        #expect(GrokBotCacheReader.isCacheName(good + ".blob"))
        #expect(GrokBotCacheReader.isCacheName(good.uppercased() + ".blob"))
        #expect(GrokBotCacheReader.isCacheName(Self.base32("x.weekly-usage.cache") + ".blob"))
        // Not the cache: another kind, the suffix in the middle, the wrong ending, no encoding at all.
        #expect(!GrokBotCacheReader.isCacheName(Self.base32("invented-app.\(Self.fakeID).conversation.one") + ".blob"))
        #expect(!GrokBotCacheReader.isCacheName(Self.base32("invented-app.weekly-usage.cache.old") + ".blob"))
        #expect(!GrokBotCacheReader.isCacheName(Self.base32("invented-app.weekly-usage.cach") + ".blob"))
        #expect(!GrokBotCacheReader.isCacheName(good + ".json"))
        #expect(!GrokBotCacheReader.isCacheName(good))
        #expect(!GrokBotCacheReader.isCacheName("invented-app.weekly-usage.cache"))
        #expect(!GrokBotCacheReader.isCacheName("invented-app.weekly-usage.cache.blob"))   // letters outside base32
        #expect(!GrokBotCacheReader.isCacheName(good + "=.blob"))
        #expect(!GrokBotCacheReader.isCacheName(".blob"))
        #expect(!GrokBotCacheReader.isCacheName(""))
        // A name far longer than any real one is never decoded.
        #expect(!GrokBotCacheReader.isCacheName(Self.base32(String(repeating: "z", count: 2000) + ".weekly-usage.cache") + ".blob"))
    }

    /// The tests' encoder and the reader's decoder agree for every length of leftover bits.
    @Test func base32AgreesForEveryNameLength() {
        for extra in 0..<12 {
            let name = String(repeating: "q", count: extra) + ".weekly-usage.cache"
            #expect(GrokBotCacheReader.isCacheName(Self.base32(name) + ".blob"), "length \(name.count)")
        }
    }

    /// Records every file the reader opens. Nothing but the matched cache may ever be opened.
    final class Recorder: @unchecked Sendable {
        var opened: [String] = []
        func open(_ url: URL, _ max: Int) -> GrokBotCacheReader.FileRead {
            opened.append(url.lastPathComponent)
            return GrokBotCacheReader.readCapped(url, maxBytes: max)
        }
    }

    @Test func onlyTheMatchedFileIsEverOpened() throws {
        let h = goodHome()
        for i in 0..<12 {
            h.blob("invented-app.\(Self.fakeID).conversation.\(i)", #"{"schemaVersion":3,"value":{"reading":{"readAtMs":1,"usage":{"percentUsed":99}}}}"#, modified: now)
        }
        h.file("invented-app.weekly-usage.cache", Self.cache(readAt: now, percent: "88", reset: Self.ms(now.addingTimeInterval(86400))), modified: now)
        h.blob(Self.usageName, Self.cache(readAt: now, percent: "77", reset: Self.ms(now.addingTimeInterval(86400))), modified: now, ext: ".json")
        let rec = Recorder()
        let r = GrokBotCacheReader.read(paths: h.paths, now: now, open: rec.open)
        #expect(r.status == .ok)
        #expect(r.usage?.limit(LimitKind.weekly)?.usedPercent == 37.5)
        #expect(rec.opened == [Self.base32(Self.usageName) + ".blob"])
    }

    /// Two accounts on one Mac leave two caches: the one written last is the only one opened.
    @Test func withTwoCachesOnlyTheNewestIsOpened() throws {
        let h = GrokHome()
        let other = "invented-app.OTHER-FAKE-ID-QQ4.weekly-usage.cache"
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-7200), percent: "12", reset: Self.ms(now.addingTimeInterval(86400))), modified: now.addingTimeInterval(-7200))
        h.blob(other, Self.cache(readAt: now.addingTimeInterval(-60), percent: "58", reset: Self.ms(now.addingTimeInterval(2 * 86400))), modified: now.addingTimeInterval(-60))
        let rec = Recorder()
        let r = GrokBotCacheReader.read(paths: h.paths, now: now, open: rec.open)
        #expect(r.usage?.limit(LimitKind.weekly)?.usedPercent == 58)
        #expect(rec.opened == [Self.base32(other) + ".blob"])
    }

    @Test func aFolderOrASymlinkWithAMatchingNameIsNeverOpened() throws {
        let h = GrokHome()
        let name = Self.base32(Self.usageName) + ".blob"
        // A folder with the cache's name.
        try FileManager.default.createDirectory(at: h.paths.cacheFolder.appendingPathComponent(name), withIntermediateDirectories: true)
        let rec = Recorder()
        #expect(GrokBotCacheReader.read(paths: h.paths, now: now, open: rec.open).status == .waiting)
        #expect(rec.opened == [])

        // A symlink with the cache's name, pointing at a good cache somewhere else.
        let h2 = GrokHome()
        let elsewhere = makeTempHome().appendingPathComponent("elsewhere.json")
        try Data(Self.cache(readAt: now, reset: Self.ms(now.addingTimeInterval(86400))).utf8).write(to: elsewhere)
        try FileManager.default.createSymbolicLink(at: h2.paths.cacheFolder.appendingPathComponent(name), withDestinationURL: elsewhere)
        let rec2 = Recorder()
        let r = GrokBotCacheReader.read(paths: h2.paths, now: now, open: rec2.open)
        #expect(r.status == .waiting)
        #expect(r.usage == nil)
        #expect(rec2.opened == [])
        // And the real opener refuses a symlink by itself.
        #expect(GrokBotCacheReader.readCapped(h2.paths.cacheFolder.appendingPathComponent(name), maxBytes: 4096) == .unreadable)
    }

    /// Fixed examples from the base32 standard (RFC 4648), so the decoder isn't only checked
    /// against the tests' own encoder.
    @Test func base32MatchesTheStandardsExamples() {
        for (encoded, plain) in [("my", "f"), ("mzxq", "fo"), ("mzxw6", "foo"), ("mzxw6yq", "foob"), ("mzxw6ytb", "fooba"), ("mzxw6ytboi", "foobar"), ("MZXW6YTBOI", "foobar")] {
            #expect(GrokBotCacheReader.base32Decode(encoded.utf8).map { String(decoding: $0, as: UTF8.self) } == plain, "\(encoded)")
            #expect(Self.base32(plain) == encoded.lowercased())
        }
        #expect(GrokBotCacheReader.base32Decode("mzxw6ytb0i".utf8) == nil)   // 0, 1, 8 and 9 aren't in the alphabet
        #expect(GrokBotCacheReader.base32Decode("mzxw6===".utf8) == nil)
        #expect(GrokBotCacheReader.base32Decode("".utf8) == nil)
    }

    /// The cache folder itself must be a real folder. A link to somewhere else is never followed.
    @Test func aLinkedCacheFolderIsNeverRead() throws {
        let elsewhere = makeTempHome()
        try Data(Self.cache(readAt: now, reset: Self.ms(now.addingTimeInterval(86400))).utf8)
            .write(to: elsewhere.appendingPathComponent(Self.base32(Self.usageName) + ".blob"))
        let h = GrokHome(cacheFolder: false)
        try FileManager.default.createSymbolicLink(at: h.paths.cacheFolder, withDestinationURL: elsewhere)
        let rec = Recorder()
        let r = GrokBotCacheReader.read(paths: h.paths, now: now, open: rec.open)
        #expect(r.status == .waiting)
        #expect(r.usage == nil)
        #expect(rec.opened == [])
    }

    /// An empty file is one Grok Bot is still writing: wait for it, don't call it a new format.
    @Test func anEmptyCacheIsWaitingNotFormatChanged() {
        let h = GrokHome()
        h.blob(Self.usageName, "")
        let r = read(h)
        #expect(r.status == .waiting)
        #expect(r.usage == nil)
    }

    // MARK: The size cap (D202 condition 2)

    @Test func theCapIsSmall() {
        #expect(GrokBotCacheReader.maxBytes == 64 * 1024)
    }

    @Test func aFileOverTheCapIsNotRead() throws {
        let h = GrokHome()
        let padding = String(repeating: " ", count: GrokBotCacheReader.maxBytes)
        let url = h.blob(Self.usageName, Self.cache(readAt: now, reset: Self.ms(now.addingTimeInterval(86400))) + padding)
        #expect(GrokBotCacheReader.readCapped(url, maxBytes: GrokBotCacheReader.maxBytes) == .tooLarge)
        let r = read(h)
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil)
        // Exactly at the cap is still read.
        let h2 = GrokHome()
        let text = Self.cache(readAt: now, reset: Self.ms(now.addingTimeInterval(86400)))
        h2.blob(Self.usageName, text + String(repeating: " ", count: GrokBotCacheReader.maxBytes - text.utf8.count))
        #expect(read(h2).status == .ok)
    }

    // MARK: Version and shape (D202 condition 3)

    @Test func theAcceptedVersionIsExactlyThree() {
        #expect(GrokBotCacheReader.acceptedSchemaVersions == [3])
        #expect(read(goodHome(version: "3")).status == .ok)
    }

    @Test(arguments: ["2", "4", "0", "30", "-3", #""3""#, "3.5", "null", "true", "[3]"])
    func anyOtherVersionIsFormatChangedNeverANumber(version: String) {
        let r = read(goodHome(version: version))
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil)
    }

    @Test func aMissingVersionIsFormatChanged() {
        let h = GrokHome()
        let text = Self.cache(readAt: now, reset: Self.ms(now.addingTimeInterval(86400))).replacingOccurrences(of: #""schemaVersion":3,"#, with: "")
        #expect(!text.contains("schemaVersion"))
        h.blob(Self.usageName, text)
        #expect(read(h).status == .formatChanged)
        #expect(read(h).usage == nil)
    }

    @Test(arguments: [
        "   ", "not json at all", "[]", "3", #"{"schemaVersion":3"#,
        #"{"schemaVersion":3,"value":"text"}"#,
        #"{"schemaVersion":3,"value":{"reading":"text"}}"#,
        #"{"schemaVersion":3,"value":{"reading":[1,2]}}"#,
        #"{"schemaVersion":3,"value":{"reading":{"readAtMs":1800053100000}}}"#,
        #"{"schemaVersion":3,"value":{"reading":{"readAtMs":1800053100000,"usage":[]}}}"#,
        #"{"schemaVersion":3,"value":{"reading":{"readAtMs":"soon","usage":{"percentUsed":5,"nextResetMs":1800139500000}}}}"#,
        #"{"schemaVersion":3,"value":{"reading":{"usage":{"percentUsed":5,"nextResetMs":1800139500000}}}}"#,
    ])
    func unknownShapesAreFormatChangedNeverANumber(text: String) {
        let h = GrokHome()
        h.blob(Self.usageName, text)
        let r = read(h)
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil)
    }

    @Test(arguments: [#""37.5""#, "true", "false", "null", #"{"value":37.5}"#, "[37.5]"])
    func aPercentThatIsNotANumberIsFormatChanged(value: String) {
        let r = read(goodHome(percent: value))
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil)
    }

    /// PRD section 3 and W7 (fail closed): no percent is never shown as 0%.
    @Test func aMissingPercentNeverShowsZeroPercent() {
        let r = read(goodHome(percent: nil))
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil, "a reading without a percent must give no numbers at all, not 0%")
    }

    @Test(arguments: [nil, #""tomorrow""#, "true", "0", "-5", "99999999999999999"] as [String?])
    func aMissingOrOddResetIsFormatChanged(reset: String?) {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-60), reset: reset))
        let r = read(h)
        #expect(r.status == .formatChanged)
        #expect(r.usage == nil)
    }

    /// The cache is a weekly one by name. A reset further away than a week can't be "This week",
    /// so nothing is shown rather than a wrong label.
    @Test func aResetFurtherAwayThanAWeekIsFormatChanged() {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-60), reset: Self.ms(now.addingTimeInterval(20 * 86400))))
        #expect(read(h).status == .formatChanged)
        #expect(read(h).usage == nil)
        // Seven days exactly (right after a weekly reset) is fine.
        let h2 = GrokHome()
        h2.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-60), reset: Self.ms(now.addingTimeInterval(7 * 86400 - 60))))
        #expect(read(h2).status == .ok)
    }

    /// A reset that already passed is kept: the row then says "Reset …, waiting for new numbers".
    @Test func aResetThatAlreadyPassedShowsWaitingNotAPercent() throws {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-3 * 3600), percent: "91", reset: Self.ms(now.addingTimeInterval(-3600))))
        let u = try #require(read(h).usage)
        let row = try #require(UsageFormatter.display(u, context: DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour)).primary)
        #expect(row.percent == nil)
        #expect(row.percentText == "Waiting")
    }

    // MARK: States

    @Test func noIncludedLimitMeansNoPlanLimitsNeverZeroPercent() {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-60), percent: "0", reset: Self.ms(now.addingTimeInterval(86400)), included: "false"))
        let r = read(h)
        #expect(r.status == .noPlanLimits)
        #expect(r.usage == nil)
    }

    @Test(arguments: [#"{"schemaVersion":3,"value":{"kind":"invented-kind","reading":null}}"#,
                      #"{"schemaVersion":3,"value":{"kind":"invented-kind"}}"#,
                      #"{"schemaVersion":3,"value":null}"#,
                      #"{"schemaVersion":3}"#])
    func aCacheWithoutAReadingIsWaiting(text: String) {
        let h = GrokHome()
        h.blob(Self.usageName, text)
        let r = read(h)
        #expect(r.status == .waiting)
        #expect(r.usage == nil)
    }

    /// Like Codex's 7-day look-back: a reading older than a week says nothing about this week.
    @Test func aReadingOlderThanSevenDaysIsWaiting() {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-8 * 86400), reset: Self.ms(now.addingTimeInterval(-2 * 86400))))
        let r = read(h)
        #expect(r.status == .waiting)
        #expect(r.usage == nil)
        #expect(GrokBotCacheReader.lookBack == 7 * 24 * 3600)
    }

    @Test func aReadingFromTheFutureIsFormatChanged() {
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(3 * 3600), reset: Self.ms(now.addingTimeInterval(86400))))
        #expect(read(h).status == .formatChanged)
        #expect(read(h).usage == nil)
        // A clock a few seconds ahead is not "the future": the time is capped at now.
        let h2 = GrokHome()
        h2.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(20), reset: Self.ms(now.addingTimeInterval(86400))))
        #expect(read(h2).usage?.updatedAt == now)
    }

    // MARK: Safety: read-only

    @Test func theCacheIsOnlyRead() throws {
        let h = goodHome()
        let url = h.paths.cacheFolder.appendingPathComponent(Self.base32(Self.usageName) + ".blob")
        chmod(url.path, 0o400)   // read-only for its owner: reading must still work
        let before = try FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = try Data(contentsOf: url)
        let listing = try FileManager.default.contentsOfDirectory(atPath: h.paths.cacheFolder.path).sorted()
        #expect(read(h).status == .ok)
        let after = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect(before[.modificationDate] as? Date == after[.modificationDate] as? Date)
        #expect(before[.size] as? Int == after[.size] as? Int)
        #expect(try Data(contentsOf: url) == bytes)
        #expect((after[.posixPermissions] as? Int) == 0o400)
        // Nothing is created, renamed or left behind in Grok Bot's folder.
        #expect(try FileManager.default.contentsOfDirectory(atPath: h.paths.cacheFolder.path).sorted() == listing)
    }

    // MARK: Privacy (D202 conditions 1 and 4, W17)

    /// An invented cache with a fake account ID in its file name, fake conversation-like keys and
    /// fake secrets in every field Wiggleroom must ignore, next to invented conversation files.
    /// Neither the ID, the file names nor any of that text may reach the reading, its memory dump,
    /// the saved file, the App Group file, the status text or anything the popover and widget show.
    @Test func nothingButNumbersLeavesTheCache() throws {
        let fakePath = "/invented-volume/invented-person/secret-project/notes.txt"
        let fakeKey = "sk-" + String(repeating: "q", count: 40)
        let h = GrokHome()
        let chatName = "invented-app.\(Self.fakeID).conversation.SECRET-CHAT-NAME"
        let chat = h.blob(chatName, #"{"schemaVersion":3,"title":"SECRET-CHAT-TITLE","messages":[{"text":"SECRET-MESSAGE-BODY \#(fakeKey)"}]}"#, modified: now)
        let leakyUsage = #","conversationTitle":"SECRET-CHAT-TITLE","lastPrompt":"SECRET-MESSAGE-BODY","note":"\#(fakeKey)","workspace":"\#(fakePath)""#
        let leakyTop = #","messages":[{"role":"user","text":"SECRET-MESSAGE-BODY"}],"accountId":"\#(Self.fakeID)","sessionTitle":"SECRET-CHAT-TITLE""#
        let text = Self.cache(readAt: now.addingTimeInterval(-240), reset: Self.ms(now.addingTimeInterval(3 * 86400)), extraUsage: leakyUsage, extraTop: leakyTop)
            .replacingOccurrences(of: "INVENTED-PLAN", with: "SECRET-PLAN-LABEL")
            .replacingOccurrences(of: #""selectedTeamId":null"#, with: #""selectedTeamId":"SECRET-TEAM-ID""#)
            .replacingOccurrences(of: "invented-kind", with: "SECRET-KIND")
        let usageFile = h.blob(Self.usageName, text, modified: now)
        #expect(text.contains("SECRET-PLAN-LABEL") && text.contains("SECRET-TEAM-ID") && text.contains("SECRET-KIND"))

        let secrets = [Self.fakeID, "FAKE-SIGNIN", "weekly-usage", Self.usageName, chatName,
                       usageFile.lastPathComponent, usageFile.deletingPathExtension().lastPathComponent,
                       chat.lastPathComponent, chat.deletingPathExtension().lastPathComponent,
                       "SECRET-CHAT-NAME", "SECRET-CHAT-TITLE", "SECRET-MESSAGE-BODY", "SECRET-PLAN-LABEL", "SECRET-TEAM-ID", "SECRET-KIND",
                       fakeKey, fakePath, "1237", "563"]

        let r = read(h)
        #expect(r.status == .ok)
        let usage = try #require(r.usage)

        var dumped = ""
        dump(r, to: &dumped)
        var places: [(String, String)] = [
            ("memory dump of the reading", dumped),
            ("description of the reading", String(describing: r)),
            ("debug description of the reading", String(reflecting: r)),
            ("encoded snapshot", String(decoding: try usage.encoded(), as: UTF8.self)),
        ]
        // The saved copy in Wiggleroom's folder, and the App Group file the widget reads.
        let paths = WiggleroomPaths(home: makeTempHome())
        try GrokStore.save(usage, paths: paths)
        places.append(("saved file", String(decoding: try Data(contentsOf: paths.grokFile), as: UTF8.self)))
        places.append(("Wiggleroom's folder listing", try FileManager.default.contentsOfDirectory(atPath: paths.supportFolder.path).joined(separator: "\n")))
        let group = makeTempHome()
        AppGroupFiles.publishTools([ToolSnapshot(tool: .grok, usage: usage)], to: group, now: now)
        places.append(("App Group file", String(decoding: try Data(contentsOf: group.appendingPathComponent(AppGroupFiles.toolsName)), as: UTF8.self)))
        // Everything the popover and the widget would draw, and every Settings sentence.
        let d = UsageFormatter.display(usage, context: DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour))
        places.append(("shown text", ([d.asOfText, Tool.grok.displayName, Tool.grok.waitingNote] + d.rows.flatMap { [$0.id, $0.title, $0.percentText, $0.resetText, $0.resetTextShort] }).joined(separator: "\n")))
        for status in [GrokStatus.notInstalled, .waiting, .noPlanLimits, .formatChanged, .ok] {
            places.append(("status text", GrokStatusText.text(connected: true, installed: true, status: status, watching: true, hasNumbers: true)))
        }
        // The same file read as each failure: nothing of it may come back then either.
        for broken in [text.replacingOccurrences(of: #""schemaVersion":3"#, with: #""schemaVersion":4"#), String(text.dropLast(3))] {
            let hb = GrokHome()
            hb.blob(Self.usageName, broken)
            let rb = read(hb)
            #expect(rb.status == .formatChanged)
            var db = ""
            dump(rb, to: &db)
            places.append(("memory dump of a failed reading", db))
        }

        for (place, shown) in places {
            for s in secrets {
                // JSON files write "/" as "\/", so look for that spelling too.
                let leaked = shown.range(of: s, options: .caseInsensitive) != nil
                    || shown.contains(s.replacingOccurrences(of: "/", with: "\\/"))
                #expect(!leaked, "\(place) contains invented secret \(s.prefix(8))…")
            }
        }
        // What does come out: one limit, numbers only.
        #expect(usage.limits.map(\.id) == [LimitKind.weekly])
        #expect(usage.limits.first?.label == "This week")
        #expect(Set(try #require(try JSONSerialization.jsonObject(with: usage.encoded()) as? [String: Any]).keys) == UsageSnapshot.allowedKeys)
    }

    // MARK: Shown in three time zones, both clocks, and across a clock change (W11)

    @Test(arguments: [
        (vegas, ClockStyle.twelveHour, "Resets Monday 1:00 AM"), (vegas, .twentyFourHour, "Resets Monday 01:00"),
        (utc, .twelveHour, "Resets Monday 9:00 AM"), (utc, .twentyFourHour, "Resets Monday 09:00"),
        (tokyo, .twelveHour, "Resets Monday 6:00 PM"), (tokyo, .twentyFourHour, "Resets Monday 18:00"),
    ])
    func grokResetsShownLocally(tz: String, clock: ClockStyle, text: String) throws {
        let reset = date(2027, 1, 18, 9, tz: utc)
        let h = GrokHome()
        h.blob(Self.usageName, Self.cache(readAt: now.addingTimeInterval(-60), reset: Self.ms(reset)))
        let u = try #require(read(h).usage)
        #expect(u.limit(LimitKind.weekly)?.resetsAt == reset)   // stored as an absolute moment
        let row = try #require(UsageFormatter.display(u, context: DisplayContext(now: now, timeZone: TimeZone(identifier: tz)!, clock: clock)).row(LimitKind.weekly))
        #expect(row.resetText == text)
        #expect(row.title == "This week")
    }

    /// The same weekly reset (Mondays 09:00 UTC) before and after US clocks go forward on
    /// Mar 14, 2027: 1:00 AM in winter, 2:00 AM in summer. Tokyo has no clock change.
    @Test(arguments: [(vegas, "Resets Monday 1:00 AM", "Resets Monday 2:00 AM"), (tokyo, "Resets Monday 6:00 PM", "Resets Monday 6:00 PM")])
    func resetAcrossAClockChange(tz: String, before: String, after: String) throws {
        for (readAt, reset, text) in [(date(2027, 3, 4, 20, tz: utc), date(2027, 3, 8, 9, tz: utc), before),
                                      (date(2027, 3, 11, 20, tz: utc), date(2027, 3, 15, 9, tz: utc), after)] {
            let h = GrokHome()
            h.blob(Self.usageName, Self.cache(readAt: readAt, reset: Self.ms(reset)))
            let at = readAt.addingTimeInterval(120)
            let u = try #require(GrokBotCacheReader.read(paths: h.paths, now: at).usage)
            let row = try #require(UsageFormatter.display(u, context: DisplayContext(now: at, timeZone: TimeZone(identifier: tz)!, clock: .twelveHour)).row(LimitKind.weekly))
            #expect(row.resetText == text)
        }
    }

    // MARK: Speed (W15)

    /// A folder with thousands of other files: names are only listed, one small file is opened.
    @Test func aCrowdedFolderIsStillQuick() {
        let h = goodHome()
        for i in 0..<3000 { h.blob("invented-app.\(Self.fakeID).conversation.\(i)", "{}") }
        _ = read(h)   // warm up file system caches
        let start = Date()
        let r = read(h)
        let elapsed = Date().timeIntervalSince(start)
        #expect(r.status == .ok)
        // Measured at a few milliseconds; the wide margin is for busy CI machines (L4).
        #expect(elapsed < 1.5, "took \(Int(elapsed * 1000)) ms")
    }
}

/// Grok's saved numbers, Delete All Wiggleroom Data, and the words Settings shows.
@Suite struct GrokDataTests {
    @Test func savedNumbersComeBackAndAreRemoved() throws {
        let paths = WiggleroomPaths(home: makeTempHome())
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let usage = UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 37.5, resetsAt: now.addingTimeInterval(86400), label: "This week", windowMinutes: 10080)])
        #expect(GrokStore.load(paths: paths, now: now) == nil)
        try GrokStore.save(usage, paths: paths)
        #expect(GrokStore.load(paths: paths, now: now) == usage)
        #expect(SecureFile.permissions(of: paths.grokFile) == 0o600)
        #expect(SecureFile.permissions(of: paths.supportFolder) == 0o700)
        #expect(paths.grokFile.lastPathComponent == "grok.json")
        GrokStore.remove(paths: paths)
        #expect(GrokStore.load(paths: paths, now: now) == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.grokFile.path))
    }

    @Test func deleteAllDataCoversGrokButNeverTouchesGrokBotsFolder() throws {
        let home = makeTempHome()
        let paths = WiggleroomPaths(home: home)
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let usage = UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 4, resetsAt: now.addingTimeInterval(86400), label: "This week", windowMinutes: 10080)])
        try GrokStore.save(usage, paths: paths)
        #expect(FileManager.default.fileExists(atPath: paths.grokFile.path))
        // Grok Bot's own files, which must survive.
        let grok = GrokBotPaths(home: home)
        try FileManager.default.createDirectory(at: grok.cacheFolder, withIntermediateDirectories: true)
        let cache = grok.cacheFolder.appendingPathComponent(GrokBotCacheReaderTests.base32(GrokBotCacheReaderTests.usageName) + ".blob")
        try Data("{}\n".utf8).write(to: cache)
        let other = grok.appFolder.appendingPathComponent("invented-settings.json")
        try Data("{}\n".utf8).write(to: other)

        DataEraser.eraseAll(paths: paths, appGroupFolder: nil)

        #expect(!FileManager.default.fileExists(atPath: paths.grokFile.path))
        #expect(try Data(contentsOf: cache) == Data("{}\n".utf8))
        #expect(try Data(contentsOf: other) == Data("{}\n".utf8))
    }

    @Test func pathsPointAtGrokBotsOwnFolder() {
        let p = GrokBotPaths(home: URL(fileURLWithPath: "/invented-home", isDirectory: true))
        #expect(p.appFolder.path == "/invented-home/Library/Application Support/Grok Bot")
        #expect(p.cacheFolder.path == "/invented-home/Library/Application Support/Grok Bot/sand-client-persistence")
    }

    @Test func statusTexts() {
        #expect(GrokStatusText.text(connected: false, installed: false, status: .notInstalled, watching: false, hasNumbers: false) == GrokStatusText.notFound)
        #expect(GrokStatusText.text(connected: true, installed: false, status: .notInstalled, watching: false, hasNumbers: true) == GrokStatusText.notFound)
        #expect(GrokStatusText.text(connected: false, installed: true, status: .ok, watching: false, hasNumbers: false) == "Not connected")
        #expect(GrokStatusText.text(connected: true, installed: true, status: .waiting, watching: true, hasNumbers: false) == GrokStatusText.waiting)
        #expect(GrokStatusText.text(connected: true, installed: true, status: .waiting, watching: true, hasNumbers: true) == "Connected")
        #expect(GrokStatusText.text(connected: true, installed: true, status: .ok, watching: true, hasNumbers: true) == "Connected")
        #expect(GrokStatusText.text(connected: true, installed: true, status: .ok, watching: false, hasNumbers: true) == "Connected, but not watching. Click Check Again.")
        #expect(GrokStatusText.text(connected: true, installed: true, status: .noPlanLimits, watching: true, hasNumbers: false) == GrokStatusText.noPlanLimits)
        // A format change keeps the last numbers but says so.
        #expect(GrokStatusText.text(connected: true, installed: true, status: .formatChanged, watching: true, hasNumbers: true) == GrokStatusText.formatChanged)
    }
}

/// Which Grok numbers the app keeps after each read (`GrokPolicy`).
@Suite struct GrokPolicyTests {
    let now = date(2027, 1, 14, 14, 45, tz: vegas)

    func usage(_ percent: Double, age: TimeInterval) -> UsageSnapshot {
        UsageSnapshot(updatedAt: now.addingTimeInterval(-age), limits: [LimitWindow(id: "seven_day", usedPercent: percent, resetsAt: now.addingTimeInterval(3 * 86400), label: "This week", windowMinutes: 10080)])
    }

    @Test func aNewerGoodReadingReplacesTheOldOne() {
        let old = usage(37.5, age: 600), new = usage(41.2, age: 30)
        #expect(GrokPolicy.keep(current: old, reading: GrokReading(status: .ok, usage: new), now: now) == new)
        #expect(GrokPolicy.keep(current: nil, reading: GrokReading(status: .ok, usage: new), now: now) == new)
    }

    /// Lesson 12: a failed, empty or older read never replaces good numbers.
    @Test func aFailedOrOlderReadKeepsTheGoodNumbers() {
        let good = usage(37.5, age: 60)
        for status in [GrokStatus.waiting, .formatChanged, .notInstalled] {
            #expect(GrokPolicy.keep(current: good, reading: GrokReading(status: status), now: now) == good, "\(status)")
        }
        #expect(GrokPolicy.keep(current: good, reading: GrokReading(status: .ok, usage: usage(12, age: 3600)), now: now) == good)
        // Implausible numbers (a percent over 100) are refused too.
        #expect(GrokPolicy.keep(current: good, reading: GrokReading(status: .ok, usage: usage(250, age: 10)), now: now) == good)
        #expect(GrokPolicy.keep(current: nil, reading: GrokReading(status: .waiting), now: now) == nil)
    }

    /// "No plan limit" is a real answer about the account in use now, so an earlier percent
    /// (perhaps another account's) must not stay on screen.
    @Test func noPlanLimitClearsTheNumbers() {
        #expect(GrokPolicy.keep(current: usage(37.5, age: 60), reading: GrokReading(status: .noPlanLimits), now: now) == nil)
    }
}

/// Grok alerts use the same thresholds and wording as the other tools.
@Suite struct GrokAlertTests {
    @Test func grokGetsItsOwnAlertOncePerWeek() throws {
        let now = date(2027, 1, 14, 14, 45, tz: vegas)
        let reset = date(2027, 1, 18, 9, tz: utc)
        let grok = ToolSnapshot(tool: .grok, usage: UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 91.2, resetsAt: reset, label: "This week", windowMinutes: 10080)]))
        let claude = ToolSnapshot(tool: .claudeCode, usage: UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 41, resetsAt: reset)]))
        let first = AlertPlanner.evaluate(tools: [claude, grok], settings: .default, record: AlertRecord(), now: now)
        #expect(first.alerts.map(\.tool) == [.grok])
        let alert = try #require(first.alerts.first)
        #expect(alert.title == "Grok: 92% of your weekly limit used.")
        #expect(alert.body(context: DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour)) == "Resets Monday 1:00 AM.")
        #expect(alert.identifier == "grok-seven_day")
        // The same week again: nothing more.
        #expect(AlertPlanner.evaluate(tools: [claude, grok], settings: .default, record: first.record, now: now.addingTimeInterval(600)).alerts.isEmpty)
    }
}

/// Grok as the third tool: its name, its place in every order, the widgets' file and the footer.
@Suite struct GrokToolTests {
    let now = date(2027, 1, 14, 14, 45, tz: vegas)
    var ctx: DisplayContext { DisplayContext(now: now, timeZone: TimeZone(identifier: vegas)!, clock: .twelveHour) }

    func tool(_ t: Tool, week: Double?) -> ToolDisplay {
        let limits = week.map { [LimitWindow(id: "seven_day", usedPercent: $0, resetsAt: now.addingTimeInterval(4 * 86400), label: "This week", windowMinutes: 10080)] } ?? []
        return ToolDisplay(tool: t, display: UsageFormatter.display(UsageSnapshot(updatedAt: now, limits: limits), context: ctx))
    }

    @Test func grokIsTheThirdToolWithAPlainName() {
        #expect(Tool.allCases == [.claudeCode, .codex, .grok])
        #expect(Tool.grok.displayName == "Grok")
        #expect(Tool.grok.rawValue == "grok")
        #expect(Tool(rawValue: "grok") == .grok)
    }

    @Test func everyToolSaysWhenItsNumbersArrive() {
        #expect(Tool.claudeCode.waitingNote == "Your numbers appear after Claude Code's next reply.")
        #expect(Tool.codex.waitingNote == "Your numbers appear after Codex's next reply.")
        #expect(Tool.grok.waitingNote == "Your numbers appear the next time Grok Bot updates your usage.")
    }

    @Test func tiesGoClaudeCodeThenCodexThenGrok() {
        let all = [tool(.grok, week: 41), tool(.codex, week: 41), tool(.claudeCode, week: 41)]
        #expect(ToolDisplay.highestFirst(all).map(\.tool) == [.claudeCode, .codex, .grok])
        #expect(ToolDisplay.closestFirst(all).map(\.tool) == [.claudeCode, .codex, .grok])
        // The highest weekly percent still comes first, whichever tool it is.
        let grokAhead = [tool(.claudeCode, week: 41), tool(.codex, week: 12), tool(.grok, week: 63)]
        #expect(ToolDisplay.highestFirst(grokAhead).map(\.tool) == [.grok, .claudeCode, .codex])
        #expect(MenuBarChoice.highest.pick(from: grokAhead)?.tool == .grok)
        #expect(MenuBarChoice.highest.popoverOrder(grokAhead).map(\.tool) == [.grok, .claudeCode, .codex])
        // Pinned to Claude Code, the popover keeps all three.
        #expect(MenuBarChoice.tool(.claudeCode).popoverOrder(grokAhead).map(\.tool) == [.claudeCode, .grok, .codex])
    }

    @Test func theWidgetsFileRoundTripsGrokAndOlderVersionsSkipIt() throws {
        let usage = UsageSnapshot(updatedAt: now, limits: [LimitWindow(id: "seven_day", usedPercent: 37.5, resetsAt: now.addingTimeInterval(86400), label: "This week", windowMinutes: 10080)])
        let file = ToolsFile(tools: [ToolSnapshot(tool: .grok, usage: usage)])
        let data = try file.encoded()
        #expect(ToolsFile.decode(data) == file)
        #expect(String(decoding: data, as: UTF8.self).contains(#""tool":"grok""#))
        // A file with a tool this version doesn't know is still readable (0.2 reading 0.3's file).
        let newer = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: #""tool":"grok""#, with: #""tool":"invented-later-tool""#).utf8)
        #expect(ToolsFile.decode(newer)?.tools == [])
    }

    @Test func theFooterNamesAllThreeTools() {
        let all: [Tool: WatchStatus] = [.claudeCode: .watching, .codex: .watching, .grok: .watching]
        #expect(WatcherSummary.lines(tools: [.claudeCode, .codex, .grok], status: all)
                == [WatcherLine(text: "Watching Claude Code, Codex and Grok", ok: true)])
        // Whatever order the tools are given in, the line keeps the usual order.
        #expect(WatcherSummary.lines(tools: [.grok, .claudeCode, .codex], status: all)
                == [WatcherLine(text: "Watching Claude Code, Codex and Grok", ok: true)])
        #expect(WatcherSummary.lines(tools: [.claudeCode, .grok], status: all)
                == [WatcherLine(text: "Watching Claude Code and Grok", ok: true)])
        #expect(WatcherSummary.lines(tools: [.grok], status: all)
                == [WatcherLine(text: "Watching for new numbers from Grok", ok: true)])
    }

    @Test func aGrokProblemGetsItsOwnFooterLine() {
        #expect(WatcherSummary.lines(tools: [.claudeCode, .codex, .grok],
                                     status: [.claudeCode: .watching, .codex: .watching, .grok: .problem(WatcherSummary.folderMissing)])
                == [WatcherLine(text: "Not watching Grok: \(WatcherSummary.folderMissing)", ok: false),
                    WatcherLine(text: "Watching Claude Code and Codex", ok: true)])
        // A tool with no status given counts as not watched, never as watched.
        #expect(WatcherSummary.lines(tools: [.claudeCode, .grok], status: [.claudeCode: .watching])
                == [WatcherLine(text: "Not watching Grok: \(WatcherSummary.stopped)", ok: false),
                    WatcherLine(text: "Watching for new numbers from Claude Code", ok: true)])
        // Grok not connected: its watcher's state doesn't matter.
        #expect(WatcherSummary.lines(tools: [.claudeCode], status: [.claudeCode: .watching, .grok: .problem(WatcherSummary.stopped)])
                == [WatcherLine(text: "Watching for new numbers from Claude Code", ok: true)])
        // Nothing connected yet: Claude Code's watcher is what setup waits on.
        #expect(WatcherSummary.lines(tools: [], status: [.claudeCode: .watching])
                == [WatcherLine(text: "Watching for new numbers from Claude Code", ok: true)])
    }

    /// The two-tool wording from 0.2 is unchanged when it goes through the new function.
    @Test func theOldTwoToolFooterStillReadsTheSame() {
        #expect(WatcherSummary.lines(tools: [.claudeCode, .codex], claudeCode: .watching, codex: .watching)
                == WatcherSummary.lines(tools: [.claudeCode, .codex], status: [.claudeCode: .watching, .codex: .watching]))
        #expect(WatcherSummary.lines(tools: [.claudeCode, .codex], status: [.claudeCode: .starting, .codex: .problem(WatcherSummary.codexNotFound)])
                == [WatcherLine(text: "Starting to watch Claude Code…", ok: false),
                    WatcherLine(text: "Not watching Codex: \(WatcherSummary.codexNotFound)", ok: false)])
    }
}
