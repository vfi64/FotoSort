import AppKit
import Darwin
import ImageIO

struct FolderMoveEdit {
    let batch: FolderMoveBatch
    let before: [URL]
    let after: [URL]
    let selectedBefore: URL?
    let selectedAfter: URL?
}

extension Viewer {
    func isCustomYearFolder(_ folder: URL, in year: URL) -> Bool {
        comparisonPath(folder.deletingLastPathComponent()) == comparisonPath(year) &&
            folder.lastPathComponent.lowercased() != "aussortiert" &&
            yearFolderKind(folder, in: year, themes: knownThemes) == .period
    }

    func isTransferableDay(_ folder: URL, in year: URL) -> Bool {
        guard let day = captureDayFolder(folder, in: year, themes: knownThemes), comparisonPath(day) == comparisonPath(folder),
              validDayName(folder.lastPathComponent) else { return false }
        let parent = folder.deletingLastPathComponent()
        return comparisonPath(parent) == comparisonPath(year) || isCustomYearFolder(parent, in: year)
    }

    func folderDragURL(_ node: TreeNode) -> URL? {
        guard node.index == nil, let year = dayURL, let folder = node.folder,
              isTransferableDay(folder, in: year),
              folder.lastPathComponent.lowercased() != "aussortiert", treeSafeFolder(folder),
              !folderContainsLocks(folder) else { return nil }
        return folder
    }

    func canDropFolder(_ source: URL, into parent: URL) -> Bool {
        guard let year = dayURL, mayMoveBetweenWorkingAreas(source, parent, year: year),
              source.lastPathComponent.lowercased() != "aussortiert",
              parent.lastPathComponent.lowercased() != "aussortiert", source.path != parent.path,
              source.deletingLastPathComponent().path != parent.path, !parent.path.hasPrefix(source.path + "/"),
              treeSafeFolder(source), !folderContainsLocks(source),
              !folderContainsLocks(parent.appendingPathComponent(source.lastPathComponent)) else { return false }
        if isTransferableDay(source, in: year) {
            let yearRoot = comparisonPath(parent) == comparisonPath(year)
            guard yearRoot ? safeYear(year) : isCustomYearFolder(parent, in: year) && treeSafeFolder(parent) else { return false }
            return true
        }
        return false
    }

    func folderContainsLocks(_ folder: URL) -> Bool {
        guard let year = dayURL else { return true }
        let prefix = folder.pathComponents.dropFirst(year.pathComponents.count).joined(separator: "/")
        let knownLocks = folderLocks.locked.union(folderLocks.previous)
        return knownLocks.contains { $0 == prefix || $0.hasPrefix(prefix + "/") || prefix.hasPrefix($0 + "/") }
    }

    func isManualDayFolder(_ url: URL) -> Bool {
        if getxattr(url.path, "local.fotosort.manual-day", nil, 0, 0, XATTR_NOFOLLOW) == 1 { return true }
        guard let year = dayURL, let path = PhotoYearProject.relativePath(url, in: year) else { return false }
        return yearProject?.manualDays?.contains(path) == true
    }

    private func protectManualDayFolder(_ url: URL, in year: URL) throws {
        guard let path = PhotoYearProject.relativePath(url, in: year) else { throw FolderMoveError.unsafe }
        var mark: UInt8 = 1
        guard setxattr(url.path, "local.fotosort.manual-day", &mark, 1, 0, XATTR_NOFOLLOW) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        try updateYearProject { $0.manualDays = ($0.manualDays ?? []).union([path]) }
    }

    @objc func createDayFolder(_ item: NSMenuItem) {
        if let parent = item.representedObject as? URL { runWorkingCommand(.createDay, target: .destination(parent)) }
    }

    func promptNewDay(in parent: URL) {
        guard let year = dayURL else { return }
        let alert = NSAlert()
        alert.messageText = fsText("Neues Tagesverzeichnis", "New Day Folder")
        alert.informativeText = fsText("MM-TT oder MM-TT-Beschreibung. Für einen bereits vorhandenen Tag ist eine Beschreibung erforderlich.",
                                      "MM-DD or MM-DD-description. An existing date requires a description.")
        alert.addButton(withTitle: fsText("Anlegen", "Create"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        let field = NSTextField(string: "")
        field.frame.size = NSSize(width: 350, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        guard let name = try? workingName(field.stringValue), let date = dateKey(name, year: year.lastPathComponent),
              validDayName(name), name == date || validThemeName(String(name.dropFirst(6))) else {
            operationError(WorkingNameError.invalid.localizedDescription)
            return
        }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return }
        defer { close(fd) }
        guard safeYear(year), comparisonPath(parent) == comparisonPath(year) || treeSafeFolder(parent),
              !folderContainsLocks(parent.appendingPathComponent(name)) else { return }
        let existing = workDirectories(parent)
        let dateExists = directDayLocations(in: year, themes: knownThemes)[date] != nil
            || groupedDayLocations(in: year, themes: knownThemes)[date] != nil
        guard !existing.contains(where: { workNameKey($0.lastPathComponent) == workNameKey(name) }),
              name != date || !dateExists else {
            operationError(WorkingNameError.occupied.localizedDescription)
            return
        }
        let folder = parent.appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            do { try protectManualDayFolder(folder, in: year) }
            catch { _ = rmdir(folder.path); throw error }
        }
        catch { operationError(error.localizedDescription); return }
        treeNeedsReload = true
        syncTree()
        revealFolder(folder, select: true)
    }

    @objc func createYearFolder(_ item: NSMenuItem) {
        if let parent = item.representedObject as? URL, !isYearTarget(parent) { return }
        runWorkingCommand(.createPeriod, target: .period(item.representedObject as? [URL] ?? []))
    }

    func promptNewPeriod(with days: [URL]) {
        guard let year = dayURL else { return }
        let dates = days.compactMap { dateKey($0.lastPathComponent, year: year.lastPathComponent) }.sorted()
        let alert = NSAlert()
        alert.messageText = fsText("Neues Zeitraumverzeichnis", "New Date-Range Folder")
        alert.informativeText = fsText("Nur die Beschreibung eingeben, etwa Sommerferien. FotoSort ermittelt das Datum aus den enthaltenen Tagen.",
                                     "Enter a description, such as Summer trip. FotoSort derives the dates from the days in the folder.")
        if let first = dates.first, let last = dates.last {
            alert.informativeText += "\n" + (first == last ? first : first + fsText("-bis-", "-until-") + last)
        }
        alert.addButton(withTitle: fsText("Anlegen", "Create"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        let field = NSTextField(string: "")
        field.frame.size = NSSize(width: 350, height: 24)
        field.placeholderString = fsText("Beschreibung", "Description")
        field.setAccessibilityLabel(fsText("Beschreibung", "Description"))
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(fsText("Arbeitsbereich beschäftigt", "Workspace busy")); return }
        guard safeYear(year) else { close(fd); operationError(FolderMoveError.changed.localizedDescription); return }
        let target: URL
        do {
            target = try makeYearFolder(field.stringValue, in: year, themes: knownThemes)
        } catch { close(fd); operationError(error.localizedDescription); return }
        close(fd)
        if !days.isEmpty {
            if !acceptFolderMove(days, into: target) { _ = rmdir(target.path) }
            return
        }
        treeNeedsReload = true
        syncTree()
        revealFolder(target, select: true)
    }

    func treeNode(for folder: URL, below root: TreeNode) -> TreeNode? {
        if let candidate = root.folder, comparisonPath(candidate) == comparisonPath(folder) { return root }
        for child in root.children where child.index == nil {
            if let found = treeNode(for: folder, below: child) { return found }
        }
        return nil
    }

    func acceptsFolderSelection(_ sources: [URL], into parent: URL) -> Bool {
        guard let year = dayURL, !sources.isEmpty,
              Set(sources.map(comparisonPath)).count == sources.count,
              sources.allSatisfy({ canDropFolder($0, into: parent) }) else { return false }
        return Set(sources.map { workNameKey($0.lastPathComponent) }).count == sources.count
    }

    func acceptFolderMove(_ sources: [URL], into parent: URL, copies: Bool = false) -> Bool {
        runWorkingCommand(.transferFolders(parent, copies: copies), target: .folders(sources))
    }

    func canDuplicateDay(_ folder: URL, in year: URL) -> Bool {
        safeYear(year) && isTransferableDay(folder, in: year)
            && treeSafeFolder(folder) && !folderContainsLocks(folder)
    }

    func executeFolderMove(_ sources: [URL], into parent: URL, copies: Bool, duplicating: Bool = false) -> Bool {
        guard let year = dayURL else { return false }
        func canTransfer() -> Bool {
            if duplicating {
                return copies && sources.count == 1 && canDuplicateDay(sources[0], in: year)
                    && comparisonPath(sources[0].deletingLastPathComponent()) == comparisonPath(parent)
            }
            return acceptsFolderSelection(sources, into: parent)
        }
        guard canTransfer() else { return false }
        var all: FolderConflictDecision?
        do {
            var moves = [FolderMove]()
            for source in sources {
                let destinationDay = isTransferableDay(source, in: year) ? source : parent
                let duplicateName = try duplicating ? availableDayCopyName(source, in: parent) : nil
                guard let plan = try FolderMove.prepare(source, into: parent, year: year, copies: copies,
                                                        duplicateName: duplicateName, checkFile: { url in
                    if !duplicating { try self.validateFolderMoveDate(url, destination: destinationDay, year: year) }
            }, resolve: { incoming, existing in
                if let all { return all }
                let prompt = NSAlert()
                prompt.messageText = fsText("„\(existing.lastPathComponent)“ ist bereits vorhanden. Beide behalten?",
                                            "“\(existing.lastPathComponent)” already exists. Keep both?")
                prompt.informativeText = relativeWorkingName(incoming) + " → " + relativeWorkingName(existing)
                prompt.addButton(withTitle: fsText("Beide behalten", "Keep both"))
                prompt.addButton(withTitle: fsText("Abbrechen", "Cancel"))
                let replace = prompt.addButton(withTitle: fsText("Überschreiben", "Replace"))
                replace.hasDestructiveAction = true
                let checkbox = NSButton(checkboxWithTitle: fsText("Für alle Namenskonflikte anwenden", "Apply to all file name conflicts"), target: nil, action: nil)
                checkbox.sizeToFit()
                prompt.accessoryView = checkbox
                let result = fsReadableAlert(prompt)
                guard result == .alertFirstButtonReturn || result == .alertThirdButtonReturn else { return nil }
                let decision: FolderConflictDecision = result == .alertFirstButtonReturn ? .keepBoth : .replace
                if checkbox.state == .on { all = decision }
                return decision
                }) else { return false }
                if duplicating {
                    plan.prepareDuplicateFile = { [weak self] from, to in
                        guard let self, workMediaExtensions.contains(from.pathExtension.lowercased()),
                              let backup = self.reviewBackup(for: from), MediaReview.read(to).isEmpty,
                              !MediaReview.read(from, backup: backup).isEmpty else { return }
                        let fd = try MediaReview.openWorkingFile(to)
                        defer { close(fd) }
                        try MediaReview.read(from, backup: backup).write(fd)
                    }
                }
                moves.append(plan)
            }
            let batch = try FolderMoveBatch(moves)
            let fd = mediaLock()
            guard fd >= 0 else { throw FolderMoveError.changed }
            defer { close(fd) }
            guard canTransfer(),
                  moves.allSatisfy({ !folderContainsLocks($0.destination) }) else { throw FolderMoveError.changed }
            let before = paths
            let selectedBefore = paths.indices.contains(index) ? paths[index] : nil
            let oldPaths = Set(before.map(\.path))
            let replacedPaths = Set(moves.flatMap { $0.overwritten.map(\.path) })
            let replacements = moves.flatMap { $0.replacements.map { ($0.key, $0.value) } }
            let movedByPath = Dictionary(uniqueKeysWithValues: replacements.map { ($0.0.path, $0.1) })
            var after = before.filter { !replacedPaths.contains($0.path) }
            if !copies { after = after.map { movedByPath[$0.path] ?? $0 } }
            after += replacements.filter {
                (copies || !oldPaths.contains($0.0.path)) && workMediaExtensions.contains($0.1.pathExtension.lowercased())
            }.map { $0.1 }
            stopVideo()
            try batch.execute(reverse: false)
            let selectedAfter = copies ? selectedBefore : selectedBefore.map { movedByPath[$0.path] ?? $0 }
            undo.append(.folder(FolderMoveEdit(batch: batch, before: before, after: after, selectedBefore: selectedBefore, selectedAfter: selectedAfter)))
            redo.removeAll()
            refreshAfterFolderMove(paths: after, selected: selectedAfter, reveal: moves[0].destination)
            selectFolders(moves.map(\.destination), keepingPosition: true)
            return true
        } catch { operationError(error.localizedDescription); return false }
    }

    private func availableDayCopyName(_ source: URL, in parent: URL) throws -> String {
        let occupancy = Set(try FileManager.default.contentsOfDirectory(atPath: parent.path).map(workNameKey))
        let stem = source.lastPathComponent + fsText("-Kopie", "-Copy")
        var count = 1
        while true {
            let candidate = try workingName(count == 1 ? stem : "\(stem)-\(count)")
            if !occupancy.contains(workNameKey(candidate)),
               !folderContainsLocks(parent.appendingPathComponent(candidate)) { return candidate }
            count += 1
        }
    }

    private func validateFolderMoveDate(_ url: URL, destination: URL, year: URL) throws {
        guard workMediaExtensions.contains(url.pathExtension.lowercased()),
              let day = captureDayFolder(destination, in: year, themes: knownThemes), let expected = captureDay(day.lastPathComponent) else { return }
        let image = CGImageSourceCreateWithURL(url as CFURL, nil)
        let properties = image.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] }
        let exif = properties?[kCGImagePropertyExifDictionary as String] as? [String: Any]
        let recorded = (exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String).map { String($0.prefix(10)).replacingOccurrences(of: ":", with: "-") }
        let prefix = year.lastPathComponent + "/"
        let origin = savedOrigin(url).flatMap { $0.hasPrefix(prefix) ? captureDay(String($0.dropFirst(prefix.count))) : nil }
        let sourceDay = captureDayFolder(url, in: year, themes: knownThemes).flatMap { captureDay($0.lastPathComponent) }
        guard (recorded ?? origin ?? sourceDay) == expected else {
            throw FolderMoveError.invalid(fsText("Aufnahmetag passt nicht sicher zum Ziel: ", "Capture day cannot be matched to the destination: ") + url.lastPathComponent + " → " + expected)
        }
    }

    func refreshAfterFolderMove(paths updated: [URL], selected: URL?, reveal: URL) {
        discardFileMetadata()
        paths = updated
        syncReviewBackups(adding: Set(updated))
        generation += 1
        cache.removeAll()
        pending.removeAll()
        treeNeedsReload = true
        index = selected.flatMap { wanted in paths.firstIndex { $0.path == wanted.path } } ?? visible.first ?? -1
        if !valid { index = visible.first ?? -1 }
        show()
        revealFolder(reveal)
    }

    func revealFolder(_ folder: URL, select: Bool = false, expand: Bool = false, scroll: Bool = true) {
        let target = comparisonPath(folder)
        func branch(to target: String, from node: TreeNode) -> [TreeNode]? {
            if let folder = node.folder, comparisonPath(folder) == target { return [node] }
            for child in node.children where child.index == nil {
                if let path = branch(to: target, from: child) { return [node] + path }
            }
            return nil
        }
        guard let root = treeRoots.first, let path = branch(to: target, from: root),
              let node = path.last else { return }
        for parent in path.dropLast() { tree.expandItem(parent) }
        if expand { tree.expandItem(node) }
        let row = tree.row(forItem: node)
        if row >= 0 {
            if select { tree.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
            if scroll { tree.scrollRowToVisible(row) }
        }
    }

    func rebindFolderHistory(_ old: FolderEntry, to new: FolderEntry) {
        for edit in undo + redo {
            if case .folder(let moving) = edit {
                for move in moving.batch.moves { move.rebindReplacement(old, to: new) }
            }
        }
    }

    func folderHistory(_ edit: FolderMoveEdit, reverse: Bool) -> Bool {
        guard paths.map(\.path) == (reverse ? edit.after : edit.before).map(\.path) else {
            operationError(FolderMoveError.changed.localizedDescription); return false
        }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return false }
        defer { close(fd) }
        do {
            stopVideo()
            try edit.batch.execute(reverse: reverse)
            let folders = edit.batch.moves.map { reverse ? $0.source : $0.destination }
            refreshAfterFolderMove(paths: reverse ? edit.before : edit.after,
                                   selected: reverse ? edit.selectedBefore : edit.selectedAfter,
                                   reveal: folders[0])
            selectFolders(folders, keepingPosition: true)
            return true
        } catch { operationError(error.localizedDescription); return false }
    }
}
