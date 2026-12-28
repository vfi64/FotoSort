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

    func selectFolders(_ folders: [URL], keepingPosition: Bool = false) {
        let selection = folders.map(WorkingPosition.Anchor.folder)
        let rows = rowsForSelection(selection)
        guard !rows.isEmpty else { return }
        preserveTreeSelection = true
        if keepingPosition, valid {
            selectTreeRows(selection, anchor: .file(paths[index]), preview: nil)
        } else {
            tree.selectRowIndexes(rows, byExtendingSelection: false)
        }
        tree.window?.makeFirstResponder(tree)
        lastWorkingAreaWasTree = true
        if let row = rows.first { tree.scrollRowToVisible(row) }
    }

    func writeWorkingFileClipboard(_ files: [URL], cut: Bool) {
        guard !files.isEmpty else { return }
        folderClipboard = nil
        let board = workingFilePasteboard
        board.clearContents()
        cutFilePasteboardChange = board.writeObjects(files.map { $0 as NSURL }) && cut ? board.changeCount : nil
    }

    func pasteWorkingFiles(into folder: URL, move: Bool = false) -> Bool {
        let board = workingFilePasteboard
        let cut = cutFilePasteboardChange == board.changeCount
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? [])
            .compactMap { $0 as? URL }
        let transferred = batchTransfer(files, folder, move || cut, false)
        if transferred, cut {
            cutFilePasteboardChange = nil
            board.clearContents()
        }
        return transferred
    }

    static func treeCommand(_ action: String) -> WorkingCommand? {
        switch action {
        case "x": return .clipboard(cut: true)
        case "c": return .clipboard(cut: false)
        case "v": return .paste(move: false)
        case "d": return .transfer(nil, move: false, duplicate: true)
        case "rename": return .rename
        default: return nil
        }
    }

    func treeTransferCommand(_ action: String) {
        if let command = Self.treeCommand(action) { runWorkingCommand(command, treeFocused: true) }
    }

    @objc func saveFolderClipboard(_ sender: NSMenuItem) {
        if let folders = sender.representedObject as? [URL] {
            runWorkingCommand(.clipboard(cut: sender.tag == 1), target: .folders(folders))
        }
    }

    @objc func pasteFolderClipboard(_ sender: NSMenuItem) {
        if let parent = sender.representedObject as? URL { runWorkingCommand(.paste(move: false), target: .destination(parent)) }
    }

    @objc func removeEmptyPeriod(_ sender: NSMenuItem) {
        if let folder = sender.representedObject as? URL { runWorkingCommand(.removeEmptyFolder, target: .destination(folder)) }
    }

    @objc func treeEditMenu(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        if let editor = clipboardTextEditor {
            switch key {
            case "x": editor.cut(sender); return
            case "c": editor.copy(sender); return
            case "v": editor.paste(sender); return
            default: break
            }
        }
        if photoFocus, canPastePhoto {
            switch key {
            case "x": photoSelectionCommand("cut"); return
            case "c": copyPhotoRegion(); return
            case "v": beginPhotoPaste(); return
            default: break
            }
        }
        if key == "undo" || key == "redo" { perform(key) }
        else if let command = Self.treeCommand(key) { runWorkingCommand(command) }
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
            (fsText("Duplizieren", "Duplicate"), "d", "d"),
            (fsText("Umbenennen", "Rename"), "rename", "\r")
        ] {
            if action == "x" { edit.addItem(.separator()) }
            let item = edit.addItem(withTitle: label, action: #selector(treeEditMenu(_:)), keyEquivalent: equivalent)
            item.target = self
            item.representedObject = action
            if action == "rename" { item.keyEquivalentModifierMask = [] }
        }
        edit.addItem(.separator())
        addTrashMenuItems(to: edit)
        let create = edit.addItem(withTitle: fsText("Neues Zeitraumverzeichnis …", "New Date-Range Folder …"),
                                  action: #selector(createYearFolder(_:)), keyEquivalent: "")
        create.target = self
        let day = edit.addItem(withTitle: fsText("Neues Tagesverzeichnis …", "New Day Folder …"),
                               action: #selector(createDayFolderFromSelection), keyEquivalent: "n")
        day.target = self
        day.keyEquivalentModifierMask = [.command, .shift]
        let period = edit.addItem(withTitle: fsText("Zeitraum aus Auswahl anlegen …", "New Date-Range Folder from Selection …"),
                                  action: #selector(createPeriodFromSelection), keyEquivalent: "n")
        period.target = self
        period.keyEquivalentModifierMask = [.control, .command]
        edit.addItem(withTitle: fsText("Alles auswählen", "Select All"),
                     action: #selector(selectPhotoOrText(_:)), keyEquivalent: "a").target = self
        addPhotoSessionItem(edit, name: "invert", title: fsText("Bildauswahl umkehren", "Invert Photo Selection"),
                            key: "i", modifiers: [.command, .shift])
        addPhotoSessionItem(edit, name: "save", title: fsText("Bildänderungen sichern …", "Save Photo Edits…"), key: "s")
        edit.addItem(.separator())
        let editingTitle = fsText("Bildbearbeitung", "Image Editing")
        let imageEditing = NSMenu(title: editingTitle)
        let editingItem = NSMenuItem(title: editingTitle, action: nil, keyEquivalent: "")
        editingItem.submenu = imageEditing
        edit.addItem(editingItem)
        addPhotoSessionItem(imageEditing, name: "fill", title: fsText("Farbeimer", "Paint Bucket"), key: "g", modifiers: [])
        addPhotoSessionItem(imageEditing, name: "foreground", title: fsText("Motiv auswählen", "Select Subject"), key: "k", modifiers: [])
        addPhotoSessionItem(imageEditing, name: "delete", title: fsText("Bildauswahl transparent machen", "Clear Photo Selection"),
                            key: "\u{8}", modifiers: [])
        addPhotoSessionItem(imageEditing, name: "crop", title: fsText("Auf Auswahl beschneiden", "Crop to Selection"))
        addPhotoSessionItem(imageEditing, name: "discard", title: fsText("Bildänderungen verwerfen", "Discard Photo Edits"))
        imageEditing.addItem(.separator())
        for action in ["rotate", "rotateClockwise", "horizontal", "vertical", "redeye", "perspective", "horizon",
                       "sharpen", "upscale", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "convert", "frame", "videoEdit"] {
            guard let command = commands.first(where: { $0.0 == action }) else { continue }
            let label = command.2
            let item = imageEditing.addItem(withTitle: label, action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "")
            item.representedObject = action
            item.target = self
        }
    }

    func dayCreationParent(for node: TreeNode) -> URL? {
        switch node.kind {
        case .year: return dayURL
        case .period: return node.folder
        case .day: return node.folder?.deletingLastPathComponent()
        default: return nil
        }
    }

    var dayCreationTarget: WorkingTarget? {
        switch workingAnchor {
        case .folder(let folder):
            if let year = dayURL, isTransferableDay(folder, in: year) {
                return .destination(folder.deletingLastPathComponent())
            }
            return .destination(folder)
        case .file(let file):
            guard let year = dayURL, let day = captureDayFolder(file, in: year, themes: knownThemes),
                  isTransferableDay(day, in: year) else { return dayURL.map(WorkingTarget.destination) }
            return .destination(day.deletingLastPathComponent())
        case .group, nil: return dayURL.map(WorkingTarget.destination)
        }
    }

    @objc func createDayFolderFromSelection() {
        guard let target = dayCreationTarget else { return }
        runWorkingCommand(.createDay, target: target)
    }

    @objc func duplicateDayFolder(_ item: NSMenuItem) {
        guard let folder = item.representedObject as? URL else { return }
        runWorkingCommand(.transfer(nil, move: false, duplicate: true), target: .folders([folder]))
    }

    func requestFileRename(_ file: URL) {
        guard !conversionInProgress, checkedMedia(file), let index = paths.firstIndex(of: file),
              let expected = try? EditFileIdentity(file) else { return }
        if treeDisplay == 0 { setTreeDisplay(1) }
        selectIndex(index)
        show()
        revealFolder(file.deletingLastPathComponent(), expand: true)
        guard let node = nodes[index] else { return }
        let suffix = "." + file.pathExtension
        openRenameEditor(for: node, value: file.deletingPathExtension().lastPathComponent, suffix: suffix) { [weak self] value in
            guard let self, let index = self.paths.firstIndex(of: file) else { throw FolderMoveError.changed }
            let name = try workingName(value, suffix: suffix)
            let to = file.deletingLastPathComponent().appendingPathComponent(name + suffix)
            guard to.path != file.path else { return }
            try self.commitFileRename(index, to: to, expected: expected)
            self.undo.append(.name(self.historyFile(index), file, to))
            self.redo.removeAll()
            self.selectIndex(index)
            self.show()
        }
    }

    func requestFolderRename(_ folder: URL) {
        guard !conversionInProgress, let year = dayURL, let kind = folderKind(folder, year: year),
              [.day, .period, .theme].contains(kind), treeSafeFolder(folder),
              let identity = workFolderIdentity(folder) else { return }
        if treeDisplay == 0 { setTreeDisplay(1) }
        revealFolder(folder)
        guard let root = treeRoots.first, let node = treeNode(for: folder, below: root) else { return }
        let day = kind == .day ? dateKey(folder.lastPathComponent, year: year.lastPathComponent) : nil
        let name = folder.lastPathComponent
        let description = day.map { name == $0 ? "" : String(name.dropFirst($0.count + 1)) }
            ?? (kind == .theme ? themeDisplayName(name) : name)
        let prefix = day.map { $0 + "-" } ?? (kind == .theme && hasThemeFolderPrefix(name) ? themeFolderPrefix : "")
        openRenameEditor(for: node, value: description, prefix: prefix) { [weak self] value in
            guard let self else { throw FolderMoveError.changed }
            let description = try workingName(value, prefix: prefix, acceptsEmpty: day != nil)
            let name = day.map { description.isEmpty ? $0 : $0 + "-" + description } ?? (prefix + description)
            guard name != folder.lastPathComponent else { return }
            if day == nil {
                guard isNamedYearFolder(description), validThemeName(description) else { throw WorkingNameError.invalid }
                if kind == .theme {
                    guard !existingThemeFolders(in: year, themes: self.knownThemes).contains(where: {
                        comparisonPath($0) != comparisonPath(folder)
                            && workNameKey(themeDisplayName($0.lastPathComponent)) == workNameKey(description)
                    }) else { throw WorkingNameError.occupied }
                } else {
                    guard !self.knownThemes.contains(where: { workNameKey($0) == workNameKey(name) })
                    else { throw WorkingNameError.occupied }
                }
            }
            let target = folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
            let edit = FolderRenameEdit(old: folder, new: target, identity: identity)
            try self.commitFolderRename(edit, reverse: false)
            self.undo.append(.folderRename(edit))
            self.redo.removeAll()
            self.refreshButtons()
        }
    }

    private func openRenameEditor(for node: TreeNode, value: String, prefix: String = "", suffix: String = "",
                                  finish: @escaping (String) throws -> Void) {
        let row = tree.row(forItem: node)
        guard row >= 0, let host = tree.window?.contentView else { return }
        host.subviews.compactMap { $0 as? FolderNameEditor }.forEach { $0.removeFromSuperview() }
        tree.scrollRowToVisible(row)
        let editor = FolderNameEditor(frame: .zero)
        editor.identifier = NSUserInterfaceItemIdentifier("folder-inline-editor")
        editor.stringValue = value
        editor.isEditable = true
        editor.isSelectable = true
        editor.isBezeled = true
        editor.drawsBackground = true
        let rowView = tree.view(atColumn: 0, row: row, makeIfNecessary: false)
        let label = rowView?.subviews.compactMap { $0 as? NSTextField }.last
        let cell = label.map { $0.convert($0.bounds, to: tree) } ?? tree.frameOfCell(atColumn: 0, row: row)
        let font = label?.font ?? editor.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        editor.font = font
        func textWidth(_ text: String) -> CGFloat {
            text.isEmpty ? 0 : ceil((text as NSString).size(withAttributes: [.font: font]).width) + 7
        }
        let rowFrame = tree.rect(ofRow: row)
        let textHeight = ceil(font.ascender - font.descender + font.leading)
        let height = max(rowFrame.height, ceil(editor.intrinsicContentSize.height), textHeight + 8)
        let visible = tree.visibleRect
        let leftEdge = max(visible.minX + 4, cell.minX)
        let rightEdge = min(visible.maxX, rowFrame.maxX) - 4
        let fixedWidth = min(textWidth(prefix) + textWidth(suffix), max(0, rightEdge - leftEdge - 55))
        let left = min(leftEdge + (prefix.isEmpty ? 0 : fixedWidth), rightEdge - 1)
        let right = max(left + 1, rightEdge - (suffix.isEmpty ? 0 : fixedWidth))
        let frame = NSRect(x: left, y: rowFrame.midY - height / 2, width: right - left, height: height)
        editor.frame = tree.convert(frame, to: host)
        if fixedWidth > 0 {
            let start = prefix.isEmpty ? right : leftEdge
            let fixed = NSTextField(labelWithString: prefix.isEmpty ? suffix : prefix)
            fixed.font = font
            fixed.textColor = .secondaryLabelColor
            fixed.drawsBackground = true
            fixed.backgroundColor = .controlBackgroundColor
            fixed.frame = tree.convert(NSRect(x: start, y: rowFrame.midY - textHeight / 2, width: fixedWidth, height: textHeight + 2), to: host)
            editor.fixedLabel = fixed
            host.addSubview(fixed, positioned: .above, relativeTo: nil)
        }
        editor.finish = finish
        editor.returnFocus = tree
        host.addSubview(editor, positioned: .above, relativeTo: nil)
        if tree.window?.isKeyWindow == true { editor.selectText(nil) }
    }

    @objc func manageThemeFromTree(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { openThemeFolders(focusing: themeDisplayName(folder.lastPathComponent)) }
    }

    @objc func renameTreeFolder(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { runWorkingCommand(.rename, target: .folders([folder])) }
    }

    func renameFolder(_ edit: FolderRenameEdit, reverse: Bool) -> Bool {
        do { try commitFolderRename(edit, reverse: reverse); return true }
        catch { operationError(error.localizedDescription); return false }
    }

    func commitFolderRename(_ edit: FolderRenameEdit, reverse: Bool, migratingTheme: Bool = false) throws {
        let from = reverse ? edit.new : edit.old
        let to = reverse ? edit.old : edit.new
        let fd = mediaLock()
        guard fd >= 0 else { throw WorkingNameError.busy }
        defer { close(fd) }
        guard let year = dayURL, treeSafeFolder(from), workFolderIdentity(from) == edit.identity,
              let kind = folderKind(from, year: year), [.day, .period, .theme].contains(kind) else {
            throw FolderMoveError.changed
        }
        if migratingTheme {
            guard kind == .theme, !folderContainsLocks(from), !folderContainsLocks(to) else {
                throw WorkingNameError.busy
            }
        }
        let path = comparisonPath(from)
        let updated = paths.map { file in
            let absolute = comparisonPath(file)
            guard absolute.hasPrefix(path + "/") else { return file }
            return to.appendingPathComponent(String(absolute.dropFirst(path.count + 1)))
        }
        let selected = updated.indices.contains(index) ? updated[index] : nil
        stopVideo()
        try renameWorkingEntry(from, to: to)
        do {
            if yearProject != nil {
                let state = try updateYearProject {
                    rebaseWorkingProjectPaths(&$0, using: [(from, to)], year: year)
                    if kind == .theme {
                        $0.themes = Set($0.themes.filter { workNameKey($0) != workNameKey(from.lastPathComponent) })
                        $0.themes.insert(to.lastPathComponent)
                    }
                }
                folderLocks.loadPortableNames(state)
            } else { folderLocks.rename(from, to: to) }
        } catch {
            do { try renameWorkingEntry(to, to: from) }
            catch { throw WorkingNameError.recovery }
            throw error
        }
        if kind == .theme {
            let oldName = themeDisplayName(from.lastPathComponent)
            let newName = themeDisplayName(to.lastPathComponent)
            if oldName != newName {
                themeKeys = themeKeys.mapValues { workNameKey($0) == workNameKey(oldName) ? newName : $0 }
                themePrefs.set(themeKeys, forKey: "keys")
                themePrefs.set(Array(locallyKnownThemes.union([newName])), forKey: "known")
                refreshHelp()
            }
        }
        refreshAfterFolderMove(paths: updated, selected: selected, reveal: to)
        selectFolders([to])
    }

}

private final class FolderNameEditor: NSTextField, NSTextFieldDelegate {
    var finish: ((String) throws -> Void)?
    weak var returnFocus: NSView?
    var fixedLabel: NSTextField?
    private var errorLabel: NSTextField?

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        delegate = self
        if superview == nil {
            errorLabel?.removeFromSuperview()
            fixedLabel?.removeFromSuperview()
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.insertNewline(_:)) ||
              command == #selector(NSResponder.cancelOperation(_:)) else { return false }
        do {
            if command == #selector(NSResponder.insertNewline(_:)) { try finish?(textView.string) }
            finish = nil
            window?.makeFirstResponder(returnFocus)
            removeFromSuperview()
        } catch {
            wantsLayer = true
            layer?.borderColor = NSColor.systemRed.cgColor
            layer?.borderWidth = 2
            errorLabel?.removeFromSuperview()
            let message = NSTextField(wrappingLabelWithString: error.localizedDescription)
            message.textColor = .systemRed
            message.drawsBackground = true
            message.backgroundColor = .controlBackgroundColor
            let errorHeight = max(20, message.fittingSize.height + 5)
            message.frame = NSRect(x: frame.minX, y: frame.minY - errorHeight,
                                   width: max(frame.width, 190), height: errorHeight)
            superview?.addSubview(message, positioned: .above, relativeTo: nil)
            errorLabel = message
            toolTip = error.localizedDescription
        }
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
        let folders = existingThemeFolders(in: year, themes: knownThemes)
        let names = Dictionary(grouping: folders) { workNameKey(themeDisplayName($0.lastPathComponent)) }
        for folder in folders where canPlaceMedia(in: folder) {
            let name = themeDisplayName(folder.lastPathComponent)
            let ambiguous = names[workNameKey(name)]?.count != 1
            let key = ambiguous ? nil : themeKeys.first { workNameKey($0.value) == workNameKey(name) }?.key
            let label = ambiguous ? folder.lastPathComponent : (key.map { name + "  ⌥" + $0.uppercased() } ?? name)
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
        runWorkingCommand(.placeInTheme(destination), target: .files(files))
    }
}
