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
