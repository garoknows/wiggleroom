import Darwin
import Foundation

/// Where Grok Bot keeps its files. Wiggleroom only ever lists `cacheFolder` and opens one file
/// in it, read-only.
public struct GrokBotPaths: Sendable {
    public let home: URL
    public init(home: URL) { self.home = home }

    public var appFolder: URL {
        home.appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent("Grok Bot", isDirectory: true)
    }
    public var cacheFolder: URL { appFolder.appendingPathComponent("sand-client-persistence", isDirectory: true) }
}

/// What the Grok reader found. Only states and numbers: never any text or name from Grok's files.
public enum GrokStatus: Equatable, Sendable {
    /// No Grok Bot folder on this Mac.
    case notInstalled
    /// Grok Bot is there but hasn't written a usable weekly-usage reading yet (or not this week).
    case waiting
    /// Grok says this account has no included plan limit.
    case noPlanLimits
    /// The cache is there but its version or shape isn't one Wiggleroom understands.
    case formatChanged
    /// Numbers read.
    case ok
}

public struct GrokReading: Equatable, Sendable {
    public var status: GrokStatus
    public var usage: UsageSnapshot?

    public init(status: GrokStatus, usage: UsageSnapshot? = nil) {
        self.status = status
        self.usage = usage
    }
}

/// Reads Grok's weekly usage from the small cache file Grok Bot keeps for itself on this Mac:
/// the same weekly pool that Grok Bot, Grok Build and the Grok apps share. The cache is an
/// internal, undocumented file that sits next to Grok Bot's cached conversations, and its file
/// name holds the account's sign-in ID, so (DECISIONS D202):
/// - the file is found by matching names in code only (`isCacheName`). No file name, decoded
///   name or path is ever returned, stored, logged, printed or shown, even on errors;
/// - only that one file is opened, read-only, without following a symlink, and only if it is
///   no bigger than `maxBytes`. Nothing else in the folder is ever opened;
/// - from it only the percent, the reset time and the time of the reading are copied out.
///   "As of" is the cache's own reading time, never the file's date;
/// - `schemaVersion` must be one this version knows. Any other version or shape is
///   "format changed", never a guessed number, and a missing percent is never 0%.
public enum GrokBotCacheReader {
    /// The real file is about 400 bytes. Anything over this is not the file Wiggleroom knows.
    public static let maxBytes = 64 * 1024
    public static let acceptedSchemaVersions: Set<Int> = [3]
    /// A reading older than this says nothing about this week (the same look-back as Codex).
    public static let lookBack: TimeInterval = 7 * 24 * 3600
    /// A weekly reset is at most 7 days after its reading; a day of slack, then it isn't weekly.
    public static let longestWeek: TimeInterval = 8 * 24 * 3600
    /// A reading stamped slightly ahead of this Mac's clock is still accepted (and shown as now).
    static let clockSlack: TimeInterval = 10 * 60

    enum FileRead: Equatable {
        case data(Data)
        case tooLarge
        case unreadable
    }

    /// How the one matched file is opened. Tests pass their own to record what gets opened.
    typealias Opener = (_ file: URL, _ maxBytes: Int) -> FileRead

    public static func read(paths: GrokBotPaths, now: Date = Date()) -> GrokReading {
        read(paths: paths, now: now, open: readCapped)
    }

    static func read(paths: GrokBotPaths, now: Date, open: Opener) -> GrokReading {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: paths.appFolder.path, isDirectory: &isDir), isDir.boolValue else {
            return GrokReading(status: .notInstalled)
        }
        guard let file = cacheFile(in: paths.cacheFolder) else { return GrokReading(status: .waiting) }
        switch open(file, maxBytes) {
        case .unreadable: return GrokReading(status: .waiting)   // gone again, or being replaced right now
        case .tooLarge: return GrokReading(status: .formatChanged)
        case .data(let data):
            // An empty file is one Grok Bot is still writing.
            return data.isEmpty ? GrokReading(status: .waiting) : reading(from: data, now: now)
        }
    }

    // MARK: Finding the file (names only; nothing is opened here)

    static let nameSuffix = Array(".weekly-usage.cache".utf8)
    static let fileExtension = ".blob"
    /// Real names are about 140 characters. Longer ones are never decoded.
    static let longestName = 512

    /// The weekly-usage cache in Grok Bot's cache folder, or nil. Only the folder's listing and
    /// file dates are looked at. With several (one per account), the one written last wins, so
    /// only one file is ever opened. Folders and symlinks are skipped.
    static func cacheFile(in folder: URL) -> URL? {
        // The cache folder must be a real folder: a link to somewhere else is never followed.
        var folderInfo = stat()
        guard lstat(folder.path, &folderInfo) == 0, (folderInfo.st_mode & S_IFMT) == S_IFDIR else { return nil }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var best: (URL, timespec)?
        for name in names where isCacheName(name) {
            let url = folder.appendingPathComponent(name)
            var st = stat()
            guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else { continue }
            let m = st.st_mtimespec
            if let b = best, (b.1.tv_sec, b.1.tv_nsec) >= (m.tv_sec, m.tv_nsec) { continue }
            best = (url, m)
        }
        return best?.0
    }

    /// True when `name` is `<base32>.blob` and the base32 part decodes to a name that ends in
    /// `.weekly-usage.cache`. The decoded name holds the account's sign-in ID: it lives only
    /// inside this function, and only this yes or no comes out.
    static func isCacheName(_ name: String) -> Bool {
        guard name.utf8.count <= longestName, name.hasSuffix(fileExtension) else { return false }
        guard let decoded = base32Decode(name.utf8.dropLast(fileExtension.utf8.count)) else { return false }
        return decoded.count >= nameSuffix.count && decoded.suffix(nameSuffix.count).elementsEqual(nameSuffix)
    }

    /// RFC 4648 base32 without padding, either letter case. Nil for any other character.
    static func base32Decode<S: Sequence>(_ text: S) -> [UInt8]? where S.Element == UInt8 {
        var out: [UInt8] = []
        var buffer: UInt32 = 0
        var bits = 0
        var any = false
        for c in text {
            let v: UInt32
            switch c {
            case UInt8(ascii: "a")...UInt8(ascii: "z"): v = UInt32(c - UInt8(ascii: "a"))
            case UInt8(ascii: "A")...UInt8(ascii: "Z"): v = UInt32(c - UInt8(ascii: "A"))
            case UInt8(ascii: "2")...UInt8(ascii: "7"): v = UInt32(c - UInt8(ascii: "2")) + 26
            default: return nil
            }
            any = true
            buffer = ((buffer << 5) | v) & 0xFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> UInt32(bits)) & 0xFF))
            }
        }
        return any ? out : nil
    }

    // MARK: Opening the one file

    /// A regular file of at most `maxBytes`, opened read-only without following a symlink.
    /// Grok Bot may be replacing it; nothing is locked, changed or created.
    static func readCapped(_ file: URL, maxBytes: Int) -> FileRead {
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { return .unreadable }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else { return .unreadable }
        let size = Int(st.st_size)
        guard size <= maxBytes else { return .tooLarge }
        var data = Data(count: size)
        let got = size == 0 ? 0 : data.withUnsafeMutableBytes { pread(fd, $0.baseAddress, size, 0) }
        guard got == size else { return .unreadable }
        return .data(data)
    }

    // MARK: Copying out the three numbers

    /// The only keys ever decoded. Everything else in the file (plan names, team IDs, money
    /// amounts, anything Grok Bot adds later) is skipped by the decoder and never held.
    private struct Head: Decodable {
        var schemaVersion: Int
    }

    private struct Body: Decodable {
        var value: Value?

        struct Value: Decodable {
            var reading: Reading?
        }

        struct Reading: Decodable {
            var readAtMs: Double
            var usage: Usage
        }

        struct Usage: Decodable {
            var percentUsed: Double?
            var nextResetMs: Double?
            var hasNonZeroIncludedLimit: Bool?
        }
    }

    static func reading(from data: Data, now: Date) -> GrokReading {
        let changed = GrokReading(status: .formatChanged)
        let decoder = JSONDecoder()
        guard let head = try? decoder.decode(Head.self, from: data),
              acceptedSchemaVersions.contains(head.schemaVersion),
              let body = try? decoder.decode(Body.self, from: data) else { return changed }
        // No reading in the cache yet (Grok Bot hasn't fetched one).
        guard let reading = body.value?.reading else { return GrokReading(status: .waiting) }

        let readAt = Date(timeIntervalSince1970: reading.readAtMs / 1000)
        guard reading.readAtMs.isFinite, RateLimitParser.plausibleDates.contains(readAt),
              readAt <= now.addingTimeInterval(clockSlack) else { return changed }
        guard now.timeIntervalSince(readAt) <= lookBack else { return GrokReading(status: .waiting) }
        if reading.usage.hasNonZeroIncludedLimit == false { return GrokReading(status: .noPlanLimits) }

        // No percent is never 0% (fail closed), and no reset is not a shape Wiggleroom knows.
        guard let percent = reading.usage.percentUsed, percent.isFinite,
              let resetMs = reading.usage.nextResetMs, resetMs.isFinite else { return changed }
        let reset = Date(timeIntervalSince1970: resetMs / 1000)
        guard RateLimitParser.plausibleDates.contains(reset),
              abs(reset.timeIntervalSince(readAt)) <= longestWeek else { return changed }

        let clamped = min(100, max(0, percent))
        let week = LimitWindow(id: LimitKind.weekly, usedPercent: clamped, outOfRange: clamped != percent, resetsAt: reset,
                               label: WindowNaming.label(windowMinutes: 10080), windowMinutes: 10080)
        return GrokReading(status: .ok, usage: UsageSnapshot(updatedAt: min(readAt, now), limits: [week]))
    }
}

/// Which Grok numbers the app keeps after a read.
public enum GrokPolicy {
    /// - A good, newer reading replaces the old numbers.
    /// - A failed, empty or older read never does (lesson 12): the old numbers stay and go stale.
    /// - "No plan limit" is a real answer about the account in use now, so earlier numbers
    ///   (perhaps another account's) are dropped instead of staying on screen.
    public static func keep(current: UsageSnapshot?, reading: GrokReading, now: Date) -> UsageSnapshot? {
        switch reading.status {
        case .noPlanLimits:
            return nil
        case .ok:
            if let usage = reading.usage, SnapshotPolicy.shouldReplace(current: current, with: usage, now: now) { return usage }
            return current
        case .notInstalled, .waiting, .formatChanged:
            return current
        }
    }
}

/// Keeps Grok's last good numbers in Wiggleroom's own private folder (0600, atomic).
public enum GrokStore {
    public static func save(_ usage: UsageSnapshot, paths: WiggleroomPaths) throws {
        try SecureFile.ensurePrivateFolder(paths.supportFolder)
        try SecureFile.atomicWrite(try usage.encoded(), to: paths.grokFile, mode: 0o600)
    }

    public static func load(paths: WiggleroomPaths, now: Date = Date()) -> UsageSnapshot? {
        SecureFile.readSmallFile(paths.grokFile).flatMap(UsageSnapshot.decode).flatMap {
            SnapshotPolicy.isPlausible($0, now: now) ? $0 : nil
        }
    }

    public static func remove(paths: WiggleroomPaths) {
        try? FileManager.default.removeItem(at: paths.grokFile)
    }
}

/// What the Grok row in Settings says.
public enum GrokStatusText {
    public static let notFound = "Grok Bot not found on this Mac"
    public static let waiting = "Connected. Your numbers appear the next time Grok Bot updates your usage."
    public static let noPlanLimits = "Grok isn't reporting a plan limit for this account"
    public static let formatChanged = "Grok Bot changed its usage file; Wiggleroom needs an update"

    public static func text(connected: Bool, installed: Bool, status: GrokStatus, watching: Bool, hasNumbers: Bool) -> String {
        guard installed, status != .notInstalled else { return notFound }
        guard connected else { return "Not connected" }
        switch status {
        case .ok: return watching ? "Connected" : "Connected, but not watching. Click Check Again."
        case .noPlanLimits: return noPlanLimits
        case .formatChanged: return formatChanged
        case .waiting: return hasNumbers ? "Connected" : waiting
        case .notInstalled: return notFound
        }
    }
}
