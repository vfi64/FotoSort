import AppKit
import Darwin

struct ThemeFolderRow {
    var key: String
    var name: String
    let original: String?
    var create: Bool
    var remove = false
}

extension Viewer {
    @objc func manageThemes() { openThemeFolders(focusing: nil) }

    @objc func migrateThemeFolders() { offerThemeMigration(onOpening: false) }

    func offerThemeMigration(onOpening: Bool, preferences: UserDefaults = .standard) {
        guard !conversionInProgress, let year = dayURL, safeYear(year), yearProject != nil else { return }
        let key = "themeMigrationOffered:" + comparisonPath(year)
        if onOpening && preferences.bool(forKey: key) { return }
        let folders = existingThemeFolders(in: year, themes: knownThemes)
            .filter { !hasThemeFolderPrefix($0.lastPathComponent) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !folders.isEmpty else {
            if !onOpening { reportViewerStatus(fsText("Alle Sonderordner verwenden SD-.", "All theme folders use SD-.")) }
            return
        }
        let alert = NSAlert()
        alert.messageText = fsText("\(folders.count) Sonderordner auf „SD-…“ umstellen?",
                                   "Rename \(folders.count) theme folders to “SD-…”?")
        alert.informativeText = folders.map(\.lastPathComponent).joined(separator: "\n")
        let later = alert.addButton(withTitle: fsText("Später", "Later"))
        later.keyEquivalent = "\r"
        alert.window.initialFirstResponder = later
        alert.addButton(withTitle: fsText("Umstellen", "Rename")).keyEquivalent = ""
        preferences.set(true, forKey: key)
        guard fsReadableAlert(alert) == .alertSecondButtonReturn else { return }
        var skipped = [String]()
        var renamed = 0
        for folder in folders {
            do {
                let name = try workingName(folder.lastPathComponent, prefix: themeFolderPrefix)
                guard let identity = workFolderIdentity(folder) else { throw FolderMoveError.changed }
                let edit = FolderRenameEdit(old: folder, new: themeFolder(name, in: year), identity: identity)
                try commitFolderRename(edit, reverse: false, migratingTheme: true)
                undo.append(.folderRename(edit))
                renamed += 1
            } catch {
                skipped.append(folder.lastPathComponent + " – " + error.localizedDescription)
            }
        }
        if renamed > 0 { redo.removeAll(); refreshButtons() }
        var message = fsText("\(renamed) Sonderordner umgestellt.", "\(renamed) theme folders renamed.")
        if !skipped.isEmpty { message += "\n\n" + skipped.joined(separator: "\n"); operationError(message) }
        reportViewerStatus(message)
    }


    func openThemeFolders(focusing name: String?) {
        guard !conversionInProgress, let year = dayURL, safeYear(year) else { return }
        let folders = existingThemeFolders(in: year, themes: knownThemes)
        let grouped = Dictionary(grouping: folders) { workNameKey(themeDisplayName($0.lastPathComponent)) }
        var assigned = Set<URL>()
        var rows = themeKeys.sorted { $0.key < $1.key }.map { shortcut in
            let folder = grouped[workNameKey(shortcut.value)]?.first
            if let folder { assigned.insert(folder) }
            return ThemeFolderRow(key: shortcut.key, name: shortcut.value,
                                  original: folder?.lastPathComponent, create: false)
        }
        rows += folders.filter { !assigned.contains($0) }.map {
            ThemeFolderRow(key: "", name: themeDisplayName($0.lastPathComponent),
                           original: $0.lastPathComponent, create: false)
        }

        while true {
            let alert = NSAlert()
            alert.messageText = fsText("Sonderordner verwalten", "Manage theme folders")
            alert.informativeText = fsText(
                "Kürzel mit ⌥ gelten für alle Jahre. Ordneränderungen gelten für \(year.lastPathComponent). Gelöscht werden können nur leere Ordner.",
                "Option shortcuts apply to all years. Folder changes apply to \(year.lastPathComponent). Only empty folders can be deleted.")
            alert.addButton(withTitle: fsText("Übernehmen", "Apply"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            alert.addButton(withTitle: fsText("Zeile hinzufügen", "Add Row"))
            let height = CGFloat(min(rows.count+1, 12)*31+16)
            let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 580, height: height))
            scroll.hasVerticalScroller = true
            let box = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: CGFloat((rows.count+1)*31)))
            scroll.documentView = box
            let fields = rows.enumerated().map { index, row -> (NSTextField, NSTextField, NSButton, NSButton) in
                let y = CGFloat(rows.count-index-1)*31
                let key = NSTextField(string: row.key.uppercased())
                key.frame = NSRect(x: 8, y: y, width: 38, height: 24)
                let field = NSTextField(string: row.name)
                field.frame = NSRect(x: 55, y: y, width: 245, height: 24)
                let create = NSButton(checkboxWithTitle: fsText("Hier anlegen", "Create here"), target: nil, action: nil)
                create.frame = NSRect(x: 310, y: y, width: 120, height: 24)
                create.isEnabled = row.original == nil
                create.state = row.create ? .on : .off
                let remove = NSButton(checkboxWithTitle: fsText("Entfernen", "Remove"), target: nil, action: nil)
                remove.frame = NSRect(x: 439, y: y, width: 115, height: 24)
                remove.state = row.remove ? .on : .off
                for view in [key, field, create, remove] as [NSView] { box.addSubview(view) }
                return (key, field, create, remove)
            }
            for (title, offset, width) in [("⌥", 8, 38), (fsText("Ordnername", "Folder name"), 55, 245),
                                         (year.lastPathComponent, 310, 120), (fsText("Löschen", "Delete"), 439, 115)] {
                let field = NSTextField(labelWithString: title)
                field.frame = NSRect(x: CGFloat(offset), y: CGFloat(rows.count*31), width: CGFloat(width), height: 24)
                box.addSubview(field)
            }
            alert.accessoryView = scroll
            if let index = rows.firstIndex(where: { $0.name == name }) {
                alert.window.initialFirstResponder = fields[index].1
                box.scrollToVisible(fields[index].1.frame)
            }
            let response = fsReadableAlert(alert)
            if response == .alertSecondButtonReturn { return }
            rows = fields.enumerated().map { index, field in
                ThemeFolderRow(key: field.0.stringValue.lowercased(),
                               name: field.1.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                               original: rows[index].original, create: field.2.state == .on, remove: field.3.state == .on)
            }
            if response == .alertThirdButtonReturn {
                rows.append(ThemeFolderRow(key: "", name: "", original: nil, create: true))
                continue
            }
            do {
                try updateThemeFolders(rows.filter { $0.original != nil || (!$0.remove && !$0.name.isEmpty) }, in: year)
                return
            } catch { operationError(error.localizedDescription) }
        }
    }

    func updateThemeFolders(_ proposed: [ThemeFolderRow], in year: URL, preferences: UserDefaults = themePrefs) throws {
        let rows = try proposed.map { value -> ThemeFolderRow in
            var row = value
            if !row.remove { row.name = try workingName(row.name) }
            return row
        }
        var names = Set<String>()
        var shortcuts = [String: String]()
        for row in rows where !row.remove {
            let originalName = row.original.map(themeDisplayName)
            guard validThemeName(row.name), (row.name == originalName || isNamedYearFolder(row.name)),
                  row.key.isEmpty || validThemeKey(row.key) else { throw WorkingNameError.invalid }
            guard names.insert(workNameKey(row.name)).inserted, row.key.isEmpty || shortcuts[row.key] == nil else {
                throw WorkingNameError.occupied
            }
            if !row.key.isEmpty { shortcuts[row.key] = row.name }
        }
        let fd = mediaLock()
        guard fd >= 0 else { throw FolderMoveError.changed }
        defer { close(fd) }
        guard safeYear(year), yearProjectError == nil else { throw FolderMoveError.unsafe }
        var renames: [(URL, URL)] = []
        var removals = [URL]()
        var creates = [URL]()
        func occupied(_ url: URL) -> Bool {
            var info = stat()
            return lstat(url.path, &info) == 0
        }
        var present = Set<String>()
        let existing = existingThemeFolders(in: year, themes: knownThemes)
        let edited = Set(rows.compactMap(\.original).map(workNameKey))
        for row in rows {
            if !row.remove, row.create || row.original.map(themeDisplayName) != row.name, row.original != nil || row.create {
                guard !existing.contains(where: {
                    !edited.contains(workNameKey($0.lastPathComponent))
                        && workNameKey(themeDisplayName($0.lastPathComponent)) == workNameKey(row.name)
                }) else { throw WorkingNameError.occupied }
            }
            if let old = row.original {
                let prefix = hasThemeFolderPrefix(old) ? themeFolderPrefix : ""
                let target = year.appendingPathComponent(prefix + row.name, isDirectory: true)
                let folder = year.appendingPathComponent(old, isDirectory: true)
                if occupied(folder) {
                    guard treeSafeFolder(folder), existing.contains(where: { $0.path == folder.path }) else {
                        throw FolderMoveError.unsafe
                    }
                    if row.remove || row.name != themeDisplayName(old) {
                        guard !folderContainsLocks(folder) else { throw FolderMoveError.changed }
                    }
                    if row.remove {
                        guard try emptyTheme(folder) else {
                            throw FolderMoveError.invalid(fsText("Dieses Sonderverzeichnis ist nicht leer: ",
                                                                 "This theme folder is not empty: ") + old)
                        }
                        removals.append(folder)
                    } else if row.name != themeDisplayName(old) {
                        _ = try workingName(row.name, prefix: prefix)
                        guard workingNameAvailable(from: folder, to: target) else { throw WorkingNameError.occupied }
                        renames.append((folder, target))
                        present.insert(target.lastPathComponent)
                    } else {
                        present.insert(old)
                    }
                } else if !row.remove {
                    throw FolderMoveError.changed
                }
            } else if !row.remove && row.create {
                _ = try workingName(row.name, prefix: themeFolderPrefix)
                let target = themeFolder(row.name, in: year)
                guard !occupied(target) else { throw WorkingNameError.occupied }
                creates.append(target)
                present.insert(target.lastPathComponent)
            }
        }

        stopVideo()
        var completed: [(URL, URL)] = []
        var staged = [URL]()
        var created = [URL]()
        let mapped = paths.map { file in
            let path = comparisonPath(file)
            for (from, to) in renames {
                let prefix = comparisonPath(from) + "/"
                if path.hasPrefix(prefix) { return to.appendingPathComponent(String(path.dropFirst(prefix.count))) }
            }
            return file
        }
        do {
            for pair in renames { try renameWorkingEntry(pair.0, to: pair.1); completed.append(pair) }
            for folder in removals {
                let temporary = year.appendingPathComponent(".fotosort-empty-theme-" + UUID().uuidString)
                try renameWorkingEntry(folder, to: temporary)
                completed.append((folder, temporary))
                guard try emptyTheme(temporary) else { throw FolderMoveError.changed }
                staged.append(temporary)
            }
            for folder in creates {
                guard mkdir(folder.path, 0o755) == 0 else { throw FolderMoveError.changed }
                created.append(folder)
            }
            if yearProject != nil {
                let mentioned = Set(rows.compactMap(\.original).map(workNameKey))
                let project = try updateYearProject { state in
                    rebaseWorkingProjectPaths(&state, using: renames, year: year)
                    state.themes = Set(state.themes.filter { !mentioned.contains(workNameKey($0)) })
                    state.themes.formUnion(present)
                }
                folderLocks.loadPortableNames(project)
            }
        } catch {
            var failed = false
            for folder in created.reversed() where rmdir(folder.path) != 0 { failed = true }
            for (from, to) in completed.reversed() {
                do { try renameWorkingEntry(to, to: from) } catch { failed = true; logSight("ROLLBACK \(to.path)") }
            }
            if failed { throw FolderMoveError.invalid(fsText("Rücknahme unvollständig. Prüfe das Sichtungsprotokoll.",
                                                             "Rollback incomplete. Check the review log.")) }
            throw error
        }
        for folder in staged {
            _ = rmdir(folder.appendingPathComponent("aussortiert").path)
            if rmdir(folder.path) != 0 { logSight("EMPTY THEME CLEANUP \(folder.path)") }
        }
        if yearProject == nil {
            for (old, new) in renames { folderLocks.rename(old, to: new) }
        }
        let known = locallyKnownThemes.union(rows.filter { !$0.remove }.map(\.name))
        preferences.set(Array(known), forKey: "known")
        preferences.set(shortcuts, forKey: "keys")
        themeKeys = shortcuts
        relocateCaptureTimes(Array(zip(paths, mapped)))
        discardReviewMetadata()
        paths = mapped
        for (old, new) in renames {
            if let identity = workFolderIdentity(new) {
                undo.append(.folderRename(FolderRenameEdit(old: old, new: new, identity: identity)))
            }
        }
        redo.removeAll()
        generation += 1
        cache.removeAll()
        pending.removeAll()
        treeNeedsReload = true
        refreshHelp()
        show()
    }

    private func emptyTheme(_ folder: URL) throws -> Bool {
        let children = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [])
        if children.isEmpty { return true }
        guard children.count == 1, let discarded = children.first, discarded.lastPathComponent == "aussortiert",
              isWorkingDirectory(discarded) else { return false }
        return try FileManager.default.contentsOfDirectory(atPath: discarded.path).isEmpty
    }
}
