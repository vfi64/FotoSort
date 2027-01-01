import Foundation
import CryptoKit
import Darwin

/// SMB assigns a device number on each mount. Bind the cache to the mounted
/// share instead. For other filesystems, retain the device number in the key.
struct ImportCacheVolume {
    let share: String?

    init(share: String?) { self.share = share }

    init(root: URL) {
        var info = statfs()
        guard statfs(root.path, &info) == 0 else { self.init(share: nil); return }
        let kind = withUnsafeBytes(of: info.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let origin = withUnsafeBytes(of: info.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        self.init(share: kind == "smbfs" && !origin.isEmpty ? origin : nil)
    }

    func key(for info: stat) -> String {
        "\(share ?? String(info.st_dev)):\(info.st_ino)"
    }
}

/// File records survive a partial scan. The cache is disposable.
struct ImportFingerprintCache {
    private struct Record: Codable {
        let fingerprint: String
        let hash: String
        let day: String?
        let provenance: String?
    }

    private let root: URL
    private let storage: URL?
    private let volume: ImportCacheVolume
    private let rootDevice: Int32?
    private var records: [String: Record]
    private var dirty = false
    private var lastSave: TimeInterval?

    init(root: URL, scope: String) {
        self.root = root
        volume = ImportCacheVolume(root: root)
        var info = stat()
        let available = lstat(root.path, &info) == 0
        rootDevice = available ? info.st_dev : nil
        guard available, let directory = ProcessInfo.processInfo.environment["FOTOSORT_IMPORT_CACHE"] else {
            storage = nil
            records = [:]
            return
        }
        let namespace = "v2:\(scope):\(root.path):\(volume.key(for: info)):\(TimeZone.current.identifier)"
        let key = SHA256.hash(data: Data(namespace.utf8)).map { String(format: "%02x", $0) }.joined()
        let url = URL(fileURLWithPath: directory).appendingPathComponent(key + ".json")
        storage = url
        records = (try? JSONDecoder().decode([String: Record].self, from: Data(contentsOf: url))) ?? [:]
    }

    private func key(_ url: URL) -> String {
        String(url.path.dropFirst(root.path.count + 1))
    }

    private func fingerprint(_ url: URL) throws -> String {
        var info = stat()
        try require(lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG, "Datei nicht verfügbar")
        let fileVolume = info.st_dev == rootDevice ? volume : ImportCacheVolume(root: url)
        return "\(fileVolume.key(for: info)):\(info.st_size):" +
            "\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):" +
            "\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec):" +
            "\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
    }

    mutating func entry(_ url: URL, stamp originalStamp: String, period: CapturePeriod?) throws -> Entry {
        let path = key(url)
        let before = try fingerprint(url)
        let cached = records[path].flatMap { $0.fingerprint == before ? $0 : nil }
        let (day, provenance) = cached.flatMap { record in
            record.day.flatMap { day in record.provenance.map { (day, $0) } }
        } ?? dateInfo(url)
        let eligible = period.map { CapturePeriod.validDate(day) && $0.contains(day) } ?? true
        let hash = try eligible ? (cached?.hash ?? digest(url)) : ""
        try require(tryStamp(url) == originalStamp, "Quelle verändert")
        let after = try fingerprint(url)
        try require(before == after, "Quelle verändert")
        if eligible && cached == nil { record(Record(fingerprint: before, hash: hash, day: day, provenance: provenance), at: path) }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return Entry(path: url.path, stamp: originalStamp, hash: hash, bytes: bytes, day: day, provenance: provenance)
    }

    mutating func hash(_ url: URL) throws -> String {
        let path = key(url)
        let before = try fingerprint(url)
        let saved = records[path].flatMap { $0.fingerprint == before ? $0.hash : nil }
        let hash = try saved ?? digest(url)
        let after = try fingerprint(url)
        try require(before == after, "Zieldatei verändert")
        if saved == nil { record(Record(fingerprint: before, hash: hash, day: nil, provenance: nil), at: path) }
        return hash
    }

    private mutating func record(_ record: Record, at path: String) {
        records[path] = record
        dirty = true
        let now = ProcessInfo.processInfo.systemUptime
        if lastSave.map({ now - $0 >= 2 }) ?? true {
            lastSave = now
            save()
        }
    }

    mutating func save() {
        guard dirty, let storage else { return }
        do {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(records).write(to: storage, options: .atomic)
            dirty = false
        } catch {
            // Cache writes never affect the result of an import.
        }
    }
}

enum ImportProgress {
    static let path = ProcessInfo.processInfo.environment["FOTOSORT_IMPORT_PROGRESS"].map { URL(fileURLWithPath: $0) }
    static var bytesRead = 0
    static var ignored = 0
    private static var name = "listing"
    private static var count = 0
    private static var total = 0
    private static var last = 0.0

    static func stage(_ name: String, total: Int) throws {
        self.name = name
        self.total = total
        count = 0
        try report(force: true)
    }

    static func advance() throws { count += 1; try pulse() }
    static func pulse() throws { try report(force: false) }

    static func checkCancellation() throws {
        if let path {
            try require(!FileManager.default.fileExists(atPath: path.appendingPathExtension("cancel").path),
                        "Import abgebrochen")
        }
    }

    static func report(force: Bool) throws {
        guard let path else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - last >= 0.25 else { return }
        try checkCancellation()
        last = now
        let data = try JSONSerialization.data(withJSONObject: [
            "stage": name, "count": count, "total": total, "bytesRead": bytesRead
        ])
        try? data.write(to: path, options: .atomic)
    }
}
