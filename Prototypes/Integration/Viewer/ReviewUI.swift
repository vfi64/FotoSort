import AppKit
import Darwin

enum OperationTarget {
    case tree([URL])
    case picture(URL)

    static func resolve(treeFocused: Bool, selected: [URL], rowCount: Int, displayed: URL?) -> Self? {
        if treeFocused {
            guard !selected.isEmpty, selected.count == rowCount else { return nil }
            return .tree(selected)
        }
        return displayed.map(Self.picture)
    }

    var files: [URL] {
        switch self {
        case .tree(let files): return files
        case .picture(let file): return [file]
        }
    }
}

enum ReviewCursor: Equatable {
    case file(Int)
    case folder(URL)
}

func reviewSuccessor(in order: [Int], selected: Set<Int>, rejecting: Bool,
                     isRejected: (Int) -> Bool, folder: (Int) -> URL) -> ReviewCursor? {
    guard let first = order.firstIndex(where: selected.contains),
          let last = order.lastIndex(where: selected.contains) else { return nil }
    func eligible(_ index: Int) -> Bool {
        !rejecting || !isRejected(index)
    }
    if let next = order.dropFirst(last + 1).first(where: eligible) {
        return .file(next)
    }
    if let previous = order.prefix(first).reversed().first(where: eligible) {
        return .file(previous)
    }
    return .folder(folder(order[first]))
}

extension ReviewStatus {
    var symbol: String {
        switch self {
        case .kept: return "🟢"
        case .rejected: return "🔴"
        case .unreviewed: return "⚪"
        }
    }

    var title: String {
        switch self {
        case .kept: return fsText("Gesichtet", "Reviewed")
        case .rejected: return fsText("Aussortiert", "Rejected")
        case .unreviewed: return fsText("Ungesichtet", "Unreviewed")
        }
    }
}

extension Viewer {
    func reviewStatus(_ url: URL) -> ReviewStatus {
        .forFile(url, flags: reviewFlags(url))
    }

    func keepBeforeBrowsing() -> Bool {
        guard valid, reviewStatus(paths[index]) == .unreviewed else { return true }
        guard !conversionInProgress, !folderLocks.skips(paths[index]) else { return false }
        let selected = index
        guard transition(selected, ReviewStatus.kept.rawValue) else { return false }
        return true
    }

    func reviewFilterMenu() -> NSMenuItem {
        let title = fsText("Sichtungsstatus filtern", "Filter review status")
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        let labels = [fsText("Alle", "All"), fsText("Gesichtete", "Reviewed"),
                      fsText("Aussortierte", "Rejected"), fsText("Ungesichtete", "Unreviewed")]
        for (index, label) in labels.enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(selectReviewFilter(_:)), keyEquivalent: String(index + 1))
            item.tag = index
            item.target = self
        }
        return item
    }

    func installReviewMenu(in menu: NSMenu) {
        let title = fsText("Sichtung", "Review")
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let review = NSMenu(title: title)
        root.submenu = review
        menu.addItem(root)
        for (title, action) in [
            (fsText("Als gesichtet markieren", "Mark as Reviewed"), "markKept"),
            (fsText("Aussortieren", "Reject"), "reject"),
            (fsText("Zurücklegen", "Restore"), "restore")
        ] {
            let item = review.addItem(withTitle: title, action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "")
            item.representedObject = action
            item.target = self
        }
    }

    @objc func runViewerMenuCommand(_ sender: NSMenuItem) {
        if let action = sender.representedObject as? String { perform(action) }
    }

    @objc func searchDay() {
        guard let year = dayURL else { return }
        let alert = NSAlert()
        alert.messageText = fsText("Tagesordner suchen", "Find Day Folder")
        alert.informativeText = fsText("Datum im Format MM-TT eingeben.", "Enter a date in MM-DD format.")
        let field = NSTextField(string: "")
        field.frame.size = NSSize(width: 290, height: 24)
        field.placeholderString = "07-14"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: fsText("Suchen", "Find"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let date = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = (directDayLocations(in: year, themes: knownThemes)[date] ?? [])
            + (groupedDayLocations(in: year, themes: knownThemes)[date] ?? [])
        guard var destination = candidates.first else {
            operationError(fsText("Kein Tagesordner für dieses Datum.", "No day folder matches this date."))
            return
        }
        if candidates.count > 1 {
            let match = NSAlert()
            match.messageText = fsText("Tagesordner auswählen", "Choose a Day Folder")
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
            picker.addItems(withTitles: candidates.map { PhotoYearProject.relativePath($0, in: year) ?? $0.lastPathComponent })
            match.accessoryView = picker
            match.addButton(withTitle: fsText("Zeigen", "Show"))
            match.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            guard fsReadableAlert(match) == .alertFirstButtonReturn,
                  candidates.indices.contains(picker.indexOfSelectedItem) else { return }
            destination = candidates[picker.indexOfSelectedItem]
        }
        if treeDisplay == 0 { toggleSidebar() }
        revealFolder(destination, select: true, expand: true)
        lastWorkingAreaWasTree = true
        tree.window?.makeFirstResponder(tree)
    }

    @objc func selectReviewFilter(_ item: NSMenuItem) { filter(item.tag) }
    @objc func markKeptFromMenu() { perform("markKept") }

    @objc func toggleBookmarkedMedia() {
        guard valid else { return }
        let selected = index
        let previous = reviewFlags(paths[selected]).bookmarked
        guard writeBookmark(selected, expected: previous, value: !previous) else { return }
        undo.append(.bookmark(historyFile(selected), previous, !previous))
        redo.removeAll()
        if !valid { index = visible.first ?? selected }
        show()
    }

    func writeBookmark(_ selected: Int, expected: Bool, value: Bool) -> Bool {
        guard !conversionInProgress, paths.indices.contains(selected) else { return false }
        let url = paths[selected]
        let lock = mediaLock()
        guard lock >= 0 else {
            operationError(fsText("Ziel gesperrt", "Destination locked"))
            return false
        }
        defer { close(lock) }
        guard checkedMedia(url), !folderLocks.skips(url) else { return false }
        do {
            let fd = try MediaReview.openWorkingFile(url)
            defer { close(fd) }
            let previous = try MediaReview.read(fd, backup: reviewBackup(for: url))
            var review = previous
            guard review.bookmarked == expected else {
                rememberReview(review, for: url)
                operationError(fsText("Die Vormerkung wurde extern geändert.", "The bookmark was changed externally."))
                return false
            }
            if value { review.insert(.bookmarked) } else { review.remove(.bookmarked) }
            try persistReview(review, fd: fd, url: url)
            rememberReview(review, for: url)
            return true
        } catch {
            operationError(error.localizedDescription)
            return false
        }
    }
}
