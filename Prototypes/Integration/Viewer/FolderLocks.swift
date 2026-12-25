import AppKit

struct FolderLocks {
    private(set) var locked: Set<String> = []
    private(set) var previous: Set<String> = []
    let root: URL?
    private let defaults: UserDefaults
    private let persist: ((Set<String>, Set<String>) throws -> Void)?
    private(set) var persistenceError: String?

    init(root: URL?, defaults: UserDefaults = .standard, portable: PhotoYearProject? = nil,
         persist: ((Set<String>, Set<String>) throws -> Void)? = nil) {
        self.root = root
        self.defaults = defaults
        self.persist = persist
        if let portable {
            locked = portable.locked
            previous = portable.previousLocks
        } else if let key {
            let saved = defaults.dictionary(forKey: key)
            locked = Set(saved?["locked"] as? [String] ?? [])
            previous = Set(saved?["previous"] as? [String] ?? [])
        }
    }

    private var key: String? { root.map { "folderLocks:" + $0.standardizedFileURL.path } }

    private func relative(_ url: URL) -> [String]? {
        guard let root else { return nil }
        let prefix = root.standardizedFileURL.pathComponents
        let path = url.standardizedFileURL.pathComponents
        guard path.starts(with: prefix), path.count > prefix.count else { return nil }
        return Array(path.dropFirst(prefix.count))
    }

    func isLocked(_ folder: URL) -> Bool {
        guard let parts = relative(folder) else { return false }
        return locked.contains(parts.joined(separator: "/"))
    }

    func skips(_ media: URL) -> Bool {
        guard !locked.isEmpty, let parts = relative(media.deletingLastPathComponent()) else { return false }
        return (1...parts.count).contains { locked.contains(parts.prefix($0).joined(separator: "/")) }
    }

    mutating func toggle(_ folder: URL) {
        guard let parts = relative(folder) else { return }
        let id = parts.joined(separator: "/")
        var newLocks = locked
        if newLocks.remove(id) == nil { newLocks.insert(id) }
        commit(newLocks, previous)
    }

    mutating func loadPortableNames(_ state: PhotoYearProject) {
        locked = state.locked
        previous = state.previousLocks
        persistenceError = nil
    }

    mutating func rename(_ from: URL, to: URL) {
        guard let old = relative(from)?.joined(separator: "/"),
              let new = relative(to)?.joined(separator: "/"), old != new else { return }
        func rebased(_ set: Set<String>) -> Set<String> {
            Set(set.map { $0 == old || $0.hasPrefix(old + "/") ? new + $0.dropFirst(old.count) : $0 })
        }
        commit(rebased(locked), rebased(previous))
    }

    mutating func openAll() {
        guard !locked.isEmpty else { return }
        commit([], locked)
    }

    mutating func restore() {
        guard !previous.isEmpty else { return }
        commit(previous, [])
    }

    private mutating func commit(_ newLocks: Set<String>, _ newPrevious: Set<String>) {
        persistenceError = nil
        guard newLocks != locked || newPrevious != previous else { return }
        do {
            if let persist {
                try persist(newLocks, newPrevious)
            } else if let key {
                defaults.set(["locked": newLocks.sorted(), "previous": newPrevious.sorted()], forKey: key)
            }
            locked = newLocks
            previous = newPrevious
        } catch {
            persistenceError = error.localizedDescription
        }
    }

}

final class FolderLockButton: NSButton {
    var folder: URL?
    override var acceptsFirstResponder: Bool { isEnabled }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49, !event.isARepeat { performClick(nil); return }
        super.keyDown(with: event)
    }
}

extension Viewer: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(photoSessionMenu(_:)):
            return (photoFocus || !reviewUsesTreeSelection()) && canRunPhotoSessionItem(item.representedObject as? String ?? "")
        case #selector(trashMenuAction(_:)):
            let command = WorkingCommand.trash(permanent: item.tag == 1)
            let target = (item.representedObject as? [URL]).map(WorkingTarget.files) ?? workingTarget(for: command)
            return workingCommandBlock(command, target: target) == nil
        case #selector(compareSelectedPhotos): return photoComparisonSelection != nil
        case #selector(markKeptFromMenu):
            return workingCommandBlock(.markReviewed, target: workingTarget(for: .markReviewed)) == nil
        case #selector(toggleBookmarkedMedia):
            return workingCommandBlock(.bookmark, target: workingTarget(for: .bookmark)) == nil
        case #selector(selectReviewFilter(_:)):
            item.state = mode == item.tag ? .on : .off
            return true
        case #selector(runViewerMenuCommand(_:)):
            switch item.representedObject as? String {
            case "full", "help": return true
            case "positionBack", "positionForward":
                return canUseTrashCommands && viewerPositionHistory.canStep(
                    back: item.representedObject as? String == "positionBack",
                    accepting: { $0 != self.viewerPosition && self.positionIsAvailable($0) })
            case "trash", "markKept", "reject", "restore":
                let command: WorkingCommand
                switch item.representedObject as? String {
                case "trash": command = .trash(permanent: false)
                case "reject": command = .review(.rejected)
                case "restore": command = .review(.kept)
                default: command = .markReviewed
                }
                return workingCommandBlock(command, target: workingTarget(for: command)) == nil
            case "convert":
                return editingAvailable("convert")
            case "rotate":
                return editingAvailable("rotate")
            case let action?:
                return editingAvailable(action)
            default:
                return false
            }
        case #selector(startManualDiagnostics): return diagnosticSession == nil
        case #selector(stopManualDiagnostics): return diagnosticSession != nil
        case #selector(createDayFolderFromSelection):
            return workingCommandBlock(.createDay, target: dayCreationTarget) == nil
        case #selector(createPeriodFromSelection):
            let selection = treeSelectedNodes()
            return !conversionInProgress && !selection.isEmpty && selection.allSatisfy { folderDragURL($0) != nil }
        case #selector(createYearFolder(_:)):
            return !conversionInProgress && dayURL.map(safeYear) == true
        case #selector(treeEditMenu(_:)):
            if photoFocus, canPastePhoto {
                switch item.representedObject as? String {
                case "x", "c": return canUsePhotoSelection && picture.photoPaste == nil
                case "v": return PhotoClipboard.containsImage(.general) && picture.photoPaste == nil
                case "undo": if let photoSession { return photoSession.canUndo }
                case "redo": if let photoSession { return photoSession.canRedo }
                default: break
                }
            }
            guard !conversionInProgress, let action = item.representedObject as? String else { return false }
            if ["x", "c", "v"].contains(action), clipboardTextEditor != nil { return true }
            if action == "c" && photoRegionHasFocus { return true }
            if action == "v", NSApp.keyWindow?.firstResponder === picture, canPastePhoto,
               PhotoClipboard.containsImage(.general) { return true }
            if action == "undo" { return !undo.isEmpty }
            if action == "redo" { return !redo.isEmpty }
            guard let command = Self.treeCommand(action) else { return false }
            return workingCommandBlock(command, target: workingTarget(for: command)) == nil
        case #selector(openAllFolders): return !conversionInProgress && !folderLocks.locked.isEmpty
        case #selector(restoreFolderLocks): return !conversionInProgress && !folderLocks.previous.isEmpty
        default: validateTreePresentationMenuItem(item); return true
        }
    }

    func lockTitle(_ folder: URL) -> String {
        folderLocks.isLocked(folder) ? fsText("Ordner entriegeln", "Unlock folder") : fsText("Ordner verriegeln", "Lock folder")
    }

    func folderRow(_ node: TreeNode) -> NSView {
        if node.kind == .separator {
            let rule = NSBox()
            rule.boxType = .separator
            rule.setAccessibilityLabel(fsText("Trennlinie nach Sonderordnern", "Separator after theme folders"))
            return rule
        }
        let label = NSTextField(labelWithString: node.displayTitle)
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = node.displayTitle
        guard let folder = treeFolder(node) else { return label }
        let button = FolderLockButton()
        let title = lockTitle(folder)
        button.image = NSImage(systemSymbolName: folderLocks.isLocked(folder) ? "lock.fill" : "lock.open", accessibilityDescription: title)
        button.toolTip = title
        button.setAccessibilityLabel(title + ": " + node.title)
        button.isBordered = false
        button.folder = folder
        button.target = self
        button.action = #selector(lockButtonClicked(_:))
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 22).isActive = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 20).isActive = true
        var cells: [NSView] = [button]
        if let (symbol, description) = node.kind?.icon {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
                ?? NSImage(systemSymbolName: "folder", accessibilityDescription: description)
            let icon = NSImageView(image: image ?? NSImage())
            icon.toolTip = description
            icon.setAccessibilityLabel(description)
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
            cells.append(icon)
            label.toolTip = description + " · " + node.displayTitle
        }
        cells.append(label)
        let row = NSStackView(views: cells)
        row.alignment = .centerY
        row.spacing = 4
        return row
    }

    @objc func lockButtonClicked(_ sender: FolderLockButton) {
        guard let folder = sender.folder else { return }
        toggleFolderLock(folder)
    }

    @objc func toggleFolderLockMenu(_ sender: NSMenuItem) {
        guard let folder = sender.representedObject as? URL else { return }
        toggleFolderLock(folder)
    }

    private func toggleFolderLock(_ folder: URL) {
        guard !conversionInProgress, yearProjectError == nil else { return }
        let wasLocked = folderLocks.isLocked(folder)
        folderLocks.toggle(folder)
        let justLocked = !wasLocked && folderLocks.isLocked(folder) && folderLocks.persistenceError == nil
        let filterDisabled = justLocked && treePresentation.onlyOpen
        if filterDisabled {
            treePresentation.onlyOpen = false
            UserDefaults.standard.set(false, forKey: "treeOnlyOpen")
        }
        refreshAfterLockChange()
        if justLocked { revealFolder(folder, scroll: true) }
        if filterDisabled {
            showFolderFilterNotice()
        }
    }

    private func showFolderFilterNotice() {
        let message = fsText("Ordnerfilter aus · Verriegelte Ordner bleiben sichtbar",
                             "Folder filter off · Locked folders remain visible")
        let notice = NSTextField(labelWithString: message)
        notice.drawsBackground = true
        notice.backgroundColor = .windowBackgroundColor
        notice.alignment = .center
        notice.frame = status.bounds
        notice.autoresizingMask = [.width, .height]
        status.addSubview(notice)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak notice] in notice?.removeFromSuperview() }
    }

    @objc func openAllFolders() {
        guard !conversionInProgress, yearProjectError == nil else { return }
        folderLocks.openAll()
        refreshAfterLockChange()
    }

    @objc func restoreFolderLocks() {
        guard !conversionInProgress, yearProjectError == nil else { return }
        folderLocks.restore()
        refreshAfterLockChange()
    }

    private func refreshAfterLockChange() {
        if let error = folderLocks.persistenceError {
            operationError(error)
            return
        }
        let hadFocus = tree.window?.firstResponder is FolderLockButton
        if !valid {
            let ordered = treeFiles
            let unlocked = Set(visible)
            if let position = ordered.firstIndex(of: index),
               let next = ordered.dropFirst(position).first(where: unlocked.contains) ?? ordered[..<position].last(where: unlocked.contains) {
                index = next
            } else if let first = visible.first {
                index = first
            }
        }
        treeNeedsReload = true
        show()
        if hadFocus { tree.window?.makeFirstResponder(tree) }
    }
}

func folderLocksSelfTest() throws {
    enum Failure: Error { case expected(String) }
    func check(_ condition: Bool, _ label: String) throws { if !condition { throw Failure.expected(label) } }
    let suite = "local.fotosort.folder-lock-test." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let root = URL(fileURLWithPath: "/synthetic/2026")
    let day = root.appendingPathComponent("01-10")
    let red = day.appendingPathComponent("aussortiert")
    let other = root.appendingPathComponent("01-11")
    let paths = [day, red, other].map { $0.appendingPathComponent("test.jpg") }
    var state = FolderLocks(root: root, defaults: defaults)
    try check(!paths.contains(where: state.skips), "initially open")
    state.toggle(red)
    try check(paths.map(state.skips) == [false, true, false], "nested folder only")
    state.toggle(day)
    try check(paths.map(state.skips) == [true, true, false], "parent and children")
    state.toggle(root.deletingLastPathComponent())
    try check(state.locked.count == 2, "out of scope ignored")
    state.openAll(); state.openAll()
    try check(!paths.contains(where: state.skips), "all open")
    state = FolderLocks(root: root, defaults: defaults)
    state.restore()
    try check(paths.map(state.skips) == [true, true, false], "exact previous set restored across restart")
    try check(FolderLocks(root: root, defaults: defaults).locked == state.locked, "lock persistence")
    try check(FolderLocks(root: other, defaults: defaults).locked.isEmpty, "year isolation")
    state.toggle(day); state.toggle(red)
    try check(!paths.contains(where: state.skips), "individual unlock")
    print("FOLDER LOCKS PASS")
}
