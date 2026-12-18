import AppKit
import Darwin

struct WorkingTrashEdit {
    let source: URL
    let trash: URL
    let identity: String
    let flags: MediaReview
    let position: Int
    let originalParents: [FolderEntry]
}

extension Viewer {
    var canUseTrashCommands: Bool {
        guard !conversionInProgress else { return false }
        let responder = (NSApp.keyWindow ?? window).firstResponder
        if let text = responder as? NSTextView, text.isEditable { return false }
        if let field = responder as? NSTextField, field.isEditable { return false }
        return true
    }

    func trashSelection(permanently: Bool, treeFocused: Bool) -> [URL]? {
        if !treeFocused { return valid ? [paths[index]] : nil }
        let rows = treeSelectedNodes()
        let files = selectedWorkingFiles()
        let fileCount = rows.filter { $0.index != nil }.count
        guard !files.isEmpty, files.count == fileCount,
              !permanently || fileCount == rows.count else { return nil }
        return files
    }

    func trashReviewSelection(permanently: Bool = false) {
        guard canUseTrashCommands,
              let files = trashSelection(permanently: permanently, treeFocused: reviewUsesTreeSelection()) else { return }
        removeWorkingFiles(files, permanently: permanently)
    }

    func addTrashMenuItems(to menu: NSMenu, files: [URL]? = nil, allowPermanent: Bool = true) {
        let backspace = "\u{8}"
        let trash = menu.addItem(withTitle: fsText("In den Papierkorb legen", "Move to Trash"),
                                 action: #selector(trashMenuAction(_:)), keyEquivalent: backspace)
        trash.target = self
        trash.representedObject = files
        guard allowPermanent else { return }
        let remove = menu.addItem(withTitle: fsText("Sofort löschen …", "Delete Immediately …"),
                                  action: #selector(trashMenuAction(_:)), keyEquivalent: backspace)
        remove.target = self
        remove.tag = 1
        remove.keyEquivalentModifierMask = [.command, .option]
        remove.isAlternate = true
        remove.representedObject = files
    }

    @objc func trashMenuAction(_ item: NSMenuItem) {
        if let files = item.representedObject as? [URL] { removeWorkingFiles(files, permanently: item.tag == 1) }
        else { trashReviewSelection(permanently: item.tag == 1) }
    }

    func removeWorkingFiles(_ files: [URL], permanently: Bool = false) {
        guard canUseTrashCommands, !files.isEmpty, Set(files).count == files.count else { return }
        let identities = files.compactMap { file -> EditFileIdentity? in
            guard paths.contains(file), checkedMedia(file), !folderLocks.skips(file) else { return nil }
            return try? EditFileIdentity(file)
        }
        guard identities.count == files.count else {
            reportViewerStatus(fsText("Mindestens eine Datei ist verriegelt oder nicht sicher erreichbar.",
                                      "At least one file is locked or cannot be accessed safely."))
            return
        }
        if permanently && !confirmPermanentRemoval(files) { return }
        let fd = mediaLock()
        guard fd >= 0 else {
            reportViewerStatus(fsText("Ziel gesperrt.", "Destination locked."))
            return
        }
        defer { close(fd) }
        guard zip(files, identities).allSatisfy({ checkedMedia($0) && !folderLocks.skips($0) && $1.matches($0) }) else {
            reportViewerStatus(FolderMoveError.changed.localizedDescription)
            return
        }
        var removed = Set<URL>()
        var records = [WorkingTrashEdit]()
        var failures = 0
        stopVideo()
        for (file, expected) in zip(files, identities) {
            do {
                guard expected.matches(file), let position = paths.firstIndex(of: file) else {
                    throw FolderMoveError.changed
                }
                if permanently {
                    guard unlink(file.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                    removed.insert(file)
                } else {
                    let oldIdentity = HistoryFile.identity(of: file)
                    let flags = MediaReview.read(file, backup: reviewBackup(for: file))
                    let parents = trashFolderEntries(for: file)
                    var resultingURL: NSURL?
                    try FileManager.default.trashItem(at: file, resultingItemURL: &resultingURL)
                    removed.insert(file)
                    if let result = resultingURL as URL?,
                       let identity = HistoryFile.identity(of: result.resolvingSymlinksInPath()) {
                        if let oldIdentity, oldIdentity != identity { rebindHistoryIdentity(oldIdentity, to: identity) }
                        records.append(WorkingTrashEdit(source: file, trash: result.resolvingSymlinksInPath(), identity: identity, flags: flags,
                                                        position: position, originalParents: parents))
                    }
                }
                logSight("TRASH " + file.path)
            } catch {
                failures += 1
                logSight("TRASH ERROR " + error.localizedDescription)
            }
        }
        if !removed.isEmpty {
            finishRemoving(removed)
            redo.removeAll()
            if let edit = trashHistoryEntry(records) { undo.append(edit); refreshButtons() }
        }
        let count = removed.count
        if failures > 0 || (!permanently && count != records.count) {
            reportViewerStatus(fsText("\(count) Dateien entfernt. Nicht alle Dateien konnten verschoben oder für ⌘Z erfasst werden.",
                                      "\(count) files removed. Some files could not be moved or recorded for Undo."))
        } else if permanently {
            reportViewerStatus(fsText("\(count) Dateien endgültig gelöscht.", "\(count) files deleted permanently."))
        } else {
            reportViewerStatus(count == 1 ? fsText("1 Datei im Papierkorb – ⌘Z legt zurück", "1 file in Trash – ⌘Z restores it")
                : fsText("\(count) Dateien im Papierkorb – ⌘Z legt zurück", "\(count) files in Trash – ⌘Z restores them"))
        }
    }

    private func trashFolderEntries(for file: URL) -> [FolderEntry] {
        let parent = file.deletingLastPathComponent()
        let day = mediaDay(file)
        return (day.path == parent.path ? [parent] : [parent, day]).compactMap { try? FolderEntry($0) }
    }

    private func confirmPermanentRemoval(_ files: [URL]) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = files.count == 1
            ? fsText("„\(files[0].lastPathComponent)“ endgültig löschen?", "Delete “\(files[0].lastPathComponent)” permanently?")
            : fsText("\(files.count) Dateien endgültig löschen?", "Delete \(files.count) files permanently?")
        alert.informativeText = fsText("Dies kann nicht rückgängig gemacht werden. Ein erneuter Import holt gelöschte Inhalte nicht zurück.",
                                       "This cannot be undone. Importing again will not bring back deleted content.")
        let cancel = alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        cancel.keyEquivalent = "\r"
        let remove = alert.addButton(withTitle: fsText("Endgültig löschen", "Delete Permanently"))
        remove.hasDestructiveAction = true
        remove.keyEquivalent = ""
        alert.window.initialFirstResponder = cancel
        return fsReadableAlert(alert) == .alertSecondButtonReturn
    }

    private func finishRemoving(_ files: Set<URL>) {
        let order = visible
        let selected = Set(paths.indices.filter { files.contains(paths[$0]) })
        let cursor = reviewSuccessor(in: order, selected: selected, rejecting: false,
                                     isRejected: { _ in false }, folder: { mediaDay(paths[$0]) })
        let current = valid ? paths[index] : nil
        let next: URL? = if case .file(let position) = cursor { paths[position] } else { nil }
        paths.removeAll(where: files.contains)
        for file in files { removeEmptiedDay(for: file) }
        syncReviewBackups(adding: [], removing: files)
        refreshAfterTrash(preferred: next ?? current)
        if case .folder = cursor { applyTrashFolderCursor(cursor) }
        show()
    }

    private func refreshAfterTrash(preferred: URL?) {
        discardFileMetadata()
        generation += 1
        cache.removeAll()
        pending.removeAll()
        preserveTreeSelection = false
        index = preferred.flatMap { paths.firstIndex(of: $0) } ?? visible.first ?? -1
    }

    private func trashHistoryEntry(_ edits: [WorkingTrashEdit]) -> Edit? {
        guard let first = edits.first else { return nil }
        return edits.count == 1 ? .trash(first) : .batch(edits.map(Edit.trash))
    }

    func replayTrash(_ records: [WorkingTrashEdit], restoring: Bool) {
        guard !conversionInProgress, let year = dayURL, safeYear(year) else { return }
        let fd = mediaLock()
        guard fd >= 0 else {
            reportViewerStatus(fsText("Ziel gesperrt.", "Destination locked."))
            return
        }
        defer { close(fd) }
        var applied = [WorkingTrashEdit]()
        let fm = FileManager.default
        stopVideo()
        let order = restoring ? Array(records.reversed()) : records
        for record in order {
            let from = restoring ? record.trash : record.source
            guard HistoryFile.identity(of: from) == record.identity else { continue }
            do {
                if restoring {
                    try restoreTrashedFile(record, in: year)
                    applied.append(record)
                } else {
                    guard checkedMedia(from), !folderLocks.skips(from), let position = paths.firstIndex(of: from) else { continue }
                    let parents = trashFolderEntries(for: from)
                    var result: NSURL?
                    try fm.trashItem(at: from, resultingItemURL: &result)
                    if let url = (result as URL?)?.resolvingSymlinksInPath(),
                       let identity = HistoryFile.identity(of: url) {
                        if identity != record.identity { rebindHistoryIdentity(record.identity, to: identity) }
                        applied.append(WorkingTrashEdit(source: from, trash: url, identity: identity, flags: record.flags,
                                                       position: position, originalParents: parents))
                    } else {
                        finishRemoving([from])
                    }
                }
            } catch { logSight("TRASH ERROR " + error.localizedDescription) }
        }
        if restoring {
            undo.removeLast()
            if let entry = trashHistoryEntry(Array(applied.reversed())) { redo.append(entry) }
            let restored = applied.reversed().map(\.source)
            if let first = restored.first {
                for entry in applied.sorted(by: { $0.position < $1.position }) {
                    paths.insert(entry.source, at: min(entry.position, paths.count))
                }
                syncReviewBackups(adding: Set(restored))
                refreshAfterTrash(preferred: first)
                show()
            }
        } else {
            redo.removeLast()
            if let entry = trashHistoryEntry(applied) {
                undo.append(entry)
                finishRemoving(Set(applied.map(\.source)))
            }
        }
        refreshButtons()
        if applied.count != records.count {
            reportViewerStatus(fsText("Einträge übersprungen: Datei fehlt, wurde geändert oder der alte Platz ist belegt.",
                                      "Entries skipped: a file is missing, changed, or its previous location is occupied."))
        }
    }

    private func restoreTrashedFile(_ edit: WorkingTrashEdit, in year: URL) throws {
        let to = edit.source
        let parent = to.deletingLastPathComponent()
        var occupied = stat()
        guard workingArea(to, in: year) != nil, !folderLocks.skips(to),
              lstat(to.path, &occupied) != 0, errno == ENOENT, !paths.contains(to) else { throw FolderMoveError.changed }
        var created = [URL]()
        do {
            try prepareThemeReturn(parent, in: year, created: &created)
            guard treeSafeFolder(parent), HistoryFile.identity(of: edit.trash) == edit.identity else {
                throw FolderMoveError.changed
            }
            if !edit.flags.isEmpty && MediaReview.read(edit.trash).isEmpty {
                let fd = try MediaReview.openWorkingFile(edit.trash)
                defer { close(fd) }
                try edit.flags.write(fd)
            }
            guard renamex_np(edit.trash.path, to.path, UInt32(RENAME_EXCL)) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            for folder in created {
                if let original = edit.originalParents.first(where: { $0.url.path == folder.path }),
                   let recreated = try? FolderEntry(folder) {
                    rebindFolderHistory(original, to: recreated)
                }
            }
        } catch {
            for folder in created.reversed() { _ = rmdir(folder.path) }
            throw error
        }
    }
}
