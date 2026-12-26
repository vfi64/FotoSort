import AppKit
import Darwin

enum ReviewCursor: Equatable {
    case file(Int)
    case folder(URL)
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

    func keepBeforeBrowsing(at position: Int? = nil) -> Bool {
        let selected = position ?? index
        guard navigation.position[selected] != nil, reviewStatus(paths[selected]) == .unreviewed else { return true }
        guard !conversionInProgress, !folderLocks.skips(paths[selected]) else { return false }
        return transition(selected, ReviewStatus.kept.rawValue)
    }

    func addReviewMenuItems(to menu: NSMenu, files: [URL]) {
        guard !files.isEmpty else { return }
        for state in [ReviewStatus.rejected, .kept] {
            let rejecting = state == .rejected
            guard files.contains(where: { (reviewStatus($0) == .rejected) != rejecting }) else { continue }
            let item = menu.addItem(withTitle: rejecting ? fsText("Aussortieren", "Reject") : fsText("Zurücklegen", "Restore"),
                                    action: #selector(contextReview(_:)), keyEquivalent: "")
            item.target = self
            item.tag = state.rawValue
            item.representedObject = files
            item.isEnabled = workingCommandBlock(.review(state), target: .files(files)) == nil
        }
    }

    @objc private func contextReview(_ item: NSMenuItem) {
        guard let files = item.representedObject as? [URL], let state = ReviewStatus(rawValue: item.tag) else { return }
        runWorkingCommand(.review(state), target: .files(files))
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
        let before = viewerPosition
        defer { recordPositionChange(from: before) }
        if treeDisplay == 0 { toggleSidebar() }
        revealFolder(destination, select: true, expand: true)
        lastWorkingAreaWasTree = true
        tree.window?.makeFirstResponder(tree)
    }

    @objc func selectReviewFilter(_ item: NSMenuItem) { filter(item.tag) }
    @objc func markKeptFromMenu() { perform("markKept") }

    @objc func toggleBookmarkedMedia() { runWorkingCommand(.bookmark) }

    func toggleWorkingBookmarks(_ files: [URL]) {
        let before = captureWorkingPosition()
        let edits = files.compactMap { file -> Edit? in
            guard let selected = paths.firstIndex(of: file) else { return nil }
            let previous = reviewFlags(file).bookmarked
            guard writeBookmark(selected, expected: previous, value: !previous) else { return nil }
            return .bookmark(historyFile(selected), previous, !previous)
        }
        finishPersistentReview(before, edits: edits)
    }

    func markWorkingFilesReviewed(_ files: [URL]) {
        let before = captureWorkingPosition()
        let edits = files.compactMap { file -> Edit? in
            guard let selected = paths.firstIndex(of: file), reviewStatus(file) == .unreviewed,
                  transition(selected, ReviewStatus.kept.rawValue) else { return nil }
            return .state(historyFile(selected), ReviewStatus.unreviewed.rawValue, ReviewStatus.kept.rawValue)
        }
        finishPersistentReview(before, edits: edits)
    }

    private func finishPersistentReview(_ before: WorkingPosition, edits: [Edit]) {
        guard let first = edits.first else { return }
        undo.append(edits.count == 1 ? first : .batch(edits))
        redo.removeAll()
        applyWorkingPosition(before, affected: [], advances: false)
        show()
    }

    func writeBookmark(_ selected: Int, expected: Bool, value: Bool) -> Bool {
        guard directFolder == nil, !conversionInProgress, paths.indices.contains(selected) else { return false }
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

    func change(_ value: Int, advance: Bool) {
        guard valid, !conversionInProgress else { return }
        let i = index
        let old = reviewStatus(paths[i]).rawValue
        let source = paths[i]
        let rejecting = old != value && value == ReviewStatus.rejected.rawValue
        let before = captureWorkingPosition()
        let openingComparison = rejecting && photoComparison?.urls.first == source
        let nextPair = openingComparison ? photoComparison.flatMap {
            comparisonPair(startingAt: $0.urls[1], step: 0)
        } : nil
        if old != value {
            guard transition(i, value) else { show(); return }
            undo.append(.state(historyFile(i), old, value))
            redo.removeAll()
        }
        if old != value { applyWorkingPosition(before, affected: [source], advances: advance, rejecting: rejecting) }
        if openingComparison {
            if let nextPair, let promoted = paths.firstIndex(of: nextPair[0]) {
                photoComparison?.display(nextPair)
                index = promoted
            } else {
                photoComparison?.close()
            }
        }
        let day = mediaDay(source)
        let reveal = rejecting && valid && index != i && mediaDay(paths[index]).path == day.path
            ? day.appendingPathComponent("aussortiert", isDirectory: true) : nil
        save()
        show(revealingRejection: reveal)
    }
    func applyReviewCommand(to selection: [URL], requested: ReviewStatus?) {
        if selection.count == 1, valid, selection[0] == paths[index] {
            change(requested?.rawValue ?? (reviewStatus(selection[0]) == .rejected ? 1 : 2), advance: true)
            return
        }
        let indices = selection.compactMap { paths.firstIndex(of: $0) }
        let statuses = indices.map { reviewStatus(paths[$0]) }
        let target: ReviewStatus
        if let requested {
            target = requested
        } else if statuses.allSatisfy({ $0 == .rejected }) {
            target = .kept
        } else if statuses.allSatisfy({ $0 != .rejected }) {
            target = .rejected
        } else {
            let alert = NSAlert()
            alert.messageText = fsText("Auswahl enthält aktive und aussortierte Dateien", "Selection contains active and rejected files")
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            alert.addButton(withTitle: fsText("Aussortieren", "Reject"))
            alert.addButton(withTitle: fsText("Zurücklegen", "Restore"))
            switch fsReadableAlert(alert) {
            case .alertSecondButtonReturn: target = .rejected
            case .alertThirdButtonReturn: target = .kept
            default: return
            }
        }
        let before = captureWorkingPosition()
        var affected = Set<URL>()
        var edits: [Edit] = []
        for (i, status) in zip(indices, statuses) {
            guard (target == .rejected) != (status == .rejected) else { continue }
            let source = paths[i]
            if transition(i, target.rawValue) {
                affected.insert(source)
                edits.append(.state(historyFile(i), status.rawValue, target.rawValue))
            }
        }
        guard !edits.isEmpty else { return }
        undo.append(.batch(edits))
        redo.removeAll()
        treeNeedsReload = true
        applyWorkingPosition(before, affected: affected, advances: true, rejecting: target == .rejected)
        save()
        show()
    }

}
