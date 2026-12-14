import Foundation
import Darwin

/// Dates are local calendar days. ISO storage makes comparisons independent of time zones and locales.
struct CapturePeriod: Codable, Equatable {
    static let markerName = ".fotosort-period.json"
    let name: String
    let start: String
    let end: String

    init?(name: String, start: String, end: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !title.isEmpty, !title.hasPrefix("."), title.utf8.count <= 120, !title.contains("/"), !title.contains(":"),
              title.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }),
              Self.validDate(start), Self.validDate(end), start <= end else { return nil }
        self.name = title; self.start = start; self.end = end
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let title = try container.decode(String.self, forKey: .name)
        let start = try container.decode(String.self, forKey: .start)
        let end = try container.decode(String.self, forKey: .end)
        guard let period = Self(name: title, start: start, end: end) else {
            throw DecodingError.dataCorruptedError(forKey: .start, in: container, debugDescription: "Invalid capture period")
        }
        self = period
    }

    var years: ClosedRange<Int> { Int(start.prefix(4))!...Int(end.prefix(4))! }

    func contains(folder day: String, inYear year: String) -> Bool {
        contains(year + "-" + day)
    }

    static func hasMarker(in folder: URL) -> Bool {
        var entry = stat()
        let marker = folder.appendingPathComponent(markerName)
        return lstat(marker.path, &entry) == 0
    }

    func attach(to folder: URL) throws {
        let canonical = folder.standardizedFileURL
        guard canonical.lastPathComponent == name, canonical.path == folder.resolvingSymlinksInPath().path,
              try canonical.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        if Self.hasMarker(in: folder) {
            guard try Self.read(in: folder) == self else { throw CocoaError(.fileWriteFileExists) }
            return
        }
        let staging = folder.appendingPathComponent(".fotosort-period-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: staging) }
        try JSONEncoder().encode(self).write(to: staging, options: .withoutOverwriting)
        let marker = folder.appendingPathComponent(Self.markerName)
        guard renamex_np(staging.path, marker.path, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func contains(_ day: String) -> Bool { Self.validDate(day) && start <= day && day <= end }

    static func validDate(_ day: String) -> Bool {
        let b = Array(day.utf8)
        guard b.count == 10, b[4] == 45, b[7] == 45,
              b.enumerated().allSatisfy({ $0.offset == 4 || $0.offset == 7 || (48...57).contains($0.element) }),
              let year = Int(day.prefix(4)), (1900...2200).contains(year),
              let month = Int(day.dropFirst(5).prefix(2)), (1...12).contains(month),
              let date = Int(day.suffix(2)), date > 0 else { return false }
        let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        return date <= [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
    }

    static func read(in folder: URL) throws -> CapturePeriod {
        let marker = folder.appendingPathComponent(markerName)
        let values = try marker.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard folder.resolvingSymlinksInPath().path == folder.standardizedFileURL.path,
              values.isRegularFile == true, values.isSymbolicLink != true, (values.fileSize ?? .max) <= 4096 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let period = try JSONDecoder().decode(Self.self, from: Data(contentsOf: marker))
        guard folder.lastPathComponent == period.name else { throw CocoaError(.fileReadCorruptFile) }
        return period
    }
}
