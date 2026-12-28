import Darwin
import AppKit

enum WorkingTarget: Equatable {
    case files([URL])
    case folders([URL])
    case destination(URL)
    case period([URL])
}

enum WorkingCommand: Equatable {
    case trash(permanent: Bool)
    case review(ReviewStatus?)
    case markReviewed
    case bookmark
    case placeInTheme(URL)
    case returnToDay
    case clipboard(cut: Bool)
    case paste(move: Bool)
    case transfer(URL?, move: Bool, duplicate: Bool)
    case transferFolders(URL, copies: Bool)
    case rename
    case createDay
    case createPeriod
    case removeEmptyFolder
}

extension Viewer {
    /// An explicit context-click or drop target is represented by its URLs. The
    /// keyboard, toolbar and main menus resolve their target from the working focus.
    func workingTarget(for command: WorkingCommand, treeFocused: Bool? = nil) -> WorkingTarget? {
        let focused = treeFocused ?? reviewUsesTreeSelection()
        let rows = focused ? treeSelectedNodes() : []
        let displayed = valid ? paths[index] : nil
        switch command {
        case .paste:
            if focused {
                return rows.count == 1 ? treeTargetFolder(rows[0]).map(WorkingTarget.destination) : nil
            }
            return displayed.map { .destination($0.deletingLastPathComponent()) }
        case .clipboard:
            if !rows.isEmpty, rows.allSatisfy({ $0.kind == .day }) {
                let folders = rows.compactMap(folderDragURL)
                if folders.count == rows.count { return .folders(folders) }
            }
        case .transfer(nil, false, true):
            let folders = rows.compactMap { $0.index == nil ? $0.folder : nil }
            if !folders.isEmpty { return .folders(folders) }
        case .rename:
            if rows.count == 1, let row = rows.first, [.day, .period, .theme].contains(row.kind),
               let folder = row.folder { return .folders([folder]) }
        case .trash(let permanent):
            if focused {
                let count = rows.filter { $0.index != nil }.count
                let files = selectedWorkingFiles()
                if count > 0, count == files.count, !permanent || count == rows.count { return .files(files) }
                return nil
            }
        default: break
        }
        if focused {
            let files = selectedWorkingFiles()
            return files.count == rows.count && !files.isEmpty ? .files(files) : nil
        }
        return displayed.map { .files([$0]) }
    }

    func workingCommandBlock(_ command: WorkingCommand, target: WorkingTarget?) -> String? {
        guard directFolder == nil else { return fsText("Dateiverwaltung ist im Direktmodus deaktiviert.", "File management is disabled in direct mode.") }
        guard !conversionInProgress else { return fsText("FotoSort bearbeitet gerade eine Datei.", "FotoSort is processing a file.") }
        guard let target else { return fsText("Wähle passende Arbeitsdateien oder einen Ordner aus.", "Select eligible working files or a folder.") }
        switch (command, target) {
        case (.paste, .destination(let folder)):
            if let clip = folderClipboard {
                if clip.matches && acceptsFolderSelection(clip.folders, into: folder) { return nil }
            } else if canPlaceMedia(in: folder) { return nil }
            return fsText("Der Zielordner ist dafür nicht verfügbar.", "The destination folder is unavailable for this command.")
        case (.transferFolders(let parent, _), .folders(let folders)):
            if acceptsFolderSelection(folders, into: parent) { return nil }
        case (.transfer(nil, false, true), .folders(let folders)):
            guard folders.count == 1, let folder = folders.first, let year = dayURL,
                  isTransferableDay(folder, in: year) else {
                return fsText("Wähle genau ein Tagesverzeichnis zum Duplizieren.", "Select one day folder to duplicate.")
            }
            if canDuplicateDay(folder, in: year) { return nil }
        case (.clipboard, .folders(let folders)):
            if let year = dayURL, !folders.isEmpty,
               folders.allSatisfy({ isTransferableDay($0, in: year) && treeSafeFolder($0) && !folderContainsLocks($0) }) { return nil }
        case (.rename, .folders(let folders)):
            if let year = dayURL, folders.count == 1, let folder = folders.first,
               [.day, .period, .theme].contains(folderKind(folder, year: year)),
               treeSafeFolder(folder), !folderContainsLocks(folder) { return nil }
        case (.createDay, .destination(let folder)):
            if let year = dayURL, safeYear(year),
               isYearTarget(folder) || (isCustomYearFolder(folder, in: year) && treeSafeFolder(folder) && !folderLocks.skips(folder.appendingPathComponent("probe"))) { return nil }
        case (.createPeriod, .period(let folders)):
            if let year = dayURL, safeYear(year), folders.allSatisfy({ isTransferableDay($0, in: year) && treeSafeFolder($0) }) { return nil }
        case (.removeEmptyFolder, .destination(let folder)):
            if let year = dayURL, [.day, .period].contains(folderKind(folder, year: year)),
               treeSafeFolder(folder), !folderContainsLocks(folder),
               (try? FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty) == true { return nil }
        case (_, .files(let files)):
            guard !files.isEmpty, Set(files).count == files.count,
                  files.allSatisfy({ paths.contains($0) && checkedMedia($0) }) else { break }
            if command == .clipboard(cut: false) || command == .clipboard(cut: true) { return nil }
            if case .placeInTheme(let folder) = command,
               files.contains(where: { comparisonPath($0.deletingLastPathComponent()) == comparisonPath(folder) }) {
                return fsText("Mindestens eine Datei liegt bereits in „\(folder.lastPathComponent)“.",
                              "At least one file is already in “\(folder.lastPathComponent)”.")
            }
            let eligible: Bool
            switch command {
            case .rename: eligible = files.count == 1
            case .trash: eligible = canUseTrashCommands
            case .returnToDay: eligible = dayURL.map { year in files.allSatisfy { isThemeMedia($0, in: year) } } ?? false
            case .placeInTheme(let folder):
                eligible = dayURL.map { isThemeMedia(folder.appendingPathComponent("probe"), in: $0) } == true && canPlaceMedia(in: folder)
            case .transfer(let folder, _, let duplicate): eligible = duplicate || folder.map(canPlaceMedia) == true
            case .review, .bookmark, .markReviewed:
                eligible = files.allSatisfy { file in paths.firstIndex(of: file).map { navigation.position[$0] != nil } ?? false }
            case .paste, .transferFolders, .createDay, .createPeriod, .removeEmptyFolder: eligible = false
            case .clipboard: eligible = true
            }
            if eligible && !files.contains(where: folderLocks.skips) { return nil }
        default: break
        }
        return fsText("Die Auswahl ist für diesen Befehl nicht verfügbar oder verriegelt.",
                      "The selection is unavailable or locked for this command.")
    }

    @discardableResult
    func runWorkingCommand(_ command: WorkingCommand, target explicit: WorkingTarget? = nil,
                           treeFocused: Bool? = nil) -> Bool {
        let target = explicit ?? workingTarget(for: command, treeFocused: treeFocused)
        if let message = workingCommandBlock(command, target: target) { reportViewerStatus(message); return false }
        if let source = photoWorkSource {
            let affectsImage: Bool
            switch (command, target) {
            case (.trash, .files(let files)), (.review, .files(let files)),
                 (.placeInTheme, .files(let files)), (.returnToDay, .files(let files)),
                 (.transfer(_, true, _), .files(let files)), (.rename, .files(let files)):
                affectsImage = files.contains(source.url)
            case (.rename, .folders(let folders)), (.transferFolders(_, false), .folders(let folders)):
                affectsImage = folders.contains { source.url.path.hasPrefix($0.path + "/") }
            default:
                affectsImage = false
            }
            if affectsImage, !resolvePhotoPasteBeforeLeaving({ [weak self] in
                self?.runWorkingCommand(command, target: target, treeFocused: treeFocused)
            }) { return false }
        }
        let before = viewerPosition
        defer { recordPositionChange(from: before) }
        switch (command, target) {
        case (.trash(let permanent), .files(let files)):
            removeWorkingFiles(files, permanently: permanent)
        case (.review(let status), .files(let files)):
            applyReviewCommand(to: files, requested: status)
        case (.markReviewed, .files(let files)):
            markWorkingFilesReviewed(files)
        case (.bookmark, .files(let files)):
            toggleWorkingBookmarks(files)
        case (.placeInTheme(let folder), .files(let files)):
            return transferWorkingFiles(files, folder, true, false)
        case (.returnToDay, .files(let files)):
            returnThemes(files)
        case (.clipboard(let cut), .files(let files)):
            writeWorkingFileClipboard(files, cut: cut)
        case (.clipboard(let cut), .folders(let folders)):
            folderClipboard = FolderClipboard(folders: folders, move: cut)
        case (.paste(let move), .destination(let folder)):
            if let clip = folderClipboard {
                guard runWorkingCommand(.transferFolders(folder, copies: !(clip.move || move)), target: .folders(clip.folders)) else { return false }
                if clip.move || move { folderClipboard = nil }
            } else {
                return pasteWorkingFiles(into: folder, move: move)
            }
        case (.transfer(let folder, let move, let duplicate), .files(let files)):
            return transferWorkingFiles(files, folder, move, duplicate)
        case (.transfer(nil, false, true), .folders(let folders)):
            return executeFolderMove(folders, into: folders[0].deletingLastPathComponent(), copies: true, duplicating: true)
        case (.transferFolders(let folder, let copies), .folders(let folders)):
            return executeFolderMove(folders, into: folder, copies: copies)
        case (.rename, .files(let files)):
            requestFileRename(files[0])
        case (.rename, .folders(let folders)):
            requestFolderRename(folders[0])
        case (.createDay, .destination(let folder)):
            promptNewDay(in: folder)
        case (.createPeriod, .period(let folders)):
            promptNewPeriod(with: folders)
        case (.removeEmptyFolder, .destination(let folder)):
            promptRemoveEmptyFolder(folder)
        default: return false
        }
        return true
    }

    func destructiveWorkingAlert(question: String, detail: String, action: String) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = question
        alert.informativeText = detail
        let cancel = alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        cancel.keyEquivalent = "\r"
        let remove = alert.addButton(withTitle: action)
        remove.hasDestructiveAction = true
        remove.keyEquivalent = ""
        alert.window.initialFirstResponder = cancel
        return alert
    }

    func relativeWorkingName(_ url: URL) -> String {
        if let year = dayURL, url.path.hasPrefix(year.path + "/") { return String(url.path.dropFirst(year.path.count + 1)) }
        return url.lastPathComponent
    }

    private func promptRemoveEmptyFolder(_ folder: URL) {
        guard let year = dayURL else { return }
        let name = relativeWorkingName(folder)
        let question = folderKind(folder, year: year) == .day
            ? fsText("Leeren Tagesordner „\(name)“ entfernen?", "Remove empty day folder “\(name)”?")
            : fsText("Leeren Zeitraumordner „\(name)“ entfernen?", "Remove empty date-range folder “\(name)”?")
        let alert = destructiveWorkingAlert(question: question,
            detail: fsText("Das Entfernen kann nicht rückgängig gemacht werden.", "Removing this folder cannot be undone."),
            action: fsText("Entfernen", "Remove"))
        guard fsReadableAlert(alert) == .alertSecondButtonReturn else { return }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return }
        defer { close(fd) }
        guard workingCommandBlock(.removeEmptyFolder, target: .destination(folder)) == nil, rmdir(folder.path) == 0 else {
            operationError(fsText("Der Ordner muss leer und sicher erreichbar sein.", "The folder must be empty and safely accessible."))
            return
        }
        treeNeedsReload = true
        syncTree()
    }
}
