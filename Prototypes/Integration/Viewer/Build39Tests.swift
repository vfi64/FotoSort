import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

func build39SelfTest(_ scenario: String) throws {
    let app = NSApplication.shared
    let fm = FileManager.default
    let year = URL(fileURLWithPath: try JSONDecoder().decode(String.self,
        from: Data(contentsOf: Bundle.main.url(forResource: "day", withExtension: "json")!)), isDirectory: true)
    func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw FolderMoveError.invalid(message) }
    }
    func photo(_ name: String) throws -> URL {
        let url = year.appendingPathComponent(name)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bitmap = CGContext(data: nil, width: 20, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        bitmap.setFillColor(red: 0.1, green: 0.5, blue: 0.8, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: 20, height: 12))
        let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, bitmap.makeImage()!, nil)
        try check(CGImageDestinationFinalize(writer), "create synthetic JPEG")
        return url
    }
    let a = try photo("01-02/A.jpg")
    let b = try photo("01-03/B.jpg")
    let period = year.appendingPathComponent("Reise", isDirectory: true)
    try fm.createDirectory(at: period, withIntermediateDirectories: false)
    let moved = period.appendingPathComponent("01-02/A.jpg")
    let viewer = Viewer([b, a])
    let tree = viewer.tree
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("build39"))
    tree.addTableColumn(column)
    tree.outlineTableColumn = column
    tree.allowsMultipleSelection = true
    tree.dataSource = viewer
    tree.delegate = viewer
    viewer.sidebar.frame = NSRect(x: 0, y: 0, width: 300, height: 420)
    viewer.sidebar.documentView = tree
    viewer.window.contentView?.addSubview(viewer.sidebar)
    viewer.treeDisplay = 1
    viewer.index = 1
    viewer.syncTree()
    var alerts = 0
    var nextResponse = NSApplication.ModalResponse.alertSecondButtonReturn
    let timer = Timer(timeInterval: 0.02, repeats: true) { _ in
        if app.modalWindow != nil { alerts += 1; app.stopModal(withCode: nextResponse) }
    }
    RunLoop.current.add(timer, forMode: .modalPanel)
    defer { timer.invalidate() }

    switch scenario {
    case "folder-orientation", "orientation-folder", "external-replacement":
        func moveDay() throws {
            nextResponse = .alertFirstButtonReturn
            try check(viewer.acceptFolderMove([a.deletingLastPathComponent()], into: period), "move test day")
            nextResponse = .alertSecondButtonReturn
            try check(fm.fileExists(atPath: moved.path), "moved JPEG is present")
        }
        if scenario == "orientation-folder" {
            viewer.orientPhoto(.rotateRight)
            try moveDay()
            viewer.history(true)
            viewer.history(true)
            viewer.history(false)
            let before = alerts
            viewer.history(false)
            try check(alerts == before && fm.fileExists(atPath: moved.path), "Redo must move the reoriented day")
        } else {
            try moveDay()
            if scenario == "external-replacement" {
                let content = try Data(contentsOf: moved)
                try content.write(to: moved, options: .atomic)
                let before = alerts
                viewer.history(true)
                try check(alerts > before && fm.fileExists(atPath: moved.path), "external replacement must still block folder Undo")
            } else {
                viewer.orientPhoto(.rotateRight)
                viewer.history(true)
                let before = alerts
                viewer.history(true)
                try check(alerts == before && fm.fileExists(atPath: a.path), "Undo must restore the day after Undo of rotation")
            }
        }
    case "trash-folder-history":
        nextResponse = .alertFirstButtonReturn
        try check(viewer.acceptFolderMove([a.deletingLastPathComponent()], into: period), "move a day before trashing its last file")
        nextResponse = .alertSecondButtonReturn
        viewer.removeWorkingFiles([moved])
        viewer.history(true)
        try check(fm.fileExists(atPath: moved.path), "restore the last file into the moved day")
        let before = alerts
        viewer.history(true)
        try check(fm.fileExists(atPath: a.path) && alerts == before, "restoring Trash must keep earlier folder Undo usable")
        viewer.history(false)
        viewer.history(false)
        try check(!fm.fileExists(atPath: moved.path), "Redo restores the folder move then again sends its file to Trash")
        viewer.history(true)
        viewer.history(true)
        try check(fm.fileExists(atPath: a.path), "a second Undo round trip keeps the folder history usable")
    case "trash":
        let contents = try Data(contentsOf: a)
        viewer.perform("trash")
        try check(alerts == 0 && !fm.fileExists(atPath: a.path), "Trash must move the working file without a dialog")
        try check(viewer.window.representedURL == b, "Trash must advance in tree order")
        viewer.history(true)
        try check(try Data(contentsOf: a) == contents, "Undo must restore the trashed working file")
        viewer.history(false)
        try check(!fm.fileExists(atPath: a.path), "Redo must trash the same file")
        viewer.history(true)
        try check(try Data(contentsOf: a) == contents, "second Undo must restore the same bytes")
    case "trash-collision", "trash-missing":
        viewer.perform("trash")
        guard case .trash(let edit) = viewer.undo.last else { throw FolderMoveError.changed }
        defer {
            if Viewer.HistoryFile.identity(of: edit.trash) == edit.identity { try? fm.removeItem(at: edit.trash) }
        }
        if scenario == "trash-collision" {
            try fm.createDirectory(at: a.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("new occupant".utf8).write(to: a)
        } else {
            try fm.removeItem(at: edit.trash)
        }
        viewer.history(true)
        try check(viewer.undo.isEmpty && viewer.redo.isEmpty && viewer.viewerStatusNotice != nil,
                  "missing or occupied restore is skipped with feedback")
        if scenario == "trash-collision" {
            try check(try Data(contentsOf: a) == Data("new occupant".utf8), "undo cannot overwrite a new file")
        }
    case "trash-batch":
        try check(viewer.transition(1, ReviewStatus.kept.rawValue), "prepare portable status")
        try storeOrigin(a, "2025/01-02")
        try viewer.flushProjectChanges()
        try check(removexattr(a.path, "local.fotosort.review", XATTR_NOFOLLOW) == 0, "exercise portable review fallback")
        let menu = NSMenu()
        viewer.addTrashMenuItems(to: menu, files: [a, b])
        guard let item = menu.items.first else { throw FolderMoveError.changed }
        _ = app.sendAction(item.action!, to: item.target, from: item)
        try check(!fm.fileExists(atPath: a.path) && !fm.fileExists(atPath: b.path) && alerts == 0, "multi-file context menu uses dialog-free Trash")
        viewer.history(true)
        try check(MediaReview.read(a).kept && savedOrigin(a) == "2025/01-02" && fm.fileExists(atPath: b.path),
                  "undo restores both files, backed-up review and origin")
    case "trash-mixed-key", "trash-mixed-menu", "trash-mixed-context":
        let second = try photo("01-02/C.jpg")
        let rejected = try photo("01-02/aussortiert/R.jpg")
        viewer.paths += [second, rejected]
        viewer.treeNeedsReload = true
        let paths = [a, second, rejected, b]
        let bytes = try paths.map { try Data(contentsOf: $0) }
        let folder = rejected.deletingLastPathComponent()
        for mode in [0, 1] {
            viewer.treeMode = mode
            viewer.syncTree()
            let rows = IndexSet((0..<tree.numberOfRows).filter { row in
                guard let node = tree.item(atRow: row) as? TreeNode else { return false }
                if node.folder?.path == folder.path { return true }
                return node.index.map { [a, second].contains(viewer.paths[$0]) } ?? false
            })
            try check(rows.count == 3, "two working files and their rejected folder are visible")
            tree.selectRowIndexes(rows, byExtendingSelection: false)
            viewer.window.makeFirstResponder(tree)
            viewer.lastWorkingAreaWasTree = true
            func key(_ code: UInt16, _ characters: String) {
                let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
                _ = viewer.handleViewerKey(event, responder: tree)
            }
            if scenario == "trash-mixed-key" {
                key(51, "\u{8}")
            } else {
                let menu: NSMenu
                if scenario == "trash-mixed-context" {
                    let rect = tree.rect(ofRow: rows.first!)
                    let point = tree.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil)
                    let event = NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [],
                        timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil, eventNumber: 0,
                        clickCount: 1, pressure: 1)!
                    guard let context = viewer.treeContext(event) else {
                        throw FolderMoveError.invalid("mixed selection must offer Move to Trash")
                    }
                    menu = context
                } else {
                    menu = NSMenu()
                    viewer.addTrashMenuItems(to: menu)
                }
                let item = menu.items.first { $0.action == #selector(Viewer.trashMenuAction(_:)) && !$0.isAlternate }
                guard let item else { throw FolderMoveError.invalid("missing Move to Trash") }
                try check(viewer.validateMenuItem(item), "Move to Trash is enabled for selected files")
                viewer.trashMenuAction(item)
            }
            try check(alerts == 0 && !fm.fileExists(atPath: a.path) && !fm.fileExists(atPath: second.path),
                      "mixed selection must move both explicitly marked files")
            try check(fm.fileExists(atPath: rejected.path) && fm.fileExists(atPath: b.path),
                      "the marked folder and the unselected files stay intact")
            try check(viewer.window.representedURL == b || viewer.window.representedURL == rejected,
                      "the cursor and preview move to an available file")
            key(6, "z")
            try check(try paths.map { try Data(contentsOf: $0) } == bytes,
                      "one Command-Z restores both working files with their original bytes")
            try check(alerts == 0 && [a, second].contains(viewer.window.representedURL),
                      "undo is dialog-free and previews one of the restored files")
        }
    case "trash-permanent":
        nextResponse = .alertFirstButtonReturn
        viewer.trashReviewSelection(permanently: true)
        try check(alerts == 1 && fm.fileExists(atPath: a.path), "cancel preserves the file")
        nextResponse = .alertSecondButtonReturn
        viewer.trashReviewSelection(permanently: true)
        try check(alerts == 2 && !fm.fileExists(atPath: a.path) && viewer.undo.isEmpty, "confirmed permanent deletion has no Undo")
    case "rename-menu":
        let menu = NSMenu()
        viewer.installTreeEditMenu(in: menu)
        let item = menu.items.compactMap(\.submenu).flatMap(\.items).first { $0.representedObject as? String == "rename" }!
        _ = app.sendAction(item.action!, to: item.target, from: item)
        let editors = viewer.window.contentView?.subviews.compactMap { $0 as? NSTextField }
            .filter { $0.identifier?.rawValue == "folder-inline-editor" }
        try check(alerts == 0 && editors?.count == 1, "Edit → Rename must open the inline editor")
        let field = editors![0]
        let input = NSTextView()
        input.string = "/ungültig"
        _ = field.delegate?.control?(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        try check(field.superview != nil && field.toolTip == WorkingNameError.invalid.localizedDescription, "invalid input stays open")
        input.string = "a"
        _ = field.delegate?.control?(field, textView: input, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        let renamed = a.deletingLastPathComponent().appendingPathComponent("a.jpg")
        try check(field.superview == nil && viewer.window.representedURL == renamed, "case-only rename stays on the working photo")
        viewer.history(true)
        try check(viewer.window.representedURL == a, "Undo restores spelling")
        viewer.history(false)
        try check(viewer.window.representedURL == renamed, "Redo restores the new spelling")
    case "rename-backup":
        try check(viewer.transition(1, ReviewStatus.kept.rawValue), "prepare reviewed file")
        try viewer.flushProjectChanges()
        try check(removexattr(a.path, "local.fotosort.review", XATTR_NOFOLLOW) == 0, "remove review attribute")
        let renamed = a.deletingLastPathComponent().appendingPathComponent("Grüße.jpg")
        let typed = "Gru\u{308}ße"
        try check(try workingName(typed) == "Grüße", "canonical composition of Unicode")
        try viewer.commitFileRename(1, to: renamed)
        try check(viewer.reviewStatus(renamed) == .kept && viewer.reviewBackup(for: a) == nil,
                  "rename carries the portable review without relying on the xattr")
    case "viewport-shortcuts":
        viewer.picture.frame = NSRect(x: 0, y: 0, width: 260, height: 190)
        viewer.picture.image = NSImage(size: NSSize(width: 520, height: 380))
        func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags,
                 _ responder: NSResponder) -> NSEvent? {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            return viewer.handleViewerKey(event, responder: responder)
        }
        try check(key(24, "=", .command, viewer.picture) == nil && viewer.picture.zoom > 1, "Command-plus zooms at image focus")
        let position = viewer.picture.pan
        try check(key(124, "", .shift, viewer.picture) != nil && viewer.picture.pan == position,
                  "Shift-arrow does not pan at image focus")
        try check(key(124, "", .option, viewer.picture) == nil && viewer.picture.pan != position,
                  "Option-arrow pans a zoomed image")
        try check(key(29, "0", .command, tree) == nil && viewer.picture.zoom == 1 && viewer.picture.pan == .zero,
                  "Command-zero fits the image even with tree focus")
        try check(key(125, "", .shift, tree) == nil &&
                  Set(viewer.selectedWorkingFiles()) == Set([a, b]) && viewer.workingAnchor == .file(a) &&
                  viewer.window.representedURL == b && viewer.picture.pan == .zero,
                  "Shift-Down extends the tree selection without panning and previews the added file")
    case "editor-geometry":
        let suite = "local.fotosort.Build39Frame." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        guard let screen = NSScreen.main else { throw FolderMoveError.changed }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let placement = EditorWindowFrame(window, kind: "test", defaults: defaults)
        try check(window.frame == screen.visibleFrame, "editor first opens within the complete usable screen")
        let smaller = screen.visibleFrame.insetBy(dx: 65, dy: 45)
        window.setFrame(smaller, display: false)
        placement.save(window)
        _ = EditorWindowFrame(window, kind: "test", defaults: defaults)
        try check(window.frame == smaller, "editor reopens at its saved size and position")
        defaults.set(NSStringFromRect(smaller.offsetBy(dx: 100_000, dy: 0)), forKey: "EditorFrame.test")
        _ = EditorWindowFrame(window, kind: "test", defaults: defaults)
        try check(window.frame == screen.visibleFrame, "off-screen frames fall back to the current display")
    default:
        throw FolderMoveError.invalid("unknown build 39 scenario")
    }
    print("BUILD 39 PASS \(scenario)")
}
