import AVFoundation
import Darwin
import Foundation
import ImageIO

private func recordedCaptureDate(_ file: URL) -> String? {
    func calendarDay(_ value: String?) -> String? {
        guard let value else { return nil }
        let day = String(value.prefix(10)).replacingOccurrences(of: ":", with: "-")
        return CapturePeriod.validDate(day) ? day : nil
    }
    if let image = CGImageSourceCreateWithURL(file as CFURL, nil),
       let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [String: Any],
       let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any],
       let day = calendarDay(exif[kCGImagePropertyExifDateTimeOriginal as String] as? String) {
        return day
    }
    guard ["mov", "mp4", "m4v", "mpg"].contains(file.pathExtension.lowercased()) else { return nil }
    let asset = AVURLAsset(url: file)
    return asset.metadata(forFormat: .quickTimeMetadata)
        .first { $0.identifier == .quickTimeMetadataCreationDate }
        .flatMap { calendarDay($0.stringValue) }
        ?? calendarDay(asset.creationDate?.stringValue)
}

private func dateFromOrigin(_ file: URL) -> String? {
    guard let parts = savedOrigin(file)?.split(separator: "/"), parts.count == 2,
          let day = dateKey(String(parts[1]), year: String(parts[0])) else { return nil }
    return parts[0] + "-" + day
}

private func fileEntryExists(_ url: URL) -> Bool {
    var entry = stat()
    return lstat(url.path, &entry) == 0
}

extension Viewer {
    func isYearTarget(_ folder: URL) -> Bool {
        dayURL?.standardizedFileURL.path == folder.standardizedFileURL.path
    }

    func removeEmptyDayFoldersOnOpen() {
        guard let year = dayURL, safeYear(year) else { return }
        let fd = mediaLock()
        guard fd >= 0 else { return }
        defer { close(fd) }
        guard safeYear(year) else { return }

        let themes = knownThemes
        for folder in workDirectories(year) {
            switch yearFolderKind(folder, in: year, themes: themes) {
            case .day:
                removeEmptyDay(folder, in: year)
            case .period:
                for day in groupedDayFolders(folder, in: year, themes: themes) {
                    removeEmptyDay(day, in: year)
                }
            case .theme, .system:
                break
            }
        }
    }

    func removeEmptiedDay(for file: URL) {
        guard let year = dayURL, let day = captureDayFolder(file, in: year, themes: knownThemes) else { return }
        removeEmptyDay(day, in: year)
    }

    private func removeEmptyDay(_ day: URL, in year: URL) {
        guard !isManualDayFolder(day), isTransferableDay(day, in: year), treeSafeFolder(day), !folderContainsLocks(day),
              let entries = try? FileManager.default.contentsOfDirectory(atPath: day.path),
              entries.allSatisfy({ $0 == ".DS_Store" || $0 == "aussortiert" }) else { return }

        if entries.contains("aussortiert") {
            let rejected = day.appendingPathComponent("aussortiert", isDirectory: true)
            guard treeSafeFolder(rejected), removeEmptyFolderAllowingFinderInfo(rejected) else { return }
        }
        if removeEmptyFolderAllowingFinderInfo(day) {
            treeNeedsReload = true
            logSight("REMOVE EMPTY DAY " + day.path)
        }
    }

    /// Only a directory and its verified, single-link Finder metadata file are eligible.
    private func removeEmptyFolderAllowingFinderInfo(_ folder: URL) -> Bool {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return false }
        if entries.isEmpty { return rmdir(folder.path) == 0 }
        guard entries == [".DS_Store"] else { return false }

        let directory = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else { return false }
        defer { close(directory) }

        let metadata = openat(directory, ".DS_Store", O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard metadata >= 0 else { return false }
        defer { close(metadata) }

        var info = stat()
        guard fstat(metadata, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_nlink == 1 else { return false }
        var signature = [UInt8](repeating: 0, count: 8)
        let readCount = signature.withUnsafeMutableBytes { read(metadata, $0.baseAddress, $0.count) }
        guard readCount == signature.count,
              signature == [0, 0, 0, 1, 0x42, 0x75, 0x64, 0x31] else { return false }

        var current = stat()
        guard fstatat(directory, ".DS_Store", &current, AT_SYMLINK_NOFOLLOW) == 0,
              current.st_dev == info.st_dev, current.st_ino == info.st_ino,
              (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) == [".DS_Store"],
              unlinkat(directory, ".DS_Store", 0) == 0 else { return false }
        return rmdir(folder.path) == 0
    }

    /// Used when a theme move is undone after its original day was removed.
    func prepareThemeReturn(_ parent: URL, in year: URL, created: inout [URL]) throws {
        if isWorkingDirectory(parent) { return }
        let day = parent.lastPathComponent == "aussortiert" ? parent.deletingLastPathComponent() : parent
        let system = isSystemYearFolder(day.lastPathComponent) && parent.path == day.path
            && isYearTarget(day.deletingLastPathComponent())
        guard system || isTransferableDay(day, in: year) else { throw FolderMoveError.unsafe }
        try ensurePlacementFolder(day, created: &created)
        if parent.path != day.path { try ensurePlacementFolder(parent, created: &created) }
    }

    private func ensurePlacementFolder(_ folder: URL, created: inout [URL]) throws {
        guard !folderLocks.skips(folder.appendingPathComponent("probe")) else { throw FolderMoveError.unsafe }
        if isWorkingDirectory(folder) { return }
        let parent = folder.deletingLastPathComponent()
        guard !fileEntryExists(folder), let year = dayURL,
              isYearTarget(parent) ? safeYear(year) : treeSafeFolder(parent) else { throw FolderMoveError.unsafe }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        created.append(folder)
    }

    @discardableResult
    func placeFilesInYear(_ files: [URL], move: Bool) -> Bool {
        guard !conversionInProgress, let year = dayURL, safeYear(year) else { return false }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return false }
        defer { close(fd) }

        let direct = directDayLocations(in: year, themes: knownThemes)
        let grouped = groupedDayLocations(in: year, themes: knownThemes)
        let yearName = year.lastPathComponent
        func destination(for file: URL) throws -> URL {
            let pathDay = captureDayFolder(file, in: year, themes: knownThemes)
                .flatMap { dateKey($0.lastPathComponent, year: yearName) }
                .map { yearName + "-" + $0 }
            guard let date = recordedCaptureDate(file) ?? pathDay ?? dateFromOrigin(file) else {
                if viewingPeriod != nil {
                    throw FolderMoveError.invalid(fsText("Aufnahmedatum im Zeitraumprojekt unbekannt.",
                                                         "Unknown capture date in date-range project."))
                }
                return year.appendingPathComponent("Datum_unbekannt", isDirectory: true)
            }
            if let period = viewingPeriod,
               !period.contains(date) || !date.hasPrefix(yearName + "-") {
                throw FolderMoveError.invalid(fsText("Aufnahmetag passt nicht zur Jahreszeile oder zum Projektzeitraum.",
                                                     "Capture date does not match the year row or project date range."))
            }
            guard date.hasPrefix(yearName + "-") else {
                return year.appendingPathComponent("Andere-Jahre", isDirectory: true)
            }
            let key = String(date.suffix(5))
            let directDays = direct[key] ?? []
            let groupedDays = grouped[key] ?? []
            let bare = year.appendingPathComponent(key, isDirectory: true)
            let day: URL
            if let exact = directDays.first(where: { $0.lastPathComponent == key }) {
                day = exact
            } else if directDays.count == 1 {
                day = directDays[0]
            } else if directDays.count > 1 {
                throw FolderMoveError.invalid(fsText("Mehrere Tagesordner für ", "Multiple day folders for ") + key)
            } else {
                day = groupedDays.count == 1 ? groupedDays[0] : bare
            }
            return isRejectedWorkFile(file) ? day.appendingPathComponent("aussortiert", isDirectory: true) : day
        }

        let fm = FileManager.default
        var created: [URL] = []
        var staged: [URL] = []
        var placed: [(source: URL, target: URL)] = []
        var finished = false
        defer {
            for temporary in staged { try? fm.removeItem(at: temporary) }
            if !finished { for folder in created.reversed() { _ = rmdir(folder.path) } }
        }
        do {
            guard safeYear(year), Set(files.map(\.path)).count == files.count,
                  files.allSatisfy({ paths.contains($0) && checkedMedia($0) && !folderLocks.skips($0) }) else {
                throw FolderMoveError.unsafe
            }
            let transfers = try files.compactMap { file -> (source: URL, target: URL)? in
                let folder = try destination(for: file)
                let target = folder.appendingPathComponent(file.lastPathComponent)
                return move && file.path == target.path ? nil : (file, target)
            }
            guard Set(transfers.map { workNameKey($0.target.path) }).count == transfers.count,
                  transfers.allSatisfy({ !fileEntryExists($0.target) }) else {
                throw FolderMoveError.invalid(fsText("Zielkonflikt. Nichts übertragen.", "Destination conflict. Nothing transferred."))
            }
            for transfer in transfers {
                let folder = transfer.target.deletingLastPathComponent()
                if folder.lastPathComponent == "aussortiert" {
                    try ensurePlacementFolder(folder.deletingLastPathComponent(), created: &created)
                }
                try ensurePlacementFolder(folder, created: &created)
                guard treeSafeFolder(folder) else { throw FolderMoveError.unsafe }
                if !move {
                    let temporary = folder.appendingPathComponent(".fotosort-copy-" + UUID().uuidString)
                    staged.append(temporary)
                    try fm.copyItem(at: transfer.source, to: temporary)
                }
            }
            if move { stopVideo() }
            for (index, transfer) in transfers.enumerated() {
                let prepared = move ? transfer.source : staged[index]
                guard treeSafeFolder(transfer.target.deletingLastPathComponent()),
                      renamex_np(prepared.path, transfer.target.path, UInt32(RENAME_EXCL)) == 0 else {
                    throw FolderMoveError.changed
                }
                placed.append(transfer)
            }
            finished = true
            applyYearFilePlacement(placed, move: move)
            if move { for file in placed.map(\.source) { removeEmptiedDay(for: file) } }
            if let last = placed.last { refreshAfterFolderMove(paths: paths, selected: last.target, reveal: last.target.deletingLastPathComponent()) }
            return true
        } catch {
            let remaining = placed.reversed().filter { transfer in
                if move { return renamex_np(transfer.target.path, transfer.source.path, UInt32(RENAME_EXCL)) != 0 }
                return unlink(transfer.target.path) != 0
            }
            if let last = remaining.first {
                applyYearFilePlacement(Array(remaining), move: move)
                refreshAfterFolderMove(paths: paths, selected: last.target, reveal: last.target.deletingLastPathComponent())
                operationError(fsText("Übertragung konnte nicht vollständig zurückgesetzt werden. Prüfe Quelle und Ziel.",
                                      "The transfer could not be fully rolled back. Check the source and destination."))
            } else {
                operationError(error.localizedDescription)
            }
            return false
        }
    }

    private func applyYearFilePlacement(_ entries: [(source: URL, target: URL)], move: Bool) {
        guard !entries.isEmpty else { return }
        if move {
            let replacements = Dictionary(uniqueKeysWithValues: entries.map { ($0.source.path, $0.target) })
            paths = paths.map { replacements[$0.path] ?? $0 }
            undo.removeAll()
            redo.removeAll()
        } else {
            paths.append(contentsOf: entries.map(\.target))
        }
        for entry in entries {
            logSight((move ? "YEAR MOVE " : "YEAR COPY ") + entry.source.path + " -> " + entry.target.path)
        }
        preserveTreeSelection = false
    }
}
