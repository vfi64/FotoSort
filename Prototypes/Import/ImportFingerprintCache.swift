import Foundation
import CryptoKit
import Darwin

/// A session only persists records it has revalidated. The cache is disposable.
struct ImportFingerprintCache {
    private struct Record: Codable {
        let fingerprint: String
        let hash: String
        let day: String?
        let provenance: String?
    }

    private let root: URL
    private let storage: URL?
    private let original: [String: Record]
    private var current = [String: Record]()

    init(root: URL, scope: String) {
        self.root = root
        guard let directory = ProcessInfo.processInfo.environment["FOTOSORT_IMPORT_CACHE"],
              let rootID = try? identity(root) else {
            storage = nil
            original = [:]
            return
        }
        let namespace = "\(scope):\(root.path):\(rootID):\(TimeZone.current.identifier)"
        let key = SHA256.hash(data: Data(namespace.utf8)).map { String(format: "%02x", $0) }.joined()
        let url = URL(fileURLWithPath: directory).appendingPathComponent(key + ".json")
        storage = url
        original = (try? JSONDecoder().decode([String: Record].self, from: Data(contentsOf: url))) ?? [:]
    }

    private func key(_ url: URL) -> String {
        String(url.path.dropFirst(root.path.count + 1))
    }

    private func fingerprint(_ url: URL) throws -> String {
        var info = stat()
        try require(lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG, "Datei nicht verfügbar")
        return "\(info.st_dev):\(info.st_ino):\(info.st_size):" +
            "\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):" +
            "\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec):" +
            "\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
    }

    mutating func entry(_ url: URL, stamp originalStamp: String, period: CapturePeriod?) throws -> Entry {
        let path = key(url)
        let before = try fingerprint(url)
        let cached = original[path].flatMap { $0.fingerprint == before ? $0 : nil }
        let (day, provenance) = cached.flatMap { record in
            record.day.flatMap { day in record.provenance.map { (day, $0) } }
        } ?? dateInfo(url)
        let eligible = period.map { CapturePeriod.validDate(day) && $0.contains(day) } ?? true
        let hash = try eligible ? (cached?.hash ?? digest(url)) : ""
        try require(tryStamp(url) == originalStamp, "Quelle verändert")
        let after = try fingerprint(url)
        try require(before == after, "Quelle verändert")
        if eligible { current[path] = Record(fingerprint: before, hash: hash, day: day, provenance: provenance) }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return Entry(path: url.path, stamp: originalStamp, hash: hash, bytes: bytes, day: day, provenance: provenance)
    }

    mutating func hash(_ url: URL) throws -> String {
        let path = key(url)
        let before = try fingerprint(url)
        let saved = original[path].flatMap { $0.fingerprint == before ? $0.hash : nil }
        let hash = try saved ?? digest(url)
        let after = try fingerprint(url)
        try require(before == after, "Zieldatei verändert")
        current[path] = Record(fingerprint: before, hash: hash, day: nil, provenance: nil)
        return hash
    }

    func save() {
        guard let storage else { return }
        try? FileManager.default.createDirectory(at: storage.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        if let data = try? JSONEncoder().encode(current) { try? data.write(to: storage, options: .atomic) }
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
