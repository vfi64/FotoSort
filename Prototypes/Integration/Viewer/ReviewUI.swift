import AppKit
import Darwin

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
        case .kept: return fsText("Behalten", "Kept")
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
        undo.append(.state(selected, ReviewStatus.unreviewed.rawValue, ReviewStatus.kept.rawValue))
        redo.removeAll()
        return true
    }

    func reviewFilterMenu() -> NSMenuItem {
        let title = fsText("Sichtungsstatus filtern", "Filter review status")
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        let labels = [fsText("Alle", "All"), fsText("Behaltene", "Kept"),
                      fsText("Aussortierte", "Rejected"), fsText("Ungesichtete", "Unreviewed"),
                      fsText("Fotobuch-Vormerkungen", "Photo book bookmarks")]
        for (index, label) in labels.enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(selectReviewFilter(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
        }
        let edit = NSMenuItem.separator()
        menu.addItem(edit)
        let keep = menu.addItem(withTitle: fsText("Behalten und weiter", "Keep and advance"), action: #selector(markKeptFromMenu), keyEquivalent: "")
        keep.target = self
        let bookmark = menu.addItem(withTitle: fsText("Fotobuch-Vormerkung umschalten", "Toggle photo book bookmark"),
                                    action: #selector(toggleBookmarkedMedia), keyEquivalent: "")
        bookmark.target = self
        return item
    }

    @objc func selectReviewFilter(_ item: NSMenuItem) { filter(item.tag) }
    @objc func markKeptFromMenu() { perform("markKept") }

    @objc func toggleBookmarkedMedia() {
        guard valid else { return }
        let selected = index
        let previous = reviewFlags(paths[selected]).bookmarked
        guard writeBookmark(selected, expected: previous, value: !previous) else { return }
        undo.append(.bookmark(selected, previous, !previous))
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
            try persistReview(review, replacing: previous, fd: fd, url: url)
            rememberReview(review, for: url)
            return true
        } catch {
            operationError(error.localizedDescription)
            return false
        }
    }
}
