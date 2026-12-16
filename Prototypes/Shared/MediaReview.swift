import Foundation
import Darwin
import CryptoKit

enum ReviewStatus: Int {
    case kept = 1
    case rejected = 2
    case unreviewed = 3

    static func forFile(_ url: URL, flags: MediaReview) -> Self {
        if url.deletingLastPathComponent().lastPathComponent == "aussortiert" { return .rejected }
        return flags.kept ? .kept : .unreviewed
    }
}

/// A decision travels with the working file through rename, move and Finder copy.
/// Rejection remains represented by the existing aussortiert folder.
struct MediaReview: OptionSet {
    let rawValue: UInt8

    static let kept = Self(rawValue: 1)
    static let bookmarked = Self(rawValue: 2)
    private static let attribute = "local.fotosort.review"

    var kept: Bool { contains(.kept) }
    var bookmarked: Bool { contains(.bookmarked) }

    static func read(_ url: URL) -> Self { read(url, backup: nil) }

    static func read(_ url: URL, backup: MediaReviewBackup?) -> Self {
        var byte: UInt8 = 0
        let count = getxattr(url.path, attribute, &byte, 1, 0, XATTR_NOFOLLOW)
        if count == 1 && byte <= 3 { return Self(rawValue: byte) }
        guard count == -1, errno == ENOATTR, let backup, let fd = try? openWorkingFile(url) else { return [] }
        defer { close(fd) }
        return backup.flags(in: fd)
    }

    /// The caller validates that the file is in the working year and holds the media lock.
    static func openWorkingFile(_ url: URL) throws -> Int32 {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw posixError() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else {
            close(fd)
            throw POSIXError(.EINVAL)
        }
        return fd
    }

    static func read(_ fd: Int32, backup: MediaReviewBackup? = nil) throws -> Self {
        try attributeValue(fd) ?? backup?.flags(in: fd) ?? []
    }

    static func attributeValue(_ fd: Int32) throws -> Self? {
        var byte: UInt8 = 0
        let count = fgetxattr(fd, attribute, &byte, 1, 0, 0)
        if count == -1 && errno == ENOATTR { return nil }
        guard count == 1, byte <= 3 else {
            if count == -1 { throw posixError() }
            throw POSIXError(.EINVAL)
        }
        return Self(rawValue: byte)
    }

    func write(_ fd: Int32) throws {
        // A stored zero distinguishes a cleared decision from an attribute stripped by copying.
        var byte = rawValue
        guard fsetxattr(fd, Self.attribute, &byte, 1, 0, 0) == 0 else { throw Self.posixError() }
    }

    private static func posixError() -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
}

/// A path is paired with file size and content samples so a replacement at that
/// path does not ordinarily inherit a decision. Reading is bounded for videos.
struct MediaReviewBackup: Codable, Equatable {
    let value: UInt8
    let size: Int64
    let signature: Data

    init(_ flags: MediaReview, fd: Int32) throws {
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_size >= 0 else { throw POSIXError(.EIO) }
        size = info.st_size
        signature = try Self.signature(fd, size: size)
        value = flags.rawValue
    }

    var isValid: Bool { (1...3).contains(value) && size >= 0 && signature.count == 32 }

    func flags(in fd: Int32) -> MediaReview {
        guard isValid,
              let actual = try? Self(MediaReview(rawValue: value), fd: fd),
              actual == self else { return [] }
        return MediaReview(rawValue: value)
    }

    private static func signature(_ fd: Int32, size: Int64) throws -> Data {
        let span: Int64 = 16_384
        let offsets: [Int64] = size <= 3 * span ? [0] : [0, (size - span) / 2, size - span]
        let bytes = Int(size <= 3 * span ? size : span)
        var sample = Data(count: bytes)
        var hash = SHA256()
        for offset in offsets {
            let count = sample.withUnsafeMutableBytes { pread(fd, $0.baseAddress, bytes, offset) }
            guard count == bytes else { throw POSIXError(.EIO) }
            hash.update(data: sample)
        }
        return Data(hash.finalize())
    }
}

enum ReviewFilter: Int {
    case all, kept, rejected, unreviewed, bookmarked, photoBook

    func contains(_ url: URL, flags: MediaReview) -> Bool {
        switch self {
        case .all: return true
        case .bookmarked: return flags.bookmarked
        case .photoBook: return !url.deletingLastPathComponent().pathComponents.contains("aussortiert")
        case .kept, .rejected, .unreviewed:
            return ReviewStatus.forFile(url, flags: flags).rawValue == rawValue
        }
    }
}
