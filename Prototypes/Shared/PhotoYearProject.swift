import Foundation
import Darwin

/// Portable, versioned data owned by a working year. All paths are relative to that year.
struct PhotoYearProject: Codable, Equatable {
    static let markerName = ".fotosort-project.json"
    private static let maximumBytes = 8 * 1024 * 1024

    var version = 1
    var themes: Set<String> = []
    var locked: Set<String> = []
    var previousLocks: Set<String> = []
    var dayGroups: [String: String] = [:]
    var lastMedia: String?
    var reviews: [String: MediaReviewBackup]?
    var manualDays: Set<String>?

    func reviewBackup(for url: URL, in year: URL) -> MediaReviewBackup? {
        Self.relativePath(url, in: year).flatMap { reviews?[$0] }
    }

    private static func componentIsSafe(_ value: String) -> Bool {
        !value.isEmpty && !value.hasPrefix(".") && !value.contains("/") && !value.contains(":") &&
            value.utf8.count <= 255 && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    static func relativePathIsSafe(_ path: String) -> Bool {
        !path.isEmpty && path.utf8.count <= 4096 && path.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { componentIsSafe(String($0)) }
    }

    static func relativePath(_ url: URL, in year: URL) -> String? {
        let prefix = year.path + "/"
        let path = url.path
        // The old entry in a rename or removal may no longer exist. Foundation's
        // file URL standardization can change the spelling of an absent path.
        if path.hasPrefix(prefix) {
            let relative = String(path.dropFirst(prefix.count))
            if relativePathIsSafe(relative) { return relative }
        }
        let standardized = url.standardizedFileURL.path
        let canonicalPrefix = year.standardizedFileURL.path + "/"
        guard standardized.hasPrefix(canonicalPrefix) else { return nil }
        let relative = String(standardized.dropFirst(canonicalPrefix.count))
        return relativePathIsSafe(relative) ? relative : nil
    }

    private func validate() throws {
        guard version == 1, themes.allSatisfy(Self.componentIsSafe),
              locked.allSatisfy(Self.relativePathIsSafe), previousLocks.allSatisfy(Self.relativePathIsSafe),
              dayGroups.allSatisfy({ Self.componentIsSafe($0.key) && Self.componentIsSafe($0.value) }),
              manualDays?.allSatisfy(Self.relativePathIsSafe) != false,
              lastMedia.map(Self.relativePathIsSafe) != false,
              reviews?.allSatisfy({ Self.relativePathIsSafe($0.key) && $0.value.isValid }) != false else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    static func read(in year: URL) throws -> Self? {
        let root = try openYear(year)
        defer { close(root) }
        return try read(root: root)
    }

    private static func openYear(_ year: URL) throws -> Int32 {
        let canonical = year.standardizedFileURL
        guard canonical.resolvingSymlinksInPath().path == canonical.path else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let fd = open(canonical.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        return fd
    }

    private static func read(root: Int32) throws -> Self? {
        let fd = openat(root, markerName, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        if fd < 0 && errno == ENOENT { return nil }
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var entry = stat()
        guard fstat(fd, &entry) == 0, entry.st_mode & S_IFMT == S_IFREG, entry.st_nlink == 1,
              entry.st_size <= maximumBytes,
              let data = try handle.read(upToCount: maximumBytes + 1), data.count <= maximumBytes else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate()
        return result
    }

    static func update(in year: URL, initial: Self? = nil, _ change: (inout Self) -> Void) throws -> Self {
        let root = try openYear(year)
        defer { close(root) }
        let fd = openat(root, ".fotosort-project.lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_NONBLOCK, 0o600)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(fd) }
        var entry = stat()
        guard fstat(fd, &entry) == 0, entry.st_mode & S_IFMT == S_IFREG, entry.st_nlink == 1,
              flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileLocking) }
        let previous = try read(root: root)
        guard var value = previous ?? initial else { throw CocoaError(.fileNoSuchFile) }
        change(&value)
        try value.validate()
        if previous != value {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(value)
            guard data.count <= maximumBytes else { throw CocoaError(.fileWriteOutOfSpace) }
            let temporary = ".fotosort-project-" + UUID().uuidString
            let output = openat(root, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
            guard output >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            let handle = FileHandle(fileDescriptor: output, closeOnDealloc: true)
            defer {
                try? handle.close()
                _ = unlinkat(root, temporary, 0)
            }
            try handle.write(contentsOf: data)
            if fcntl(output, F_FULLFSYNC) < 0 {
                let code = errno
                guard code == EINVAL || code == ENOTSUP || code == ENOTTY else {
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
                }
                guard fsync(output) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            }
            guard renameat(root, temporary, root, markerName) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        }
        return value
    }
}
