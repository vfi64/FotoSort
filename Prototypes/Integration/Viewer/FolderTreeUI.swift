import AppKit
import Darwin

struct FolderClipboard {
    let folders: [URL]
    let move: Bool
    private let identities: [String]

    init?(folders: [URL], move: Bool) {
        let identities = folders.compactMap(workFolderIdentity)
        guard !folders.isEmpty, identities.count == folders.count else { return nil }
        self.folders = folders
        self.move = move
        self.identities = identities
    }

    var matches: Bool { folders.compactMap(workFolderIdentity) == identities }
}

func workFolderIdentity(_ url: URL) -> String? {
    var info = stat()
    guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return nil }
    return "\(info.st_dev):\(info.st_ino)"
}

struct FolderRenameEdit {
    let old: URL
    let new: URL
    let identity: String
}

enum FolderRowKind {
    case year, day, period, rejected, theme, system, separator

    var icon: (String, String)? {
        switch self {
        case .day: return ("calendar", fsText("Tagesverzeichnis", "Day folder"))
        case .period: return ("calendar.badge.clock", fsText("Zeitraumverzeichnis für ganze Aufnahmetage", "Date-range folder for whole capture days"))
        case .theme: return ("tag", fsText("Sonderverzeichnis für einzelne Medien", "Theme folder for individual media"))
        case .rejected: return ("minus.circle", fsText("Aussortierte Medien", "Rejected media"))
        case .system: return ("tray", fsText("FotoSort-Systemordner", "FotoSort system folder"))
        case .year, .separator: return nil
        }
    }
}

func orderedYearRows(_ nodes: [TreeNode], arrange: ([TreeNode]) -> [TreeNode]) -> [TreeNode] {
    let themeNodes = nodes.filter { $0.kind == .theme }.sorted {
        $0.title.localizedStandardCompare($1.title) == .orderedAscending
    }
    let themes = arrange(themeNodes)
    let empty = arrange(nodes.filter { $0.kind == .period && $0.sortDate == nil }).sorted {
        $0.title.localizedStandardCompare($1.title) == .orderedAscending
    }
    let dated = nodes.filter { $0.sortDate != nil }.sorted { a, b in
        if a.sortDate != b.sortDate { return a.sortDate! < b.sortDate! }
        if a.kind != b.kind { return a.kind == .day }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
    let otherYears = nodes.filter { $0.kind == .system && workNameKey($0.title) == "andere-jahre" }
    let rest = nodes.filter { node in
        node.kind != .theme && node.sortDate == nil && node.kind != .period && !otherYears.contains(where: { $0 === node })
    }
    let separator = themes.isEmpty ? [] : [TreeNode("", kind: .separator)]
    return themes + separator + empty + otherYears + arrange(dated) + arrange(rest)
}


extension Viewer {
    func folderKind(_ folder: URL, year: URL) -> FolderRowKind? {
        if comparisonPath(folder) == comparisonPath(year) { return .year }
        let parent = folder.deletingLastPathComponent()
        if comparisonPath(parent) == comparisonPath(year) {
            switch yearFolderKind(folder, in: year, themes: knownThemes) {
            case .theme: return .theme
            case .system: return .system
            case .day: return .day
            case .period: return folder.lastPathComponent.lowercased() == "aussortiert" ? nil : .period
            }
        }
        if folder.lastPathComponent == "aussortiert" {
            if isTransferableDay(parent, in: year) { return .rejected }
            if comparisonPath(parent.deletingLastPathComponent()) == comparisonPath(year) {
                let parentKind = yearFolderKind(parent, in: year, themes: knownThemes)
                if parentKind == .theme || parentKind == .system { return .rejected }
            }
            return nil
        }
        if isTransferableDay(folder, in: year) { return .day }
        return nil
    }

    func treeSelectedNodes() -> [TreeNode] {
        tree.selectedRowIndexes.compactMap { tree.item(atRow: $0) as? TreeNode }
    }

    func treeTargetFolder(_ node: TreeNode) -> URL? {
        (node === treeRoots.first) ? dayURL : treeFolder(node)
    }

    func canPlaceMedia(in folder: URL) -> Bool {
        guard let year = dayURL else { return false }
        if isYearTarget(folder) { return safeYear(year) }
        guard treeSafeFolder(folder), !folderLocks.skips(folder.appendingPathComponent("probe")) else { return false }
        let kind = folderKind(folder, year: year)
        return kind == .day || kind == .theme || kind == .rejected || kind == .system
    }

    func selectFolders(_ folders: [URL]) {
        guard let root = treeRoots.first else { return }
        var rows = IndexSet()
        for folder in folders {
            let year = isYearTarget(folder)
            if !year { revealFolder(folder) }
            if let node = year ? root : treeNode(for: folder, below: root) {
                let row = tree.row(forItem: node)
                if row >= 0 { rows.insert(row) }
            }
        }
        guard !rows.isEmpty else { return }
        preserveTreeSelection = true
        tree.selectRowIndexes(rows, byExtendingSelection: false)
        tree.window?.makeFirstResponder(tree)
        if let row = rows.first { tree.scrollRowToVisible(row) }
    }

    func writeWorkingFileClipboard(_ files: [URL], cut: Bool) {
        guard !files.isEmpty else { return }
        folderClipboard = nil
        let board = NSPasteboard.general
        board.clearContents()
        cutFilePasteboardChange = board.writeObjects(files.map { $0 as NSURL }) && cut ? board.changeCount : nil
    }

    func pasteWorkingFiles(into folder: URL, move: Bool = false) {
        let board = NSPasteboard.general
        let cut = cutFilePasteboardChange == board.changeCount
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? [])
            .compactMap { $0 as? URL }
        if batchTransfer(files, folder, move || cut, false), cut {
            cutFilePasteboardChange = nil
            board.clearContents()
        }
    }

    func stepCurrentTree(_ keyCode: UInt16, repeatKey: Bool) -> Bool {
        guard keyCode == 125 || keyCode == 126,
              valid, tree.selectedRowIndexes.count <= 1 else { return false }
        let currentRow = nodes[index].map { tree.row(forItem: $0) } ?? -1
        let delta = keyCode == 125 ? 1 : -1
        if treeMode != 1 {
            guard let selected = treeSelectedNodes().first?.index, selected == index,
                  (0..<tree.numberOfRows).contains(currentRow + delta) else { return false }
            if keyCode == 125, !repeatKey, !keepBeforeBrowsing() { return true }
            if !valid { index = visible.first ?? -1; show(); return true }
            return false
        }
        guard currentRow < 0 || treeSelectedNodes().first?.index != nil else { return false }

        let previous = index
        preserveTreeSelection = false
        move(delta, keepOnDeparture: keyCode == 125 && !repeatKey)
        if currentRow < 0, index == previous { syncTree() }
        return true
    }

    func treeTransferCommand(_ action: String) {
        guard !conversionInProgress else { return }
        let nodes = treeSelectedNodes()
        if action == "v", let clipboard = folderClipboard {
            guard nodes.count == 1, let parent = nodes.first.flatMap(treeTargetFolder),
                  clipboard.matches, acceptsFolderSelection(clipboard.folders, into: parent) else {
                operationError(fsText("Wähle ein zulässiges Jahres- oder Zeitraumverzeichnis als Ziel.",
                                      "Select an eligible year or date-range folder as destination."))
                return
            }
            if acceptFolderMove(clipboard.folders, into: parent, copies: !clipboard.move), clipboard.move {
                folderClipboard = nil
            }
            return
        }
        if ["x", "c"].contains(action), nodes.contains(where: { $0.index == nil }) {
            guard let year = dayURL, !nodes.isEmpty, nodes.allSatisfy({ $0.kind == .day }) else {
                operationError(fsText("Wähle ausschließlich Tagesverzeichnisse.", "Select day folders only."))
                return
            }
            let folders = nodes.compactMap { folderDragURL($0) }.filter { isTransferableDay($0, in: year) }
            guard folders.count == nodes.count else {
                operationError(fsText("Mindestens ein Tagesverzeichnis ist verriegelt oder nicht verfügbar.",
                                      "At least one day folder is locked or unavailable."))
                return
            }
            folderClipboard = FolderClipboard(folders: folders, move: action == "x")
            return
        }
        if action == "v", nodes.count == 1, let folder = nodes.first.flatMap(treeTargetFolder), isYearTarget(folder) {
            pasteWorkingFiles(into: folder)
            return
        }
        if action == "x" {
            let files = selectedWorkingFiles()
            if files.count == nodes.count { writeWorkingFileClipboard(files, cut: true) }
        } else {
            if action == "c" { folderClipboard = nil }
            finderShortcut(action)
        }
    }

    @objc func saveFolderClipboard(_ sender: NSMenuItem) {
        guard let folders = sender.representedObject as? [URL], let year = dayURL,
              !folders.isEmpty, folders.allSatisfy({ isTransferableDay($0, in: year) && treeSafeFolder($0) }) else { return }
        guard folders.allSatisfy({ !folderContainsLocks($0) }) else {
            operationError(fsText("Mindestens ein Tagesverzeichnis ist verriegelt.", "At least one day folder is locked."))
            return
        }
        folderClipboard = FolderClipboard(folders: folders, move: sender.tag == 1)
    }

    @objc func pasteFolderClipboard(_ sender: NSMenuItem) {
        guard let clipboard = folderClipboard, let parent = sender.representedObject as? URL else { return }
        guard clipboard.matches else { operationError(FolderMoveError.changed.localizedDescription); return }
        if acceptFolderMove(clipboard.folders, into: parent, copies: !clipboard.move), clipboard.move {
            folderClipboard = nil
        }
    }

    @objc func removeEmptyPeriod(_ sender: NSMenuItem) {
        guard let folder = sender.representedObject as? URL, let year = dayURL,
              isCustomYearFolder(folder, in: year), treeSafeFolder(folder), !folderContainsLocks(folder) else { return }
        let alert = NSAlert()
        alert.messageText = fsText("Leeren Zeitraumordner entfernen?", "Remove empty date-range folder?")
        alert.informativeText = folder.path
        alert.addButton(withTitle: fsText("Entfernen", "Remove"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return }
        defer { close(fd) }
        guard treeSafeFolder(folder), rmdir(folder.path) == 0 else {
            operationError(fsText("Der Ordner muss leer und sicher erreichbar sein.", "The folder must be empty and safely accessible."))
            return
        }
        treeNeedsReload = true
        syncTree()
    }

    @objc func treeEditMenu(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        if key == "undo" || key == "redo" { perform(key) }
        else { treeTransferCommand(key) }
    }

    func installTreeEditMenu(in menu: NSMenu) {
        let title = fsText("Bearbeiten", "Edit")
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let edit = NSMenu(title: title)
        root.submenu = edit
        menu.insertItem(root, at: min(1, menu.items.count))
        for (label, action, equivalent) in [
            (fsText("Rückgängig", "Undo"), "undo", "z"),
            (fsText("Wiederholen", "Redo"), "redo", "Z"),
            (fsText("Ausschneiden", "Cut"), "x", "x"),
            (fsText("Kopieren", "Copy"), "c", "c"),
            (fsText("Einsetzen", "Paste"), "v", "v"),
            (fsText("Umbenennen …", "Rename …"), "rename", "")
        ] {
            if action == "x" { edit.addItem(.separator()) }
            let item = edit.addItem(withTitle: label, action: #selector(treeEditMenu(_:)), keyEquivalent: equivalent)
            item.target = self
            item.representedObject = action
        }
        edit.addItem(.separator())
        let trash = edit.addItem(withTitle: fsText("In den Papierkorb legen", "Move to Trash"),
                                 action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "")
        trash.representedObject = "trash"
        trash.target = self
        let create = edit.addItem(withTitle: fsText("Neues Zeitraumverzeichnis …", "New Date-Range Folder …"),
                                  action: #selector(createYearFolder(_:)), keyEquivalent: "")
        create.target = self
        let day = edit.addItem(withTitle: fsText("Neues Tagesverzeichnis …", "New Day Folder …"),
                               action: #selector(createDayFolderFromSelection), keyEquivalent: "")
        day.target = self
        let period = edit.addItem(withTitle: fsText("Zeitraum aus Auswahl anlegen …", "New Date-Range Folder from Selection …"),
                                  action: #selector(createPeriodFromSelection), keyEquivalent: "n")
        period.target = self
        period.keyEquivalentModifierMask = [.control, .command]
        edit.addItem(withTitle: fsText("Alles auswählen", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let editingTitle = fsText("Bildbearbeitung", "Image Editing")
        let imageEditing = NSMenu(title: editingTitle)
        let editingItem = NSMenuItem(title: editingTitle, action: nil, keyEquivalent: "")
        editingItem.submenu = imageEditing
        edit.addItem(editingItem)
        for action in ["rotate", "horizontal", "vertical", "redeye", "perspective", "horizon",
                       "sharpen", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "convert", "frame"] {
            guard let command = commands.first(where: { $0.0 == action }) else { continue }
            let label = command.2.components(separatedBy: " · ").first ?? command.2
            let item = imageEditing.addItem(withTitle: label, action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "")
            item.representedObject = action
            item.target = self
        }
    }

    @objc func createDayFolderFromSelection() {
        let nodes = treeSelectedNodes()
        guard nodes.count <= 1, let year = dayURL else { return }
        let item = NSMenuItem()
        if let node = nodes.first, node.kind != .year {
            guard node.kind == .period, let folder = node.folder else { return }
            item.representedObject = folder
        } else {
            item.representedObject = year
        }
        createDayFolder(item)
    }

    func requestFolderRename(_ folder: URL) {
        guard !conversionInProgress, let year = dayURL, let kind = folderKind(folder, year: year),
              [.day, .period, .theme].contains(kind), treeSafeFolder(folder),
              let root = treeRoots.first, let node = treeNode(for: folder, below: root) else { return }
        let row = tree.row(forItem: node)
        guard row >= 0, let host = tree.window?.contentView else { return }
        tree.scrollRowToVisible(row)
        let day = kind == .day ? dateKey(folder.lastPathComponent, year: year.lastPathComponent) : nil
        let name = folder.lastPathComponent
        let description = day.map { name == $0 ? "" : String(name.dropFirst($0.count + 1)) } ?? name
        let editor = FolderNameEditor(frame: .zero)
        editor.identifier = NSUserInterfaceItemIdentifier("folder-inline-editor")
        editor.stringValue = description
        editor.isEditable = true
        editor.isSelectable = true
        editor.isBezeled = true
        editor.drawsBackground = true
        let rowView = tree.view(atColumn: 0, row: row, makeIfNecessary: false)
        let label = rowView?.subviews.compactMap { $0 as? NSTextField }.last
        let cell = label.map { $0.convert($0.bounds, to: tree) } ?? tree.frameOfCell(atColumn: 0, row: row)
        let prefix = day.map { $0 + "-" }
        let font = label?.font ?? editor.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        editor.font = font
        let inset = prefix.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 4 } ?? 0
        let rowFrame = tree.rect(ofRow: row)
        let textHeight = ceil(font.ascender - font.descender + font.leading)
        let height = max(rowFrame.height, ceil(editor.intrinsicContentSize.height), textHeight + 8)
        let visible = tree.visibleRect
        let right = min(visible.maxX, rowFrame.maxX) - 4
        let left = min(max(visible.minX + 4, cell.minX + inset), right - 1)
        let frame = NSRect(x: left, y: rowFrame.midY - height / 2, width: right - left, height: height)
        editor.frame = tree.convert(frame, to: host)
        editor.finish = { [weak self] value in
            guard let self, let value else { return }
            self.applyFolderDescription(value, to: folder, kind: kind, day: day)
        }
        editor.returnFocus = tree
        host.addSubview(editor, positioned: .above, relativeTo: nil)
        if tree.window?.isKeyWindow == true { editor.selectText(nil) }
    }

    private func applyFolderDescription(_ value: String, to folder: URL, kind: FolderRowKind, day: String?) {
        let description = value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        let name = day.map { description.isEmpty ? $0 : $0 + "-" + description } ?? description
        if kind == .theme {
            renameThemeFromTree(folder, to: name)
            return
        }
        guard name != folder.lastPathComponent else { return }
        let validDay = day.map { name == $0 || (name.hasPrefix($0 + "-") && validThemeName(String(name.dropFirst(6)))) } ?? false
        let validPeriod = kind == .period && isNamedYearFolder(name) && validThemeName(name)
            && !knownThemes.contains(where: { workNameKey($0) == workNameKey(name) })
        guard (validDay || validPeriod), name.utf8.count <= 255,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            operationError(fsText("Ungültiger Ordnername oder geändertes Datum.", "Invalid folder name or changed date."))
            return
        }
        let new = folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        guard let identity = workFolderIdentity(folder) else { return }
        let edit = FolderRenameEdit(old: folder, new: new, identity: identity)
        if renameFolder(edit, reverse: false) {
            undo.append(.folderRename(edit))
            redo.removeAll()
            refreshButtons()
        }
    }

    @objc func manageThemeFromTree(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { openThemeFolders(focusing: folder.lastPathComponent) }
    }

    @objc func renameTreeFolder(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { requestFolderRename(folder) }
    }

    func renameFolder(_ edit: FolderRenameEdit, reverse: Bool) -> Bool {
        let from = reverse ? edit.new : edit.old
        let to = reverse ? edit.old : edit.new
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return false }
        defer { close(fd) }
        guard treeSafeFolder(from), workFolderIdentity(from) == edit.identity,
              !folderLocks.skips(from.appendingPathComponent("probe")) else {
            operationError(FolderMoveError.changed.localizedDescription)
            return false
        }
        let path = comparisonPath(from)
        let updated = paths.map { file in
            let absolute = comparisonPath(file)
            guard absolute.hasPrefix(path + "/") else { return file }
            return to.appendingPathComponent(String(absolute.dropFirst(path.count + 1)))
        }
        let selected = updated.indices.contains(index) ? updated[index] : nil
        stopVideo()
        guard renamex_np(from.path, to.path, UInt32(RENAME_EXCL)) == 0 else {
            operationError(POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO).localizedDescription)
            return false
        }
        folderLocks.rename(from, to: to)
        refreshAfterFolderMove(paths: updated, selected: selected, reveal: to)
        selectFolders([to])
        return true
    }

}

private final class FolderNameEditor: NSTextField, NSTextFieldDelegate {
    var finish: ((String?) -> Void)?
    weak var returnFocus: NSView?

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        delegate = self
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.insertNewline(_:)) ||
              command == #selector(NSResponder.cancelOperation(_:)) else { return false }
        let value = command == #selector(NSResponder.insertNewline(_:)) ? textView.string : nil
        let callback = finish
        finish = nil
        window?.makeFirstResponder(returnFocus)
        removeFromSuperview()
        callback?(value)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        removeFromSuperview()
    }
}

extension Viewer {
    @objc func createPeriodFromSelection() {
        let selection = treeSelectedNodes()
        let folders = selection.compactMap(folderDragURL)
        guard !folders.isEmpty, folders.count == selection.count else { return }
        let item = NSMenuItem()
        item.representedObject = folders
        createYearFolder(item)
    }

    func selectVisibleMedia(_ sender: Any?) {
        let rows = IndexSet((0..<tree.numberOfRows).filter { (tree.item(atRow: $0) as? TreeNode)?.index != nil })
        tree.selectRowIndexes(rows, byExtendingSelection: false)
    }

    func addPeriodDestinations(to menu: NSMenu, for folders: [URL]) {
        guard let year = dayURL else { return }
        let title = fsText("Zu Zeitraum hinzufügen", "Add to Date-Range Folder")
        let submenu = NSMenu(title: title)
        for folder in workDirectories(year) where isCustomYearFolder(folder, in: year) && acceptsFolderSelection(folders, into: folder) {
            let item = submenu.addItem(withTitle: folder.lastPathComponent, action: #selector(moveDaysToMenuDestination(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = (folders, folder)
        }
        guard !submenu.items.isEmpty else { return }
        let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
    }

    @objc private func moveDaysToMenuDestination(_ item: NSMenuItem) {
        guard let (folders, destination) = item.representedObject as? ([URL], URL) else { return }
        _ = acceptFolderMove(folders, into: destination)
    }

    func addThemeDestinations(to menu: NSMenu, for files: [URL], count: Int) {
        guard let year = dayURL, !files.isEmpty, files.count == count,
              files.allSatisfy({ checkedMedia($0) && !folderLocks.skips($0) && !isThemeMedia($0, in: year) }) else { return }
        let title = fsText("In Sonderverzeichnis legen", "Move to Theme Folder")
        let submenu = NSMenu(title: title)
        for folder in workDirectories(year) where yearFolderKind(folder, in: year, themes: knownThemes) == .theme && canPlaceMedia(in: folder) {
            let name = folder.lastPathComponent
            let key = themeKeys.first { workNameKey($0.value) == workNameKey(name) }?.key
            let label = key.map { name + "  ⌥" + $0.uppercased() } ?? name
            let item = submenu.addItem(withTitle: label, action: #selector(moveFilesToThemeMenuDestination(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = (files, folder)
        }
        guard !submenu.items.isEmpty else { return }
        let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
    }

    @objc private func moveFilesToThemeMenuDestination(_ item: NSMenuItem) {
        guard let (files, destination) = item.representedObject as? ([URL], URL) else { return }
        _ = batchTransfer(files, destination, true, false)
    }

    private func renameThemeFromTree(_ folder: URL, to name: String) {
        guard let year = dayURL, name != folder.lastPathComponent else { return }
        let original = folder.lastPathComponent
        var rows = themeKeys.map { key, value in
            ThemeFolderRow(key: key, name: workNameKey(value) == workNameKey(original) ? name : value,
                           original: value, create: false)
        }
        if !rows.contains(where: { $0.original.map(workNameKey) == workNameKey(original) }) {
            rows.append(ThemeFolderRow(key: "", name: name, original: original, create: false))
        }
        do { try updateThemeFolders(rows, in: year) }
        catch { operationError(error.localizedDescription) }
    }
}
