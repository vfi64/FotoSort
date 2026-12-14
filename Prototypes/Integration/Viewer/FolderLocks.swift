import AppKit

struct FolderLocks {
    private(set) var locked: Set<String> = []
    private(set) var previous: Set<String> = []
    let root: URL?
    private let defaults: UserDefaults

    init(root: URL?, defaults: UserDefaults = .standard) {
        self.root = root
        self.defaults = defaults
        guard let key else { return }
        let saved = defaults.dictionary(forKey: key)
        locked = Set(saved?["locked"] as? [String] ?? [])
        previous = Set(saved?["previous"] as? [String] ?? [])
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
        if locked.remove(id) == nil { locked.insert(id) }
        save()
    }

    mutating func rename(_ from: URL, to: URL) {
        guard let old = relative(from)?.joined(separator: "/"),
              let new = relative(to)?.joined(separator: "/"), old != new else { return }
        func rebased(_ set: Set<String>) -> Set<String> {
            Set(set.map { $0 == old || $0.hasPrefix(old + "/") ? new + $0.dropFirst(old.count) : $0 })
        }
        locked = rebased(locked)
        previous = rebased(previous)
        save()
    }

    mutating func openAll() {
        guard !locked.isEmpty else { return }
        previous = locked
        locked.removeAll()
        save()
    }

    mutating func restore() {
        guard !previous.isEmpty else { return }
        locked = previous
        previous.removeAll()
        save()
    }

    private func save() {
        guard let key else { return }
        defaults.set(["locked": locked.sorted(), "previous": previous.sorted()], forKey: key)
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
        case #selector(createYearFolder(_:)):
            return !conversionInProgress && dayURL.map(safeYear) == true
        case #selector(treeEditMenu(_:)):
            guard !conversionInProgress, let action = item.representedObject as? String else { return false }
            let nodes = treeSelectedNodes()
            switch action {
            case "undo": return !undo.isEmpty
            case "redo": return !redo.isEmpty
            case "x": return !nodes.isEmpty && (nodes.allSatisfy { $0.kind == .day } || nodes.allSatisfy { $0.index != nil })
            case "c": return valid || !nodes.isEmpty
            case "v":
                if let clip = folderClipboard {
                    return nodes.count == 1 && (nodes.first.flatMap(treeTargetFolder)
                        .map { acceptsFolderSelection(clip.folders, into: $0) } ?? false)
                }
                return nodes.first.flatMap(treeTargetFolder).map(canPlaceMedia) ?? valid
            case "rename":
                return nodes.count == 1 && (nodes[0].index != nil || [.day, .period, .theme].contains(nodes[0].kind))
            default: return false
            }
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
            rule.setAccessibilityLabel(fsText("Trennlinie nach Sonderverzeichnissen", "Separator after theme folders"))
            return rule
        }
        let label = NSTextField(labelWithString: node.displayTitle)
        label.lineBreakMode = .byTruncatingMiddle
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
        guard !conversionInProgress else { return }
        folderLocks.toggle(folder)
        refreshAfterLockChange()
    }

    @objc func openAllFolders() {
        guard !conversionInProgress else { return }
        folderLocks.openAll()
        refreshAfterLockChange()
    }

    @objc func restoreFolderLocks() {
        guard !conversionInProgress else { return }
        folderLocks.restore()
        refreshAfterLockChange()
    }

    private func refreshAfterLockChange() {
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
