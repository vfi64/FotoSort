import Foundation
import Darwin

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

    static func read(_ url: URL) -> Self {
        var byte: UInt8 = 0
        let count = getxattr(url.path, attribute, &byte, 1, 0, XATTR_NOFOLLOW)
        return count == 1 && byte <= 3 ? Self(rawValue: byte) : []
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

    static func read(_ fd: Int32) throws -> Self {
        var byte: UInt8 = 0
        let count = fgetxattr(fd, attribute, &byte, 1, 0, 0)
        if count == -1 && errno == ENOATTR { return [] }
        guard count == 1, byte <= 3 else {
            if count == -1 { throw posixError() }
            throw POSIXError(.EINVAL)
        }
        return Self(rawValue: byte)
    }

    func write(_ fd: Int32) throws {
        if isEmpty {
            guard fremovexattr(fd, Self.attribute, 0) == 0 || errno == ENOATTR else { throw Self.posixError() }
        } else {
            var byte = rawValue
            guard fsetxattr(fd, Self.attribute, &byte, 1, 0, 0) == 0 else { throw Self.posixError() }
        }
    }

    private static func posixError() -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
}

enum ReviewFilter: Int {
    case all, kept, rejected, unreviewed, bookmarked

    func contains(_ url: URL, flags: MediaReview) -> Bool {
        switch self {
        case .all: return true
        case .bookmarked: return flags.bookmarked
        case .kept, .rejected, .unreviewed:
            return ReviewStatus.forFile(url, flags: flags).rawValue == rawValue
        }
    }
}
