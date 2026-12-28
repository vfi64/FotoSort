import AppKit
import ImageIO
import UniformTypeIdentifiers

func treeScenarioSelfTest(_ scenario: String, treeMode: Int) throws {
    func check(_ passes: Bool, _ message: String) throws {
        guard passes else {
            throw NSError(domain: "TreeScenario", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }
    try check([0, 1].contains(treeMode), "Unsupported tree mode: \(treeMode)")
    let fm = FileManager.default
    let manifest = Bundle.main.url(forResource: "day", withExtension: "json")!
    let year = URL(fileURLWithPath: try JSONDecoder().decode(String.self, from: Data(contentsOf: manifest)),
                   isDirectory: true)
    func path(_ relative: String) -> URL { year.appendingPathComponent(relative) }
    func folder(_ relative: String) throws {
        try fm.createDirectory(at: path(relative), withIntermediateDirectories: true)
    }
    var originals: [URL] = []
    func media(_ relative: String) throws -> URL {
        let url = path(relative)
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
                                      bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let color = NSColor(deviceRed: CGFloat(originals.count) / 32, green: 0.4, blue: 0.7, alpha: 1)
        for y in 0..<8 { for x in 0..<8 { bitmap.setColor(color, atX: x, y: y) } }
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
        originals.append(url)
        return url
    }
    let keys = ["f": "Familie", "s": "Schule", "g": "Garten"]
    themePrefs.setVolatileDomain(["keys": keys, "known": [String]()], forName: UserDefaults.argumentDomain)
    themeKeys = keys
    var days = ["01-02", "01-03", "01-04", "Reise/01-05", "Reise/01-06"]
    if scenario == "folder-range-selection" { days.append("Sommer/02-01") }
    for day in days { try folder(day + "/aussortiert") }
    for special in ["Andere-Jahre", "Datum_unbekannt", "Familie", "Schule", "Garten"] { try folder(special) }
    let first = try media("01-02/A.png")
    let second = try media("01-02/B.png")
    let successor = try media("01-02/C.png")
    let preview = try media("Familie/Vorschau.png")
    let locked = try media("01-03/Gesperrt.png")
    for day in days {
        _ = try media(day + "/aussortiert/R.png")
        if day != "01-02" {
            _ = try media(day + "/X.png")
            _ = try media(day + "/Y.png")
        }
    }
    for special in ["Andere-Jahre", "Datum_unbekannt", "Schule", "Garten"] { _ = try media(special + "/D.png") }
    let restored = path("01-02/aussortiert/R.png")
    let nextRejected = try media("01-02/aussortiert/S.png")
    let day = path("01-02")
    let last = path("Reise/01-06/Y.png")
    let returnMenu = scenario.hasPrefix("menu-return")
    let returning = returnMenu || scenario.hasPrefix("option-return")
    let themeMenu = scenario.hasPrefix("menu-theme")
    let assigning = themeMenu || ["option-single", "option-selection", "option-picture"].contains(scenario)
    let pictureFocus = ["space-picture", "space-filter-picture", "option-picture"].contains(scenario)
    let filtered = ["space-filter", "space-filter-picture", "space-folder-click"].contains(scenario)
    let folderUndo = scenario == "space-folder-undo"
    let trash = scenario.hasPrefix("trash-")
    let trashFiltered = scenario == "trash-filtered" || scenario == "trash-context"

    let returnA = returning ? try media("Familie/Kopie-A.png") : preview
    let returnB = returning ? try media("Familie/Kopie-B.png") : preview
    if returning {
        for file in [returnA, returnB, preview] { try storeOrigin(file, "2025/01-02") }
    }
    let start: URL
    let expected: URL?
    let changed: [URL]
    switch scenario {
    case "filter-hidden-anchor":
        start = second; expected = successor; changed = []
    case "trash-filtered":
        start = second; expected = path("01-04/Y.png"); changed = [second, successor, path("01-04/X.png")]
    case "trash-context":
        start = second; expected = path("01-04/X.png"); changed = [second, successor]
    case "trash-menu", "trash-kept":
        start = second; expected = successor; changed = [second]
    case "trash-outside":
        start = second; expected = second; changed = [first, successor]
    case "trash-last":
        start = last; expected = path("Reise/01-06/X.png"); changed = [last]
    case "trash-rejected":
        start = restored; expected = nextRejected; changed = [restored]
    case "selection-rules", "folder-range-selection", "day-duplicate", "empty-folder-confirmation", "position-history", "theme-migration":
        start = first; expected = first; changed = []
    case "space-successor", "space-picture":
        start = first; expected = second; changed = [first]
    case "space-next-day":
        start = successor; expected = path("01-04/X.png"); changed = [successor]
    case "space-last":
        start = last; expected = path("Reise/01-06/X.png"); changed = [last]
    case "space-restore":
        start = restored; expected = nextRejected; changed = [restored]
    case "space-filter", "space-filter-picture", "space-folder-click":
        start = first; expected = nil; changed = [first]
    case "space-multiple":
        start = first; expected = successor; changed = [first, second]
    case "space-sparse-with-anchor", "menu-reject-sparse", "toolbar-reject-sparse":
        start = first; expected = second; changed = [first, successor]
    case "space-sparse-without-anchor":
        start = second; expected = second; changed = [first, successor]
    case "space-folder-undo":
        start = first; expected = nil; changed = [first, second]
    case "option-selection":
        start = preview; expected = preview; changed = [first, second]
    case "option-single":
        start = preview; expected = preview; changed = [first]
    case "option-picture":
        start = first; expected = second; changed = [first]
    case "menu-theme-single":
        start = preview; expected = preview; changed = [first]
    case "menu-theme-multiple":
        start = preview; expected = preview; changed = [first, second]
    case "option-return", "menu-return-single":
        start = preview; expected = preview; changed = [returnA]
    case "option-return-multiple", "menu-return-multiple":
        start = path("Schule/D.png"); expected = start; changed = [returnA, returnB]
    default:
        throw NSError(domain: "TreeScenario", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Unknown scenario: \(scenario)"])
    }
    let leading = [first, successor, locked, preview, second]
    let input = folderUndo ? [second, restored, first, nextRejected]
        : leading + originals.filter { !leading.contains($0) }.reversed()
    let originalBytes = try originals.map { try Data(contentsOf: $0) }
    func inventory(_ files: [URL]) throws -> [Data: Int] {
        try Dictionary(grouping: files.map { try Data(contentsOf: $0) }, by: { $0 }).mapValues(\.count)
    }
    let before = try inventory(input)
    try check(before.count == input.count, "Fixture images must have distinct contents")
    let app = NSApplication.shared
    let viewer = Viewer(input)
    if filtered {
        for file in originals where file != first && viewer.reviewStatus(file) == .unreviewed {
            try check(viewer.transition(input.firstIndex(of: file)!, ReviewStatus.kept.rawValue),
                      "Fixture must mark other files as reviewed")
        }
        viewer.mode = ReviewFilter.unreviewed.rawValue
    }
    if trashFiltered {
        viewer.mode = ReviewFilter.unreviewed.rawValue
    }
    if scenario == "trash-kept" {
        for file in [preview, first, second, successor] {
            try check(viewer.transition(input.firstIndex(of: file)!, ReviewStatus.kept.rawValue), "Mark the trash fixture as reviewed")
        }
        viewer.mode = ReviewFilter.kept.rawValue
    }
    viewer.folderLocks.toggle(path("01-03"))
    if scenario == "space-last" || scenario == "trash-last" {
        viewer.folderLocks.toggle(path("Datum_unbekannt"))
    }
    let originalStatuses = originals.map { viewer.reviewStatus($0) }
    let tree = viewer.tree
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("scenario"))
    tree.addTableColumn(column)
    tree.outlineTableColumn = column
    tree.allowsMultipleSelection = true
    tree.dataSource = viewer
    tree.delegate = viewer
    viewer.sidebar.frame = NSRect(x: 0, y: 0, width: 260, height: 360)
    viewer.sidebar.documentView = tree
    viewer.window.contentView?.addSubview(viewer.sidebar)
    viewer.treeMode = treeMode
    viewer.index = input.firstIndex(of: start)!
    viewer.syncTree()
    if pictureFocus { viewer.window.contentView?.addSubview(viewer.picture) }
    let responder: NSView = pictureFocus ? viewer.picture : tree
    try check(viewer.window.makeFirstResponder(responder) && viewer.window.firstResponder === responder,
              "Fixture must focus the requested working area")
    // A test window can own a responder without becoming the system key window.
    viewer.lastWorkingAreaWasTree = !pictureFocus
    func selected() -> [URL] {
        viewer.treeSelectedNodes().compactMap { $0.index.map { viewer.paths[$0] } }
    }
    func runCommand(_ invoke: () throws -> Void) throws -> String? {
        var warning: String?
        let timer = Timer(timeInterval: 0.03, repeats: true) { _ in
            guard let window = app.modalWindow else { return }
            func labels(_ view: NSView) -> [String] {
                (view as? NSTextField).map { [$0.stringValue] } ?? view.subviews.flatMap(labels)
            }
            warning = window.contentView.map(labels)?.joined(separator: " / ") ?? "Unexpected modal alert"
            app.stopModal(withCode: .alertSecondButtonReturn)
        }
        RunLoop.current.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        try invoke()
        return warning
    }
    func press(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = [],
               typed: String? = nil, repeated: Bool = false) throws -> String? {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                     windowNumber: viewer.window.windowNumber, context: nil,
                                     characters: typed ?? characters, charactersIgnoringModifiers: characters,
                                     isARepeat: repeated, keyCode: code)!
        return try runCommand {
            try check(viewer.handleViewerKey(event, responder: viewer.window.firstResponder) == nil,
                      "Viewer must consume the synthetic key")
        }
    }
    let order = viewer.visible.map { viewer.paths[$0] }
    try check(!order.contains(locked), "Fixture must skip the locked day")
    if !filtered && !folderUndo && !trashFiltered {
        try check(order.firstIndex(of: preview)! < order.firstIndex(of: first)! &&
                  order.firstIndex(of: second) == order.firstIndex(of: first).map { $0 + 1 },
                  "Fixture must diverge from input order")
    } else if filtered {
        try check(order == [first], "Fixture must expose exactly one unreviewed photo")
    }
    if scenario == "space-last" {
        try check(order.last == last, "Fixture must place the starting image last, got \(order.last?.path ?? "none")")
    }
    if ["space-multiple", "space-sparse-with-anchor", "space-sparse-without-anchor",
        "menu-reject-sparse", "toolbar-reject-sparse"].contains(scenario) || folderUndo || assigning || returning || pictureFocus && !filtered {
        viewer.revealFolder(returning ? path("Familie") : day, expand: true)
        let selection = pictureFocus ? [second] : changed
        let rows = selection.map { tree.row(forItem: viewer.nodes[input.firstIndex(of: $0)!]) }
        try check(rows.allSatisfy { $0 >= 0 }, "Fixture must expose the selected files")
        tree.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
        // Selecting a single row updates the preview. Restore the deliberate mismatch.
        viewer.index = input.firstIndex(of: start)!
        viewer.preserveTreeSelection = true
        viewer.show()
        try check(Set(selected()) == Set(selection) && viewer.window.representedURL == start,
                  "Fixture must retain the intended selection and preview")
    } else {
        try check(selected() == [start], "Fixture must start on the expected file")
    }

    if trash {
        let anchor = WorkingPosition.Anchor.file(start)
        viewer.selectTreeRows(changed.map(WorkingPosition.Anchor.file), anchor: anchor, preview: anchor)
        let warning: String?
        if scenario == "trash-kept" { viewer.invalidateNavigation() }
        switch scenario {
        case "trash-context", "trash-menu":
            let menu = NSMenu()
            viewer.addTrashMenuItems(to: menu, files: scenario == "trash-context" ? changed : nil)
            let item = menu.items[0]
            warning = try runCommand {
                try check(app.sendAction(item.action!, to: item.target, from: item), "Trash menu item must run")
            }
        default:
            warning = try press(51, "\u{8}", .command)
        }
        try check(warning == nil && changed.allSatisfy { !fm.fileExists(atPath: $0.path) }, "Move to Trash without an alert")
        try check(viewer.window.representedURL == expected && selected() == expected.map { [$0] },
                  "Preview and cursor must stay together at \(expected?.path ?? "no file"), got \(viewer.window.representedURL?.path ?? "no file")")
        _ = try press(6, "z", .command)
        let afterUndo = try inventory(viewer.paths)
        try check(afterUndo == before, "Undo restores every original file")
        _ = try press(6, "z", [.command, .shift])
        try check(changed.allSatisfy { !fm.fileExists(atPath: $0.path) }, "Redo removes the same files")
        _ = try press(6, "z", .command)
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "position-history" {
        _ = try press(125, "\u{f701}")
        _ = try press(125, "\u{f701}", repeated: true)
        _ = try press(125, "\u{f701}", repeated: true)
        let end = viewer.window.representedURL
        let reviewed = viewer.reviewStatus(first)
        let undoCount = viewer.undo.count
        try check(end?.deletingLastPathComponent() != day && end != first, "Repeats browse beyond the starting day")
        _ = try press(5, "5", [.command, .option], typed: "[")
        try check(viewer.window.representedURL == first && selected() == [first],
                  "One Back restores the start of repeated browsing")
        viewer.window.contentView?.addSubview(viewer.picture)
        try check(viewer.window.makeFirstResponder(viewer.picture), "Use preview focus for Forward")
        _ = try press(30, "]", .command)
        try check(viewer.window.representedURL == end && viewer.reviewStatus(first) == reviewed && viewer.undo.count == undoCount,
                  "Forward restores the preview without editing or registering Undo")
        _ = try press(33, "[", .command)
        _ = try press(125, "\u{f701}")
        _ = try press(30, "]", .command)
        try check(viewer.window.representedURL == second, "New browsing clears Forward")
        let writing = NSTextView()
        let bracket = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                       timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil,
                                       characters: "[", charactersIgnoringModifiers: "[", isARepeat: false, keyCode: 33)!
        try check(viewer.handleViewerKey(bracket, responder: writing) === bracket, "Text editing receives its own keystrokes")
        viewer.perform("last")
        guard let far = viewer.window.representedURL else { throw FolderMoveError.changed }
        try fm.removeItem(at: second)
        viewer.paths.removeAll { $0 == second }
        viewer.selectTreeRows([.file(far)], anchor: .file(far), preview: .file(far))
        _ = try press(33, "[", .command)
        try check(viewer.window.representedURL == first, "Back skips a deleted entry and restores an older live position")
        viewer.perform("last")
        viewer.filter(ReviewFilter.unreviewed.rawValue)
        _ = try press(33, "[", .command)
        try check(viewer.window.representedURL == far, "Back skips reviewed entries under the unreviewed filter")
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "theme-migration" {
        try folder("SD-Schule")
        viewer.folderLocks.toggle(path("Garten"))
        let suite = "FotoSort.Migration." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        var dialogs = 0
        var defaultButton: String?
        func attempt(_ response: NSApplication.ModalResponse, opening: Bool) {
            var captured: NSWindow?
            let timer = Timer(timeInterval: 0.02, repeats: true) { _ in
                guard let window = app.modalWindow, window !== captured else { return }
                if captured == nil { defaultButton = window.defaultButtonCell?.title }
                dialogs += 1
                let choice = captured == nil ? response : .alertFirstButtonReturn
                captured = window
                app.stopModal(withCode: choice)
            }
            RunLoop.main.add(timer, forMode: .modalPanel)
            defer { timer.invalidate() }
            viewer.offerThemeMigration(onOpening: opening, preferences: preferences)
        }
        attempt(.alertFirstButtonReturn, opening: true)
        try check(defaultButton == fsText("Später", "Later") && fm.fileExists(atPath: preview.path),
                  "Later is the default and keeps legacy directories")
        attempt(.alertFirstButtonReturn, opening: true)
        try check(dialogs == 1, "An opening prompt appears once per year")
        attempt(.alertSecondButtonReturn, opening: false)
        let migrated = path("SD-Familie/Vorschau.png")
        try check(fm.fileExists(atPath: migrated.path) && fm.fileExists(atPath: path("Schule/D.png").path)
                    && fm.fileExists(atPath: path("SD-Schule").path) && fm.fileExists(atPath: path("Garten/D.png").path)
                    && themeKeys["f"] == "Familie",
                  "Confirmed migration preserves metadata and skips colliding and locked directories")
        try check(viewer.yearProject?.themes.contains("SD-Familie") == true, "Persist physical theme names")
        viewer.selectTreeRows([.file(first)], anchor: .file(first), preview: .file(first))
        _ = try press(3, "f", .option)
        let moved = path("SD-Familie/A.png")
        try check(fm.fileExists(atPath: moved.path) && savedOrigin(moved) == "2025/01-02", "Option shortcut uses migrated directory")
        viewer.selectTreeRows([.file(moved)], anchor: .file(moved), preview: .file(moved))
        _ = try press(51, "\u{8}", .option)
        try check(fm.fileExists(atPath: first.path), "Option-Delete returns a file to its original day")
        viewer.history(true)
        viewer.history(true)
        viewer.history(true)
        try check(fm.fileExists(atPath: preview.path) && viewer.yearProject?.themes.contains("Familie") == true
                    && themeKeys["f"] == "Familie", "Undo restores the original folder name and shortcut")

        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "filter-hidden-anchor" {
        for file in [preview, successor] {
            try check(viewer.transition(viewer.paths.firstIndex(of: file)!, ReviewStatus.kept.rawValue),
                      "Keep two photos on either side of the working position")
        }
        viewer.filter(ReviewFilter.kept.rawValue)
        try check(viewer.window.representedURL.map(comparisonPath) == comparisonPath(successor),
                  "The filter must continue below the hidden working position")
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "folder-range-selection" {
        for (one, two) in [("Reise", "Sommer"), ("Familie", "Schule")] {
            let anchor = WorkingPosition.Anchor.folder(path(one))
            let other = WorkingPosition.Anchor.folder(path(two))
            viewer.selectTreeRows([anchor], anchor: anchor, preview: anchor)
            guard let row = viewer.rowsForSelection([other]).first else {
                try check(false, "Fixture must expose folder " + two)
                return
            }
            try check(viewer.modifyTreeSelection(row, extending: false) && tree.selectedRowIndexes.count == 2,
                      "Command-click adds the second folder: " + two)
            _ = try press(125, "\u{f701}")
            try check(tree.selectedRowIndexes.count == 1 && viewer.workingAnchor != anchor,
                      "Down clears the folder selection and moves the working position: " + two)
        }
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "selection-rules" {
        func row(_ file: URL) -> Int { tree.row(forItem: viewer.nodes[viewer.paths.firstIndex(of: file)!]) }
        try check(viewer.modifyTreeSelection(row(second), extending: false) &&
                  selected() == [first, second] && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == second, "Command adds a file and previews it while retaining the anchor")
        try check(viewer.modifyTreeSelection(row(first), extending: false) &&
                  selected() == [second] && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == first, "Removing the anchor from the selection still previews it")
        viewer.treeNeedsReload = true
        viewer.syncTree()
        try check(selected() == [second] && viewer.workingAnchor == .file(first), "Reload retains the exact selected row and anchor")
        _ = try press(53, "\u{1b}")
        _ = try press(125, "\u{f701}", .shift)
        _ = try press(125, "\u{f701}", .shift)
        try check(selected() == [first, second, successor] && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == successor, "Shift-arrow extends the range and previews its new end")
        _ = try press(126, "\u{f700}", .shift)
        try check(selected() == [first, second] && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == second, "Shift-arrow shrinks the range and previews its new end")
        let folderRow = tree.row(forItem: viewer.treeNode(for: day, below: viewer.treeRoots[0]))
        try check(viewer.modifyTreeSelection(folderRow, extending: false) && selected() == [first, second],
                  "Command cannot add a day folder to a file selection")
        let point = tree.convert(NSPoint(x: 120, y: tree.rect(ofRow: row(successor)).midY), to: nil)
        let event = NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                                       windowNumber: viewer.window.windowNumber, context: nil,
                                       eventNumber: 1, clickCount: 1, pressure: 1)!
        let context = viewer.treeContext(event)
        try check(context?.items.contains(where: { $0.title == fsText("Aussortieren", "Reject") }) == true &&
                  selected() == [successor] && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == successor, "Right-click selects the target and offers Reject while retaining the anchor")
        viewer.selectVisibleMedia(nil)
        try check(selected() == order && viewer.workingAnchor == .file(first) &&
                  viewer.window.representedURL == successor, "Select All follows the filter and leaves anchor and preview in place")
        _ = try press(53, "\u{1b}")
        try check(selected() == [first] && viewer.window.representedURL == first, "Escape restores the working row and its preview")
        _ = try press(125, "\u{f701}")
        try check(selected() == [second] && viewer.workingAnchor == .file(second) &&
                  viewer.window.representedURL == second && viewer.reviewStatus(first) == .kept,
                  "Down reviews the departed file and moves selection, anchor and preview together")
        _ = try press(126, "\u{f700}", .shift)
        _ = try press(126, "\u{f700}", .shift)
        try check(viewer.window.representedURL == nextRejected, "Shift-arrow extends upwards")
        _ = try press(125, "\u{f701}", .shift)
        try check(viewer.window.representedURL == first && selected() == [first, second], "Shrink an upward range")
        _ = try press(125, "\u{f701}", .shift)
        _ = try press(125, "\u{f701}", .shift)
        try check(viewer.window.representedURL == successor && selected() == [second, successor]
                    && viewer.workingAnchor == .file(second), "Grow the range past its anchor in the other direction")

        _ = try press(125, "\u{f701}")
        try check(selected() == [successor] && viewer.workingAnchor == .file(successor),
                  "A plain arrow steps from the working file and clears the range")
        let currentDay = WorkingPosition.Anchor.folder(path("01-04"))
        let otherDays = [WorkingPosition.Anchor.folder(day), .folder(path("Reise/01-05"))]
        viewer.selectTreeRows([currentDay] + otherDays, anchor: currentDay, preview: currentDay)
        _ = try press(125, "\u{f701}")
        try check(viewer.treeSelectedNodes().count == 1 && viewer.workingAnchor == otherDays[1],
                  "A plain arrow steps to the next day and clears the selected days")

        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "day-duplicate" {
        func createDay(_ name: String) throws {
            let timer = Timer(timeInterval: 0.02, repeats: true) { _ in
                func field(in view: NSView) -> NSTextField? {
                    if let text = view as? NSTextField, text.isEditable { return text }
                    return view.subviews.lazy.compactMap { field(in: $0) }.first
                }
                guard let content = app.modalWindow?.contentView, let input = field(in: content) else { return }
                input.stringValue = name
                app.stopModal(withCode: .alertFirstButtonReturn)
            }
            RunLoop.main.add(timer, forMode: .modalPanel)
            defer { timer.invalidate() }
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                                         timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil,
                                         characters: "N", charactersIgnoringModifiers: "N", isARepeat: false, keyCode: 45)!
            try check(viewer.handleViewerKey(event, responder: tree) == nil, "Command-Shift-N opens the day dialog")
        }
        let marker = fsText("-Kopie", "-Copy")
        let anchor = WorkingPosition.Anchor.folder(day)
        try check(viewer.transition(viewer.paths.firstIndex(of: first)!, ReviewStatus.kept.rawValue), "Mark original reviewed")
        viewer.selectTreeRows([anchor], anchor: anchor, preview: anchor)
        try check(viewer.dayCreationTarget == .destination(year), "A new day is created beside the working day")
        try createDay("02-23")
        try check(isWorkingDirectory(path("02-23")), "A new day is saved in the year")
        viewer.selectTreeRows([anchor], anchor: anchor, preview: anchor)
        _ = try press(2, "d", .command)
        let copy = path("01-02" + marker + "/A.png")
        try check(fm.fileExists(atPath: copy.path) && viewer.reviewStatus(copy) == .kept,
                  "Command-D duplicates the day with review status")
        _ = try press(6, "z", .command)
        try check(!fm.fileExists(atPath: copy.path) && fm.fileExists(atPath: first.path), "Undo removes only the duplicate")
        _ = try press(6, "z", [.command, .shift])
        try check(fm.fileExists(atPath: copy.path), "Redo restores the duplicate")
        viewer.selectTreeRows([anchor], anchor: anchor, preview: anchor)
        _ = try press(2, "d", .command)
        try check(fm.fileExists(atPath: path("01-02" + marker + "-2/A.png").path), "A second duplicate gets a free name")
        let nested = WorkingPosition.Anchor.folder(path("Reise/01-05"))
        viewer.selectTreeRows([nested], anchor: nested, preview: nested)
        try check(viewer.dayCreationTarget == .destination(path("Reise")), "New days follow the period of the working day")
        try createDay("02-24")
        try check(isWorkingDirectory(path("Reise/02-24")), "A new day is saved inside the period")
        viewer.selectTreeRows([nested], anchor: nested, preview: nested)
        _ = try press(2, "d", .command)
        try check(fm.fileExists(atPath: path("Reise/01-05" + marker + "/X.png").path), "A day can be duplicated inside a period")
        let period = WorkingPosition.Anchor.folder(path("Reise"))
        viewer.selectTreeRows([period], anchor: period, preview: period)
        _ = try press(2, "d", .command)
        try check(viewer.viewerStatusNotice == fsText("Wähle genau ein Tagesverzeichnis zum Duplizieren.", "Select one day folder to duplicate."),
                  "Period duplication explains the supported selection")
        try check(viewer.workingCommandBlock(.transfer(nil, move: false, duplicate: true),
                                             target: .folders([path("01-03")])) != nil, "A locked day cannot be duplicated")
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    if scenario == "empty-folder-confirmation" {
        let empty = path("08-22")
        try fm.createDirectory(at: empty, withIntermediateDirectories: false)
        var defaultTitle: String?
        func attempt(_ response: NSApplication.ModalResponse) {
            let timer = Timer(timeInterval: 0.02, repeats: true) { _ in
                guard let window = app.modalWindow else { return }
                defaultTitle = window.defaultButtonCell?.title
                app.stopModal(withCode: response)
            }
            RunLoop.main.add(timer, forMode: .modalPanel)
            defer { timer.invalidate() }
            viewer.runWorkingCommand(.removeEmptyFolder, target: .destination(empty))
        }
        attempt(.alertFirstButtonReturn)
        try check(defaultTitle == fsText("Abbrechen", "Cancel") && fm.fileExists(atPath: empty.path),
                  "The default button must cancel and preserve an empty folder")
        attempt(.alertSecondButtonReturn)
        try check(!fm.fileExists(atPath: empty.path), "Only the explicit action removes the folder")
        print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
        return
    }

    let warning: String?
    if scenario == "menu-reject-sparse" {
        let menu = NSMenu()
        viewer.installReviewMenu(in: menu)
        let item = menu.items.compactMap(\.submenu).flatMap(\.items).first { $0.representedObject as? String == "reject" }!
        try check(viewer.validateMenuItem(item), "The Review menu must enable Reject for selected files")
        warning = try runCommand {
            try check(app.sendAction(item.action!, to: item.target, from: item), "The Review menu action must run")
        }
    } else if scenario == "toolbar-reject-sparse" {
        let button = NSButton()
        button.identifier = NSUserInterfaceItemIdentifier("switchState")
        warning = try runCommand { viewer.clicked(button) }
    } else if themeMenu || returnMenu {
        let point = tree.convert(NSPoint(x: 120, y: tree.rect(ofRow: tree.selectedRow).midY), to: nil)
        let event = NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                                       windowNumber: viewer.window.windowNumber, context: nil,
                                       eventNumber: 1, clickCount: 1, pressure: 1)!
        let items = viewer.treeContext(event)?.items ?? []
        let item = returnMenu ? items.first { $0.action == #selector(Viewer.returnSelectedThemes(_:)) }
            : items.compactMap(\.submenu).flatMap(\.items).first { $0.title.hasPrefix("Familie") }
        try check(item?.action != nil, "The selected files must have the requested context menu action")
        warning = try runCommand {
            try check(app.sendAction(item!.action!, to: item!.target, from: item), "The theme menu action must run")
        }
    } else if assigning {
        warning = try scenario == "option-picture" ? press(1, "s", .option, typed: "ß") : press(3, "f", .option, typed: "ƒ")
    } else if returning {
        warning = try press(51, "\u{7f}", .option)
    } else {
        warning = try press(49, " ")
    }
    try check(warning == nil, "The command unexpectedly showed an alert: \(warning ?? "")")
    for file in changed {
        let destination: URL
        if assigning {
            let theme = scenario == "option-picture" ? "Schule" : "Familie"
            destination = path(theme + "/" + file.lastPathComponent)
            try check(savedOrigin(destination) == "2025/01-02", "The move must preserve its original date")
        } else if returning || scenario == "space-restore" {
            destination = day.appendingPathComponent(file.lastPathComponent)
        } else {
            destination = file.deletingLastPathComponent().appendingPathComponent("aussortiert/" + file.lastPathComponent)
        }
        try check(!fm.fileExists(atPath: file.path) && fm.fileExists(atPath: destination.path),
                  "The command must move \(file.lastPathComponent) to \(destination.deletingLastPathComponent().lastPathComponent)")
        if !assigning && !returning {
            let expectedStatus: ReviewStatus = scenario == "space-restore" ? .kept : .rejected
            try check(viewer.reviewStatus(destination) == expectedStatus, "The review status must match the new location")
        }
    }
    if assigning || returning {
        try check(fm.fileExists(atPath: preview.path) && fm.fileExists(atPath: path("01-02/B.png").path) == !changed.contains(second),
                  "The shortcut must leave unselected files alone")
    }
    if let expected {
        let expectedPath = comparisonPath(expected)
        try check(selected().map(comparisonPath) == [expectedPath] &&
                  viewer.valid && comparisonPath(viewer.paths[viewer.index]) == expectedPath &&
                  viewer.window.representedURL.map(comparisonPath) == expectedPath,
                  "Selection and preview must both show \(expected.path); selected \(selected().map(\.path))")
        if assigning || returning {
            let deadline = Date().addingTimeInterval(2)
            while viewer.picture.image == nil && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            func redComponent(_ image: CGImage?) -> CGFloat? {
                guard let image else { return nil }
                return NSBitmapImageRep(cgImage: image).colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB)?.redComponent
            }
            let expectedRed = redComponent(photoThumbnail(expected, maxSize: viewer.quality))
            let shownRed = redComponent(viewer.picture.image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let matches = shownRed.flatMap { shown in expectedRed.map { abs(shown - $0) < 0.01 } }
            try check(matches == true, "The preview must render the image selected by the cursor")
        }
    } else {
        try check(viewer.mode == (filtered ? ReviewFilter.unreviewed.rawValue : ReviewFilter.all.rawValue) && !viewer.valid &&
                  viewer.picture.image == nil && viewer.window.representedURL == nil &&
                  viewer.treeSelectedNodes().first?.folder.map(comparisonPath) == comparisonPath(day),
                  "The filter must stay active with the day selected and the preview empty")
    }
    if scenario == "space-folder-click" {
        let other = path("01-04")
        viewer.revealFolder(other, select: true)
        viewer.treeNeedsReload = true
        viewer.syncTree()
        try check(viewer.treeSelectedNodes().first?.folder.map(comparisonPath) == comparisonPath(other) && !viewer.valid,
                  "Refreshing the tree must retain the user's empty folder selection")
    }
    if treeMode == 1 && scenario == "space-next-day" {
        try check(viewer.treeNode(for: day, below: viewer.treeRoots[0]).map { !tree.isItemExpanded($0) } == true &&
                  viewer.treeNode(for: path("01-04"), below: viewer.treeRoots[0]).map { tree.isItemExpanded($0) } == true,
                  "Current view must close the previous day and expand the next one")
    }
    try check(try inventory(viewer.paths) == before, "Operation must preserve all image contents")
    let undoWarning = try press(6, "z", .command)
    try check(undoWarning == nil, "Undo unexpectedly showed an alert: \(undoWarning ?? "")")
    try check(try originals.map { try Data(contentsOf: $0) } == originalBytes &&
              Set(viewer.paths.map(comparisonPath)) == Set(input.map(comparisonPath)),
              "Undo must restore all original file locations and contents")
    try check(originals.map { viewer.reviewStatus($0) } == originalStatuses, "Undo must restore the review statuses")
    if folderUndo {
        try check(viewer.valid && selected().map(comparisonPath) == [comparisonPath(first)],
                  "Undo must show the first restored photo in tree order")
    }
    if filtered && scenario != "space-folder-click" {
        try check(viewer.mode == ReviewFilter.unreviewed.rawValue && viewer.valid &&
                  selected().map(comparisonPath) == [comparisonPath(first)],
                  "Undo must show the restored unreviewed photo under F4 (\(scenario), mode \(viewer.mode), selected \(selected().map(\.lastPathComponent)))")
    }
    print("TREE SCENARIO PASS \(scenario) treeMode=\(treeMode)")
}

func folderMoveSelfTest() throws {
    try workingPositionMatrix()
    let fm = FileManager.default
    let scratch = fm.temporaryDirectory.appendingPathComponent("FotoSort-folder-tests-" + UUID().uuidString).resolvingSymlinksInPath()
    let root = scratch.appendingPathComponent("2026", isDirectory: true)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: scratch) }
    let first = root.appendingPathComponent("01-01")
    let second = root.appendingPathComponent("01-02")
    let source = first.appendingPathComponent("Sommer")
    let target = second.appendingPathComponent("Sommer")
    let inner = source.appendingPathComponent("Unter")
    for dir in [inner, target] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
    let incoming = source.appendingPathComponent("Foto.jpg")
    let current = target.appendingPathComponent("Foto.jpg")
    let nested = inner.appendingPathComponent("Detail.jpg")
    let unique = target.appendingPathComponent("Foto_1.jpg")
    try Data("neu".utf8).write(to: incoming)
    try Data("alt".utf8).write(to: current)
    try Data("detail".utf8).write(to: nested)
    try Data("vorhanden".utf8).write(to: unique)
    func check(_ ok: Bool, _ label: String) throws {
        guard ok else { throw FolderMoveError.invalid(label) }
        print("FOLDER MOVE PASS \(label)")
    }
    func value(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }
    func plan(_ resolve: (URL, URL) -> FolderConflictDecision?) throws -> FolderMove {
        try FolderMove.prepare(source, into: second, year: root, checkFile: { _ in }, resolve: resolve)!
    }
    let cancelled = try FolderMove.prepare(source, into: second, year: root, checkFile: { _ in }, resolve: { _, _ in nil })
    try check(cancelled == nil && value(incoming) == "neu" && value(current) == "alt", "cancel before changes")
    do {
        _ = try FolderMove.prepare(source, into: second, year: root, checkFile: { _ in throw FolderMoveError.invalid("date") }, resolve: { _, _ in .replace })
        throw FolderMoveError.invalid("date veto ignored")
    } catch FolderMoveError.invalid(let label) where label == "date" { }
    try check(value(incoming) == "neu" && value(current) == "alt", "date veto before changes")
    let keep = try plan { _, _ in .keepBoth }
    try keep.apply()
    let extra = target.appendingPathComponent("Foto_2.jpg")
    try check(value(current) == "alt" && value(unique) == "vorhanden" && value(extra) == "neu" && !fm.fileExists(atPath: source.path), "keep both and nested move")
    try keep.undo()
    try check(value(incoming) == "neu" && value(nested) == "detail" && value(extra) == nil, "undo keep both")
    let replace = try plan { _, _ in .replace }
    try replace.apply()
    try check(value(current) == "neu" && value(target.appendingPathComponent("Unter/Detail.jpg")) == "detail", "replace and merge")
    try replace.undo()
    try check(value(current) == "alt" && value(incoming) == "neu" && value(nested) == "detail", "undo restores replaced file")
    try replace.apply()
    try check(value(current) == "neu" && value(incoming) == nil, "redo replaces again")
    try Data("extern".utf8).write(to: current)
    do { try replace.undo(); throw FolderMoveError.invalid("external modification ignored") }
    catch FolderMoveError.changed { }
    try check(value(current) == "extern" && !fm.fileExists(atPath: source.path), "undo protects external edit")
    let undated = root.appendingPathComponent("Datum_unbekannt")
    let foreign = root.appendingPathComponent("Andere-Jahre")
    try fm.createDirectory(at: undated, withIntermediateDirectories: false)
    try fm.createDirectory(at: foreign, withIntermediateDirectories: false)
    for bucket in [undated, foreign] {
        do { _ = try FolderMove.prepare(target, into: bucket, year: root, checkFile: { _ in }, resolve: { _, _ in .replace }); throw FolderMoveError.invalid("misclassified dates") }
        catch FolderMoveError.unsafe { }
        try check(mayMoveBetweenWorkingAreas(bucket.appendingPathComponent("abc"), bucket, year: root), "permits moves within an established date category")
    }
    try check(!mayMoveBetweenWorkingAreas(undated.appendingPathComponent("abc"), first, year: root), "preserves the unknown-date category")
    let link = second.appendingPathComponent("Link")
    try fm.createSymbolicLink(at: link, withDestinationURL: target)
    do { _ = try FolderMove.prepare(target, into: link, year: root, checkFile: { _ in }, resolve: { _, _ in .replace }); throw FolderMoveError.invalid("symlink accepted") }
    catch FolderMoveError.unsafe { }
    var groups = DayGroups()
    groups.place(["01-01", "01-02"], in: "Sommer")
    let one = TreeNode("01-01", folder: first)
    let two = TreeNode("01-02", folder: second)
    let grouped = groups.arranged([one, two])
    try check(grouped.count == 1 && grouped[0].children.map(\.folder) == [first, second], "day group preserves working paths")
    groups.place(["01-02"], in: "Reise")
    try check(groups.arranged([one,two]).map(\.title) == ["Sommer", "Reise"], "day belongs to a single group")
    let event = root.appendingPathComponent("Sommerferien")
    let date = event.appendingPathComponent("07-04")
    let rejected = date.appendingPathComponent("aussortiert")
    try fm.createDirectory(at: rejected, withIntermediateDirectories: true)
    let photo = rejected.appendingPathComponent("Test.jpg")
    let returned = root.appendingPathComponent("07-04/aussortiert/Test.jpg")
    try Data("aussortiert".utf8).write(to: photo)
    let moveDay = try FolderMove.prepare(date, into: root, year: root, checkFile: { _ in }, resolve: { _, _ in .keepBoth })!
    try moveDay.apply()
    try check(value(returned) == "aussortiert" && value(photo) == nil, "whole day returned to year, including rejected photos")
    try moveDay.undo()
    try check(value(photo) == "aussortiert" && value(returned) == nil, "whole day undo")
    let copied = root.appendingPathComponent("Ferien")
    try fm.createDirectory(at: copied, withIntermediateDirectories: false)
    let copiedPhoto = copied.appendingPathComponent("07-04/aussortiert/Test.jpg")
    let copyDay = try FolderMove.prepare(date, into: copied, year: root, copies: true, checkFile: { _ in }, resolve: { _, _ in .keepBoth })!
    try copyDay.apply()
    try check(value(copiedPhoto) == "aussortiert" && value(photo) == "aussortiert", "copy preserves whole day and source")
    try copyDay.undo()
    try check(value(copiedPhoto) == nil && value(photo) == "aussortiert", "undo copy preserves source")
    try copyDay.apply()
    try check(value(copiedPhoto) == "aussortiert", "redo whole-day copy")
    let merged = try FolderMove.prepare(date, into: copied, year: root, copies: true, checkFile: { _ in }, resolve: { _, _ in .keepBoth })!
    try merged.apply()
    let duplicate = copiedPhoto.deletingLastPathComponent().appendingPathComponent("Test_1.jpg")
    try check(value(duplicate) == "aussortiert" && value(photo) == "aussortiert", "copy merges and keeps both")
    try merged.undo()
    try check(value(duplicate) == nil && value(copiedPhoto) == "aussortiert", "undo copy merge restores target")
    try fm.createDirectory(at: root.appendingPathComponent("2018"), withIntermediateDirectories: false)
    let calendar = root.appendingPathComponent("2018")
    let archive = root.appendingPathComponent("Archiv")
    let workspace = root.appendingPathComponent("Sichtung")
    try fm.createDirectory(at: archive, withIntermediateDirectories: false)
    try fm.createDirectory(at: workspace, withIntermediateDirectories: false)
    let year = workspace.appendingPathComponent("2018")
    try fm.createDirectory(at: year, withIntermediateDirectories: false)
    try check(safeWorkYear(year, workspace, archive) && !safeWorkYear(calendar, workspace, archive), "only direct safe year")
    do {
        _ = try makeYearFolder("Nur-im-projekt", in: year, themes: ["Nur-im-projekt"])
        throw FolderMoveError.invalid("reserved theme name accepted")
    } catch WorkingNameError.occupied { }
    let trip = try makeYearFolder("Sommerferien", in: year, themes: [])
    try check(workDirectories(year).contains(where: { comparisonPath($0) == comparisonPath(trip) }) &&
              (try? fm.contentsOfDirectory(atPath: trip.path).isEmpty) == true, "new empty folder directly in year")
    do {
        _ = try makeYearFolder("Sommerferien", in: year, themes: [])
        throw FolderMoveError.invalid("existing date-range folder name accepted")
    } catch WorkingNameError.occupied { }
    for invalid in ["aussortiert", "07-04", "sd-Test", "x/y", "x:y", ".versteckt"] {
        do {
            _ = try makeYearFolder(invalid, in: year, themes: [])
            throw FolderMoveError.invalid("invalid folder name accepted: \(invalid)")
        } catch WorkingNameError.invalid { }
    }
    try check(workDirectories(year).map(\.lastPathComponent) == ["Sommerferien"], "duplicate and invalid names leave tree unchanged")
    let day = trip.appendingPathComponent("07-04")
    try fm.createDirectory(at: day, withIntermediateDirectories: false)
    try check(captureDayFolder(day.appendingPathComponent("Foto.jpg"), in: year).map(comparisonPath) == comparisonPath(day),
              "nested date identified")
    try check(groupedDayLocations(in: year)["07-04"]?.first.map(comparisonPath) == comparisonPath(day),
              "import finds nested day")
    let suite = "FotoSort.GroupedDayTests." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    var locks = FolderLocks(root: year, defaults: prefs)
    locks.toggle(trip)
    try check(FolderLocks(root: year, defaults: prefs).skips(day.appendingPathComponent("Foto.jpg")), "named folder lock covers its days after reload")
    let named = year.appendingPathComponent("05-29-Himmelfahrt")
    try fm.createDirectory(at: named, withIntermediateDirectories: false)
    let namedFile = named.appendingPathComponent("Wanderung.jpg")
    try Data("Himmelfahrt".utf8).write(to: namedFile)
    try check(dateKey(named.lastPathComponent, year: "2018") == "05-29", "day name preserves capture date")
    try check(yearFolderKind(named, in: year, themes: []) == .day &&
              captureDayFolder(namedFile, in: year).map(comparisonPath) == comparisonPath(named),
              "named day is recognized in the tree")
    let next = year.appendingPathComponent("07-06")
    try fm.createDirectory(at: next, withIntermediateDirectories: false)
    let nextFile = next.appendingPathComponent("Reise.jpg")
    try Data("Reise".utf8).write(to: nextFile)
    let destinations = try [named, next].map { source in
        try FolderMove.prepare(source, into: trip, year: year, copies: true, checkFile: { _ in },
                               resolve: { _, _ in .keepBoth })!
    }
    let batch = try FolderMoveBatch(destinations)
    let changed = trip.appendingPathComponent("07-06")
    try fm.createDirectory(at: changed, withIntermediateDirectories: false)
    do {
        try batch.execute(reverse: false)
        throw FolderMoveError.unsafe
    } catch FolderMoveError.changed { }
    try check(value(namedFile) == "Himmelfahrt" && !fm.fileExists(atPath: destinations[0].destination.path), "batch checks every target before the first copy")
    try fm.removeItem(at: changed)
    try batch.execute(reverse: false)
    try check(value(destinations[0].destination.appendingPathComponent("Wanderung.jpg")) == "Himmelfahrt" &&
              value(destinations[1].destination.appendingPathComponent("Reise.jpg")) == "Reise",
              "batch copies two whole days")
    try batch.execute(reverse: true)
    try check(destinations.allSatisfy { !fm.fileExists(atPath: $0.destination.path) }, "one undo restores the entire batch")
    try batch.execute(reverse: false)
    try check(periodTitle(trip, days: ["07-06", "05-29", "07-04"]) == "05-29-until-07-06-Sommerferien",
              "period title uses earliest and latest days")
    try check(periodTitle(trip, days: ["07-06", "05-29"], connector: "bis") == "05-29-bis-07-06-Sommerferien",
              "German period display uses bis")
    let legacy = year.appendingPathComponent("07-13-bis-20-Gasthaus-Saegfeiler")
    try fm.createDirectory(at: legacy.appendingPathComponent("07-13"), withIntermediateDirectories: true)
    try check(yearFolderKind(legacy, in: year, themes: []) == .period &&
              periodTitle(legacy, days: ["07-13"]) == "07-13-Gasthaus-Saegfeiler", "keeps legacy range folders recognizable")
    let topicRow = TreeNode("Enkel", kind: .theme)
    let emptyRow = TreeNode("Sommerreise", kind: .period)
    let periodRow = TreeNode("Sommerferien", kind: .period); periodRow.sortDate = "07-02"
    let june = TreeNode("06-02", kind: .day); june.sortDate = "06-02"
    let july = TreeNode("07-12", kind: .day); july.sortDate = "07-12"
    let order = orderedYearRows([july, periodRow, emptyRow, june, topicRow], arrange: { $0 })
    try check(order.map(\.title) == ["Enkel", "", "Sommerreise", "06-02", "Sommerferien", "07-12"],
              "theme section, empty periods and dated periods have the agreed order")
    print("FOLDER MOVE SELFTEST PASS")
}


func treeOperationsSelfTest() throws {
    let fm = FileManager.default
    let app = NSApplication.shared
    guard let manifest = Bundle.main.url(forResource: "day", withExtension: "json"),
          let path = try? JSONDecoder().decode(String.self, from: Data(contentsOf: manifest)) else {
        throw NSError(domain: "TreeOperations", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing test application manifest"])
    }
    let year = URL(fileURLWithPath: path, isDirectory: true)
    func url(_ relative: String) -> URL { year.appendingPathComponent(relative) }
    func check(_ condition: Bool, _ label: String) throws {
        guard condition else {
            throw NSError(domain: "TreeOperations", code: 1, userInfo: [NSLocalizedDescriptionKey: label])
        }
        print("TREE OPERATIONS PASS " + label)
    }
    func fixture(_ relative: String, _ value: String) throws -> URL {
        let path = url(relative)
        try fm.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(value.utf8).write(to: path)
        return path
    }
    func answer(_ responses: [NSApplication.ModalResponse], applyConflictToAll: Bool = false, _ action: () -> Void) {
        var pending = responses
        let tick = Timer(timeInterval: 0.06, repeats: true) { _ in
            guard let window = app.modalWindow else { return }
            guard !pending.isEmpty else { app.stopModal(withCode: .alertSecondButtonReturn); return }
            if applyConflictToAll && pending.count == 1 {
                func checkbox(in view: NSView) -> NSButton? {
                    if let button = view as? NSButton,
                       button.title == fsText("Für alle Namenskonflikte anwenden", "Apply to all file name conflicts") {
                        return button
                    }
                    return view.subviews.lazy.compactMap(checkbox(in:)).first
                }
                window.contentView.flatMap(checkbox(in:))?.state = .on
            }
            app.stopModal(withCode: pending.removeFirst())
        }
        RunLoop.current.add(tick, forMode: .modalPanel)
        defer { tick.invalidate() }
        action()
    }
    let first = try fixture("07-02/Fahrt.jpg", "first")
    let rejected = try fixture("07-02/aussortiert/Unscharf.jpg", "rejected")
    let later = try fixture("07-06/Wanderung.jpg", "later")
    let oldTheme = try fixture("Familie/Bestand.jpg", "theme")
    let foreign = try fixture("Andere-Jahre/Aelter.jpg", "foreign")
    let period = try makeYearFolder("Sommerferien", in: year, themes: [])
    let empty = try makeYearFolder("Winterferien", in: year, themes: [])
    let viewer = Viewer([first, rejected, later, oldTheme])
    viewer.workingFilePasteboard = NSPasteboard.withUniqueName()
    defer { viewer.workingFilePasteboard.releaseGlobally() }
    let settings = UserDefaults.standard
    settings.set(["Zoom"], forKey: "sharedHidden")
    viewer.loadLayout()
    try check(viewer.hiddenGroups == ["Zoom", "Vorschauqualität"], "preview quality hidden by default, preserving other settings")
    settings.set(["Zoom"], forKey: "sharedHidden")
    viewer.loadLayout()
    try check(viewer.hiddenGroups == ["Zoom"], "explicitly visible preview quality stays visible")
    let tree = viewer.tree
    tree.frame = NSRect(x: 0, y: 0, width: 400, height: 600)
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("folder-test"))
    tree.addTableColumn(column)
    tree.outlineTableColumn = column
    tree.allowsMultipleSelection = true
    tree.dataSource = viewer
    tree.delegate = viewer
    viewer.treeMode = 0
    viewer.treePresentation = FileTreePresentation()
    viewer.window.contentView?.addSubview(tree)
    viewer.syncTree()
    let menu = NSMenu()
    viewer.installTreeEditMenu(in: menu)
    try check(menu.items.flatMap { $0.submenu?.items ?? [] }.contains {
        $0.action == #selector(Viewer.createYearFolder(_:))
    }, "Edit menu creates a date-range folder in the open year")
    let rootPoint = tree.convert(NSPoint(x: 120, y: tree.rect(ofRow: 0).midY), to: nil)
    let contextClick = NSEvent.mouseEvent(with: .rightMouseDown, location: rootPoint, modifierFlags: [],
                                           timestamp: 0, windowNumber: viewer.window.windowNumber,
                                           context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    try check(viewer.treeContext(contextClick)?.items.contains {
        $0.action == #selector(Viewer.createYearFolder(_:)) && $0.isEnabled
    } == true, "year context menu creates a date-range folder")
    let hdr = NSButton()
    viewer.buttons["hdr"] = hdr
    let imageRows = IndexSet([0, 1].compactMap { viewer.nodes[$0].map { tree.row(forItem: $0) } }.filter { $0 >= 0 })
    tree.selectRowIndexes(imageRows, byExtendingSelection: false)
    try check(imageRows.count == 2 && hdr.isEnabled, "HDR toolbar action enables for a photo selection")
    try check(Set(viewer.photoComparisonSelection ?? []) == Set([first, rejected]), "compare selected photo identities")
    tree.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    try check(!hdr.isEnabled, "HDR toolbar action disables for a year row")
    try check(viewer.photoComparisonSelection == nil, "year row cannot be compared")
    let day = first.deletingLastPathComponent()
    let last = later.deletingLastPathComponent()
    let root = viewer.treeRoots[0]
    func node(_ folder: URL) -> TreeNode? { viewer.treeRoots.first.flatMap { viewer.treeNode(for: folder, below: $0) } }

    try check(root.children.map(\.displayTitle) == ["Familie", "", "Sommerferien", "Winterferien", "Andere-Jahre", "07-02", "07-06"],
              "theme divider and empty periods")
    for (folder, description) in [(day, ""), (period, "Sommerferien"), (oldTheme.deletingLastPathComponent(), "Familie")] {
        let item = NSMenuItem()
        item.representedObject = folder
        viewer.renameTreeFolder(item)
        guard let editor = viewer.window.contentView?.subviews.compactMap({ $0 as? NSTextField }).first(where: { $0.identifier?.rawValue == "folder-inline-editor" && $0.isEditable }) else {
            throw FolderMoveError.invalid("Folder rename did not install an inline editor for \(folder.lastPathComponent), safe: \(viewer.treeSafeFolder(folder)), row: \(node(folder).map { tree.row(forItem: $0) } ?? -1)")
        }
        try check(editor.stringValue == description, "rename action opens the description in the file tree")
        let font = editor.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let textHeight = ceil(font.ascender - font.descender + font.leading)
        let editorBounds = tree.convert(editor.frame, from: editor.superview)
        try check(editorBounds.height >= textHeight + 8, "inline rename field leaves room for text and bezel")
        try check(editorBounds.maxX <= tree.visibleRect.maxX, "inline rename field stays within the file tree")
        let fieldEditor = NSTextView()
        _ = editor.delegate?.control?(editor, textView: fieldEditor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        try check(editor.superview == nil && fm.fileExists(atPath: folder.path), "Escape cancels inline folder rename")
    }

    try check(viewer.acceptsFolderSelection([day, last], into: period) &&
              !viewer.acceptsFolderSelection([day, oldTheme.deletingLastPathComponent()], into: period) &&
              !viewer.acceptsFolderSelection([day], into: last) &&
              !viewer.acceptsFolderSelection([last], into: oldTheme.deletingLastPathComponent()) &&
              !viewer.acceptsFolderSelection([last], into: rejected.deletingLastPathComponent()),
              "folder targets and mixed selections")
    try check(!viewer.canPlaceMedia(in: period) && viewer.canPlaceMedia(in: year) &&
              viewer.canPlaceMedia(in: day) && viewer.canPlaceMedia(in: rejected.deletingLastPathComponent()) &&
              viewer.canPlaceMedia(in: oldTheme.deletingLastPathComponent()), "media targets")
    viewer.treeMode = 1
    viewer.treePresentation.onlyOpen = true
    let dayLock = FolderLockButton()
    dayLock.folder = day
    viewer.lockButtonClicked(dayLock)
    try check(!viewer.treePresentation.onlyOpen && viewer.folderLocks.isLocked(day) &&
              node(day).map { tree.row(forItem: $0) >= 0 } == true && !viewer.visible.contains(0),
              "clicking a row lock retains the visible folder and skips its media")
    try check(viewer.status.subviews.contains { ($0 as? NSTextField)?.stringValue.contains(fsText("Ordnerfilter aus", "Folder filter off")) == true },
              "locking announces that the visibility filter was disabled")
    viewer.lockButtonClicked(dayLock)
    try check(!viewer.folderLocks.isLocked(day), "the visible row lock can unlock the same folder")
    viewer.treeMode = 0

    viewer.folderLocks.toggle(period)
    try check(!viewer.acceptsFolderSelection([day, last], into: period), "locked destination")
    viewer.folderLocks.toggle(period)
    viewer.folderLocks.toggle(day)
    try check(!viewer.visible.contains(0) && !viewer.visible.contains(1) && viewer.visible.contains(2) &&
              !viewer.acceptsFolderSelection([day, last], into: period), "lock refreshes navigation and blocks a batch")
    viewer.folderLocks.toggle(day)
    viewer.mode = 2
    try check(viewer.visible == [1], "rejected filter refreshes navigation")
    viewer.mode = 0
    viewer.selectFolders([day, last])
    try check(viewer.treeSelectedNodes().allSatisfy { $0.kind == .day } &&
              viewer.treeSelectedNodes().count == 2, "folder rows selected without selecting their media")
    viewer.treeTransferCommand("x")
    try check(viewer.folderClipboard?.folders.count == 2 && fm.fileExists(atPath: first.path),
              "cut waits for paste")
    viewer.selectFolders([period])
    viewer.treeTransferCommand("v")
    let moved = viewer.folderClipboard == nil
    try check(moved && !fm.fileExists(atPath: first.path), "paste moves both source days")
    try check(fm.fileExists(atPath: url("Sommerferien/07-02/aussortiert/Unscharf.jpg").path), "moved day keeps rejected media")
    try check(node(period)?.displayTitle == fsText("07-02-bis-07-06-Sommerferien", "07-02-until-07-06-Sommerferien"), "period name expands with its day range")
    try check(viewer.treeSelectedNodes().count == 2 && viewer.treeSelectedNodes().allSatisfy { $0.kind == .day },
              "destination is expanded and both moved days are selected")
    viewer.history(true)
    try check(fm.fileExists(atPath: first.path) && node(period)?.displayTitle == "Sommerferien", "undo moves the entire batch back")
    viewer.history(false)
    try check(!fm.fileExists(atPath: first.path) && node(period)?.sortDate == "07-02", "redo and chronological placement")
    viewer.history(true)

    viewer.selectFolders([day, last])
    viewer.treeTransferCommand("c")
    viewer.selectFolders([period])
    viewer.treeTransferCommand("v")
    try check(fm.fileExists(atPath: first.path) && fm.fileExists(atPath: url("Sommerferien/07-02/Fahrt.jpg").path), "copy keeps both days and originals")

    viewer.selectFolders([period])
    answer([.alertSecondButtonReturn]) { viewer.treeTransferCommand("v") }
    try check(!fm.fileExists(atPath: url("Sommerferien/07-02/Fahrt_1.jpg").path) &&
              fm.fileExists(atPath: later.path), "cancel at the conflict leaves all selected days unchanged")
    answer([.alertFirstButtonReturn], applyConflictToAll: true) {
        viewer.treeTransferCommand("v")
    }
    try check(fm.fileExists(atPath: url("Sommerferien/07-02/Fahrt_1.jpg").path) &&
              fm.fileExists(atPath: url("Sommerferien/07-06/Wanderung_1.jpg").path),
              "merge matching days and keep both files for all conflicts")
    viewer.history(true)
    try check(!fm.fileExists(atPath: url("Sommerferien/07-02/Fahrt_1.jpg").path) &&
              fm.fileExists(atPath: url("Sommerferien/07-02/Fahrt.jpg").path), "undo a multi-day merge")

    let sameDate = url("07-02-Abendessen")
    try fm.createDirectory(at: sameDate, withIntermediateDirectories: false)
    try check(viewer.acceptsFolderSelection([day, sameDate], into: period),
              "different names on the same date can be moved together")
    try fm.removeItem(at: sameDate)

    let renamed = url("07-02-Ausflug")
    let rename = FolderRenameEdit(old: day, new: renamed, identity: workFolderIdentity(day)!)
    try check(viewer.renameFolder(rename, reverse: false) && node(renamed)?.sortDate == "07-02" &&
              viewer.folderClipboard?.matches == false, "rename keeps the date and invalidates a stale clipboard")
    try check(viewer.renameFolder(rename, reverse: true) && fm.fileExists(atPath: rejected.path), "reverse rename preserves media")

    guard let index = viewer.paths.firstIndex(of: first) else { throw FolderMoveError.changed }
    let renamedFile = url("07-02/Reise.jpg")
    try check(viewer.checkedMedia(viewer.paths[index]), "renamed folder keeps a valid working file path")
    try check(viewer.renameFile(index, renamedFile) && fm.fileExists(atPath: renamedFile.path), "rename a media file")
    viewer.treeTransfer(renamedFile, day, false, true)
    try check(fm.fileExists(atPath: url("07-02/Reise Kopie.jpg").path), "duplicate a media file")
    viewer.treeTransfer(renamedFile, oldTheme.deletingLastPathComponent(), false, false)
    try check(fm.fileExists(atPath: renamedFile.path) && savedOrigin(url("Familie/Reise.jpg")) == year.lastPathComponent + "/07-02",
              "copy a file into a theme and record its day")
    try check(viewer.transition(index, 2) && fm.fileExists(atPath: url("07-02/aussortiert/Reise.jpg").path) &&
              viewer.transition(index, 1) && fm.fileExists(atPath: renamedFile.path), "reject and restore a media file")
    viewer.selectIndex(index)
    viewer.lastWorkingAreaWasTree = false
    viewer.perform("toggleBookmark")
    try check(MediaReview.read(renamedFile).bookmarked, "bookmark toggles on the working file")
    viewer.history(true)
    try check(!MediaReview.read(renamedFile).bookmarked, "bookmark undo restores the old decision")
    viewer.history(false)
    try check(MediaReview.read(renamedFile).bookmarked, "bookmark redo reapplies the decision")
    let replacementFd = try MediaReview.openWorkingFile(renamedFile)
    try MediaReview().write(replacementFd)
    close(replacementFd)
    viewer.refreshAfterFolderMove(paths: viewer.paths, selected: renamedFile, reveal: day)
    try check(viewer.reviewStatus(renamedFile) == .unreviewed && !viewer.reviewFlags(renamedFile).bookmarked,
              "refresh reads replaced contents at the same path instead of retaining review flags")
    viewer.mode = 0
    guard let keepIndex = viewer.paths.firstIndex(where: { $0.standardizedFileURL == renamedFile.standardizedFileURL }) else {
        throw FolderMoveError.changed
    }
    viewer.selectIndex(keepIndex)
    viewer.preserveTreeSelection = false
    viewer.show()
    if viewer.picture.superview == nil { viewer.window.contentView?.addSubview(viewer.picture) }
    viewer.window.makeFirstResponder(viewer.picture)
    viewer.lastWorkingAreaWasTree = false
    let keepTarget = viewer.workingTarget(for: .markReviewed)
    let targetPath: String? = if case .files(let files) = keepTarget, files.count == 1 { comparisonPath(files[0]) } else { nil }
    try check(viewer.valid && targetPath == comparisonPath(renamedFile),
              "select a visible, unreviewed working file before pressing K; valid \(viewer.valid), got \(String(describing: keepTarget)), expected \(renamedFile.path)")
    viewer.perform("markKept")
    try check(MediaReview.read(renamedFile).kept, "explicit keep acts on the selected working file")
    try viewer.flushProjectChanges()
    let backup = try PhotoYearProject.read(in: year)?.reviewBackup(for: renamedFile, in: year)
    guard let backup else { throw FolderMoveError.changed }
    let plain = try fixture("07-02/Import-ohne-Attribute.jpg", String(contentsOf: renamedFile, encoding: .utf8))
    try check(MediaReview.read(plain).isEmpty && MediaReview.read(plain, backup: backup).kept,
              "a copy without xattrs can recover the backed-up keep decision")
    try Data("replacement at same path".utf8).write(to: plain)
    try check(MediaReview.read(plain, backup: backup).isEmpty, "different contents cannot inherit the backup")
    try fm.removeItem(at: plain)


    let suite = "FotoSort.TreeOperations." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let removal = ThemeFolderRow(key: "f", name: "Familie", original: "Familie", create: false, remove: true)
    do {
        try viewer.updateThemeFolders([removal], in: year, preferences: preferences)
        throw FolderMoveError.unsafe
    } catch FolderMoveError.invalid { }
    try check(fm.fileExists(atPath: oldTheme.path), "refuse to delete a nonempty theme")
    let physik = ThemeFolderRow(key: "p", name: "Physik", original: nil, create: true)
    let umbau = ThemeFolderRow(key: "u", name: "Umbau", original: nil, create: true)
    do {
        try viewer.updateThemeFolders([physik, umbau], in: year, preferences: preferences)
    } catch {
        throw FolderMoveError.invalid("create Physik with ⌥P and Umbau with ⌥U: \(error.localizedDescription)")
    }
    try check(node(url("SD-Physik"))?.kind == .theme && node(url("SD-Umbau"))?.kind == .theme &&
              preferences.dictionary(forKey: "keys") as? [String: String] == ["p": "Physik", "u": "Umbau"],
              "create Physik and Umbau and save their Option shortcuts")
    let newTheme = ThemeFolderRow(key: "f", name: "Testthema", original: nil, create: true)
    try viewer.updateThemeFolders([newTheme], in: year, preferences: preferences)
    try check(node(url("SD-Testthema"))?.kind == .theme, "create a theme and display it while empty")
    let renamedTheme = ThemeFolderRow(key: "f", name: "NeuesThema", original: "SD-Testthema", create: false)
    try viewer.updateThemeFolders([renamedTheme], in: year, preferences: preferences)
    try check(node(url("SD-NeuesThema"))?.kind == .theme && !fm.fileExists(atPath: url("SD-Testthema").path), "rename from theme management")
    let deleteTheme = ThemeFolderRow(key: "f", name: "NeuesThema", original: "SD-NeuesThema", create: false, remove: true)
    try viewer.updateThemeFolders([deleteTheme], in: year, preferences: preferences)
    try check(!fm.fileExists(atPath: url("SD-NeuesThema").path), "delete an empty theme from management")
    try viewer.updateThemeFolders([ThemeFolderRow(key: "p", name: "Sommerferien", original: nil, create: true)],
                                  in: year, preferences: preferences)
    try check(node(url("SD-Sommerferien"))?.displayTitle == "Sommerferien" && node(period)?.kind == .period,
              "Theme and period with the same logical name coexist")

    try check(node(empty)?.kind == .period && fm.fileExists(atPath: oldTheme.path), "unrelated folders and media remain")

    let dated = try fixture("Familie/Erinnerung.jpg", "with origin")
    let unknown = try fixture("Familie/OhneDatum.jpg", "without origin")
    let older = try fixture("Familie/Vorjahr.jpg", "from other year")
    try storeOrigin(dated, "2025/03-14")
    try storeOrigin(older, "2024/03-14")
    viewer.paths.append(contentsOf: [dated, unknown, older, foreign])
    viewer.batchTransfer([dated, older, unknown], year, false, false)
    try check(fm.fileExists(atPath: dated.path) && fm.fileExists(atPath: url("03-14/Erinnerung.jpg").path) &&
              fm.fileExists(atPath: url("Andere-Jahre/Vorjahr.jpg").path) &&
              fm.fileExists(atPath: url("Datum_unbekannt/OhneDatum.jpg").path), "copy into year routes by capture day, with other and unknown years")
    let moveOne = try fixture("Familie/Verschieben.jpg", "cut working file")
    let moveTwo = try fixture("Familie/Ebenfalls.jpg", "second cut working file")
    try storeOrigin(moveOne, "2025/03-14")
    try storeOrigin(moveTwo, "2025/02-08")
    viewer.paths.append(contentsOf: [moveOne, moveTwo])
    viewer.writeWorkingFileClipboard([moveOne, moveTwo], cut: true)
    viewer.selectFolders([year])
    let paste = menu.items.compactMap(\.submenu).flatMap(\.items).first { $0.representedObject as? String == "v" }!
    try check(viewer.validateMenuItem(paste), "Edit menu enables paste into a selected year")
    viewer.treeEditMenu(paste)
    try check(!fm.fileExists(atPath: moveOne.path) && !fm.fileExists(atPath: moveTwo.path) &&
              fm.fileExists(atPath: url("03-14/Verschieben.jpg").path) &&
              fm.fileExists(atPath: url("02-08/Ebenfalls.jpg").path), "cut and paste resolves separate destinations")

    let moveFromDay = try fixture("04-24/FalschesDatum.jpg", "")
    let pixel = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let jpg = CGImageDestinationCreateWithURL(moveFromDay as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(jpg, pixel.makeImage()!, [
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2025:07:06 10:15:21"]
    ] as CFDictionary)
    try check(CGImageDestinationFinalize(jpg), "write synthetic capture date metadata")
    viewer.paths.append(moveFromDay)
    try check(viewer.placeFilesInYear([moveFromDay], move: true) &&
              fm.fileExists(atPath: url("07-06/FalschesDatum.jpg").path) &&
              !fm.fileExists(atPath: url("04-24").path), "capture metadata routes a day file to a matching direct day")
    let moveConflict = try fixture("Familie/Erinnerung.jpg", "existing destination")
    try storeOrigin(moveConflict, "2025/03-14")
    let noCollision = try fixture("Familie/NochNicht.jpg", "batch should stay untouched")
    try storeOrigin(noCollision, "2025/02-09")
    viewer.paths.append(contentsOf: [moveConflict, noCollision])
    answer([.alertFirstButtonReturn]) { viewer.batchTransfer([noCollision, moveConflict], year, true, false) }
    try check(fm.fileExists(atPath: noCollision.path) && fm.fileExists(atPath: moveConflict.path) &&
              !fm.fileExists(atPath: url("02-09").path), "a name conflict blocks the complete year transfer")

    let lastFile = try fixture("Winterferien/01-09/aussortiert/Schnee.jpg", "last file")
    viewer.paths.append(lastFile)
    viewer.treeTransfer(lastFile, oldTheme.deletingLastPathComponent(), true, false)
    try check(!fm.fileExists(atPath: url("Winterferien/01-09").path) && fm.fileExists(atPath: empty.path) &&
              node(empty)?.sortDate == nil, "last moved file removes its day and keeps the period")
    viewer.history(true)
    try check(fm.fileExists(atPath: lastFile.path), "undo recreates the grouped day and rejected folder")
    viewer.history(false)
    try check(!fm.fileExists(atPath: url("Winterferien/01-09").path), "redo removes the empty day again")

    let finderInfo = Data([0, 0, 0, 1, 0x42, 0x75, 0x64, 0x31])
    let gone = try fixture("04-01/Leer.jpg", "trashed")
    try finderInfo.write(to: url("04-01/.DS_Store"))
    viewer.paths.append(gone)
    answer([.alertSecondButtonReturn]) { viewer.batchTrash([gone]) }
    try check(!fm.fileExists(atPath: url("04-01").path), "trash removes the day after the last file despite Finder metadata")

    let keptNote = try fixture("04-02/.annotation", "preserve unrelated file")
    let removed = try fixture("04-02/Leer.jpg", "trashed")
    viewer.paths.append(removed)
    answer([.alertSecondButtonReturn]) { viewer.batchTrash([removed]) }
    try check(fm.fileExists(atPath: keptNote.path), "trash preserves a day with a hidden user file")

    let removedBeforeUndo = try fixture("04-03/Frueh.jpg", "trash first")
    let undoCandidate = try fixture("04-04/Spaet.jpg", "retain history")
    viewer.paths.append(contentsOf: [removedBeforeUndo, undoCandidate])
    let undoPosition = viewer.paths.firstIndex(of: undoCandidate)!
    try check(viewer.transition(undoPosition, ReviewStatus.kept.rawValue), "prepare review after earlier row")
    viewer.undo.append(.state(viewer.historyFile(undoPosition), ReviewStatus.unreviewed.rawValue, ReviewStatus.kept.rawValue))
    answer([.alertSecondButtonReturn]) { viewer.batchTrash([removedBeforeUndo]) }
    viewer.history(true)
    if !fm.fileExists(atPath: removedBeforeUndo.path) { throw FolderMoveError.changed }
    viewer.history(true)
    try check(viewer.reviewStatus(undoCandidate) == .unreviewed, "undo after earlier row goes to trash resolves file identity")

    let displayedReview = try fixture("04-05/Vorschau.jpg", "displayed review")
    let selectedReview = try fixture("04-06/Auswahl.jpg", "selected review")
    let testRGB = CGColorSpaceCreateDeviceRGB()
    let testContext = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                space: testRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let testJPEG = CGImageDestinationCreateWithURL(selectedReview as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(testJPEG, testContext.makeImage()!, nil)
    try check(CGImageDestinationFinalize(testJPEG), "write synthetic still image for the upscale availability check")
    let selectedSecond = try fixture("04-06/Auswahl2.jpg", "second selected review")
    viewer.paths.append(contentsOf: [displayedReview, selectedReview, selectedSecond])
    viewer.treeNeedsReload = true
    viewer.syncTree()
    viewer.revealFolder(selectedReview.deletingLastPathComponent(), select: true, expand: true)
    viewer.lastWorkingAreaWasTree = true
    viewer.index = viewer.paths.firstIndex(of: displayedReview)!
    viewer.perform("switchState")
    try check(viewer.reviewStatus(displayedReview) == .unreviewed, "a selected folder does not reject the displayed media")
    let selectedRows = IndexSet([selectedReview, selectedSecond].compactMap { file in
        viewer.paths.firstIndex(of: file).flatMap { viewer.nodes[$0] }.map { tree.row(forItem: $0) }
    }.filter { $0 >= 0 })
    try check(selectedRows.count == 2, "locate both selected review rows")
    let visibleMedia = Set(viewer.visible.map { viewer.paths[$0] })
    tree.selectMediaRows = { [weak viewer] in viewer?.selectVisibleMedia(nil) }
    tree.selectAll(nil)
    try check(Set(viewer.selectedWorkingFiles()) == visibleMedia &&
              viewer.treeSelectedNodes().allSatisfy { $0.index != nil },
              "select all includes every media file in the current filter and excludes folder rows")
    viewer.lastWorkingAreaWasTree = true
    try check(viewer.sidebar.layer?.borderWidth == 2 && viewer.picture.layer?.borderWidth == 0,
              "focus outline follows the active file tree")

    let oneRow = viewer.rowsForSelection([.file(selectedReview)])
    tree.selectRowIndexes(oneRow,byExtendingSelection:false)
    viewer.index=viewer.paths.firstIndex(of:displayedReview)!
    try check(viewer.editingAvailable("horizontal") && viewer.editingAvailable("horizon"),
              "single tree file enables editing even when another image is displayed")
    for action in ["rotate","horizontal","vertical","redeye","perspective","horizon","sharpen","upscale","color","filter","retouch","smudge","date","qualityCheck"] {
        try check(viewer.editingAvailable(action),"single tree image enables " + action)
    }
    let selectedEditingIndex=viewer.treeSelectedNodes().first!.index!
    try check(viewer.prepareEditingTarget("horizontal") && viewer.index==selectedEditingIndex,
              "editing target is the selected tree file rather than the previous preview")
    let editingItem=NSMenuItem(title:"Rotate",action:#selector(Viewer.runViewerMenuCommand(_:)),keyEquivalent:"")
    editingItem.representedObject="rotate"
    try check(viewer.validateMenuItem(editingItem),"menu enables rotation for a single tree file")
    try check(Viewer.plainCommand("z")=="videoEdit" && Viewer.plainCommand("q")=="qualityCheck",
              "Z opens video editing and Q retains print quality")
    try check(!viewer.editingAvailable("videoEdit"),"video editing is disabled for an image")
    viewer.revealFolder(selectedReview.deletingLastPathComponent(),select:true,expand:true)
    try check(!viewer.editingAvailable("horizontal"),"folder selection disables single-file editing")
    tree.selectRowIndexes(oneRow,byExtendingSelection:false)
    viewer.lastWorkingAreaWasTree=false
    viewer.index=viewer.paths.firstIndex(of:displayedReview)!
    try check(viewer.editingTargetIndex==viewer.index,"picture focus keeps the displayed image as its target")
    viewer.lastWorkingAreaWasTree=true
    tree.selectRowIndexes(selectedRows,byExtendingSelection:false)
    try check(!viewer.editingAvailable("horizontal") && !viewer.editingAvailable("horizon"),
              "multiple tree files disable single-file editing")
    try check(!viewer.validateMenuItem(editingItem),"menu disables rotation for multiple files")
    tree.selectRowIndexes(selectedRows, byExtendingSelection: false)
    viewer.index = viewer.paths.firstIndex(of: displayedReview)!
    viewer.perform("switchState")
    try check(viewer.reviewStatus(displayedReview) == .unreviewed &&
              fm.fileExists(atPath: url("04-06/aussortiert/Auswahl.jpg").path) &&
              fm.fileExists(atPath: url("04-06/aussortiert/Auswahl2.jpg").path),
              "toolbar command uses last tree selection rather than the displayed image")
    viewer.history(true)
    viewer.lastWorkingAreaWasTree = false

    let winterFirst = try fixture("Winterferien/01-10/Eins.jpg", "first winter day")
    let winterSecond = try fixture("Winterferien/01-11/Zwei.jpg", "second winter day")
    viewer.paths.append(contentsOf: [winterFirst, winterSecond])
    viewer.treeMode = 1
    viewer.treeNeedsReload = true
    viewer.preserveTreeSelection = false
    viewer.index = viewer.paths.firstIndex(of: winterFirst)!
    viewer.syncTree()
    try check(viewer.stepCurrentTree(125, repeatKey: false) && viewer.paths[viewer.index] == winterSecond &&
              node(winterFirst.deletingLastPathComponent()).map { !tree.isItemExpanded($0) } == true &&
              node(winterSecond.deletingLastPathComponent()).map { tree.isItemExpanded($0) } == true,
              "Down opens the next day and closes the previous day in the same period")
    try check(viewer.stepCurrentTree(126, repeatKey: true) && viewer.paths[viewer.index] == winterFirst,
              "Up and repeated arrows browse the previous image")
    try check(viewer.reviewStatus(winterFirst) == .kept && viewer.reviewStatus(winterSecond) == .unreviewed,
              "single Down marks reviewed while repeated Up leaves status unchanged")

    viewer.perform("next", repeatKey: true)
    try check(viewer.stepCurrentTree(126, repeatKey: false) && viewer.paths[viewer.index] == winterFirst &&
              MediaReview.read(winterSecond).kept, "single Up marks the departing file reviewed")
    let sibling = try fixture("Winterferien/01-10/Foto-02.jpg", "second photo")
    let lastSibling = try fixture("Winterferien/01-10/Foto-03.jpg", "third photo")
    let skipped = try fixture("Winterferien/01-10/aussortiert/Schnee.jpg", "rejected photo")
    viewer.paths.append(contentsOf: [sibling, lastSibling, skipped])
    viewer.syncTree()
    let comparisonRows = IndexSet([winterFirst, sibling].compactMap { file in
        viewer.paths.firstIndex(of: file).flatMap { viewer.nodes[$0] }.map { tree.row(forItem: $0) }
    }.filter { $0 >= 0 })
    tree.selectRowIndexes(comparisonRows, byExtendingSelection: false)
    viewer.compareSelectedPhotos()
    guard let comparison = viewer.photoComparison else { throw FolderMoveError.changed }
    try check(comparison.stopAtFolder.state == .on && comparison.urls == [winterFirst, sibling],
              "comparison starts with the selected pair and stops at folder boundaries by default")
    guard let content = comparison.previousButton.window?.contentView else { throw FolderMoveError.changed }
    content.layoutSubtreeIfNeeded()
    let buttonGroup = comparison.previousButton.convert(comparison.previousButton.bounds, to: content)
        .union(comparison.nextButton.convert(comparison.nextButton.bounds, to: content))
    let comparisonControlsAreCentered = abs(buttonGroup.midX - content.bounds.midX) < 1 &&
        buttonGroup.height > 0 && buttonGroup.midY < content.bounds.midY
    try check(!comparison.previousButton.isEnabled && comparison.nextButton.isEnabled,
              "only the forward comparison button is enabled at the start")
    comparison.nextButton.performClick(nil)
    try check(comparison.previousButton.isEnabled && !comparison.nextButton.isEnabled &&
              comparison.urls == [sibling, lastSibling] &&
              viewer.treeSelectedNodes().first?.index == viewer.paths.firstIndex(of: sibling),
              "Right skips rejected entries and highlights the left comparison photo")
    viewer.stepComparison(1)
    try check(comparison.urls == [sibling, lastSibling], "comparison keeps its pair at the folder boundary")
    comparison.stopAtFolder.performClick(nil)
    try check(comparison.nextButton.isEnabled, "clearing the folder stop enables the next eligible pair")
    viewer.stepComparison(1)
    try check(comparison.urls == [lastSibling, winterSecond] && viewer.photoComparison === comparison,
              "clearing the checkbox allows a pair across folders without closing the window")
    viewer.stepComparison(-1)
    try check(comparison.urls == [sibling, lastSibling] && viewer.paths[viewer.index] == sibling,
              "Left returns to the previous comparison pair")
    comparison.close()
    try check(viewer.photoComparison == nil &&
              viewer.reviewStatus(sibling) == .unreviewed && viewer.reviewStatus(skipped) == .rejected,
              "comparison closes cleanly and leaves review decisions unchanged")
    let comparisonFixtures = [sibling, lastSibling, skipped]
    viewer.paths.removeAll { comparisonFixtures.contains($0) }
    for file in comparisonFixtures { try fm.removeItem(at: file) }
    var regressions: [String] = []
    func regression(_ passes: Bool, _ label: String) {
        print("TREE OPERATIONS " + (passes ? "PASS " : "FAIL ") + label)
        if !passes { regressions.append(label) }
    }
    let copyFrom = try fixture("Familie/Erstes.jpg", "copied into a day")
    let cutFrom = try fixture("Familie/Zweites.jpg", "moved into a day")
    let copyDay = url("01-08")
    try fm.createDirectory(at: copyDay, withIntermediateDirectories: false)
    viewer.paths.append(contentsOf: [copyFrom, cutFrom])
    viewer.treeNeedsReload = true
    viewer.syncTree()
    let pasteIntoDay = NSMenuItem()
    pasteIntoDay.representedObject = copyDay
    viewer.selectFolders([copyDay])
    viewer.writeWorkingFileClipboard([copyFrom], cut: false)
    viewer.treePaste(pasteIntoDay)
    let copied = url("01-08/Erstes.jpg")
    regression(fm.fileExists(atPath: copied.path) && viewer.treeSelectedNodes().first?.folder.map(comparisonPath) == comparisonPath(copyDay) &&
               viewer.window.representedURL.map(comparisonPath) == comparisonPath(copied),
               "context paste copies a file and retains the destination folder as working position")
    viewer.perform("next")
    regression(viewer.window.representedURL.map(comparisonPath) == comparisonPath(winterFirst),
               "following the copy, the next image belongs to the next day")
    viewer.selectFolders([copyDay])
    viewer.writeWorkingFileClipboard([cutFrom], cut: true)
    viewer.treePaste(pasteIntoDay)
    let cut = url("01-08/Zweites.jpg")
    regression(!fm.fileExists(atPath: cutFrom.path) && fm.fileExists(atPath: cut.path) &&
               viewer.window.representedURL.map(comparisonPath) == comparisonPath(copied),
               "context paste moves a cut file and resumes from the original folder position")
    viewer.perform("next")
    regression(viewer.window.representedURL.map(comparisonPath) == comparisonPath(cut), "the moved file is next in the destination day")
    viewer.perform("next")
    regression(viewer.window.representedURL.map(comparisonPath) == comparisonPath(winterFirst), "browsing after the moved file reaches the next day")

    let emptyOnOpen = url("03-11")
    let emptyInPeriod = url("Winterferien/03-12")
    let emptyLocked = url("03-13")
    for folder in [emptyOnOpen, emptyInPeriod.appendingPathComponent("aussortiert"), emptyLocked] {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    for folder in [emptyOnOpen, emptyInPeriod, emptyInPeriod.appendingPathComponent("aussortiert"), emptyLocked] {
        try finderInfo.write(to: folder.appendingPathComponent(".DS_Store"))
    }
    try finderInfo.write(to: keptNote.deletingLastPathComponent().appendingPathComponent(".DS_Store"))
    let fakeFinderInfo = try fixture("03-16/.DS_Store", "preserve a file with an unrecognized format")
    let foreignFinderInfo = year.deletingLastPathComponent().appendingPathComponent(".foreign-finder-info")
    let linkedFinderInfo = url("03-17/.DS_Store")
    try finderInfo.write(to: foreignFinderInfo)
    try fm.createDirectory(at: linkedFinderInfo.deletingLastPathComponent(), withIntermediateDirectories: false)
    try fm.createSymbolicLink(at: linkedFinderInfo, withDestinationURL: foreignFinderInfo)
    let separateYear = year.deletingLastPathComponent().appendingPathComponent("2024/03-11")
    let linkedDay = url("03-15")
    try fm.createDirectory(at: separateYear, withIntermediateDirectories: true)
    try fm.createSymbolicLink(at: linkedDay, withDestinationURL: separateYear)
    viewer.folderLocks.toggle(emptyLocked)
    defer { viewer.folderLocks.toggle(emptyLocked) }
    let reopened = Viewer(viewer.paths)
    withExtendedLifetime(reopened) {
        regression(!fm.fileExists(atPath: emptyOnOpen.path) && !fm.fileExists(atPath: emptyInPeriod.path) &&
                   fm.fileExists(atPath: emptyLocked.path) && fm.fileExists(atPath: empty.path) &&
                   fm.fileExists(atPath: keptNote.path) && fm.fileExists(atPath: separateYear.path) &&
                   fm.fileExists(atPath: emptyLocked.appendingPathComponent(".DS_Store").path) &&
                   fm.fileExists(atPath: keptNote.deletingLastPathComponent().appendingPathComponent(".DS_Store").path) &&
                   fm.fileExists(atPath: fakeFinderInfo.path) && fm.fileExists(atPath: foreignFinderInfo.path) &&
                   (try? fm.destinationOfSymbolicLink(atPath: linkedFinderInfo.path)) == foreignFinderInfo.path &&
                   (try? fm.destinationOfSymbolicLink(atPath: linkedDay.path)) == separateYear.path,
                   "viewer startup removes Finder-only days and preserves locked, nonempty, and external folders")
    }

    viewer.preserveTreeSelection = false
    viewer.index = viewer.paths.firstIndex(of: winterFirst)!
    viewer.syncTree()
    guard let yearRow = viewer.treeRoots.first else { throw FolderMoveError.changed }
    tree.collapseItem(yearRow, collapseChildren: true)
    tree.selectRowIndexes(IndexSet(integer: tree.row(forItem: yearRow)), byExtendingSelection: false)
    let steppedFromClosedTree = viewer.stepCurrentTree(125, repeatKey: false)
    regression(steppedFromClosedTree && tree.isItemExpanded(yearRow) &&
               viewer.treeSelectedNodes().count == 1 && viewer.treeSelectedNodes().first !== yearRow &&
               viewer.treeSelectedNodes().first.flatMap(viewer.selectionID) == viewer.workingAnchor,
               "Down opens a collapsed year and moves the working position to the first selectable row")

    viewer.index = viewer.visible.first!
    viewer.preserveTreeSelection = false
    viewer.syncTree()
    tree.collapseItem(yearRow, collapseChildren: true)
    tree.deselectAll(nil)
    let steppedAtStart = viewer.stepCurrentTree(126, repeatKey: false)
    let firstFileVisible = viewer.nodes[viewer.index].map { tree.row(forItem: $0) >= 0 } ?? false
    regression(steppedAtStart && viewer.index == viewer.visible.first && firstFileVisible,
               "Up at the first file reopens its folder when the tree has no selection")
    viewer.mode = 0
    let firstRejection = try fixture("01-05/Anfang.jpg", "first rejection of the day")
    let secondRejection = try fixture("01-05/Dazwischen.jpg", "second rejection in same day")
    let lastImage = try fixture("01-05/Ende.jpg", "successor in same day")
    let nextImage = try fixture("01-06/Bleibt.jpg", "next day")
    let nextRejected = try fixture("01-06/aussortiert/Alt.jpg", "already rejected in next day")
    viewer.paths.append(contentsOf: [firstRejection, secondRejection, lastImage, nextImage, nextRejected])
    viewer.preserveTreeSelection = false
    viewer.index = viewer.paths.firstIndex(of: firstRejection)!
    viewer.syncTree()

    let folderScroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 170, height: 110))
    folderScroll.hasVerticalScroller = true
    folderScroll.hasHorizontalScroller = true
    tree.removeFromSuperview()
    tree.columnAutoresizingStyle = .noColumnAutoresizing
    column.width = 400
    tree.setFrameSize(NSSize(width: 400, height: tree.frame.height))
    folderScroll.documentView = tree
    viewer.window.contentView?.addSubview(folderScroll)
    folderScroll.tile()
    folderScroll.contentView.scroll(to: NSPoint(x: 65, y: 0))
    let startX = folderScroll.contentView.bounds.origin.x

    viewer.change(2, advance: true)
    let rejectFolder = url("01-05/aussortiert")
    regression(fm.fileExists(atPath: rejectFolder.appendingPathComponent("Anfang.jpg").path) &&
               viewer.paths[viewer.index] == secondRejection &&
               node(rejectFolder).map { tree.isItemExpanded($0) } == true,
               "first rejection opens the rejected folder and advances within the same day")
    viewer.perform("switchState")
    regression(viewer.paths[viewer.index].path == lastImage.path &&
               node(rejectFolder).map { tree.isItemExpanded($0) } == true,
               "another rejection keeps the rejected folder open and advances in the same day")
    viewer.treeNeedsReload = true
    viewer.syncTree()
    regression(viewer.paths[viewer.index].path == lastImage.path &&
               node(rejectFolder).map { tree.isItemExpanded($0) } == true,
               "an expanded rejected folder stays open across a refresh after another rejection")
    regression(comparisonControlsAreCentered, "comparison controls are centered under both photos")
    viewer.perform("switchState")
    regression(viewer.paths[viewer.index] == nextImage &&
               node(lastImage.deletingLastPathComponent()).map { !tree.isItemExpanded($0) } == true &&
               node(nextImage.deletingLastPathComponent()).map { tree.isItemExpanded($0) } == true,
               "last file rejection closes the day and skips an already rejected file in All")
    let afterRejectionX = folderScroll.contentView.bounds.origin.x
    if let currentYear = viewer.treeRoots.first {
        tree.collapseItem(currentYear, collapseChildren: true)
        tree.expandItem(currentYear)
    }
    viewer.syncTree()
    regression(startX > 0 && abs(afterRejectionX - startX) < 0.5 &&
               abs(folderScroll.contentView.bounds.origin.x - startX) < 0.5,
               "rejection, collapsing and reopening keep the horizontal scroll position")
    let conversion = try fixture("01-07/Bild-13.tiff", "")
    let tiff = CGImageDestinationCreateWithURL(conversion as CFURL, UTType.tiff.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(tiff, pixel.makeImage()!, nil)
    try check(CGImageDestinationFinalize(tiff), "write synthetic TIFF for the U key")
    viewer.paths.append(conversion)
    for number in 1...25 where number != 13 {
        let name = String(format: "Bild-%02d.jpg", number)
        viewer.paths.append(try fixture("01-07/" + name, "synthetic tree row"))
    }
    viewer.index = viewer.paths.firstIndex(of: conversion)!
    viewer.syncTree()
    let conversionRow = tree.row(forItem: viewer.nodes[viewer.index]!)
    let desiredPosition = NSPoint(x: startX, y: tree.rect(ofRow: conversionRow).minY - 36)
    folderScroll.contentView.scroll(to: desiredPosition)
    let beforeConversion = folderScroll.contentView.bounds.origin
    viewer.window.makeKeyAndOrderFront(nil)
    let input=NSTextField(string:"Name")
    input.frame=NSRect(x:10,y:10,width:180,height:28)
    viewer.window.contentView!.addSubview(input)
    app.activate(ignoringOtherApps:true)
    viewer.window.makeKeyAndOrderFront(nil)
    viewer.window.makeFirstResponder(input)
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.1))
    try check(viewer.editingTargetIndex==nil,"editable text input blocks media-editing commands")
    let previewBeforeTyping=viewer.index
    viewer.perform("horizontal")
    try check(viewer.index==previewBeforeTyping,"editing command cannot change the target while entering text")
    viewer.window.makeFirstResponder(tree);input.removeFromSuperview()

    viewer.perform("convert")
    let deadline = Date().addingTimeInterval(6)
    while viewer.conversionInProgress && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    let afterConversion = folderScroll.contentView.bounds.origin
    let converted = url("01-07/Bild-13.png")
    regression(fm.fileExists(atPath: converted.path) && viewer.paths[viewer.index] == converted &&
               beforeConversion.y > 0 && abs(beforeConversion.x - afterConversion.x) < 0.5 &&
               abs(beforeConversion.y - afterConversion.y) < 0.5,
               "U converts the TIFF and keeps a visible result at the same scroll position (\(beforeConversion) → \(afterConversion))")
    if !regressions.isEmpty { try check(false, regressions.joined(separator: " / ")) }
    func verifyDialog(_ keys: [(UInt16, String, NSEvent.ModifierFlags)], expected: NSApplication.ModalResponse) throws {
        let alert = NSAlert()
        alert.messageText = "Synthetic irreversible decision"
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        alert.addButton(withTitle: "Second button")
        let visual = alert.window
        let tick = Timer(timeInterval: 0.06, repeats: false) { _ in
            for (key, characters, flags) in keys {
                let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                             timestamp: 0, windowNumber: visual.windowNumber, context: nil,
                                             characters: characters, charactersIgnoringModifiers: characters,
                                             isARepeat: false, keyCode: key)!
                app.postEvent(event, atStart: false)
            }
        }
        let guardTimer = Timer(timeInterval: 1.5, repeats: false) { _ in app.stopModal(withCode: .abort) }
        RunLoop.current.add(tick, forMode: .modalPanel)
        RunLoop.current.add(guardTimer, forMode: .modalPanel)
        defer { tick.invalidate(); guardTimer.invalidate(); visual.orderOut(nil) }
        let result = runDecisionAlert(alert)
        try check(result == expected, "keyboard dialog keys \(keys.map(\.0)), response \(result.rawValue)")
    }
    try verifyDialog([(36, "\r", [])], expected: .alertFirstButtonReturn)
    try verifyDialog([(48, "\t", []), (36, "\r", [])], expected: .alertSecondButtonReturn)
    try verifyDialog([(48, "\t", [.shift]), (36, "\r", [])], expected: .alertSecondButtonReturn)
    try verifyDialog([(125, "\u{f701}", []), (36, "\r", [])], expected: .alertSecondButtonReturn)
    try verifyDialog([(125, "\u{f701}", []), (53, "\u{1b}", [])], expected: .alertFirstButtonReturn)
    let rejectLeft = try fixture("10-21/A.jpg", "left photo")
    let promoteRight = try fixture("10-21/B.jpg", "right photo")
    let newRight = try fixture("10-21/C.jpg", "following photo")
    viewer.mode = 0
    viewer.treeMode = 1
    viewer.paths.append(contentsOf: [rejectLeft, promoteRight, newRight])
    viewer.selectIndex(viewer.paths.firstIndex(of: rejectLeft)!)
    viewer.preserveTreeSelection = false
    viewer.syncTree()
    let rejectionPairRows = IndexSet([rejectLeft, promoteRight].compactMap { file in
        viewer.paths.firstIndex(of: file).flatMap { viewer.nodes[$0] }.map { tree.row(forItem: $0) }
    }.filter { $0 >= 0 })
    tree.selectRowIndexes(rejectionPairRows, byExtendingSelection: false)
    viewer.compareSelectedPhotos()
    guard let rejectionComparison = viewer.photoComparison else { throw FolderMoveError.changed }
    viewer.perform("switchState")
    try check(rejectionComparison.urls == [promoteRight, newRight] &&
              viewer.treeSelectedNodes().first?.index == viewer.paths.firstIndex(of: promoteRight),
              "rejecting the left comparison photo promotes the right and loads the next photo")
    viewer.perform("switchState")
    try check(viewer.photoComparison == nil && viewer.paths[viewer.index] == newRight,
              "a comparison closes cleanly when only one eligible photo remains")
    let compareA = url(".Vergleich-A.tiff")
    let compareB = url(".Vergleich-B.tiff")
    try fm.copyItem(at: conversion, to: compareA)
    try fm.copyItem(at: conversion, to: compareB)
    let standaloneComparison = PhotoComparisonWindow()
    standaloneComparison.display([compareA, compareB])
    standaloneComparison.open()
    try check(standaloneComparison.isVisible && app.modalWindow == nil, "two-photo comparison opens without blocking the viewer")
    standaloneComparison.close()
    try check(!standaloneComparison.isVisible, "closing the comparison dismisses the window")
    let middleDay = try fixture("01-10-Extra/Z.jpg", "overlapping day")
    let toolbarFile = try fixture("01-10-Extra/A.jpg", "toolbar")
    viewer.paths.append(contentsOf: [middleDay, toolbarFile])
    let earliest = try fixture("01-01/ErsterTag.jpg", "first day")
    viewer.paths.append(earliest)
    viewer.index = viewer.paths.firstIndex(of: middleDay)!
    viewer.preserveTreeSelection = false
    viewer.treeMode = 0
    viewer.syncTree()
    viewer.perform("back")
    try check(viewer.paths[viewer.index] == toolbarFile && MediaReview.read(middleDay).kept,
              "Back marks only the file left behind")
    viewer.perform("next", repeatKey: true)
    try check(!MediaReview.read(toolbarFile).kept, "repeated Next only browses")
    for order in [0, 1, 2, 0] {
        let item = NSMenuItem()
        item.tag = order
        viewer.setTreeNameOrder(item)
        let rows = (0..<tree.numberOfRows).compactMap { (tree.item(atRow: $0) as? TreeNode)?.index }
        try check(rows == viewer.visible && rows.count > 25, "navigation matches every expanded file row, order \(order)")
        if order == 0 {
            let folders = rows.map { viewer.paths[$0] }
            let firstDay = folders.firstIndex(of: earliest)
            try check(firstDay.map { $0 > 1 && folders[$0 - 1].deletingLastPathComponent().path == url("Andere-Jahre").path &&
                folders[..<$0].contains(foreign) && folders[..<$0].contains(oldTheme) } == true,
                "other years sits between special folders and the first day")
            try check(folders.firstIndex(of: winterFirst).map { $0 + 1 < folders.count && folders[$0 + 1] == winterSecond } == true,
                      "an overlapping standalone day never splits a period")
        }
    }
    for treeMode in [0, 1, 2] {
        viewer.treeMode = treeMode
        viewer.index = viewer.paths.firstIndex(of: earliest)!
        viewer.preserveTreeSelection = false
        viewer.syncTree()
        try check(viewer.stepCurrentTree(126, repeatKey: true) &&
                  viewer.paths[viewer.index].deletingLastPathComponent().path == url("Andere-Jahre").path &&
                  viewer.stepCurrentTree(125, repeatKey: true) && viewer.paths[viewer.index] == earliest,
                  "first day reaches other years and back in tree mode \(treeMode)")
    }
    viewer.mode = 3
    viewer.index = viewer.paths.firstIndex(of: toolbarFile)!
    guard let pos = viewer.navigation.position[viewer.index], pos > 0 else { throw FolderMoveError.changed }
    let previousUnreviewed = viewer.visible[pos - 1]
    viewer.perform("back")
    try check(viewer.index == previousUnreviewed && !viewer.visible.contains(viewer.paths.firstIndex(of: toolbarFile)!),
              "Up preserves its predecessor when the reviewed row leaves the filter")
    viewer.mode = 0
    viewer.treeMode = 1
    viewer.perform("first")
    let sequence = viewer.visible
    var followed = true
    for direction in [1, -1] {
        for expected in (direction == 1 ? sequence : Array(sequence.reversed())).dropFirst() {
            viewer.perform(direction == 1 ? "next" : "back", repeatKey: true)
            let row = tree.selectedRow
            guard row >= 0 else { followed = false; break }
            let frame = tree.rect(ofRow: row)
            let viewport = folderScroll.documentVisibleRect
            followed = followed && viewer.index == expected && viewer.treeSelectedNodes().first?.index == expected &&
                frame.minY >= viewport.minY && frame.maxY <= viewport.maxY
        }
        let edge = viewer.index
        viewer.perform(direction == 1 ? "next" : "back")
        followed = followed && edge == viewer.index
    }
    try check(followed, "both directions follow visible rows across branch changes without wrapping")
    folderScroll.setFrameSize(NSSize(width: 170, height: 260))
    folderScroll.tile()
    viewer.index = viewer.paths.firstIndex(of: converted)!
    viewer.syncTree()
    tree.scrollRowToVisible(0)
    viewer.syncTree()
    let selectedFrame = tree.rect(ofRow: tree.selectedRow)
    try check(folderScroll.documentVisibleRect.maxY - selectedFrame.maxY >= 3 * selectedFrame.height - 1,
              "the selected row has a scrolling margin in a long day")
    try check(viewer.icons["openFolders"] == "line.3.horizontal.decrease.circle" &&
              viewer.captions["openFolders"] == fsText("Verriegelte Ordner ausblenden", "Hide locked folders"),
              "the visibility filter has a distinct symbol and label")
    let renameFile = try fixture("12-14/Name.jpg", "rename test")
    let conflictFile = try fixture("12-14-Belegt/Name.jpg", "conflict")
    viewer.paths.append(contentsOf: [renameFile, conflictFile])
    viewer.selectIndex(viewer.paths.firstIndex(of: renameFile)!)
    viewer.syncTree()
    tree.target = viewer
    tree.doubleAction = #selector(Viewer.treeDoubleClick(_:))
    func renameInTree(_ folder: URL, _ text: String, doubleClick: Bool, conflict: Bool = false) throws {
        viewer.selectFolders([folder])
        viewer.window.makeFirstResponder(tree)
        if doubleClick {
            final class DoubleClick: NSOutlineView {
                override var clickedRow: Int { selectedRow }
            }
            let sender = DoubleClick()
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("double-click"))
            sender.addTableColumn(column)
            sender.outlineTableColumn = column
            sender.dataSource = viewer
            sender.reloadData()
            sender.expandItem(viewer.treeRoots[0])
            guard let target = node(folder), sender.row(forItem: target) >= 0 else { throw FolderMoveError.changed }
            sender.selectRowIndexes(IndexSet(integer: sender.row(forItem: target)), byExtendingSelection: false)
            viewer.treeDoubleClick(sender)
        } else {
            viewer.renameTreeSelection()
        }
        guard let field = viewer.window.contentView?.subviews.compactMap({ $0 as? NSTextField })
            .first(where: { $0.identifier?.rawValue == "folder-inline-editor" }) else { throw FolderMoveError.invalid("Missing rename field") }
        let editor = (field.currentEditor() as? NSTextView) ?? NSTextView()
        editor.string = text
        answer([.alertFirstButtonReturn]) {
            _ = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        }
        if conflict {
            try check(field.superview != nil && field.toolTip == WorkingNameError.occupied.localizedDescription,
                      "conflict keeps the name editor open with a localized reason")
            _ = field.delegate?.control?(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        }
        try check(field.superview == nil, "Return ends a successful edit and Escape closes a conflict")
    }
    try renameInTree(url("12-14"), "Ausflug", doubleClick: true)
    let renamedDayFile = url("12-14-Ausflug/Name.jpg")
    try check(viewer.paths.contains(renamedDayFile) && fm.fileExists(atPath: renamedDayFile.path) && !fm.fileExists(atPath: renameFile.path),
              "double click and Return rename the folder and preserve its date")
    try renameInTree(url("12-14-Ausflug"), "Belegt", doubleClick: false, conflict: true)
    try check((try? String(contentsOf: renamedDayFile, encoding: .utf8)) == "rename test" &&
              (try? String(contentsOf: conflictFile, encoding: .utf8)) == "conflict",
              "keyboard rename rejects a duplicate without replacing either file")
    let reviewBurst = try (1...20).map { try fixture("11-24/Folge-\($0).jpg", "review burst \($0)") }
    viewer.paths.append(contentsOf: reviewBurst)
    let marker = year.appendingPathComponent(PhotoYearProject.markerName)
    func markerInode() throws -> UInt64 {
        let attributes = try fm.attributesOfItem(atPath: marker.path)
        guard let inode = attributes[.systemFileNumber] as? NSNumber else { throw FolderMoveError.changed }
        return inode.uint64Value
    }
    try viewer.flushProjectChanges()
    var lastInode = try markerInode()
    var writesDuringBurst = 0
    for file in reviewBurst {
        guard let position = viewer.paths.firstIndex(of: file) else { throw FolderMoveError.changed }
        try check(viewer.transition(position, ReviewStatus.kept.rawValue) && MediaReview.read(file).kept,
                  "review burst writes the file attribute immediately for \(file.lastPathComponent)")
        let inode = try markerInode()
        if inode != lastInode { writesDuringBurst += 1 }
        lastInode = inode
    }
    try check(writesDuringBurst == 0, "twenty fast decisions defer all project-file rewrites")
    RunLoop.current.run(until: Date().addingTimeInterval(0.75))
    try check(try markerInode() != lastInode &&
              (try PhotoYearProject.read(in: year))?.reviews?.keys.filter { $0.hasPrefix("11-24/") }.count == 20,
              "one debounced project replacement persists the twenty decisions")
    let afterBatch = try markerInode()
    RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    try check(try markerInode() == afterBatch, "the timer does not rewrite a flushed batch")

    guard let last = reviewBurst.last, let position = viewer.paths.firstIndex(of: last) else {
        throw FolderMoveError.changed
    }
    try check(viewer.transition(position, ReviewStatus.unreviewed.rawValue) && MediaReview.read(last).isEmpty,
              "resetting a decision clears the attribute flags immediately")
    viewer.scheduleLastMedia(last)
    let projectLock = open(year.appendingPathComponent(".fotosort-project.lock").path, O_RDWR | O_NOFOLLOW)
    guard projectLock >= 0 else { throw FolderMoveError.changed }
    do {
        defer { close(projectLock) }
        guard flock(projectLock, LOCK_EX | LOCK_NB) == 0 else { throw FolderMoveError.changed }
        var allowedToClose = true
        answer([.alertFirstButtonReturn]) { allowedToClose = viewer.windowShouldClose(viewer.window) }
        try check(!allowedToClose && markerInode() == afterBatch,
                  "a busy project blocks closing and retains pending review changes")
    }
    try check(viewer.windowShouldClose(viewer.window), "the viewer closes after retrying the pending write")
    let stateAfterClose = try PhotoYearProject.read(in: year)
    try check(stateAfterClose?.reviewBackup(for: last, in: year) == nil &&
              stateAfterClose?.lastMedia == "11-24/" + last.lastPathComponent,
              "viewer close commits pending review changes before another year or export")
    try check(viewer.transition(position, ReviewStatus.kept.rawValue), "queue a decision before app termination")
    try check(viewer.applicationShouldTerminate(app) == .terminateNow &&
              (try PhotoYearProject.read(in: year))?.reviewBackup(for: last, in: year) != nil,
              "graceful termination saves pending review changes")
    var schedule = ProjectWriteSchedule()
    let plannedWrites = (0..<20).compactMap { step -> TimeInterval? in
        let now = 100 + Double(step) * 0.25
        return schedule.editingDelay(at: now).map { now + $0 }
    }
    try check(plannedWrites.first == 100.5 && plannedWrites.count == 20 &&
              plannedWrites.max() == 105 && schedule.editingDelay(at: 105) == nil,
              "continuous decisions respect the five-second ceiling with a simulated clock")
    var retrySchedule = ProjectWriteSchedule()
    let backoff = (0..<8).compactMap { _ -> TimeInterval? in
        retrySchedule.beginAttempt()
        return retrySchedule.failedAttemptDelay()
    }
    try check(backoff == [2, 4, 8, 16, 32, 60, 60, 60] && retrySchedule.failedAttemptDelay() == nil,
              "failed-write backoff doubles and caps at sixty seconds")
    retrySchedule = ProjectWriteSchedule()
    try check(retrySchedule.failedAttemptDelay() == 2, "a new write failure starts a fresh backoff")

    let afterQuit = try markerInode()
    // The alternating review decision can match the saved value when the timer fires.
    // Keep an independent pending position so the write is always observable.
    viewer.scheduleLastMedia(reviewBurst[0])
    let burstStart = ProcessInfo.processInfo.systemUptime
    var burstInterval: TimeInterval?
    var nextStatus = ReviewStatus.unreviewed
    while ProcessInfo.processInfo.systemUptime - burstStart < 8 {
        guard viewer.transition(position, nextStatus.rawValue) else { throw FolderMoveError.changed }
        nextStatus = nextStatus == .kept ? .unreviewed : .kept
        RunLoop.current.run(until: Date().addingTimeInterval(0.10))
        if try markerInode() != afterQuit {
            burstInterval = ProcessInfo.processInfo.systemUptime - burstStart
            break
        }
    }
    regression(burstInterval != nil,
               "native timer saves during continuous decisions with scheduling tolerance")
    try viewer.flushProjectChanges()

    let lockedInode = try markerInode()
    let failingLock = open(year.appendingPathComponent(".fotosort-project.lock").path, O_RDWR | O_NOFOLLOW)
    guard failingLock >= 0 else { throw FolderMoveError.changed }
    do {
        defer { close(failingLock) }
        guard flock(failingLock, LOCK_EX | LOCK_NB) == 0 else { throw FolderMoveError.changed }
        let priorFlags = MediaReview.read(last)
        try check(viewer.writeBookmark(position, expected: priorFlags.bookmarked, value: !priorFlags.bookmarked),
                  "queue a bookmark while the portable project is locked")
        viewer.scheduleLastMedia(reviewBurst[0])
        RunLoop.current.run(until: Date().addingTimeInterval(0.65))
        let retry = viewer.projectWriteTimer?.fireDate
        try check(viewer.transition(position, priorFlags.kept ? ReviewStatus.unreviewed.rawValue : ReviewStatus.kept.rawValue),
                  "a new decision still writes its attribute while waiting to retry the backup")
        regression(retry == viewer.projectWriteTimer?.fireDate && (retry?.timeIntervalSinceNow ?? 0) > 1,
                   "new decisions keep the two-second retry delay after a failed write")
        let retryStarted = Date()
        viewer.projectWriteTimer?.fire()
        regression((viewer.projectWriteTimer?.fireDate.timeIntervalSince(retryStarted) ?? 0) >= 3.9,
                   "the second automatic retry backs off to four seconds")
        let flagsBeforeClosing = MediaReview.read(last)
        var allowedToClose = false
        answer([.alertSecondButtonReturn]) { allowedToClose = viewer.windowShouldClose(viewer.window) }
        let noCloseChanges = viewer.pendingReviewBackups.isEmpty && viewer.pendingLastMedia == nil &&
            viewer.projectWriteTimer == nil
        let unchangedOnClose = try markerInode() == lockedInode && MediaReview.read(last) == flagsBeforeClosing
        regression(allowedToClose && noCloseChanges && unchangedOnClose,
                   "explicit close without backup discards pending project changes and preserves file attributes")

        try check(viewer.writeBookmark(position, expected: flagsBeforeClosing.bookmarked, value: !flagsBeforeClosing.bookmarked),
                  "queue a decision before quitting with a locked project")
        let flagsBeforeQuitting = MediaReview.read(last)
        var termination = NSApplication.TerminateReply.terminateCancel
        answer([.alertSecondButtonReturn]) { termination = viewer.applicationShouldTerminate(app) }
        let noQuitChanges = viewer.pendingReviewBackups.isEmpty && viewer.pendingLastMedia == nil &&
            viewer.projectWriteTimer == nil
        let unchangedOnQuit = try markerInode() == lockedInode && MediaReview.read(last) == flagsBeforeQuitting
        regression(termination == .terminateNow && noQuitChanges && unchangedOnQuit,
                   "explicit quit without backup discards pending project changes and preserves file attributes")
    }
    try check(regressions.isEmpty, regressions.joined(separator: " / "))
    print("TREE OPERATIONS SELFTEST PASS")
}

func workingPositionMatrix() throws {
    let root = URL(fileURLWithPath: "/fixture/2025", isDirectory: true)
    let order = [
        "Familie/Photo.png", "01-01/aussortiert/Photo.png", "01-01/A.png", "01-01/B.png", "01-01/C.png",
        "Reise/01-02/Photo.png", "01-03/Photo.png", "01-04/Photo.png"
    ].map { root.appendingPathComponent($0) }
    let indices = Array(order.indices)
    let masks: [(ReviewFilter, [Int])] = [
        (.all, indices), (.kept, [0, 3, 5, 6]), (.rejected, [1]),
        (.unreviewed, [2, 4, 7]), (.bookmarked, [0, 1, 4, 5, 7])
    ]
    let commands: [(WorkingCommand, Bool)] = [
        (.review(.rejected), true), (.review(.kept), true), (.trash(permanent: false), true),
        (.placeInTheme(root.appendingPathComponent("Schule")), true), (.returnToDay, true),
        (.transfer(root, move: true, duplicate: false), true), (.clipboard(cut: false), false)
    ]
    let rejected = order[1]
    var count = 0
    for (filter, mask) in masks {
        let visible = mask.map { order[$0] }
        let available = Set(visible)
        let anchors: [(WorkingPosition.Anchor, Int)] = visible.enumerated().map { (.file($0.element), $0.offset) }
            + [(.folder(root.appendingPathComponent("01-01")), mask.count { $0 < 1 })]
        for (anchor, index) in anchors {
            let from = min(index, visible.count - 1)
            let selections: [[URL]] = [
                [visible[from]], Array(visible.dropFirst(from).prefix(3)),
                Array(visible[max(0, from - 2)...from]), [visible[from], visible.last!],
                visible.enumerated().filter { $0.offset != from && $0.offset.isMultiple(of: 2) }.map(\.element),
                [visible.first!, visible.last!]
            ]
            for files in selections where !files.isEmpty {
                for (command, advances) in commands {
                    let affected = Set(files)
                    let rejects = command == .review(.rejected)
                    let post = available
                    let candidates = visible.enumerated().filter { !affected.contains($0.element) && (!rejects || $0.element != rejected) }
                    let expected: WorkingPosition.Anchor
                    if case .file(let current) = anchor, !advances || !affected.contains(current) {
                        expected = anchor
                    } else if case .folder = anchor, !advances {
                        expected = anchor
                    } else {
                        let after = candidates.first { offset, _ in
                            if case .folder = anchor { return offset >= index }
                            return offset > index
                        }
                        expected = (after ?? candidates.last).map { .file($0.element) } ?? {
                            if case .file(let current) = anchor { return .folder(mediaDay(current)) }
                            return anchor
                        }()
                    }
                    let state = WorkingPosition(order: visible, anchor: anchor, folderOffset: index)
                    let actual = state.successor(in: post, affected: affected, advances: advances) {
                        !rejects || $0 != rejected
                    }
                    guard actual == expected else {
                        throw FolderMoveError.invalid("Working position mismatch: \(filter) \(anchor) \(command) \(files)")
                    }
                    count += 1
                }
            }
        }
    }
    let first = WorkingPosition(order: order, anchor: .file(order[0]), folderOffset: nil)
    guard first.successor(in: [order[1]], affected: [order[0]], advances: true) == .file(order[1]),
          first.successor(in: [], affected: Set(order), advances: true) == .folder(mediaDay(order[0])),
          first.successor(in: [order[4]], affected: [], advances: false) == .file(order[4]) else {
        throw FolderMoveError.invalid("Working position must recheck the active filter after a command")
    }
    print("WORKING POSITION PASS \(count + 3)")
}
