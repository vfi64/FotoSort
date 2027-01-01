import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

final class ContextVideoView: AVPlayerView {
    var contextProvider: (() -> NSMenu?)?
    override func menu(for event:NSEvent)->NSMenu? { contextProvider?() ?? super.menu(for:event) }
}

final class GroupHandle: NSTextField {
    var onDrag: ((NSEvent,Int)->Void)?
    override func mouseDown(with event:NSEvent) { onDrag?(event,0) }
    override func mouseDragged(with event:NSEvent) { onDrag?(event,1) }
    override func mouseUp(with event:NSEvent) { onDrag?(event,2) }
}
final class GroupBox: NSBox {
    var groupName = ""
    func updatePalette() {
        let dark = effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        fillColor = dark ? NSColor(srgbRed:0.19,green:0.23,blue:0.30,alpha:1) : NSColor(srgbRed:0.92,green:0.95,blue:0.99,alpha:1)
        borderColor = dark ? NSColor(srgbRed:0.39,green:0.45,blue:0.54,alpha:1) : NSColor(srgbRed:0.81,green:0.85,blue:0.91,alpha:1)
        needsDisplay = true
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updatePalette()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePalette()
    }
}
final class ToolCanvas: NSView { override var isFlipped: Bool { true } }

func sightState(_ url: URL) -> Int { ReviewStatus.forFile(url, flags: MediaReview.read(url)).rawValue }


func mediaDay(_ u:URL)->URL { let p=u.deletingLastPathComponent(); return p.lastPathComponent == "aussortiert" ? p.deletingLastPathComponent() : p }
final class TreeNode: NSObject {
    let title: String
    let index: Int?
    let file: URL?
    let folder: URL?
    let group: String?
    let kind: FolderRowKind?
    var displayTitle: String
    var sortDate: String?
    var children = [TreeNode]()
    weak var parent: TreeNode?
    init(_ title: String, _ index: Int? = nil, file: URL? = nil, folder: URL? = nil, group: String? = nil, kind: FolderRowKind? = nil) {
        self.title = title; self.index = index; self.file = file; self.folder = folder; self.group = group; self.kind = kind
        displayTitle = title
    }
}
final class FormatTooltipRow: NSView {
        var regions: [(NSView, String)] = []
        private var hints: [Int: String] = [:]
        override func layout() {
            super.layout()
            removeAllToolTips()
            hints.removeAll()
            for (field, message) in regions {
                let rect = convert(field.bounds, from: field).intersection(bounds)
                if !rect.isEmpty {
                    let tag = addToolTip(rect, owner: self, userData: nil)
                    hints[tag] = message
                }
            }
        }
        @objc func view(_ view: NSView, stringForToolTip tag: Int, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
            return hints[tag] ?? ""
        }
    }
    final class BlueRow: NSTableRowView {
    var isWorkingPosition = false {
        didSet { if isWorkingPosition != oldValue { needsDisplay = true } }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        NSColor(srgbRed: 0.23, green: 0.40, blue: 0.66, alpha: 1).setFill()
        NSBezierPath(rect: bounds).fill()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isWorkingPosition else { return }
        (isSelected ? NSColor.white : .labelColor).setFill()
        NSBezierPath(roundedRect: NSRect(x: 2, y: (bounds.height - 14) / 2, width: 3, height: 14),
                     xRadius: 1.5, yRadius: 1.5).fill()
    }
}
final class ContextOutline: NSOutlineView {
    var contextProvider: ((NSEvent)->NSMenu?)?
    var allowFocus: (() -> Bool)?
    override func becomeFirstResponder() -> Bool {
        guard allowFocus?() ?? true else { return false }
        return super.becomeFirstResponder()
    }
    override func menu(for event:NSEvent)->NSMenu? {contextProvider?(event)}
    var selectMediaRows: (() -> Void)?
    var modifySelection: ((Int, NSEvent.ModifierFlags) -> Bool)?
    var finishPlainClick: ((Int) -> Void)?
    var captureClickPosition: (() -> ViewerPosition?)?
    var recordClickPosition: ((ViewerPosition?) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let position = captureClickPosition?()
        defer { recordClickPosition?(position) }
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if row >= 0, modifiers == .command || modifiers == .shift,
           modifySelection?(row, modifiers) == true {
            window?.makeFirstResponder(self)
            return
        }
        let item = row >= 0 ? item(atRow: row) as? TreeNode : nil
        super.mouseDown(with: event)
        if modifiers.isEmpty, event.clickCount == 1, let item {
            let current = self.row(forItem: item)
            if current >= 0, selectedRowIndexes.contains(current) { finishPlainClick?(current) }
        }
    }

    override func selectAll(_ sender: Any?) {
        if let selectMediaRows { selectMediaRows() }
        else { super.selectAll(sender) }
    }

    var scrollOrigin: NSPoint? { enclosingScrollView?.contentView.bounds.origin }

    func restoreScrollOrigin(_ origin: NSPoint?) {
        guard let origin, let scroll = enclosingScrollView else { return }
        let clip = scroll.contentView
        let target = clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin
        guard target != clip.bounds.origin else { return }
        clip.scroll(to: target)
        scroll.reflectScrolledClipView(clip)
    }

    override func expandItem(_ item: Any?, expandChildren: Bool) {
        let origin = scrollOrigin
        super.expandItem(item, expandChildren: expandChildren)
        restoreScrollOrigin(origin)
    }

    override func collapseItem(_ item: Any?, collapseChildren: Bool) {
        let origin = scrollOrigin
        super.collapseItem(item, collapseChildren: collapseChildren)
        restoreScrollOrigin(origin)
    }

    override func scrollRowToVisible(_ row: Int) {
        guard row >= 0, row < numberOfRows else { return }
        guard let scroll = enclosingScrollView, var origin = scrollOrigin else {
            super.scrollRowToVisible(row)
            return
        }
        var viewport = scroll.documentVisibleRect
        let bounds = rect(ofRow: row)
        if scroll.hasHorizontalScroller, scroll.scrollerStyle == .overlay, frame.width > viewport.width {
            viewport.size.height -= NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
        }
        let stride = bounds.height + intercellSpacing.height
        let margin = stride * min(3, max(0, floor((viewport.height - bounds.height) / (2 * stride))))
        if bounds.minY < viewport.minY + margin {
            origin.y += bounds.minY - viewport.minY - margin
        } else if bounds.maxY > viewport.maxY - margin {
            origin.y += bounds.maxY - viewport.maxY + margin
        }
        restoreScrollOrigin(origin)
    }
}
final class Viewer: NSObject, NSApplicationDelegate, NSWindowDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let tree=ContextOutline();let sidebar=NSScrollView();var treeRoots=[TreeNode]();var nodes=[Int:TreeNode]();var treeNeedsReload = true { didSet { if treeNeedsReload { navigationCache = nil } } };var syncing=false;var sidebarWidth:NSLayoutConstraint?; var treePanel:NSPanel?; let treeHost=NSView(); var treeDisplay=1; var treeHostWidth:NSLayoutConstraint?; var treeHostConstraints=[NSLayoutConstraint](); let treeModes=NSSegmentedControl(labels:[fsText("Alle", "All"),fsText("Aktuell", "Current"),fsText("Manuell", "Manual")],trackingMode:.selectOne,target:nil,action:nil); var treeMode=1
    private var manualTreeExpansion = Set<WorkingPosition.Anchor>()
    var photoComparison: PhotoComparisonWindow?
    var yearProject: PhotoYearProject?
    var yearProjectError: String?
    var pendingLastMedia: String?
    var pendingReviewBackups: [String: MediaReviewBackup?] = [:]
    var projectWriteTimer: Timer?
    var projectWriteSchedule = ProjectWriteSchedule()
    var folderLocks = FolderLocks(root: nil) { didSet { invalidateNavigation() } }
    var folderClipboard: FolderClipboard?
    var preserveTreeSelection = false
    var pinnedSelectionAnchor: WorkingPosition.Anchor?
    var selectionExtent: WorkingPosition.Anchor?
    var workingFilePasteboard: NSPasteboard = .general
    var cutFilePasteboardChange: Int?
    var treePresentation = FileTreePresentation(
        order: FileTreePresentation.NameOrder(rawValue: UserDefaults.standard.integer(forKey: "treeNameOrder")) ?? .standard,
        grouping: FileTreePresentation.FolderGrouping(rawValue: UserDefaults.standard.integer(forKey: "treeFolderGrouping")) ?? .standard,
        onlyOpen: UserDefaults.standard.bool(forKey: "treeOnlyOpen"))

    lazy var viewingPeriod: CapturePeriod? = {
        guard let url = Bundle.main.url(forResource: "period", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CapturePeriod.self, from: data)
    }()

    func captureDay(_ folder: String) -> String? {
        guard let year=dayURL else { return nil }
        guard let day = dateKey(folder, year: year.lastPathComponent) else { return nil }
        let full = year.lastPathComponent + "-" + day
        return viewingPeriod?.contains(full) == false ? nil : full
    }

    func validDayName(_ name: String) -> Bool { captureDay(name) != nil }
    func safeYear(_ year:URL)->Bool {
        guard let target=manifestURL("target"),let source=manifestURL("source"),
              let protectedSources else{return false}
        return ([source] + protectedSources).allSatisfy { safeWorkYear(year, target, $0) }
    }
    func dayNamePrompt(_ title:String,_ initial:String)->String? {
        let a=NSAlert();a.messageText=title;a.informativeText=viewingPeriod == nil ? fsText("Aufnahmetag im Format MM-TT","Capture day in MM-DD format") : fsText("Aufnahmetag im Format MM-TT, innerhalb des Projektzeitraums.","Capture day in MM-DD format, inside the project date range.");a.addButton(withTitle:fsText("Bestätigen","Confirm"));a.addButton(withTitle:fsText("Abbrechen","Cancel"))
        let field=NSTextField(string:initial);field.frame=NSRect(x:0,y:0,width:220,height:24);a.accessoryView=field
        guard fsReadableAlert(a) == .alertFirstButtonReturn else{return nil}
        guard validDayName(field.stringValue) else{operationError(fsText("Ungültiger Aufnahmetag","Invalid capture day"));return nil};return field.stringValue
    }
    @objc func dayFolderAction(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { runWorkingCommand(.removeEmptyFolder, target: .destination(folder)) }
    }

    func treeFolder(_ node: TreeNode) -> URL? {
        if let i=node.index,paths.indices.contains(i) { return paths[i].deletingLastPathComponent() }
        return node.folder
    }
    func treeSafeFolder(_ folder: URL) -> Bool {
        guard let year=dayURL, safeYear(year), let target=manifestURL("target"), let source=manifestURL("source"),
              let area=workingArea(folder, in:year), safeSightRoot(area,target,source), isWorkingDirectory(folder) else { return false }
        return !folder.deletingLastPathComponent().pathComponents.dropFirst(year.pathComponents.count).contains("aussortiert")
    }
    func addMediaActions(_ menu:NSMenu,_ u:URL) {
            let ext=u.pathExtension.lowercased()
            let image=imageRotationExtensions.contains(ext), movie=videoRotationExtensions.contains(ext)
            let rotations = ["rotate", "rotateClockwise"]
            let actions = image ? rotations + ["horizontal","vertical","redeye","perspective","horizon","sharpen","upscale","color","filter","retouch","smudge","date","qualityCheck"] : movie ? rotations + ["videoEdit","frame","play"] : ext == "pdf" ? rotations : []
            for key in actions + (conversionKind(u) != nil ? ["convert"] : []) {
                if key == "upscale", CGImageSourceCreateWithURL(u as CFURL, nil).map({ CGImageSourceGetCount($0) == 1 }) != true { continue }
                if let command=commands.first(where:{$0.0==key}) {
                    let item=NSMenuItem(title:command.2,action:#selector(treeEdit(_:)),keyEquivalent:"")
                    item.target=self;item.representedObject=["url":u,"action":key] as [String:Any];menu.addItem(item)
                }
            }
    }
    func pictureContext(includeRegion: Bool = false)->NSMenu? {
        guard !conversionInProgress,valid,paths.indices.contains(index),checkedMedia(paths[index]) else{return nil}
        let file = paths[index]
        let menu = NSMenu()
        menu.autoenablesItems = false
        if includeRegion, picture.photoPaste != nil {
            menu.addItem(withTitle: fsText("Einfügen absetzen", "Place Pasted Image"),
                         action: #selector(applyPhotoPasteFromMenu(_:)), keyEquivalent: "").target = self
            menu.addItem(withTitle: fsText("Einfügen verwerfen", "Discard Paste"),
                         action: #selector(discardPhotoPasteFromMenu(_:)), keyEquivalent: "").target = self
            addPhotoSessionItem(menu, name: "save", title: fsText("Sichern …", "Save…"))
            return menu
        }
        if includeRegion && canPastePhoto {
            let item = menu.addItem(withTitle: fsText("Bild einfügen", "Paste Image"),
                                   action: #selector(pastePhotoFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.isEnabled = PhotoClipboard.containsImage(.general)
            addPhotoSessionItem(menu, name: "all", title: fsText("Ganzes Bild auswählen", "Select All Photo Pixels"))
            addPhotoSessionItem(menu, name: "invert", title: fsText("Auswahl umkehren", "Invert Selection"))
            addPhotoSessionItem(menu, name: "fill", title: fsText("Farbeimer", "Paint Bucket"))
            addPhotoSessionItem(menu, name: "foreground", title: fsText("Motiv auswählen", "Select Subject"))
            if photoSession != nil {
                menu.addItem(.separator())
                addPhotoSessionItem(menu, name: "undo", title: fsText("Bildschritt rückgängig", "Undo Photo Edit"))
                addPhotoSessionItem(menu, name: "redo", title: fsText("Bildschritt wiederholen", "Redo Photo Edit"))
                addPhotoSessionItem(menu, name: "save", title: fsText("Sichern …", "Save…"))
                addPhotoSessionItem(menu, name: "discard", title: fsText("Bildänderungen verwerfen", "Discard Photo Edits"))
            }
            menu.addItem(.separator())
        }
        if includeRegion && photoRegionAvailable {
            menu.addItem(withTitle: fsText("Auswahl kopieren", "Copy Selection"),
                         action: #selector(copyPhotoRegionFromMenu(_:)), keyEquivalent: "").target = self
            addPhotoSessionItem(menu, name: "cut", title: fsText("Auswahl ausschneiden", "Cut Selection"))
            addPhotoSessionItem(menu, name: "delete", title: fsText("Auswahl transparent machen", "Clear Selection"))
            menu.addItem(withTitle: fsText("Auf Auswahl beschneiden", "Crop to Selection"),
                         action: #selector(cropPhotoRegionFromMenu(_:)), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        addMediaActions(menu, file)
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let rename = menu.addItem(withTitle: fsText("Umbenennen", "Rename"), action: #selector(treeRename(_:)), keyEquivalent: "")
        rename.target = self
        rename.representedObject = file
        addReviewMenuItems(to: menu, files: [file])
        addTrashMenuItems(to: menu, files: [file])
        return menu
    }
    func treeContext(_ event:NSEvent)->NSMenu? {
        let row=tree.row(at:tree.convert(event.locationInWindow,from:nil));guard !conversionInProgress,row>=0,let node=tree.item(atRow:row) as? TreeNode,node.kind != .separator else{return nil}
        if !tree.selectedRowIndexes.contains(row), let id = selectionID(node) {
            selectTreeRows([id], anchor: workingAnchor ?? id, preview: id, scroll: false)
        }
        let menu=NSMenu();menu.autoenablesItems=false
        if node.kind == .year, let year = dayURL {
            let create = menu.addItem(withTitle: fsText("Neues Zeitraumverzeichnis …", "New Date-Range Folder …"),
                                      action: #selector(createYearFolder(_:)), keyEquivalent: "")
            create.target = self
            create.representedObject = year
            create.isEnabled = safeYear(year)
        }
        if let folder = dayCreationParent(for: node) {
            let item = menu.addItem(withTitle: fsText("Neues Tagesverzeichnis …", "New Day Folder …"),
                                    action: #selector(createDayFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = folder
            item.isEnabled = workingCommandBlock(.createDay, target: .destination(folder)) == nil
        }
        if node.kind == .day, let folder = node.folder {
            let item = menu.addItem(withTitle: fsText("Tagesverzeichnis duplizieren", "Duplicate Day Folder"),
                                    action: #selector(duplicateDayFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = folder
            item.isEnabled = workingCommandBlock(.transfer(nil, move: false, duplicate: true), target: .folders([folder])) == nil
        }
        let chosenDays = tree.selectedRowIndexes.contains(row) ? treeSelectedNodes() : [node]
        let dayFolders = chosenDays.compactMap(folderDragURL)
        if !dayFolders.isEmpty, dayFolders.count == chosenDays.count {
            let item = menu.addItem(withTitle: fsText("Zeitraum aus Auswahl anlegen …", "New Date-Range Folder from Selection …"),
                                    action: #selector(createYearFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dayFolders
            addPeriodDestinations(to: menu, for: dayFolders)
        }
        let dates = chosenDays.compactMap { item in
            item.folder.flatMap { isGroupableDay($0) ? String($0.lastPathComponent.prefix(5)) : nil }
        }
        if !dates.isEmpty, dates.count == chosenDays.count {
            let membership = dayGroups().membership
            if dates.contains(where: { membership[$0] != nil }) {
                let remove = menu.addItem(withTitle: fsText("Aus Gruppe lösen", "Remove from group"),
                                          action: #selector(ungroupDays(_:)), keyEquivalent: "")
                remove.target = self
                remove.representedObject = dates
            }
        }
        if let group = node.group {
            let item = menu.addItem(withTitle: fsText("Gruppe auflösen", "Ungroup days"), action: #selector(ungroupDays(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = dayGroups().membership.filter { $0.value == group }.map(\.key)
            return menu
        }
        if chosenDays.allSatisfy({ $0.kind == .day }) {
            let folders = chosenDays.compactMap(folderDragURL)
            if folders.count == chosenDays.count {
                for (title, tag) in [(fsText("Ausschneiden", "Cut"), 1), (fsText("Kopieren", "Copy"), 0)] {
                    let item = menu.addItem(withTitle: title, action: #selector(saveFolderClipboard(_:)), keyEquivalent: "")
                    item.target = self
                    item.tag = tag
                    item.representedObject = folders
                }
            }
            if chosenDays.count > 1 { return menu.items.isEmpty ? nil : menu }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
        }
        if let year = dayURL {
            let selectedMedia = chosenDays.compactMap { item in item.index.map { paths[$0] } }
            if selectedMedia.count == chosenDays.count { addReviewMenuItems(to: menu, files: selectedMedia) }
            addThemeDestinations(to: menu, for: selectedMedia, count: chosenDays.count)
            if !selectedMedia.isEmpty, selectedMedia.count == chosenDays.count,
               selectedMedia.allSatisfy({ isThemeMedia($0, in: year) }) {
                let item = menu.addItem(withTitle: fsText("In Tagesverzeichnis zurücklegen", "Return to Day Folder"),
                                        action: #selector(returnSelectedThemes(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = selectedMedia
            }
        }
        if chosenDays.count > 1 {
            let files = selectedWorkingFiles()
            guard files.count == chosenDays.count else {
                if let trashFiles = trashSelection(permanently: false, treeFocused: true) {
                    addTrashMenuItems(to: menu, files: trashFiles, allowPermanent: false)
                }
                return menu.items.isEmpty ? nil : menu
            }
            if photoComparisonSelection != nil {
                let compare = menu.addItem(withTitle: fsText("Zwei Fotos vergleichen …", "Compare two photos …"),
                                           action: #selector(compareSelectedPhotos), keyEquivalent: "")
                compare.target = self
            }
            if canMergeHDRSelection {
                let hdr = menu.addItem(withTitle: fsText("Zu HDR zusammenführen …", "Merge to HDR …"), action: #selector(mergeSelectedHDR(_:)), keyEquivalent: "")
                hdr.target = self
            }
            if PhotoStitch.accepts(files) {
                let stitch = menu.addItem(withTitle: fsText("Überlappende Fotos zusammensetzen …", "Stitch overlapping photos …"),
                                          action: #selector(stitchPhotos(_:)), keyEquivalent: "")
                stitch.target = self
                stitch.representedObject = files
            }
            if canMergeHDRSelection || PhotoStitch.accepts(files) { menu.addItem(.separator()) }
            for (title,key) in [(fsText("Auswahl ausschneiden","Cut selection"),"x"),(fsText("Auswahl kopieren","Copy selection"),"c"),(fsText("Auswahl duplizieren","Duplicate selection"),"d")] {let m=NSMenuItem(title:title,action:#selector(batchMenu(_:)),keyEquivalent:"");m.target=self;m.representedObject=key;menu.addItem(m)}
            addTrashMenuItems(to: menu, files: files)
            return menu
        }
        func add(_ title:String,_ action:Selector,_ url:URL) {let item=NSMenuItem(title:title,action:action,keyEquivalent:"");item.target=self;item.representedObject=url;menu.addItem(item)}
        if let i=node.index,paths.indices.contains(i),checkedMedia(paths[i]) {
            let u=paths[i]
            addMediaActions(menu,u)
            if !menu.items.isEmpty {menu.addItem(.separator())}
            add(fsText("Ausschneiden", "Cut"), #selector(treeCut(_:)), u)
            add(fsText("Kopieren","Copy"),#selector(treeCopy(_:)),u)
            add(fsText("Duplizieren","Duplicate"),#selector(treeDuplicate(_:)),u)
            add(fsText("Umbenennen","Rename"),#selector(treeRename(_:)),u)
            add(fsText("Verschieben …","Move …"),#selector(treeMove(_:)),u)
            addTrashMenuItems(to: menu, files: [u])
            menu.addItem(.separator())
        }
        if let year=dayURL,safeYear(year) {
            func folderAction(_ title:String,_ tag:Int,_ url:URL) {let m=NSMenuItem(title:title,action:#selector(dayFolderAction(_:)),keyEquivalent:"");m.target=self;m.tag=tag;m.representedObject=url;menu.addItem(m)}
            if node === treeRoots.first {
                add(fsText("Im Finder zeigen", "Show in Finder"), #selector(treeReveal(_:)), year)
            }
            if node.kind == .day, let folder = node.folder, treeSafeFolder(folder),
               (try? FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty) == true {
                folderAction(fsText("Leeren Tagesordner entfernen …","Remove empty day folder …"),2,folder)
            }
            if node.kind == .period, let folder = node.folder, treeSafeFolder(folder),
               (try? FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty) == true {
                add(fsText("Leeren Zeitraumordner entfernen …", "Remove empty date-range folder …"), #selector(removeEmptyPeriod(_:)), folder)
            }
            if let folder = node.folder, [.day, .period, .theme].contains(node.kind) {
                add(fsText("Umbenennen", "Rename"), #selector(renameTreeFolder(_:)), folder)
                if node.kind == .theme { add(fsText("Löschen …", "Delete …"), #selector(manageThemeFromTree(_:)), folder) }
            }
            if let target = treeTargetFolder(node), let clip = folderClipboard, acceptsFolderSelection(clip.folders, into: target) {
                add(fsText("Hier einsetzen", "Paste here"), #selector(pasteFolderClipboard(_:)), target)
            }
        }
        if node.index == nil, let folder = treeFolder(node) {
            add(lockTitle(folder), #selector(toggleFolderLockMenu(_:)), folder)
        }
        if let folder = treeTargetFolder(node), canPlaceMedia(in: folder), folderClipboard == nil {
            add(fsText("Hier einsetzen", "Paste here"), #selector(treePaste(_:)), folder)
        }
        if let folder = treeFolder(node), !isYearTarget(folder), treeSafeFolder(folder) {
            add(fsText("Im Finder zeigen", "Show in Finder"), #selector(treeReveal(_:)), folder)
        }
        return menu.items.isEmpty ? nil : menu
    }
    @objc func batchMenu(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String else { return }
        switch key {
        case "x", "c": runWorkingCommand(.clipboard(cut: key == "x"))
        case "d": runWorkingCommand(.transfer(nil, move: false, duplicate: true))
        case "delete": runWorkingCommand(.trash(permanent: false))
        default: break
        }
    }

    func selectedWorkingFiles()->[URL] {
        tree.selectedRowIndexes.compactMap { row in
            guard let n=tree.item(atRow:row) as? TreeNode,let i=n.index,paths.indices.contains(i),checkedMedia(paths[i]) else{return nil};return paths[i]
        }
    }
    func outlineView(_ outlineView:NSOutlineView,pasteboardWriterForItem item:Any)->NSPasteboardWriting? {
        guard let node = item as? TreeNode else { return nil }
        if let i = node.index, paths.indices.contains(i), checkedMedia(paths[i]) { return paths[i] as NSURL }
        if let folder = node.folder, isGroupableDay(folder) { return folder as NSURL }
        return folderDragURL(node) as NSURL?
    }
    private func draggedURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []).compactMap { $0 as? URL }
    }
    func outlineView(_ outlineView:NSOutlineView,validateDrop info:NSDraggingInfo,proposedItem item:Any?,proposedChildIndex childIndex:Int)->NSDragOperation {
        if !conversionInProgress, (info.draggingSource as? NSOutlineView) === tree, let node = item as? TreeNode, node.group != nil {
            let days = draggedURLs(info)
            guard !days.isEmpty, days.allSatisfy(isGroupableDay) else { return [] }
            outlineView.setDropItem(node, dropChildIndex: NSOutlineViewDropOnItemIndex)
            return .move
        }
        guard !conversionInProgress, (info.draggingSource as? NSOutlineView) === tree,
              let n = item as? TreeNode, n.index == nil,
              let folder = treeTargetFolder(n) else { return [] }
        let urls = draggedURLs(info)
        if urls.contains(where: isWorkingDirectory) {
            guard acceptsFolderSelection(urls, into: folder) else { return [] }
        } else {
            guard canPlaceMedia(in: folder),
                  !urls.isEmpty, urls.allSatisfy({ checkedMedia($0) && paths.contains($0) }) else { return [] }
        }
        outlineView.setDropItem(n,dropChildIndex:NSOutlineViewDropOnItemIndex)
        return NSEvent.modifierFlags.contains(.option) ? .copy : .move
    }
    func outlineView(_ outlineView:NSOutlineView,acceptDrop info:NSDraggingInfo,item:Any?,childIndex:Int)->Bool {
        if !conversionInProgress, (info.draggingSource as? NSOutlineView) === tree, let group = (item as? TreeNode)?.group {
            let days = draggedURLs(info)
            guard days.allSatisfy(isGroupableDay) else { return false }
            return changeDayGroups(days.map { String($0.lastPathComponent.prefix(5)) }, to: group)
        }
        guard !conversionInProgress, (info.draggingSource as? NSOutlineView) === tree,
              let node = item as? TreeNode, node.index == nil,
              let folder = treeTargetFolder(node) else { return false }
        let urls = draggedURLs(info)
        let copies = NSEvent.modifierFlags.contains(.option)
        if urls.contains(where: isWorkingDirectory) {
            return acceptFolderMove(urls, into: folder, copies: copies)
        }
        guard canPlaceMedia(in: folder),
              !urls.isEmpty, urls.allSatisfy({checkedMedia($0) && paths.contains($0)}) else { return false }
        return batchTransfer(urls, folder, !copies, false)
    }
    func finderShortcut(_ key: String, move: Bool = false) {
        switch key {
        case "x", "c": runWorkingCommand(.clipboard(cut: key == "x"))
        case "d": runWorkingCommand(.transfer(nil, move: false, duplicate: true))
        case "v": runWorkingCommand(.paste(move: move))
        case "delete": runWorkingCommand(.trash(permanent: false))
        case "r":
            if reviewUsesTreeSelection(), let folder = treeSelectedNodes().first.flatMap(treeTargetFolder),
               treeSelectedNodes().allSatisfy({ $0.index == nil }) {
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } else if case .files(let files) = workingTarget(for: .clipboard(cut: false)) {
                NSWorkspace.shared.activateFileViewerSelecting(files)
            }
        default: break
        }
    }

    @objc func treeReveal(_ item:NSMenuItem){if let u=item.representedObject as? URL,treeSafeFolder(u) || (dayURL?.path == u.path && safeYear(u)){NSWorkspace.shared.activateFileViewerSelecting([u])}}
    @objc func treeCut(_ item: NSMenuItem) {
        if let file = item.representedObject as? URL { runWorkingCommand(.clipboard(cut: true), target: .files([file])) }
    }
    @objc func treeCopy(_ item: NSMenuItem) {
        if let file = item.representedObject as? URL { runWorkingCommand(.clipboard(cut: false), target: .files([file])) }
    }
    func treeSelect(_ item:NSMenuItem)->Bool {guard !conversionInProgress,let u=item.representedObject as? URL,checkedMedia(u),let i=paths.firstIndex(of:u) else{return false};selectIndex(i);show();return true}
    @objc func treeEdit(_ item:NSMenuItem){
        guard !conversionInProgress,let data=item.representedObject as? [String:Any],let u=data["url"] as? URL,let action=data["action"] as? String,checkedMedia(u),let i=paths.firstIndex(of:u) else{return}
        selectIndex(i);show();perform(action)
    }
    @objc func treeRename(_ item:NSMenuItem){if let url = item.representedObject as? URL { runWorkingCommand(.rename, target: .files([url])) }}
    @objc func treeTrash(_ item:NSMenuItem){if let url = item.representedObject as? URL { runWorkingCommand(.trash(permanent: false), target: .files([url])) }}
    @objc func treeDuplicate(_ item:NSMenuItem){if let u=item.representedObject as? URL {treeTransfer(u,u.deletingLastPathComponent(),false,true)}}
    @objc func treePaste(_ item:NSMenuItem) {
        guard let folder = item.representedObject as? URL else { return }
        runWorkingCommand(.paste(move: false), target: .destination(folder))
    }
    @objc func treeMove(_ item:NSMenuItem){guard let u=item.representedObject as? URL,checkedMedia(u) else{return};let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.allowsMultipleSelection=false;p.directoryURL=u.deletingLastPathComponent();guard p.runModal() == .OK,let folder=p.url else{return};treeTransfer(u,folder,true,false)}
    func outlineView(_ outlineView:NSOutlineView,numberOfChildrenOfItem item:Any?)->Int {(item as? TreeNode)?.children.count ?? treeRoots.count}
    func outlineView(_ outlineView:NSOutlineView,child index:Int,ofItem item:Any?)->Any {((item as? TreeNode)?.children ?? treeRoots)[index]}
    func outlineView(_ outlineView:NSOutlineView,isItemExpandable item:Any)->Bool { !( (item as? TreeNode)?.children.isEmpty ?? true ) }
    func outlineView(_ outlineView:NSOutlineView,shouldSelectItem item:Any)->Bool {
        guard let node = item as? TreeNode else { return false }
        return node.kind != .separator
    }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        let row = BlueRow()
        if let node = item as? TreeNode, let anchor = workingAnchor {
            row.isWorkingPosition = selectionID(node) == anchor
        }
        return row
    }
    func outlineView(_ outlineView:NSOutlineView,viewFor tableColumn:NSTableColumn?,item:Any)->NSView? {
        guard let n=item as? TreeNode else{return nil}
        guard let i=n.index,paths.indices.contains(i) else { return folderRow(n) }
        let row=FormatTooltipRow();let status=reviewStatus(paths[i]);let dot=NSTextField(labelWithString:status.symbol)
        let ready=Set(["jpg","jpeg","png","heic","mp4"]).contains(paths[i].pathExtension.lowercased())
        let mark=NSTextField(labelWithString:ready ? "✓" : "×");mark.alignment = .center;mark.font=NSFont.boldSystemFont(ofSize:13)
        dot.toolTip=status.title
        let ext=paths[i].pathExtension.lowercased()
        let target=Set(["mp4","mov","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"]).contains(ext) ? "MP4" : "PNG"
        mark.toolTip=ready ? fsText("Gewünschtes Zielformat vorhanden","Preferred target format available") : (ext == "pdf" ? fsText("Export als Bild erforderlich","Export as image required") : fsText("Formatkonvertierung erforderlich","Format conversion required")+" → "+target)
        let name=NSTextField(labelWithString:paths[i].lastPathComponent)
        name.lineBreakMode = .byTruncatingMiddle
        name.toolTip=paths[i].lastPathComponent
        for v in [dot,mark,name] {v.translatesAutoresizingMaskIntoConstraints=false;row.addSubview(v)}
        row.regions = [(dot,dot.toolTip ?? ""),(mark,mark.toolTip ?? ""),(name,name.toolTip ?? "")]
        dot.toolTip=nil;mark.toolTip=nil;name.toolTip=nil;row.needsLayout=true
        NSLayoutConstraint.activate([dot.leadingAnchor.constraint(equalTo:row.leadingAnchor),dot.widthAnchor.constraint(equalToConstant:20),mark.leadingAnchor.constraint(equalTo:dot.trailingAnchor,constant:2),mark.widthAnchor.constraint(equalToConstant:16),name.leadingAnchor.constraint(equalTo:mark.trailingAnchor,constant:4),name.trailingAnchor.constraint(equalTo:row.trailingAnchor),dot.centerYAnchor.constraint(equalTo:row.centerYAnchor),mark.centerYAnchor.constraint(equalTo:row.centerYAnchor),name.centerYAnchor.constraint(equalTo:row.centerYAnchor)])
        return row
    }
    func isDayNode(_ item: Any) -> Bool { (item as? TreeNode)?.kind == .day }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !syncing else { return }
        if NSApp.keyWindow?.firstResponder === tree { lastWorkingAreaWasTree = true }
        let chosen = treeSelectedNodes()
        if chosen.count == 1, let node = chosen.first, let id = selectionID(node) {
            selectTreeRows([id], anchor: id, preview: id, scroll: false)
        } else {
            preserveTreeSelection = chosen.count > 1
            refreshButtons()
            refreshWorkingMarker()
        }
    }

    @objc func treeDoubleClick(_ sender: NSOutlineView) {
        renameTreeSelection(in: sender, row: sender.clickedRow)
    }

    func renameTreeSelection() {
        renameTreeSelection(in: tree, row: tree.selectedRow)
    }

    private func renameTreeSelection(in sender: NSOutlineView, row: Int) {
        guard !syncing, !conversionInProgress, sender.selectedRowIndexes.count == 1,
              row >= 0, sender.selectedRowIndexes.contains(row),
              let node = sender.item(atRow: row) as? TreeNode else { return }
        if [.day, .period, .theme].contains(node.kind), let folder = node.folder {
            runWorkingCommand(.rename, target: .folders([folder]))
            return
        }
        guard let i = node.index, navigation.position[i] != nil else { return }
        if index != i || !valid { selectIndex(i); show() }
        renameSelected()
    }
    @objc func toggleSidebar(){setTreeDisplay((treeDisplay+1)%3)}
    func setTreeDisplay(_ mode:Int){
        defer { fitViewerWindow(); showWorkingArea() }
        treeDisplay=mode
        NSLayoutConstraint.deactivate(treeHostConstraints);treeHost.removeFromSuperview();treePanel?.orderOut(nil)
        treeHostWidth?.constant=mode==1 ? 260 : 0
        guard mode != 0 else{return}
        if mode==2 && treePanel==nil {let p=NSPanel(contentRect:NSRect(x:0,y:0,width:300,height:600),styleMask:[.titled,.closable,.resizable,.utilityWindow],backing:.buffered,defer:false);p.title=fsText("Dateibaum", "File tree");p.isReleasedWhenClosed=false;p.delegate=self;p.center();p.setFrameAutosaveName("FotoSortTree");p.setFrameUsingName("FotoSortTree");treePanel=p}
        let host=mode==1 ? treeSlot : treePanel!.contentView!
        host.addSubview(treeHost);treeHostConstraints=[treeHost.leadingAnchor.constraint(equalTo:host.leadingAnchor),treeHost.trailingAnchor.constraint(equalTo:host.trailingAnchor),treeHost.topAnchor.constraint(equalTo:host.topAnchor),treeHost.bottomAnchor.constraint(equalTo:host.bottomAnchor)];NSLayoutConstraint.activate(treeHostConstraints)
        if mode==2 {treePanel?.orderFront(nil)};syncTree()
    }
    let treeSlot=NSView()
    @objc func setTreeMode(_ sender:NSSegmentedControl){treeMode=sender.selectedSegment;UserDefaults.standard.set(treeMode,forKey:"treeMode");syncTree()}
    func syncTree(revealingRejection: URL? = nil, rememberPosition: Bool = true) {
        syncing = true
        let origin = tree.scrollOrigin
        var itemToReveal: TreeNode?
        var rejectedFolderToOpen = revealingRejection
        var opened = Set<String>()
        defer {
            if let rejectedFolderToOpen { revealFolder(rejectedFolderToOpen, expand: true, scroll: false) }
            tree.restoreScrollOrigin(origin)
            if let itemToReveal {
                sidebar.layoutSubtreeIfNeeded()
                tree.layoutSubtreeIfNeeded()
                tree.scrollRowToVisible(tree.row(forItem: itemToReveal))
            }
            syncing = false
            refreshWorkingMarker()
        }
        if treeNeedsReload {
            let active = treeFiles
            func remember(_ node: TreeNode) {
                let expanded = tree.isItemExpanded(node)
                if expanded, let folder = node.folder { opened.insert(folder.path) }
                if treeMode == 2, let key = selectionID(node) {
                    if expanded { manualTreeExpansion.insert(key) }
                    else { manualTreeExpansion.remove(key) }
                }
                for child in node.children where child.index == nil { remember(child) }
            }
            let previousSelection = preserveTreeSelection ? treeSelectedNodes().compactMap(selectionID) : []
            if let oldYear = treeRoots.first {
                remember(oldYear)
                tree.deselectAll(nil); tree.collapseItem(oldYear, collapseChildren: true)
            }
            let year = navigation.root
            nodes = navigation.nodes
            treeRoots = formatFilter == LiveVideo.filterTag && active.isEmpty ? [] : [year]
            treeNeedsReload = false
            func restore(_ branch: TreeNode) {
                if let key = selectionID(branch), manualTreeExpansion.contains(key) { tree.expandItem(branch) }
                for child in branch.children where child.index == nil { restore(child) }
            }
            tree.reloadData()
            if !treeRoots.isEmpty {
                tree.expandItem(year)
                if treeMode == 2 { restore(year) }
            }
            if preserveTreeSelection {
                if let anchor = pinnedSelectionAnchor { _ = rowsForSelection([anchor]) }
                let wanted = rowsForSelection(previousSelection)
                tree.selectRowIndexes(wanted, byExtendingSelection: false)
                preserveTreeSelection = !wanted.isEmpty || pinnedSelectionAnchor != nil
            }
            logSight("TREE refresh: \(active.count) Dateien, \(year.children.count) Bereiche")
        }
        if let folder = reviewCursorFolder {
            if isYearTarget(folder), let root = treeRoots.first {
                let row = tree.row(forItem: root)
                if row >= 0 { tree.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
            } else {
                revealFolder(folder, select: true, scroll: false)
            }
            itemToReveal = treeSelectedNodes().first
            return
        }
        if preserveTreeSelection { return }
        guard valid,let n=nodes[index] else {tree.deselectAll(nil);return}
        if treeMode == 1, rejectedFolderToOpen == nil, !opened.isEmpty {
            let rejected = mediaDay(paths[index]).appendingPathComponent("aussortiert", isDirectory: true)
            if opened.contains(where: { comparisonPath(URL(fileURLWithPath: $0)) == comparisonPath(rejected) }) {
                rejectedFolderToOpen = rejected
            }
        }
        if treeMode == 0, let year = treeRoots.first {
            tree.expandItem(year, expandChildren: true)
        } else {
            var branch: [TreeNode] = []
            var child = n
            while let parent = child.parent {
                branch.append(parent)
                if treeMode == 1, child.index == nil {
                    for sibling in parent.children where sibling !== child && tree.isItemExpanded(sibling) {
                        tree.collapseItem(sibling, collapseChildren: true)
                    }
                }
                child = parent
            }
            for parent in branch.reversed() where !tree.isItemExpanded(parent) { tree.expandItem(parent) }
        }
        let row=tree.row(forItem:n)
        if row >= 0 {
            tree.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            itemToReveal = n
        }
        if rememberPosition, !restoringViewerPosition { scheduleLastMedia(paths[index]) }
    }

    var paths: [URL] {
        didSet {
            let currentPaths = Set(paths.map(\.standardizedFileURL))
            let previousPaths = Set(oldValue.map(\.standardizedFileURL))
            let currentKeys = Set(currentPaths.map(\.path))
            reviewCache = reviewCache.filter { currentKeys.contains($0.key) }
            syncReviewBackups(adding: currentPaths.subtracting(previousPaths), removing: previousPaths.subtracting(currentPaths))
            invalidateNavigation()
            if captureTimeStarted { prepareCaptureTimes() }
        }
    }
    private var reviewCache: [String: MediaReview] = [:]
    func reviewFlags(_ url: URL) -> MediaReview {
        let key = url.standardizedFileURL.path
        if let flags = reviewCache[key] { return flags }
        let flags = MediaReview.read(url, backup: reviewBackup(for: url))
        reviewCache[key] = flags
        return flags
    }
    func rememberReview(_ flags: MediaReview, for url: URL) {
        let key = url.standardizedFileURL.path
        let previous = reviewCache.updateValue(flags, forKey: key)
        if let previous, let filter = ReviewFilter(rawValue: mode),
           filter.contains(url, flags: previous) == filter.contains(url, flags: flags) {
            if !treeNeedsReload, let i = paths.firstIndex(where: { $0.standardizedFileURL.path == key }),
               let node = nodes[i], tree.row(forItem: node) >= 0 {
                let wasSyncing = syncing
                syncing = true
                tree.reloadItem(node)
                syncing = wasSyncing
            }
        } else {
            invalidateNavigation()
        }
    }
    func discardReviewMetadata() {
        reviewCache.removeAll()
        invalidateNavigation()
    }

    func discardFileMetadata(for url: URL? = nil) {
        if let url {
            reviewCache.removeValue(forKey: url.standardizedFileURL.path)
            captureTimes.removeValue(forKey: url)
            inspectedCaptureTimes.remove(url)
        } else {
            reviewCache.removeAll()
            captureTimes.removeAll()
            inspectedCaptureTimes.removeAll()
        }
        invalidateNavigation()
    }
    let window = NSWindow(contentRect: NSRect(x:0,y:0,width:1000,height:700), styleMask:[.titled,.closable,.resizable,.miniaturizable], backing:.buffered,defer:false)
    let picture = PreviewView()
    var gifTimer: Timer?
    var gifPlayback: GIFPlayback?
    var gifURL: URL?
    var gifIndex = 0
    var gifPlaying = true
    let gifPlayButton = NSButton()
    let gifExportButton = NSButton()
    let video = ContextVideoView()
    var isVideo: Bool { paths.indices.contains(index) && ["mov","mp4","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"].contains(paths[index].pathExtension.lowercased()) }
    let controls = NSStackView()
    let pdfBar = NSStackView()
    let pdfLabel = NSTextField(labelWithString: "")
    var pdfHeight: NSLayoutConstraint?
    var pdfURL: URL?
    var pdfIndex = 0
    var pdfCount = 0
    func rotatePDFCurrent(_ clockwise:Bool) {
        guard valid,pdfCount>0,pdfURL==paths[index] else{return}
        if rotateMedia(index,clockwise,pdfIndex) {undo.append(.pdfRotation(historyFile(index),pdfIndex,clockwise));redo.removeAll();show()}
    }
    @objc func pdfRotateButton(_ sender:NSButton) {rotatePDFCurrent(sender.tag==11)}
    @objc func pdfNavigate(_ sender:NSButton) {
        if gifPlayback != nil { navigateGIF(sender.tag); return }
        guard pdfCount>0 else{return}
        switch sender.tag {case -2:pdfIndex=0;case 2:pdfIndex=pdfCount-1;default:pdfIndex=max(0,min(pdfCount-1,pdfIndex+sender.tag))}
        show()
    }
    func showPDF(_ url:URL)->Bool {
        guard let doc=PDFDocument(url:url), !doc.isLocked, doc.pageCount>0 else{return false}
        if pdfURL != url {pdfIndex=0;pdfURL=url}
        pdfCount=doc.pageCount;pdfIndex=min(pdfIndex,pdfCount-1)
        guard let page=doc.page(at:pdfIndex) else{return false}
        let thumb=page.thumbnail(of:NSSize(width:quality,height:quality),for:.mediaBox)
        var rect=CGRect(origin:.zero,size:thumb.size)
        guard let im=thumb.cgImage(forProposedRect:&rect,context:nil,hints:nil).flatMap({turnedImage($0,pdfPageTurns(url,pdfIndex))}) else{return false}
        updateSequenceBar(index: pdfIndex, count: pdfCount, gif: false)
        display(im,pdfLabel.stringValue);return true
    }
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:950,height:310),styleMask:[.titled,.utilityWindow,.resizable,.closable],backing:.buffered,defer:false)
    let dock = NSView()
    var groupOrder: [String] = []
    var hiddenGroups: Set<String> = []
    var showCaptions = false
    let customize = NSButton(title:fsText("Werkzeuge anpassen …", "Customize tools …"),target:nil,action:nil)
    var mode = 0 {
        didSet {
            if mode != oldValue {
                reviewCursorFolder = nil
                invalidateNavigation()
            }
        }
    }
    var separate = true
    var hidden = false
    struct HistoryFile {
        let path: URL
        let identity: String?

        init(_ url: URL) {
            path = url
            identity = Self.identity(of: url)
        }

        static func identity(of url: URL) -> String? {
            var info = stat()
            guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
                  info.st_nlink == 1 else { return nil }
            return "\(info.st_dev):\(info.st_ino):\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
        }
    }

    private var replacedHistoryIdentities: [String: String] = [:]

    // A verified edit replaces the working file atomically, so its physical identity changes.
    func rebindHistoryIdentity(_ previous: String, to current: String) {
        let older = replacedHistoryIdentities.compactMap { $0.value == previous ? $0.key : nil }
        for identity in older { replacedHistoryIdentities[identity] = current }
        replacedHistoryIdentities[previous] = current
        replacedHistoryIdentities.removeValue(forKey: current)
    }

    func historyIndex(_ file: HistoryFile) -> Int? {
        guard let original = file.identity else { return nil }
        let identity = replacedHistoryIdentities[original] ?? original
        if let position = paths.firstIndex(of: file.path), checkedMedia(paths[position]),
           HistoryFile.identity(of: paths[position]) == identity { return position }
        return paths.firstIndex { HistoryFile.identity(of: $0) == identity && checkedMedia($0) }
    }

    func historyFile(_ index: Int) -> HistoryFile { HistoryFile(paths[index]) }

    indirect enum Edit { case batch([Edit]); case trash(WorkingTrashEdit); case move(HistoryFile, URL, URL); case state(HistoryFile,Int,Int); case bookmark(HistoryFile,Bool,Bool); case name(HistoryFile,URL,URL); case theme(HistoryFile,URL,URL); case rotation(HistoryFile,Bool); case mirror(HistoryFile,Bool); case photoOrientation(HistoryFile,PhotoOrientationState,PhotoOrientationState); case pdfRotation(HistoryFile,Int,Bool); case folder(FolderMoveEdit); case folderRename(FolderRenameEdit); case dayGroups(DayGroups, DayGroups) }
    var undo: [Edit] = []
    var redo: [Edit] = []
    var quality = 1600
    var generation = 0
    var playing = false
    var formatFilter = 0 { didSet { if formatFilter != oldValue { invalidateNavigation() } } }
    func targetReady(_ u:URL)->Bool { Set(["jpg","jpeg","png","heic","mp4"]).contains(u.pathExtension.lowercased()) }
    private var navigationCache: ViewerNavigation?
    var captureTimes: [URL: Date] = [:]
    var inspectedCaptureTimes = Set<URL>()
    let readCaptureMedia: (URL, Bool) async -> LiveVideo
    var captureTimeWork: Task<Void, Never>?
    var captureTimeGeneration = 0
    var captureTimeStarted = false
    var liveVideos: [String: LiveVideo] = [:]
    var searchingLiveVideos = false
    var navigation: ViewerNavigation {
        if let navigationCache { return navigationCache }
        let prepared = makeNavigation(mode: mode, allFormats: false)
        navigationCache = prepared
        return prepared
    }
    func makeNavigation(mode: Int, allFormats: Bool) -> ViewerNavigation {
        let liveOnly = !allFormats && formatFilter == LiveVideo.filterTag
        return ViewerNavigation(paths: paths, year: dayURL, mode: mode, includes: { url in
            if liveOnly { return isLiveVideo(url) }
            return allFormats || formatFilter == 0 || targetReady(url) == (formatFilter == 1)
        }, isLocked: folderLocks.skips, review: reviewFlags, themes: knownThemes, captureTimes: captureTimes,
           presentation: treePresentation, groups: dayGroups(), lockedFolder: folderLocks.isLocked,
           classify: folderKind, omitEmptyFolders: liveOnly, populate: populateTreeFolders)
    }
    func invalidateNavigation() {
        treeNeedsReload = true
    }
    var treeFiles: [Int] { navigation.treeFiles }
    private var positionBeforeLiveFilter: ViewerPosition?

    @objc func chooseFormatFilter(_ sender: NSMenuItem) {
        if sender.tag != formatFilter, !resolvePhotoPasteBeforeLeaving({ [weak self] in self?.chooseFormatFilter(sender) }) {
            return
        }
        let wasLiveFilter = formatFilter == LiveVideo.filterTag
        let willUseLiveFilter = sender.tag == LiveVideo.filterTag
        let changesLiveFilter = wasLiveFilter || willUseLiveFilter
        let leavingEmptyLiveFilter = wasLiveFilter && !willUseLiveFilter && visible.isEmpty
        let savedPosition = leavingEmptyLiveFilter ? positionBeforeLiveFilter : nil
        if !wasLiveFilter, willUseLiveFilter { positionBeforeLiveFilter = viewerPosition }
        if !willUseLiveFilter { positionBeforeLiveFilter = nil }
        let before = changesLiveFilter ? nil : captureWorkingPosition(complete: true)
        formatFilter = sender.tag
        if formatFilter == LiveVideo.filterTag {
            invalidateNavigation()
            if !searchingLiveVideos { prepareCaptureTimes() }
        }
        for item in sender.menu?.items ?? [] { item.state = item.tag == formatFilter ? .on : .off }
        if let savedPosition, positionIsAvailable(savedPosition) {
            syncTree(rememberPosition: false)
            restoreViewerPosition(savedPosition)
            return
        }
        if !valid {
            if let before { applyWorkingPosition(before, affected: [], advances: true) }
            else if let first = visible.first { selectReviewCursor(.file(first)) }
        }
        show(rememberPosition: !changesLiveFilter)
    }
    var visible: [Int] { navigation.visible }
    func selectIndex(_ i:Int) {guard paths.indices.contains(i) else{return};index=i}

    var valid: Bool { reviewCursorFolder == nil && navigation.position[index] != nil }
    var buttons: [String:NSButton] = [:]
    let commands: [(String,String,String)] = [
      ("manageThemes","",fsText("Sonderordner verwalten","Manage theme folders")),
      ("horizontal","",fsText("Horizontal spiegeln · X","Flip horizontally · X")),
("vertical","",fsText("Vertikal spiegeln · Y","Flip vertically · Y")),
("redeye","",fsText("Rote-Augen-Korrektur · E","Red-eye correction · E")),
("perspective","",fsText("Perspektivkorrektur · P","Perspective correction · P")),
("color","",fsText("Licht und Farbe · C","Light and color · C")),
("hdr","",fsText("Ausgewählte Belichtungen zu HDR zusammenführen","Merge selected exposures to HDR")),
("filter","",fsText("Bildfilter · B","Image filters · B")),
("retouch","",fsText("Objekte entfernen · O","Remove objects · O")),
("smudge","",fsText("Manuelle Retusche – Wischfinger · W","Manual retouching – Smudge · W")),
("sharpen","",fsText("Bild schärfen · S","Sharpen image · S")),
("upscale","",fsText("Bild hochskalieren · L","Upscale image · L")),
("horizon","",fsText("Horizontkorrektur · H","Horizon correction · H")),
("date","",fsText("Aufnahmedatum korrigieren · A","Correct capture date · A")),
("qualityCheck","",fsText("Druckqualität prüfen · Q","Check print quality · Q")),
("frame","",fsText("Videostandbild · V","Capture video frame · V")),
("videoEdit","✂",fsText("Video kürzen und zuschneiden · Z", "Trim and crop video · Z")),
      ("first","⏮",fsText("Erstes Bild · ⌘↑", "First image · ⌘↑")),("back10","← Tag",fsText("Vorheriger Tag · ←", "Previous day · ←")),("back","◀",fsText("Zurück · ↑", "Previous · ↑")),("next","▶",fsText("Weiter · ↓", "Next · ↓")),("forward10","Tag →",fsText("Nächster Tag · →", "Next day · →")),("last","⏭",fsText("Letztes Bild · ⌘↓", "Last image · ⌘↓")),("switchState","⊘",fsText("Aussortieren / zurücklegen · Leertaste", "Reject / restore · Space")),("convert","U",fsText("Format umwandeln · U", "Convert format · U")),("rotate","↺",fsText("90° gegen den Uhrzeigersinn · R", "90° counterclockwise · R")),("rotateClockwise","↻",fsText("90° im Uhrzeigersinn · ⇧R", "90° clockwise · ⇧R")),("trash","⌘⌫",fsText("Papierkorb · ⌘⌫", "Trash · ⌘⌫")),("undo","↶",fsText("Rückgängig · ⌘Z", "Undo · ⌘Z")),("redo","↷",fsText("Wiederholen · ⌘⇧Z", "Redo · ⌘⇧Z")),
      ("all","Alle",fsText("Alle · F1", "All · F1")),("keep","🟢",fsText("Gesichtete · F2", "Reviewed · F2")),("red","🔴",fsText("Aussortierte · F3", "Rejected · F3")),("openFolders","",fsText("Verriegelte Ordner ausblenden", "Hide locked folders")),("minus","−",fsText("Verkleinern · − / ⌘−", "Zoom out · − / ⌘−")),("fit","Einpassen",fsText("Einpassen · 0 / ⌘0", "Fit · 0 / ⌘0")),("plus","+",fsText("Vergrößern · + / ⌘+", "Zoom in · + / ⌘+")),("actual","100%",fsText("100 Prozent · Doppelklick", "100 percent · Double-click")),("left","←",fsText("Ausschnitt links · ⌥←", "Pan left · ⌥←")),("right","→",fsText("Ausschnitt rechts · ⌥→", "Pan right · ⌥→")),("up","↑",fsText("Ausschnitt oben · ⌥↑", "Pan up · ⌥↑")),("down","↓",fsText("Ausschnitt unten · ⌥↓", "Pan down · ⌥↓")),
      ("q1","1",fsText("Schnelle Vorschau · 1", "Fast preview · 1")),("q2","2","Standard · 2"),("q3","3","Detail · 3"),("play","⏯",fsText("Video starten/pausieren · T", "Play/pause video · T")),("full","⛶",fsText("Vollbild · F / ⌃⌘F", "Full screen · F / ⌃⌘F")),("toggle",fsText("Leiste", "Toolbar"),fsText("Werkzeugleiste: separat / integriert / aus · I", "Toolbar: separate / docked / off · I")),("detach","↗",fsText("Werkzeugleiste integrieren/separieren (Icon)", "Dock/undock toolbar (icon)")),("help","?",fsText("Tastaturübersicht · ?", "Keyboard shortcuts · ?")),("metadata","i",fsText("Metadaten: rechts / separat / aus · M", "Metadata: right / separate / off · M")),("rename","",fsText("Umbenennen · Doppelklick im Dateibaum", "Rename · Double-click in file tree")),("tree","",fsText("Dateibaum: integriert / separat / aus · D", "File tree: docked / separate / off · D"))]

    // Stable bindings independent of translated labels.
    static let plainBindings: [(String,String)] = [
        ("g","paintBucket"),("k","selectSubject"),("r","rotate"),("u","convert"),("t","play"),("f","full"),
        ("e","redeye"),("p","perspective"),("h","horizon"),("s","sharpen"),("l","upscale"),("c","color"),
        ("b","filter"),("o","retouch"),("w","smudge"),("a","date"),("q","qualityCheck"),("z","videoEdit"),("v","frame"),("x","horizontal"),("y","vertical"),
        ("+","plus"),("=","plus"),("-","minus"),("0","fit"),("1","q1"),("2","q2"),("3","q3"),
        ("?","help"),("i","toggle"),("m","metadata"),("d","tree")]
    static let plainShortcuts = Dictionary(uniqueKeysWithValues: plainBindings)
    static let shiftedShortcuts = ["r": "rotateClockwise"]
    static func plainCommand(_ key:String, shifted:Bool=false)->String? {
        let key=key.lowercased()
        return (shifted ? shiftedShortcuts : plainShortcuts)[key]
    }
    static let finderBindings = ["x":"x","c":"c","v":"v","d":"d","r":"r"]

    let helpSide=NSTabView()
    var helpWidth:NSLayoutConstraint?
    var helpPanel:NSPanel?
    var helpDisplay=UserDefaults.standard.object(forKey:"helpDisplay") as? Int ?? 0
    var helpInlineText:NSTextView?
    var helpSeparateText:NSTextView?
    var helpInlineEdit:NSTextView?
    var helpSeparateEdit:NSTextView?
    func helpTabs(_ tabs:NSTabView)->(NSTextView,NSTextView) {
        let a=NSScrollView(),b=NSScrollView();let ta=helpDocument(a),tb=helpDocument(b)
        for (label,view) in [(fsText("Grundfunktionen","Basics"),a),(fsText("Bearbeitung","Editing"),b)] {let item=NSTabViewItem(identifier:label);item.label=label;item.view=view;tabs.addTabViewItem(item)}
        return (ta,tb)
    }
    func helpDocument(_ scroll:NSScrollView)->NSTextView {
        scroll.hasVerticalScroller=true
        let t=NSTextView(frame:NSRect(x:0,y:0,width:260,height:400))
        t.isEditable=false;t.isVerticallyResizable=true;t.isHorizontallyResizable=false
        t.autoresizingMask=[.width];t.textContainer?.widthTracksTextView=true
        t.textContainerInset=NSSize(width:6,height:6);scroll.documentView=t;return t
    }
    func refreshHelp(){
        let result=NSMutableAttributedString(string:"")
        let keyFont=NSFont.boldSystemFont(ofSize:11)
        let column=ceil(("Backspace   " as NSString).size(withAttributes:[.font:keyFont]).width)
        let style=NSMutableParagraphStyle();style.tabStops=[NSTextTab(textAlignment:.left,location:column,options:[:])];style.headIndent=column
        func gap(){result.append(NSAttributedString(string:"\n",attributes:[.font:NSFont.systemFont(ofSize:11)]))}
        func heading(_ s:String){if result.length>0 {gap()};result.append(NSAttributedString(string:s+"\n",attributes:[.font:NSFont.boldSystemFont(ofSize:13),.foregroundColor:NSColor.systemBlue]))}
        func line(_ key:String,_ text:String){result.append(NSAttributedString(string:key+"\t",attributes:[.font:NSFont.boldSystemFont(ofSize:11),.foregroundColor:NSColor.labelColor,.paragraphStyle:style]));result.append(NSAttributedString(string:text+"\n",attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor,.paragraphStyle:style]))}
        func note(_ text:String){gap();result.append(NSAttributedString(string:text+"\n",attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor]))}
        guard let reference = CommandReference.bundled else {
            note(fsText("Die Befehlsübersicht fehlt. Öffne die FotoSort-Hilfe.", "The command reference is missing. Open FotoSort Help."))
            helpInlineText?.textStorage?.setAttributedString(result)
            helpSeparateText?.textStorage?.setAttributedString(result)
            return
        }
        func renderTab(_ name: String) {
            for group in reference.groups where group.tab == name {
                heading(fsText(group.de, group.en))
                for command in reference.commands where command.group == group.id {
                    line(CommandReference.label(fsText(command.keys_de, command.keys_en)),
                         CommandReference.label(fsText(command.de, command.en)))
                }
                if group.id == "FOLDERS" {
                    for key in themeKeys.keys.sorted() { line("⌥" + key.uppercased(), themeKeys[key] ?? "") }
                }
            }
        }
        renderTab("basics")
        helpInlineText?.textStorage?.setAttributedString(result)
        helpSeparateText?.textStorage?.setAttributedString(result)
        result.mutableString.setString("")
        renderTab("editing")
        helpInlineEdit?.textStorage?.setAttributedString(result)
        helpSeparateEdit?.textStorage?.setAttributedString(result)
    }
    func setHelpDisplay(_ value:Int){
        helpDisplay=value;UserDefaults.standard.set(value,forKey:"helpDisplay")
        helpSide.isHidden=value != 1;helpWidth?.constant=value == 1 ? 300 : 0
        if value == 2 {
            if helpPanel == nil {let p=NSPanel(contentRect:NSRect(x:0,y:0,width:300,height:500),styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false);p.title=fsText("FotoSort – Hilfe", "FotoSort – Help");p.isReleasedWhenClosed=false;p.delegate=self;p.hidesOnDeactivate=true;let s=NSTabView(frame:p.contentView!.bounds);s.autoresizingMask=[.width,.height];(helpSeparateText,helpSeparateEdit)=helpTabs(s);p.contentView?.addSubview(s);helpPanel=p}
            synchronizeWindows(from:window);helpPanel?.orderFront(nil)
        } else {helpPanel?.orderOut(nil)}
        synchronizeWindows(from:window)
        refreshHelp()
        fitViewerWindow()
    }
    var metadataPanel:NSPanel?
    let metadataSide=NSView(); var metadataWidth:NSLayoutConstraint?; var metadataDisplay=1; var metadataSideText:NSTextView?; var metadataSideModes:NSSegmentedControl?; var metadataPanelModes:NSSegmentedControl?
    var metadataText:NSTextView?
    var metadataAll=false
    @objc func metadataMode(_ sender:NSSegmentedControl){metadataAll=sender.selectedSegment==1;metadataSideModes?.selectedSegment=sender.selectedSegment;metadataPanelModes?.selectedSegment=sender.selectedSegment;updateMetadata()}
    private let manifestBundle: Bundle
    lazy var protectedSources: [URL]? = {
        guard let resource = manifestBundle.url(forResource: "protected-sources", withExtension: "json") else { return [] }
        guard let data = try? Data(contentsOf: resource),
              let paths = try? JSONDecoder().decode([String].self, from: data),
              paths.allSatisfy({ $0.hasPrefix("/") }) else { return nil }
        return paths.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }()
    lazy var directFolder = manifestURL("direct-folder")
    lazy var dayURL: URL? = manifestURL("day")
    func manifestURL(_ name:String)->URL? {guard let u=manifestBundle.url(forResource:name,withExtension:"json"),let data=try? Data(contentsOf:u),let p=try? JSONDecoder().decode(String.self,from:data) else{return nil};return URL(fileURLWithPath:p)}
    var diagnosticSession: [String]?

    @objc func startManualDiagnostics() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        diagnosticSession = ["FotoSort \(version) (\(build))"]
        appendManualDiagnostic("session-start")
    }

    @objc func stopManualDiagnostics() {
        guard diagnosticSession != nil else { return }
        appendManualDiagnostic("session-stop")
        let report = diagnosticSession?.joined(separator: "\n") ?? ""
        diagnosticSession = nil
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "FotoSort-Testdiagnose.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try (report + "\n").write(to: url, atomically: true, encoding: .utf8) }
        catch { operationError(error.localizedDescription) }
    }

    func appendManualDiagnostic(_ event: String) {
        guard diagnosticSession != nil else { return }
        let treeActive = reviewUsesTreeSelection()
        let scope = treeActive ? "tree" : "image"
        let count = treeActive ? selectedWorkingFiles().count : (valid ? 1 : 0)
        diagnosticSession?.append("\(ISO8601DateFormatter().string(from: Date())) \(event) scope=\(scope) count=\(count)")
    }

    func logSight(_ text:String) {
        let knownResults: [String: String] = [
            "FEHLER ": "result=error", "STATUS ": "result=review-saved",
            "MOVE ": "result=moved", "THEME ": "result=theme-moved",
            "TRASH ERROR ": "result=trash-error", "TRASH ": "result=trashed",
            "RENAME ": "result=renamed", "REMOVE EMPTY DAY ": "result=empty-day-removed"
        ]
        if diagnosticSession != nil, let match = knownResults.first(where: { text.hasPrefix($0.key) }) {
            appendManualDiagnostic(match.value)
        }

        let dir=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FotoSort")
        do {try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700]);let u=dir.appendingPathComponent("Sichtung.log");let fd=open(u.path,O_WRONLY|O_APPEND|O_CREAT|O_NOFOLLOW,0o600);guard fd>=0 else{return};let h=FileHandle(fileDescriptor:fd,closeOnDealloc:true);defer{try? h.close()};try h.write(contentsOf:Data((ISO8601DateFormatter().string(from:Date())+" "+text.replacingOccurrences(of:"\n",with:" | ")+"\n").utf8))}catch{NSLog("Sichtung.log nicht verfügbar")}
    }

    func operationError(_ message:String) {logSight("FEHLER "+message);let a=NSAlert();a.messageText=message;fsReadableAlert(a)}
    func checkedMedia(_ u:URL)->Bool {
        if let root = directFolder {
            let file = u.standardizedFileURL
            let rootPath = comparisonPath(root)
            guard comparisonPath(file).hasPrefix(rootPath.hasSuffix("/") ? rootPath : rootPath + "/"),
                  file.resolvingSymlinksInPath().path == file.path,
                  let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
            return values.isRegularFile == true && values.isSymbolicLink != true
        }
        guard let year=dayURL,let target=manifestURL("target"),let source=manifestURL("source") else{return false}
        let file = u.standardizedFileURL
        let parent = file.deletingLastPathComponent()
        guard let area = workingArea(file, in: year), safeSightRoot(area, target, source), treeSafeFolder(parent),
              file.resolvingSymlinksInPath().path == file.path,
              let r = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              r.isRegularFile == true, r.isSymbolicLink != true else { return false }
        return true
    }
    func mediaLock()->Int32 {
        let fd: Int32
        if let directFolder {
            fd = open(directFolder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        } else {
            guard let t=manifestURL("target") else{return -1}
            fd = open(t.appendingPathComponent(".fotosort-import.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        }
        guard fd>=0 else{return -1};if flock(fd,LOCK_EX|LOCK_NB) != 0 {close(fd);return -1};return fd
    }

    func rotateMedia(_ i:Int,_ clockwise:Bool,_ page:Int?=nil)->Bool {
        guard paths.indices.contains(i) else{return false}
        let u=paths[i], fm=FileManager.default, ext=u.pathExtension.lowercased()
        guard directFolder == nil || ext != "pdf" else { return false }
        guard checkedMedia(u) else{operationError(fsText("Unsicherer Zielpfad", "Unsafe destination path"));return false}
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return false};defer{close(fd)}
        func fail(_ s:String)->NSError {NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:s])}
        do {
            guard checkedMedia(u) else{throw fail(fsText("Datei nicht mehr sicher erreichbar", "File no longer safely accessible"))}
            let attrs=try fm.attributesOfItem(atPath:u.path)
            guard (attrs[.referenceCount] as? NSNumber)?.intValue == 1 else{throw fail(fsText("Datei mit mehreren Hardlinks wird nicht verändert", "Files with multiple hard links are not modified"))}
            stopVideo()
            if ext == "pdf" {
                guard let doc=PDFDocument(url:u), !doc.isLocked, doc.pageCount>0 else{throw fail(fsText("PDF nicht lesbar", "PDF unreadable"))}
                if let p=page {guard (0..<doc.pageCount).contains(p) else{return false};try setPDFPageTurns(u,p,pdfPageTurns(u,p)+(clockwise ? 1 : -1))} else {try setImageTurns(u,imageTurns(u)+(clockwise ? 1 : -1))};generation+=1;cache.removeAll();pending.removeAll();return true
            } else if imageRotationExtensions.contains(ext) {
                guard let src=CGImageSourceCreateWithURL(u as CFURL,nil),CGImageSourceGetCount(src)>0,let im=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:512] as CFDictionary) ?? (ext=="psd" ? CGImageSourceCreateImageAtIndex(src,0,nil):nil) ?? tiffFallback(u,maxSize:512),turnedImage(im,1) != nil else{throw fail(fsText("Bild nicht dekodierbar", "Image cannot be decoded"))}
                let before=imageTurns(u)
                try setImageTurns(u,before+(clockwise ? 1 : -1))
                generation+=1;cache.removeAll();pending.removeAll();logSight("ROTATE metadata "+u.path);return true
            } else if videoRotationExtensions.contains(ext) {
                let asset=AVURLAsset(url:u)
                guard (asset.isPlayable && videoComposition(asset,1) != nil) || ffmpegFrame(u,maxSize:512) != nil else{throw fail(fsText("Video nicht nativ abspielbar; keine Datei verändert", "Video cannot be played natively; no file changed"))}
                try setImageTurns(u,imageTurns(u)+(clockwise ? 1 : -1))
                generation+=1;cache.removeAll();pending.removeAll();logSight("ROTATE video metadata "+u.path);return true
            } else {throw fail(fsText("Rotation für dieses Format noch nicht unterstützt; Original bleibt unverändert", "Rotation not supported for this format; original unchanged"))}

        }catch{show();operationError(error.localizedDescription);return false}
    }
    func mirrorMedia(_ i:Int,_ horizontal:Bool)->Bool {
        guard paths.indices.contains(i) else{return false}
        let u=paths[i]
        guard imageRotationExtensions.contains(u.pathExtension.lowercased()),checkedMedia(u) else{return false}
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt","Destination locked"));return false};defer{close(fd)}
        do {
            guard checkedMedia(u),let attrs=try? FileManager.default.attributesOfItem(atPath:u.path),(attrs[.referenceCount] as? NSNumber)?.intValue==1 else{throw NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:fsText("Unsicherer Zielpfad","Unsafe destination")])}
            try toggleImageMirror(u,horizontal);generation+=1;cache.removeAll();pending.removeAll();return true
        } catch {operationError(error.localizedDescription);return false}
    }
    func batchTrash(_ urls: [URL]) { runWorkingCommand(.trash(permanent: false), target: .files(urls)) }
    func trashMedia() { runWorkingCommand(.trash(permanent: false), treeFocused: false) }
    var conversionInProgress = false
    private func brandedAlert() -> NSAlert {
        let alert = NSAlert()
        if let icon = fotoSortBundleIcon() { alert.icon = icon }
        return alert
    }

    func printQuality(_ u:URL) {
        guard let source=CGImageSourceCreateWithURL(u as CFURL,nil),let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,w>0,h>0 else{return}
        let orientation=props[kCGImagePropertyOrientation] as? Int ?? 1
        let swap=(orientation>=5 && orientation<=8) != (imageTurns(u)%2 != 0)
        let width=Double(swap ? h:w),height=Double(swap ? w:h)
        let dialog=brandedAlert();dialog.messageText=fsText("Fotobuch-Druckqualität", "Photo book print quality")
        dialog.informativeText=fsText("Bildgröße auf der Seite in Zentimetern eingeben. Bewertung nur nach Pixelauflösung, nicht nach Schärfe.", "Enter printed image size in centimetres. Rating measures pixel resolution, not sharpness.")
        let box=NSStackView();box.orientation = .vertical;box.alignment = .leading;box.spacing=8
        let wf=NSTextField(string:"15"),hf=NSTextField(string:String(format:"%.2f",15*height/width))
        for (label,field) in [(fsText("Breite (cm)","Width (cm)"),wf),(fsText("Höhe (cm)","Height (cm)"),hf)] {let row=NSStackView(views:[NSTextField(labelWithString:label),field]);field.widthAnchor.constraint(equalToConstant:90).isActive=true;box.addArrangedSubview(row)}
        box.frame=NSRect(x:0,y:0,width:300,height:80);dialog.accessoryView=box;dialog.addButton(withTitle:fsText("Berechnen", "Calculate"));dialog.addButton(withTitle:fsText("Abbrechen", "Cancel"));guard fsReadableAlert(dialog) == .alertFirstButtonReturn else{return}
        guard let a=Double(wf.stringValue.replacingOccurrences(of:",",with:".")),let b=Double(hf.stringValue.replacingOccurrences(of:",",with:".")),a.isFinite,b.isFinite,a>0,b>0 else{operationError(fsText("Ungültige Bildgröße", "Invalid image size"));return}
        let displayedPPI = printResolution(width,height,a,b)
        let factor = UpscaleProvenance.factor(at: u)
        let ppi = displayedPPI / (factor ?? 1)
        guard ppi.isFinite else { return }
        let provenance = factor.map { String(format: fsText("%.0f ppi, hochskaliert auf %.0f %%. Echte Auflösung: %.0f ppi.\n", "%.0f ppi, upscaled to %.0f %%. Effective resolution: %.0f ppi.\n"), displayedPPI, $0 * 100, ppi) } ?? ""
        let rating=ppi>=300 ? fsText("Sehr gut", "Very good"):(ppi>=200 ? fsText("Gut", "Good"):(ppi>=150 ? fsText("Eingeschränkt", "Limited"):fsText("Niedrig", "Low")))
        let result=NSAlert();result.messageText=rating+" · "+String(format:"%.0f ppi",ppi);result.informativeText=provenance+fsText("Bei 300 ppi: ","At 300 ppi: ")+String(format:"%.1f × %.1f cm",width*2.54/300/(factor ?? 1),height*2.54/300/(factor ?? 1))+"\n"+fsText("Richtwerte: 300 / 200 / 150 ppi. Beschnitt, Druckverfahren und Bildschärfe können das Ergebnis beeinflussen.", "Guidelines: 300 / 200 / 150 ppi. Cropping, printing process and image sharpness may affect results.");fsReadableAlert(result)
    }
    func captureDate(_ u:URL) -> Double? {
            let dialog=brandedAlert();dialog.messageText=fsText("Aufnahmedatum der neuen Kopie", "Capture date of new copy")
            dialog.informativeText=fsText("Das Original bleibt unverändert. Datum und Uhrzeit in lokaler Zeit eingeben.", "The original stays unchanged. Enter local date and time.")
            let picker=NSDatePicker(frame:NSRect(x:0,y:0,width:300,height:30));picker.datePickerElements=[.yearMonthDay,.hourMinuteSecond];picker.dateValue=Date()
            if let source=CGImageSourceCreateWithURL(u as CFURL,nil),let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],let exif=props[kCGImagePropertyExifDictionary] as? [CFString:Any],let value=exif[kCGImagePropertyExifDateTimeOriginal] as? String {let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyy:MM:dd HH:mm:ss";if let date=formatter.date(from:value){picker.dateValue=date}}
            dialog.accessoryView=picker;dialog.addButton(withTitle:fsText("Vorschau", "Preview"));dialog.addButton(withTitle:fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(dialog) == .alertFirstButtonReturn else{return nil}
        return picker.dateValue.timeIntervalSince1970
    }
    func editMedia(_ requested: String? = nil, photoEdit: PhotoImageEdit? = nil, onSave: (() -> Void)? = nil) {
        if photoEdit == nil, !resolvePhotoPasteBeforeLeaving({ [weak self] in self?.editMedia(requested) }) { return }
        guard valid,!conversionInProgress else{return}
        let u=paths[index],ext=u.pathExtension.lowercased(),movie=videoRotationExtensions.contains(ext)
        guard movie || imageRotationExtensions.contains(ext),checkedMedia(u) else{return}
        let time=video.player?.currentTime().seconds ?? 0
        var seconds=time.isFinite ? max(0,time):0
        video.player?.pause();playing=false
        let modes = movie ? ["videoEdit","frame"] : ["horizontal","vertical","rotateLeft","rotateRight","date","quality","redeye","perspective","horizon","sharpen","upscale","color","filter","retouch","smudge"]
        let mode:String
        if let requested=requested {
            guard modes.contains(requested) || (photoEdit?.name == requested && photoEdit?.source.url == u && !movie) else { return }
            mode = requested
        }
        else {
            let choose=NSAlert();choose.messageText=fsText("Medium bearbeiten","Edit media")
            let options = movie ? [fsText("Video kürzen und zuschneiden", "Trim and crop video"),fsText("Standbild","Capture frame")] : [fsText("Horizontal spiegeln","Flip horizontally"),fsText("Vertikal spiegeln","Flip vertically"),fsText("90° gegen den Uhrzeigersinn", "90° counterclockwise"),fsText("90° im Uhrzeigersinn", "90° clockwise"),fsText("Aufnahmedatum korrigieren","Correct capture date"),fsText("Druckqualität prüfen","Check print quality"),fsText("Rote Augen korrigieren","Correct red eyes"),fsText("Perspektive korrigieren","Correct perspective"),fsText("Horizont korrigieren","Correct horizon"),fsText("Bild schärfen","Sharpen image"),fsText("Bild hochskalieren","Upscale image"),fsText("Licht und Farbe","Light and color"),fsText("Bildfilter","Image filters"),fsText("Objekte entfernen","Remove objects"),fsText("Manuelle Retusche – Wischfinger","Manual retouching – Smudge")]
            let picker=NSPopUpButton(frame:NSRect(x:0,y:0,width:320,height:32),pullsDown:false);picker.addItems(withTitles:options);choose.accessoryView=picker
            choose.addButton(withTitle:fsText("Weiter","Continue"));choose.addButton(withTitle:fsText("Abbrechen","Cancel"));guard fsReadableAlert(choose) == .alertFirstButtonReturn,modes.indices.contains(picker.indexOfSelectedItem) else{return};mode=modes[picker.indexOfSelectedItem]
        }
        if mode == "upscale", photoEdit == nil {
            guard let input = CGImageSourceCreateWithURL(u as CFURL, nil),
                  let source = PhotoRegionSource(u, image: input, identity: try? EditFileIdentity(u)),
                  let settings = chooseImageUpscale(source, parent: window) else { return }
            editMedia("upscale", photoEdit: .upscale(source, settings))
            return
        }
        if mode=="videoEdit" { if directFolder == nil { editVideo() }; return }
        if let action = PhotoOrientationAction(rawValue: mode) { orientPhoto(action); return }
        guard let sourceIdentity = photoEdit?.source.identity ?? (try? EditFileIdentity(u)) else {operationError(fsText("Unsichere Arbeitsdatei", "Unsafe working file"));return}
        if mode=="quality" {printQuality(u);return}
        let correctionMode=["redeye","perspective","horizon","sharpen","color","filter"].contains(mode)
        let correction=correctionMode ? chooseCorrection(u,mode=="perspective",horizon:mode=="horizon",sharpening:mode=="sharpen", coloring:mode=="color",filtering:mode=="filter",parent:window):nil
        if correctionMode && correction==nil{return}
        let retouch = mode=="retouch" ? chooseRetouch(u,parent:window):(mode=="smudge" ? chooseSmudge(u,parent:window):nil)
        if ["retouch","smudge"].contains(mode) && retouch==nil{return}
        if mode=="date" {
            guard let chosen = captureDate(u) else{return};seconds=chosen
        }
        let editSeconds=seconds
        let playbackDuration = video.player?.currentItem?.duration.seconds
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return}
        let fm=FileManager.default,parent=u.deletingLastPathComponent(),staging=parent.appendingPathComponent(".fotosort-edit-"+UUID().uuidString,isDirectory:true)
        guard checkedMedia(u), photoEdit == nil || (!folderLocks.skips(u) && sourceIdentity.matches(u)) else {
            close(fd); return
        }
        do{try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}catch{close(fd);operationError(error.localizedDescription);return}
        let tmp=staging.appendingPathComponent(u.deletingPathExtension().lastPathComponent+"-"+mode+".png")
        let replacement = staging.appendingPathComponent("replacement." + u.pathExtension)
        conversionInProgress=true
        let wait=NSAlert();wait.messageText=fsText("Vorschau wird erstellt …", "Preparing preview …");wait.addButton(withTitle:fsText("Bitte warten", "Please wait")).isEnabled=false;wait.beginSheetModal(for:window,completionHandler:nil)
        DispatchQueue.global(qos:.userInitiated).async {
            let result: Result<(EditedPhoto?, VideoStill?, Bool), Error> = Result {
                if let photoEdit {
                    let photo = try EditedPhoto(photoEdit)
                    return (photo, nil, photoEdit.name != "upscale" && photo.prepareReplacement(at: replacement))
                }
                if mode == "frame" {
                    let still = try captureVideoStill(u, at: editSeconds, staging: staging,
                                                      playbackDuration: playbackDuration)
                    return (nil, still, false)
                }
                try editCopy(u, tmp, mode, editSeconds, correction, retouch)
                return (nil, nil, editableImageTypes[ext] != nil)
            }
            DispatchQueue.main.async {
                self.window.endSheet(wait.window)
                var saved = false
                defer {
                    try? fm.removeItem(at: staging)
                    close(fd)
                    self.conversionInProgress = false
                    if saved, let onSave { onSave() } else { self.show() }
                }
                let photo: EditedPhoto?
                let still: VideoStill?
                let canReplace: Bool
                switch result {
                case .success((let prepared, let frame, let allowed)):
                    photo = prepared
                    still = frame
                    canReplace = allowed
                case .failure(let error): self.operationError(error.localizedDescription); return
                }
                let preparedImage = photo?.image ?? still?.image
                guard let image = preparedImage.map({ NSImage(cgImage: $0, size: .zero) }) ?? NSImage(contentsOf: tmp) else { return }
                let view = NSImageView(frame: NSRect(x: 0, y: 0, width: 440, height: 300))
                view.image = image
                view.imageScaling = .scaleProportionallyUpOrDown
                let formats: [PhotoCopyFormat] = still != nil ? [.jpeg, .heic] : photo?.copyFormats ?? []
                let suggested: String
                do {
                    suggested = try still?.suggestedName(for: u) ?? formats.first.map {
                        tmp.deletingPathExtension().appendingPathExtension($0.fileExtension(for: u)).lastPathComponent
                    } ?? tmp.lastPathComponent
                } catch { self.operationError(error.localizedDescription); return }
                let note: String?
                if mode == "upscale" {
                    note = fsText("Die Kopie enthält die bearbeitete SDR-Ansicht.", "The copy contains the edited SDR image.")
                } else if photo?.hasTransparency == true {
                    note = fsText("PNG und HEIC erhalten transparente Bereiche. Beim Speichern als JPEG werden transparente Bereiche weiß.",
                                  "PNG and HEIC preserve transparent areas. When saved as JPEG, transparent areas turn white.")
                } else if canReplace && PhotoCopyFormat(extension: u.pathExtension) == .jpeg && photo != nil {
                    note = fsText("JPEG wird beim Speichern erneut komprimiert.", "JPEG is compressed again on save.")
                } else if formats.count > 1 {
                    note = fsText("Wähle beim Benennen JPEG oder HEIC. Die Kopie enthält die bearbeitete SDR-Ansicht.",
                                  "Choose JPEG or HEIC when naming the copy. The copy contains the edited SDR image.")
                } else { note = nil }
                guard let destination = chooseEditDestination(source: u, suggested: suggested,
                    canReplace: canReplace, preview: view, note: note, copyFormats: formats, allowOverwritingCopy: self.directFolder == nil), self.checkedMedia(u),
                    photoEdit == nil || !self.folderLocks.skips(u) else { return }
                let dest=destination.url
                do {
                    var output=tmp
                    if destination.replacesSource {
                        output = replacement
                        if photoEdit == nil { try encodedEditImage(tmp, replacing: u, to: output) }
                    } else if let photo {
                        let format = PhotoCopyFormat(extension: dest.pathExtension)
                        guard formats.contains(format) else { throw WorkingNameError.invalid }
                        output = tmp.deletingPathExtension().appendingPathExtension(dest.pathExtension)
                        try photo.writeCopy(to: output, format: format)
                    } else if let still {
                        let format = PhotoCopyFormat(extension: dest.pathExtension)
                        output = tmp.deletingPathExtension().appendingPathExtension(dest.pathExtension)
                        try still.write(to: output, format: format)
                    }
                    guard sourceIdentity.matches(u) else {throw editOutputError("Quelldatei geändert", "Source file changed")}
                    if photoEdit != nil { try self.preserveCropAttributes(from: u, to: output) }
                    else { try preserveEditedAttributes(from:u,to:output) }
                    if case .upscale(_, let settings)? = photoEdit {
                        try UpscaleProvenance.write((UpscaleProvenance.factor(at: u) ?? 1) * settings.factor, to: output)
                    } else if photoEdit != nil, let factor = UpscaleProvenance.factor(at: u) {
                        try UpscaleProvenance.write(factor, to: output)
                    }
                    if let date = still?.capturedAt {
                        try fm.setAttributes([.creationDate: date], ofItemAtPath: output.path)
                    }
                    if let _=destination.existing {guard self.checkedMedia(dest) else{throw editOutputError("Unsicheres Ziel", "Unsafe destination")}}
                    try commitEditOutput(output,source:u,identity:sourceIdentity,destination:destination)
                    self.logSight("EDIT SAVED "+dest.path)
                    if photoEdit != nil {
                        if self.directFolder == nil { self.syncReviewBackups(adding: [dest]) }
                        self.discardPhotoSession(redraw: false)
                    }
                    saved = true
                } catch {self.operationError(error.localizedDescription);return}
                if let existingIndex = self.paths.firstIndex(of: dest) {
                    self.discardFileMetadata(for: dest)
                    if self.captureTimeStarted { self.prepareCaptureTimes() }
                    self.index = existingIndex
                } else {
                    self.paths.append(dest)
                    self.index = self.paths.count - 1
                }
                self.treeNeedsReload=true;self.generation+=1;self.cache.removeAll();self.pending.removeAll();self.stopVideo()
            }
        }
    }
    func convertMedia() {
        guard !conversionInProgress else{return}
        guard valid else{return};let u=paths[index];guard let defaultKind=conversionKind(u) else{return};guard checkedMedia(u) else{operationError(fsText("Unsicherer Zielpfad", "Unsafe destination path"));return}
        var selectedKind=defaultKind; var selectedPage:Int?=nil; var selectedDPI=300
        if u.pathExtension.lowercased()=="pdf" {
            guard let doc=PDFDocument(url:u), !doc.isLocked, doc.pageCount>0 else{return}
            let dialog=NSAlert();dialog.messageText=fsText("PDF exportieren", "Export PDF")
            let panel=NSView(frame:NSRect(x:0,y:0,width:340,height:132))
            let pages=NSPopUpButton(frame:NSRect(x:130,y:92,width:202,height:30),pullsDown:false)
            pages.addItem(withTitle:fsText("Alle Seiten", "All pages"));for i in 1...doc.pageCount {pages.addItem(withTitle:fsText("Seite", "Page")+" \(i)")};if pdfURL==u {pages.selectItem(at:pdfIndex+1)}
            let formats=NSPopUpButton(frame:NSRect(x:130,y:52,width:202,height:30),pullsDown:false)
            formats.addItems(withTitles:["PNG","JPEG"])
            let resolutions=NSPopUpButton(frame:NSRect(x:130,y:12,width:202,height:30),pullsDown:false)
            resolutions.addItems(withTitles:["150 dpi","300 dpi","600 dpi"]);resolutions.selectItem(at:1)
            for (title,control) in [(fsText("Seiten", "Pages"),pages),(fsText("Bildformat", "Image format"),formats),(fsText("Auflösung", "Resolution"),resolutions)] {
                let label=NSTextField(labelWithString:title)
                label.frame=NSRect(x:8,y:control.frame.minY+5,width:118,height:22)
                control.setAccessibilityLabel(title)
                panel.addSubview(label);panel.addSubview(control)
            }
            dialog.informativeText=fsText("Wähle Seiten, Bildformat und Auflösung. Das Original bleibt unverändert.", "Choose pages, image format and resolution. The original remains unchanged.")
            dialog.accessoryView=panel;dialog.addButton(withTitle:fsText("Exportieren", "Export"));dialog.addButton(withTitle:fsText("Abbrechen", "Cancel"));guard fsReadableAlert(dialog) == .alertFirstButtonReturn else{return}
            guard pages.indexOfSelectedItem>=0, formats.indexOfSelectedItem>=0, (0..<3).contains(resolutions.indexOfSelectedItem) else{return}
            selectedKind=formats.indexOfSelectedItem==0 ? "png":"jpg";selectedPage=pages.indexOfSelectedItem==0 ? nil:pages.indexOfSelectedItem-1;selectedDPI=[150,300,600][resolutions.indexOfSelectedItem]
        }
        let kind=selectedKind,pdfPage=selectedPage,pdfDPI=selectedDPI
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return}
        let fm=FileManager.default;let parent=u.deletingLastPathComponent();let stem=u.deletingPathExtension().lastPathComponent
        let staging=parent.appendingPathComponent(".fotosort-convert-"+UUID().uuidString,isDirectory:true)
        do {try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}catch{close(fd);operationError(fsText("Temporäres Verzeichnis nicht verfügbar", "Temporary directory unavailable"));return}
        conversionInProgress=true;stopVideo();let alert=NSAlert();alert.messageText=fsText("Medium wird umgewandelt …", "Converting media …");alert.informativeText=u.lastPathComponent;let spinner=NSProgressIndicator(frame:NSRect(x:0,y:0,width:300,height:18));spinner.style = .bar;spinner.isIndeterminate=true;spinner.startAnimation(nil);alert.accessoryView=spinner
        // Modal sheet prevents changing the selected media while the worker runs.
        alert.addButton(withTitle:"Bitte warten").isEnabled=false;alert.beginSheetModal(for:window,completionHandler:nil)
        DispatchQueue.global(qos:.userInitiated).async {
            var published=[URL]();var failure:String?;var temporary=[URL]()
            var skippedAudio = [String]()
            do {
                func problem(_ s:String)->NSError {NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:s])}
                temporary = try renderConversion(u, staging, kind, pdfPage: pdfPage, pdfDPI: pdfDPI) {
                    skippedAudio = $0
                }
                DispatchQueue.main.async {alert.informativeText=fsText("Ausgabe wird geprüft und gespeichert …", "Validating and saving output …");spinner.isIndeterminate=false;spinner.minValue=0;spinner.maxValue=Double(temporary.count);spinner.doubleValue=0}
                let attrs=try fm.attributesOfItem(atPath:u.path);var dates=[FileAttributeKey:Any]();dates[.creationDate]=attrs[.creationDate];dates[.modificationDate]=attrs[.modificationDate]
                for tmp in temporary {try fm.setAttributes(dates,ofItemAtPath:tmp.path);let dest=parent.appendingPathComponent(tmp.lastPathComponent);guard !fm.fileExists(atPath:dest.path) else{throw problem("Zieldatei existiert bereits: "+dest.lastPathComponent)}}
                for tmp in temporary {let dest=parent.appendingPathComponent(tmp.lastPathComponent);guard renamex_np(tmp.path,dest.path,UInt32(RENAME_EXCL))==0 else{throw problem(fsText("Veröffentlichung fehlgeschlagen; kein Überschreiben", "Publishing failed; no overwrite"))};published.append(dest);let count=published.count;DispatchQueue.main.async{spinner.doubleValue=Double(count)}}
            }catch{failure=error.localizedDescription}
            // Only our private staging directory is removed; published files are never deleted.
            try? fm.removeItem(at:staging);close(fd)
            DispatchQueue.main.async {self.window.endSheet(alert.window);self.conversionInProgress=false;self.paths.append(contentsOf:published);self.generation+=1;self.cache.removeAll();self.pending.removeAll();for dest in published{self.logSight("CONVERT \(u.path) -> \(dest.path)")};if let first=published.first,let i=self.paths.firstIndex(of:first){self.index=i};self.show();if let failure=failure{self.operationError(failure)}
                else if !skippedAudio.isEmpty {
                    let notice = NSAlert()
                    notice.messageText = fsText("MP4-Kopie mit lesbaren Tonspuren gespeichert", "MP4 copy saved with readable audio tracks")
                    notice.informativeText = fsText("Nicht lesbare Tonspuren ausgelassen", "Unreadable audio tracks omitted") + ": " + skippedAudio.joined(separator: ", ")
                    _ = fsReadableAlert(notice)
                }
            }
        }
    }

    func transition(_ i:Int,_ value:Int)->Bool {
        guard directFolder == nil else { return false }
        let fm=FileManager.default;let from=paths[i].standardizedFileURL
        guard let requested = ReviewStatus(rawValue:value),
              let year=dayURL, let area=workingArea(from,in:year) else{return false};let day=mediaDay(from)
        guard let test=manifestURL("target"),let source=manifestURL("source") else{return false}
        let canonical=day.resolvingSymlinksInPath();let red=day.appendingPathComponent("aussortiert")
        func fail(_ message:String)->Bool {logSight("FEHLER "+message);let a=NSAlert();a.messageText=message;fsReadableAlert(a);return false}
        guard safeSightRoot(area,test,source),checkedMedia(from),canonical.path==day.path,from.resolvingSymlinksInPath().path==from.path, [day.path,red.path].contains(from.deletingLastPathComponent().path) else{return fail("Unsicherer Zielpfad oder Überschneidung mit der Quelle.")}
        let fd=open(test.appendingPathComponent(".fotosort-import.lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600);guard fd>=0 else{return fail(fsText("Sperre nicht verfügbar", "Lock unavailable"))};defer{close(fd)};guard flock(fd,LOCK_EX|LOCK_NB)==0 else{return fail(fsText("Import oder Sichtung aktiv", "Import or review active"))}
        do {
            let rv=try from.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]);guard rv.isRegularFile==true,rv.isSymbolicLink != true else{return fail(fsText("Keine reguläre Datei", "Not a regular file"))}
            guard checkedMedia(from) else { return false }
            let handle = try MediaReview.openWorkingFile(from)
            defer { close(handle) }
            let previous = try MediaReview.read(handle, backup: reviewBackup(for: from))
            var flags = previous
            if requested == .kept { flags.insert(.kept) }
            if requested == .unreviewed { flags.remove(.kept) }
            if flags != previous { try persistReview(flags, fd: handle, url: from) }
            var committed = false
            defer {
                if !committed && flags != previous {
                    do { try persistReview(previous, fd: handle, url: from) }
                    catch { operationError(fsText("Sichtungsstatus konnte nicht zurückgesetzt werden.", "Could not restore the review decision.")) }
                }
            }
            let dest=(value==2 ? red : day).appendingPathComponent(from.lastPathComponent)
            if dest.path != from.path {
                if value == 2 && !fm.fileExists(atPath: red.path) {
                    let kind = folderKind(day, year: year)
                    guard kind == .day || kind == .theme else {
                        return fail(fsText("Aussortieren ist hier nur in Tages- und Sonderordnern möglich.",
                                           "Rejecting here requires a day or theme folder."))
                    }
                    try fm.createDirectory(at: red, withIntermediateDirectories: false)
                }
                let parent=dest.deletingLastPathComponent();guard parent.resolvingSymlinksInPath().path==parent.path else{return fail(fsText("Unsicherer Zielpfad", "Unsafe destination path"))}
                stopVideo();generation+=1;cache.removeAll();pending.removeAll()
                guard renamex_np(from.path,dest.path,UInt32(RENAME_EXCL))==0 else{return fail("Verschieben fehlgeschlagen; kein Überschreiben: \(errno)")}
                paths[i]=dest
                logSight("MOVE \(from.path) -> \(dest.path)")
            }
            committed = true
            rememberReview(flags, for: dest)
            logSight("STATUS \(value) \(paths[i].path)");return true
        }catch{return fail("Dateivorgang fehlgeschlagen: \(error)")}
    }
    @objc func toggleMetadata(){setMetadataDisplay((metadataDisplay+1)%3)}
    func setMetadataDisplay(_ mode:Int){
        metadataDisplay = mode
        metadataSide.isHidden=metadataDisplay != 1;metadataWidth?.constant=metadataDisplay == 1 ? 300 : 0
        if metadataDisplay != 2 {metadataPanel?.orderOut(nil)}
        if metadataDisplay == 2 {
        if metadataPanel==nil {let p=NSPanel(contentRect:NSRect(x:0,y:0,width:300,height:500),styleMask:[.titled,.closable,.resizable,.utilityWindow],backing:.buffered,defer:false);p.title=fsText("Metadaten", "Metadata");p.isReleasedWhenClosed=false;p.delegate=self;let scroll=NSScrollView(frame:p.contentView!.bounds);scroll.autoresizingMask=[.width,.height];scroll.hasVerticalScroller=true;let t=NSTextView(frame:scroll.bounds);t.isEditable=false;t.autoresizingMask=[.width];scroll.documentView=t;p.contentView?.addSubview(scroll);scroll.frame=NSRect(x:0,y:0,width:300,height:460);let modes=NSSegmentedControl(labels:[fsText("Übersicht", "Overview"),fsText("Alle Metadaten","All metadata")],trackingMode:.selectOne,target:self,action:#selector(metadataMode(_:)));modes.frame=NSRect(x:12,y:466,width:276,height:26);modes.autoresizingMask=[.minYMargin];modes.selectedSegment=metadataAll ? 1 : 0;metadataPanelModes=modes;p.contentView?.addSubview(modes);metadataPanel=p;metadataText=t;p.center();p.setFrameAutosaveName("FotoSortMetadata");p.setFrameUsingName("FotoSortMetadata")}
            metadataPanel?.orderFront(nil)
        }
        synchronizeWindows(from:window)
        updateMetadata()
        fitViewerWindow()
    }
    func metadataOverview(_ u:URL)->NSAttributedString {
        let result=NSMutableAttributedString(string:"")
        let df=DateFormatter();df.locale=Locale(identifier:"de_DE");df.dateStyle = .medium;df.timeStyle = .medium
        let nf=NumberFormatter();nf.locale=Locale(identifier:"de_DE");nf.maximumFractionDigits=3
        func num(_ x:Double)->String {nf.string(from:NSNumber(value:x)) ?? String(x)}
        func value(_ x:Any?)->String? {guard let x=x else{return nil};if let n=x as? NSNumber{return num(n.doubleValue)};let s=String(describing:x);return s.isEmpty ? nil:s}
        func group(_ title:String,_ rows:[(String,String?)]) {
            let available=rows.compactMap { row -> (String,String)? in guard let val=row.1 else{return nil};return (row.0,val) };guard !available.isEmpty else{return}
            result.append(NSAttributedString(string:title+"\n",attributes:[.font:NSFont.boldSystemFont(ofSize:13),.foregroundColor:NSColor.systemBlue]))
            for (key,val) in available {result.append(NSAttributedString(string:key+": ",attributes:[.font:NSFont.boldSystemFont(ofSize:11),.foregroundColor:NSColor.labelColor]));result.append(NSAttributedString(string:val+"\n",attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor]))};result.append(NSAttributedString(string:"\n"))
        }
        let attrs=(try? FileManager.default.attributesOfItem(atPath:u.path)) ?? [:]
        let props: NSDictionary = CGImageSourceCreateWithURL(u as CFURL,nil).flatMap{CGImageSourceCopyPropertiesAtIndex($0,0,nil)}.map{$0 as NSDictionary} ?? NSDictionary()
        let ex=props["{Exif}"] as? NSDictionary ?? NSDictionary(), ti=props["{TIFF}"] as? NSDictionary ?? NSDictionary(), gps=props["{GPS}"] as? NSDictionary ?? NSDictionary()
        func unit(_ x:Any?,_ suffix:String)->String? {value(x).map{$0+suffix}}
        let w=props["PixelWidth"] as? NSNumber,h=props["PixelHeight"] as? NSNumber
        let dimensions:String? = w.flatMap{ww in h.map{hh in "\(ww.intValue) × \(hh.intValue) px"}}
        let mp:String? = w.flatMap{ww in h.map{hh in num(ww.doubleValue*hh.doubleValue/1000000)+" MP"}}
        group(fsText("Datei", "File"),[("Name",u.lastPathComponent),("Format",u.pathExtension.uppercased()),(fsText("Größe", "Size"),(attrs[.size] as? NSNumber).map{ByteCountFormatter.string(fromByteCount:$0.int64Value,countStyle:.file)}),(fsText("Auflösung", "Resolution"),dimensions),("Megapixel",mp)])
        let rawDate=value(ex["DateTimeOriginal"] ?? ti["DateTime"]);let parser=DateFormatter();parser.locale=Locale(identifier:"en_US_POSIX");parser.dateFormat="yyyy:MM:dd HH:mm:ss"
        group(fsText("Zeitangaben", "Dates"),[(fsText("Aufnahme", "Captured"),rawDate.map{parser.date(from:$0).map{df.string(from:$0)} ?? $0}),(fsText("Erstellt", "Created"),(attrs[.creationDate] as? Date).map{df.string(from:$0)}),(fsText("Geändert", "Modified"),(attrs[.modificationDate] as? Date).map{df.string(from:$0)})])
        group(fsText("Kamera und Objektiv", "Camera and lens"),[(fsText("Hersteller", "Manufacturer"),value(ti["Make"])),(fsText("Modell", "Model"),value(ti["Model"])),(fsText("Objektiv", "Lens"),value(ex["LensModel"])),(fsText("Brennweite", "Focal length"),unit(ex["FocalLength"]," mm"))])
        let exposure=(ex["ExposureTime"] as? NSNumber).map{n -> String in let x=n.doubleValue;return x>0 && x<1 && 1/x<1000000 ? "1/\(num(1/x)) s" : num(x)+" s"}
        let iso=(ex["ISOSpeedRatings"] as? [NSNumber])?.map{num($0.doubleValue)}.joined(separator:", ")
        group(fsText("Belichtung", "Exposure"),[(fsText("Blende", "Aperture"),value(ex["FNumber"]).map{"f/"+$0}),(fsText("Belichtungszeit", "Exposure time"),exposure),("ISO",iso),(fsText("Korrektur", "Compensation"),unit(ex["ExposureBiasValue"]," EV")),(fsText("Programm", "Program"),(ex["ExposureProgram"] as? NSNumber).flatMap{[1:fsText("Manuell", "Manual"),2:fsText("Programmautomatik", "Program AE"),3:fsText("Zeitautomatik", "Aperture priority"),4:fsText("Blendenautomatik", "Shutter priority")][$0.intValue]}),(fsText("Blitz", "Flash"),(ex["Flash"] as? NSNumber).map{($0.intValue & 1)==1 ? fsText("Ausgelöst", "Fired"):fsText("Nicht ausgelöst", "Not fired")})])
        group(fsText("Bildparameter", "Image properties"),[(fsText("Farbraum", "Color space"),value(props["ProfileName"] ?? props["ColorModel"])),(fsText("Farbtiefe", "Bit depth"),unit(props["Depth"]," Bit")),(fsText("Weißabgleich", "White balance"),(ex["WhiteBalance"] as? NSNumber).map{$0.intValue==0 ? fsText("Automatisch", "Automatic"):fsText("Manuell", "Manual")})])
        group(fsText("Standort", "Location"),[(fsText("Breite", "Latitude"),unit(gps["Latitude"],"° "+(value(gps["LatitudeRef"]) ?? ""))),(fsText("Länge", "Longitude"),unit(gps["Longitude"],"° "+(value(gps["LongitudeRef"]) ?? ""))),(fsText("Höhe", "Altitude"),unit(gps["Altitude"]," m"))])

        if u.pathExtension.lowercased()=="pdf",let pdf=PDFDocument(url:u){group("PDF",[(fsText("Seiten", "Pages"),String(pdf.pageCount))])}
        group("FotoSort",[("Status",reviewStatus(u).title),
                           (fsText("Zielformat", "Target format"),conversionKind(u)),
                           (fsText("Live-Video", "Live Photo video"),isLiveVideo(u) ? fsText("ja", "yes") : nil)])
        return result
    }
    func mapURL(_ u:URL)->URL? {
        guard let src=CGImageSourceCreateWithURL(u as CFURL,nil), let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any], let gps=props["{GPS}"] as? [String:Any], let lat=(gps["Latitude"] as? NSNumber)?.doubleValue, let lon=(gps["Longitude"] as? NSNumber)?.doubleValue, let ns=(gps["LatitudeRef"] as? String)?.uppercased(), let ew=(gps["LongitudeRef"] as? String)?.uppercased(), lat.isFinite, lon.isFinite, (0...90).contains(lat), (0...180).contains(lon), ["N","S"].contains(ns), ["E","W"].contains(ew) else{return nil}
        var c=URLComponents(); c.scheme="https";c.host="www.google.com";c.path="/maps/search/";c.queryItems=[URLQueryItem(name:"api",value:"1"),URLQueryItem(name:"query",value:"\(ns == "S" ? -lat : lat),\(ew == "W" ? -lon : lon)")];return c.url
    }
    func appendMap(_ result:NSMutableAttributedString,_ u:URL){
        guard let url=mapURL(u) else{return}
        result.append(NSAttributedString(string:fsText("In Google Maps öffnen (Koordinaten werden übertragen)","Open in Google Maps (coordinates are shared)")+"\n",attributes:[.link:url,.font:NSFont.systemFont(ofSize:11)]))
    }
    func metadataComplete(_ u:URL)->NSAttributedString {
        let result=NSMutableAttributedString(string:"")
        func heading(_ title:String){result.append(NSAttributedString(string:title+"\n",attributes:[.font:NSFont.boldSystemFont(ofSize:13),.foregroundColor:NSColor.systemBlue]))}
        func row(_ key:String,_ value:Any){result.append(NSAttributedString(string:key+": ",attributes:[.font:NSFont.boldSystemFont(ofSize:11),.foregroundColor:NSColor.labelColor]));result.append(NSAttributedString(string:String(describing:value)+"\n",attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor]))}
        func entries(_ dict:NSDictionary,_ prefix:String="") {for key in dict.allKeys.compactMap({$0 as? String}).sorted(){guard let value=dict[key] else{continue};if let nested=value as? NSDictionary{entries(nested,prefix+key+" / ")}else{row(prefix+key,value)}}}
        heading(fsText("Datei","File"));row(fsText("Pfad","Path"),u.path)
        if let attrs=try? FileManager.default.attributesOfItem(atPath:u.path){for key in [FileAttributeKey.size,.creationDate,.modificationDate]{if let value=attrs[key]{row(key.rawValue,value)}}}
        if let src=CGImageSourceCreateWithURL(u as CFURL,nil),let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil){let dict=props as NSDictionary;heading(fsText("Bildparameter","Image properties"));for key in dict.allKeys.compactMap({$0 as? String}).sorted(){if let value=dict[key], !(value is NSDictionary){row(key,value)}};for key in dict.allKeys.compactMap({$0 as? String}).sorted(){if let nested=dict[key] as? NSDictionary{heading(key);entries(nested)}}}

        appendMap(result,u);return result
    }
    var metadataGeneration = UUID()
    func updateMetadata(){
        let generation=UUID();metadataGeneration=generation
        guard metadataDisplay != 0,let t=(metadataDisplay == 1 ? metadataSideText : metadataText) else{return}
        guard valid else{t.string=fsText("Keine Medien", "No media");return}
        t.isSelectable=true;let u=paths[index];let all=metadataAll
        let result=NSMutableAttributedString(attributedString:all ? metadataComplete(u) : metadataOverview(u))
        if !all {appendMap(result,u)}
        t.textStorage?.setAttributedString(result)
        guard isVideo else{return}
        Task { @MainActor [weak self, weak t] in
            let a=AVURLAsset(url:u)
            var rows:[(String,String)]=[]
            if let duration=try? await a.load(.duration),CMTimeGetSeconds(duration).isFinite {rows.append((fsText("Dauer","Duration"),String(format:"%.3f s",CMTimeGetSeconds(duration))))}
            if let tracks=try? await a.load(.tracks) {
                for track in tracks where all || track.mediaType == .video {
                    if let size=try? await track.load(.naturalSize),let rate=try? await track.load(.nominalFrameRate) {rows.append((all ? track.mediaType.rawValue : fsText("Auflösung / Bildrate","Resolution / frame rate"),"\(size.width) × \(size.height) px, \(rate) fps"))}
                }
            }
            if all,let items=try? await a.load(.metadata) {for item in items {let value=(try? await item.load(.stringValue)) ?? nil;let raw=try? await item.load(.value);rows.append((item.identifier?.rawValue ?? "Metadata",value ?? String(describing:raw)))}}
            guard let self=self,let t=t,self.metadataGeneration==generation,self.valid,self.paths[self.index]==u,self.metadataDisplay != 0,self.metadataAll==all else{return}
            result.append(NSAttributedString(string:"\nVideo\n",attributes:[.font:NSFont.boldSystemFont(ofSize:13),.foregroundColor:NSColor.systemBlue]))
            for (key,value) in rows {result.append(NSAttributedString(string:key+": "+value+"\n",attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor]))}
            t.textStorage?.setAttributedString(result)
        }
    }

    func save() { UserDefaults.standard.set(mode,forKey:"filter"); UserDefaults.standard.set(separate,forKey:"separate"); UserDefaults.standard.set(hidden,forKey:"hidden") }
    func filter(_ m: Int) {
        if m != mode, !resolvePhotoPasteBeforeLeaving({ [weak self] in self?.filter(m) }) { return }
        guard ReviewFilter(rawValue: m) != nil else { return }
        let before = captureWorkingPosition(complete: true)
        mode = m
        if !valid { applyWorkingPosition(before, affected: [], advances: true) }
        save()
        show()
    }
    func selectReviewCursor(_ cursor: ReviewCursor) {
        preserveTreeSelection = false
        pinnedSelectionAnchor = nil
        selectionExtent = nil
        switch cursor {
        case .file(let next): index = next
        case .folder(var folder):
            // Moving the last file can remove its now-empty day.
            if let year = dayURL {
                while !isWorkingDirectory(folder), folder.path.hasPrefix(year.path + "/") {
                    folder.deleteLastPathComponent()
                }
            }
            reviewCursorFolder = folder
        }
    }

    func renameFile(_ i: Int, _ dest: URL) -> Bool {
        do { try commitFileRename(i, to: dest); return true }
        catch { operationError(error.localizedDescription); return false }
    }

    func commitFileRename(_ i: Int, to dest: URL, expected: EditFileIdentity? = nil) throws {
        guard directFolder == nil, paths.indices.contains(i), let year = dayURL else { throw FolderMoveError.changed }
        let from = paths[i]
        guard checkedMedia(from), dest.deletingLastPathComponent().path == from.deletingLastPathComponent().path,
              dest.pathExtension == from.pathExtension, !folderLocks.skips(from) else { throw FolderMoveError.unsafe }
        let fd = mediaLock()
        guard fd >= 0 else { throw WorkingNameError.busy }
        defer { close(fd) }
        let identity = try expected ?? EditFileIdentity(from)
        guard checkedMedia(from), identity.matches(from) else { throw FolderMoveError.changed }
        stopVideo()
        try renameWorkingEntry(from, to: dest)
        do {
            if yearProject != nil {
                try updateYearProject { rebaseWorkingProjectPaths(&$0, using: [(from, dest)], year: year) }
            }
        } catch {
            do { try renameWorkingEntry(dest, to: from) }
            catch { throw WorkingNameError.recovery }
            throw error
        }
        relocateCaptureTimes([(from, dest)])
        discardReviewMetadata()
        paths[i] = dest
        generation += 1
        cache.removeAll()
        pending.removeAll()
        logSight("RENAME " + from.path + " -> " + dest.path)
    }

    func renameSelected() {
        if valid { requestFileRename(paths[index]) }
    }

    @objc func returnSelectedThemes(_ item: NSMenuItem) {
        if let files = item.representedObject as? [URL] { runWorkingCommand(.returnToDay, target: .files(files)) }
    }

    func backTheme() { runWorkingCommand(.returnToDay) }

    func assignTheme(_ key: String) {
        guard !conversionInProgress, let name = themeKeys[key], validThemeName(name), let year = dayURL else { return }
        let matches = existingThemeFolders(in: year, themes: knownThemes).filter {
            workNameKey(themeDisplayName($0.lastPathComponent)) == workNameKey(name)
        }
        guard matches.count <= 1 else {
            operationError(fsText("Mehrere Sonderordner heißen „\(name)“.", "Several theme folders are named “\(name)”."))
            return
        }
        guard let folder = matches.first else {
            operationError(fsText("Lege das Sonderverzeichnis zuerst über „Sonderordner verwalten …“ an.",
                                  "Create the theme folder in “Manage theme folders …” first."))
            openThemeFolders(focusing: name)
            return
        }
        runWorkingCommand(.placeInTheme(folder))
    }

    var lastWorkingAreaWasTree = false {
        didSet { showWorkingArea() }
    }

    func showWorkingArea() {
        for (view, active) in [(sidebar as NSView, lastWorkingAreaWasTree && treeDisplay != 0),
                               (picture as NSView, !lastWorkingAreaWasTree || treeDisplay == 0)] {
            view.wantsLayer = true
            view.layer?.borderWidth = active ? 2 : 0
            view.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.65).cgColor
        }
    }

    func reviewUsesTreeSelection() -> Bool {
        if let responder = NSApp.keyWindow?.firstResponder {
            if responder === tree { return true }
            if responder === picture { return false }
        }
        return lastWorkingAreaWasTree
    }

    func switchSelectedReviewState(requested: ReviewStatus? = nil) {
        runWorkingCommand(.review(requested))
    }

    func replayWorkingMove(_ index: Int, from: URL, to: URL) -> Bool {
        guard paths.indices.contains(index), paths[index] == from, checkedMedia(from),
              let year = dayURL, safeYear(year), !folderLocks.skips(from), !folderLocks.skips(to) else { return false }
        let fd = mediaLock()
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var created: [URL] = []
        do {
            let parent = to.deletingLastPathComponent()
            if !isWorkingDirectory(parent) { try prepareThemeReturn(parent, in: year, created: &created) }
            guard checkedMedia(from), canPlaceMedia(in: parent),
                  renamex_np(from.path, to.path, UInt32(RENAME_EXCL)) == 0 else { throw FolderMoveError.changed }
            paths[index] = to
            syncReviewBackups(adding: [to], removing: [from])
            removeEmptiedDay(for: from)
            generation += 1
            cache.removeAll()
            pending.removeAll()
            treeNeedsReload = true
            return true
        } catch {
            for folder in created.reversed() { _ = rmdir(folder.path) }
            operationError(error.localizedDescription)
            return false
        }
    }

    func history(_ reverse:Bool) {
        guard let a=(reverse ? undo.last:redo.last) else{return};let i:Int;let ok:Bool
        func skipMissing() {
            if reverse { undo.removeLast() } else { redo.removeLast() }
            history(reverse)
        }
        switch a {
        case let .trash(record):
            replayTrash([record], restoring: reverse)
            return
        case let .batch(edits):
            let trashed = edits.compactMap { edit -> WorkingTrashEdit? in
                if case .trash(let record) = edit { return record }
                return nil
            }
            if !trashed.isEmpty && trashed.count == edits.count {
                replayTrash(trashed, restoring: reverse)
                return
            }
            var pending = reverse ? Array(edits.reversed()) : edits
            var applied: [Edit] = []
            var affected = Set<Int>()
            applyEdits: while let edit = pending.first {
                let succeeded: Bool
                let affectedIndex: Int
                switch edit {
                case let .state(file, old, new):
                    guard let n = historyIndex(file) else { pending.removeFirst(); continue }
                    affectedIndex = n
                    succeeded = reviewStatus(paths[n]).rawValue == (reverse ? new : old)
                        && transition(n, reverse ? old : new)
                case let .move(file, old, new):
                    guard let n = historyIndex(file) else { pending.removeFirst(); continue }
                    affectedIndex = n
                    succeeded = replayWorkingMove(n, from: reverse ? new : old, to: reverse ? old : new)
                case let .theme(file, old, new):
                    guard let n = historyIndex(file) else { pending.removeFirst(); continue }
                    affectedIndex = n
                    succeeded = paths[n] == (reverse ? new : old) && themeMove(n, reverse ? old : new, false) != nil
                default: break applyEdits
                }
                guard succeeded else { break }
                affected.insert(affectedIndex)
                applied.append(pending.removeFirst())
            }
            if applied.isEmpty && pending.isEmpty { skipMissing(); return }
            guard !applied.isEmpty else { return }
            if reverse {
                undo.removeLast()
                if !pending.isEmpty { undo.append(.batch(Array(pending.reversed()))) }
                redo.append(.batch(Array(applied.reversed())))
            } else {
                redo.removeLast()
                if !pending.isEmpty { redo.append(.batch(pending)) }
                undo.append(.batch(applied))
            }
            treeNeedsReload = true
            if reviewCursorFolder != nil, let next = visible.first(where: affected.contains) { index = next }
            show()
            return
        case let .state(file, old, new):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = reviewStatus(paths[n]).rawValue == (reverse ? new : old) && transition(n, reverse ? old : new)
        case let .move(file, old, new):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = replayWorkingMove(n, from: reverse ? new : old, to: reverse ? old : new)
        case let .bookmark(file, old, new):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = writeBookmark(n, expected: reverse ? new : old, value: reverse ? old : new)
        case let .name(file, old, new):
            guard let n = historyIndex(file), paths[n] == (reverse ? new : old) else { skipMissing(); return }
            i = n
            ok = renameFile(n, reverse ? old : new)
        case let .theme(file, old, new):
            guard let n = historyIndex(file), paths[n] == (reverse ? new : old) else { skipMissing(); return }
            i = n
            ok = themeMove(n, reverse ? old : new, false) != nil
        case let .mirror(file, horizontal):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = mirrorMedia(n, horizontal)
        case let .rotation(file, clockwise):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = rotateMedia(n, reverse ? !clockwise : clockwise)
        case let .photoOrientation(file, before, after):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = replayPhotoOrientation(n, from: reverse ? after : before, to: reverse ? before : after)
        case let .pdfRotation(file, page, clockwise):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = rotateMedia(n, reverse ? !clockwise : clockwise, page)
        case let .folder(edit):
            guard folderHistory(edit, reverse: reverse) else { return }
            if reverse { undo.removeLast(); redo.append(a) } else { redo.removeLast(); undo.append(a) }
            refreshButtons()
            return
        case let .folderRename(edit):
            guard renameFolder(edit, reverse: reverse) else { return }
            if reverse { undo.removeLast(); redo.append(a) } else { redo.removeLast(); undo.append(a) }
            refreshButtons()
            return
        case let .dayGroups(old, new):
            let expected = reverse ? new : old
            guard dayGroups().membership == expected.membership else { return }
            guard writeDayGroups(reverse ? old : new) else { return }
            if reverse { undo.removeLast(); redo.append(a) } else { redo.removeLast(); undo.append(a) }
            refreshButtons()
            return
        }
        guard ok else{return};if reverse{undo.removeLast();redo.append(a)}else{redo.removeLast();undo.append(a)};selectIndex(i);if !valid{mode=0;if !valid {index=visible.first ?? i}};save();show()
    }
    @objc func clicked(_ sender:NSButton) { perform(sender.identifier?.rawValue ?? "") }
    func perform(_ c:String, repeatKey:Bool=false) {
        if diagnosticSession != nil, !repeatKey {
            let action = c.hasPrefix("theme:") ? "assign-theme" : c
            appendManualDiagnostic("command=" + action)
        }
        let navigating = ["first", "last", "next", "back", "back10", "forward10"].contains(c)
        let before = navigating && !repeatKey ? viewerPosition : nil
        if navigating { preserveTreeSelection = false }
        defer { recordPositionChange(from: before) }
        if Self.singleMediaEditingCommands.contains(c) {
            guard !repeatKey, resolvePhotoPasteBeforeLeaving({ [weak self] in self?.perform(c) }),
                  prepareEditingTarget(c) else { return }
        }
        switch c {
        case "first": move(-paths.count); case "last": move(paths.count); case "back10": moveDay(-1); case "forward10": moveDay(1)
        case "back", "next": move(c == "next" ? 1 : -1, keepOnDeparture: !repeatKey)
        case "positionBack", "positionForward":
            if !repeatKey { navigateViewerHistory(back: c == "positionBack") }
        case "backTheme": if !repeatKey {backTheme()}
        case "manageThemes": if !repeatKey {manageThemes()}
        case let key where key.hasPrefix("theme:"): if !repeatKey {assignTheme(String(key.dropFirst(6)))}
        case "rotate", "rotateClockwise":
            guard valid else { return }
            let clockwise = c == "rotateClockwise"
            let ext = paths[index].pathExtension.lowercased()
            if ext == "pdf" {
                rotatePDFCurrent(clockwise)
            } else if imageRotationExtensions.contains(ext) {
                editMedia(clockwise ? "rotateRight" : "rotateLeft")
            } else if rotateMedia(index, clockwise) {
                undo.append(.rotation(historyFile(index), clockwise))
                redo.removeAll()
                show()
            }
        case "editCopy": if !repeatKey {editMedia()}
        case "horizontal": if !repeatKey && editingAvailable(c) {editMedia("horizontal")}
        case "vertical": if !repeatKey && editingAvailable(c) {editMedia("vertical")}
        case "redeye": if !repeatKey && editingAvailable(c) {editMedia("redeye")}
        case "perspective": if !repeatKey && editingAvailable(c) {editMedia("perspective")}
        case "filter": if !repeatKey && editingAvailable(c) {editMedia("filter")}
        case "hdr": if !repeatKey && canMergeHDRSelection { mergeSelectedHDR(nil) }
        case "retouch": if !repeatKey && editingAvailable(c) {editMedia("retouch")}
        case "smudge": if !repeatKey && editingAvailable(c) {editMedia("smudge")}
        case "color": if !repeatKey && editingAvailable(c) {editMedia("color")}
        case "upscale": if !repeatKey && editingAvailable(c) {editMedia("upscale")}
        case "sharpen": if !repeatKey && editingAvailable(c) {editMedia("sharpen")}
        case "horizon": if !repeatKey && editingAvailable(c) {editMedia("horizon")}
        case "date": if !repeatKey && editingAvailable(c) {editMedia("date")}
        case "qualityCheck": if !repeatKey && editingAvailable(c) {editMedia("quality")}
        case "frame": if !repeatKey && editingAvailable(c) {editMedia("frame")}
        case "videoEdit": if !repeatKey && editingAvailable(c) {editMedia("videoEdit")}
        case "convert": if !repeatKey && editingSelectionMatchesPreview() { convertMedia() }
        case "trash": if !repeatKey { trashReviewSelection() }
        case "switchState": if !repeatKey { switchSelectedReviewState() }
        case "reject": if !repeatKey { switchSelectedReviewState(requested: .rejected) }
        case "restore": if !repeatKey { switchSelectedReviewState(requested: .kept) }
        case "undo", "redo":
            if !repeatKey, !photoSessionHistory(undo: c == "undo") { history(c == "undo") }
        case "paintBucket": if photoFocus && !repeatKey { selectPhotoTool(.fill) }
        case "selectSubject": if photoFocus && !repeatKey { selectPhotoTool(.foreground) }
        case "markKept": if !repeatKey { runWorkingCommand(.markReviewed) }
        case "toggleBookmark": if !repeatKey { runWorkingCommand(.bookmark) }
        case "all": filter(0); case "keep": filter(1); case "red": filter(2)
        case "unreviewed": filter(3); case "bookmarked": filter(4)
        case "openFolders": if !repeatKey { toggleOnlyOpenFolders() }
        case "minus": zoomOut(); case "plus": zoomIn(); case "fit": resetZoom(); case "actual": picture.actualSize()
        case "left": picture.shift(40,0); case "right": picture.shift(-40,0); case "up": picture.shift(0,-40); case "down": picture.shift(0,40)
        case "q1","q2","q3": quality = c == "q1" ? 512 : (c == "q2" ? 1600 : 2560); generation += 1; cache.removeAll(); pending.removeAll(); show()
        case "play": if !repeatKey && valid && isVideo { if video.player?.timeControlStatus == .playing { video.player?.pause(); playing=false } else { picture.isHidden=true; video.isHidden=false; if video.player?.currentItem == nil { startVideo() } else { video.player?.play(); playing=true } } }
        case "full": if !repeatKey { window.toggleFullScreen(nil) }
        case "toggle": if repeatKey { break }; cycleTools()
        case "tree": if !repeatKey {toggleSidebar()}
        case "detach": if repeatKey { break }; storeLayout(); separate.toggle(); loadLayout(); rebuildGroups(); layoutTools(); save()
        case "metadata": if !repeatKey {toggleMetadata()}
        case "help": if !repeatKey {setHelpDisplay(helpDisplay == 0 ? 1 : helpDisplay == 1 ? 2 : 0)}
        default: break
        }
        refreshButtons()
    }
    func cycleTools(){storeLayout();if hidden {hidden=false;separate=true} else if separate {separate=false} else {hidden=true};loadLayout();rebuildGroups();layoutTools();save()}
    func editingSelectionMatchesPreview() -> Bool {
        guard valid, !conversionInProgress else { return false }
        return !reviewUsesTreeSelection()
            || (tree.selectedRowIndexes.count == 1 && selectedWorkingFiles() == [paths[index]])
    }

    static let singleMediaEditingCommands: Set<String> = ["rotate", "rotateClockwise", "horizontal", "vertical", "redeye", "perspective", "horizon", "sharpen", "upscale", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "frame", "videoEdit", "convert", "editCopy"]

    var editingTargetIndex: Int? {
        guard !conversionInProgress else { return nil }
        let responder=(NSApp.keyWindow ?? window).firstResponder
        if let text=responder as? NSTextView,text.isEditable { return nil }
        if let field=responder as? NSTextField,field.isEditable { return nil }
        if reviewUsesTreeSelection() {
            let selection = treeSelectedNodes()
            guard selection.count == 1, let i = selection.first?.index, paths.indices.contains(i) else { return nil }
            return i
        }
        return valid ? index : nil
    }

    func editingAvailable(_ key: String) -> Bool {
        guard Self.singleMediaEditingCommands.contains(key), let i = editingTargetIndex else { return false }
        let ext = paths[i].pathExtension.lowercased()
        if directFolder != nil && key == "videoEdit" { return false }
        if key == "convert" { return conversionKind(paths[i]) != nil }
        if key == "rotate" || key == "rotateClockwise" {
            return (ext == "pdf" && directFolder == nil) || imageRotationExtensions.contains(ext) || videoRotationExtensions.contains(ext)
        }
        if key == "upscale" {
            return imageRotationExtensions.contains(ext) &&
                CGImageSourceCreateWithURL(paths[i] as CFURL, nil).map { CGImageSourceGetCount($0) == 1 } == true
        }
        if key == "editCopy" { return imageRotationExtensions.contains(ext) || videoRotationExtensions.contains(ext) }
        return ["frame", "videoEdit"].contains(key) ? videoRotationExtensions.contains(ext) : imageRotationExtensions.contains(ext)
    }

    @discardableResult
    func prepareEditingTarget(_ key: String) -> Bool {
        guard editingAvailable(key), let target = editingTargetIndex else { return false }
        if target != index { selectIndex(target); show() }
        return true
    }
    func refreshButtons() { for (key,b) in buttons { b.state = ((key == "openFolders" && treePresentation.onlyOpen) || (key == ["all","keep","red","unreviewed","bookmarked"][mode]) || (key == (quality==512 ? "q1":quality==1600 ? "q2":"q3"))) ? .on : .off; b.isEnabled = !(["switchState","next","play"].contains(key) && !valid) && !(key=="play" && !isVideo); if key=="convert" {b.isEnabled=valid && conversionKind(paths[index]) != nil};if ["horizontal", "vertical", "redeye", "perspective", "horizon", "sharpen", "upscale", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "frame", "videoEdit", "rotate", "rotateClockwise", "convert", "editCopy"].contains(key) {b.isEnabled=editingAvailable(key)};if key=="trash" {b.isEnabled=workingCommandBlock(.trash(permanent: false), target: workingTarget(for: .trash(permanent: false))) == nil}; if key=="switchState" {b.isEnabled=workingCommandBlock(.review(nil), target: workingTarget(for: .review(nil))) == nil}; if key=="hdr" {b.isEnabled=canMergeHDRSelection}; if key=="switchState",valid {b.contentTintColor=reviewStatus(paths[index]) != .rejected ? .systemRed:.systemGreen;b.toolTip=(reviewStatus(paths[index]) != .rejected ? fsText("Aussortieren · Leertaste", "Reject · Space"):fsText("Zurücklegen · Leertaste", "Restore · Space"))} } }
    func layoutTools(refitWindow: Bool = true) {
        NSLayoutConstraint.deactivate(toolConstraints); toolScroll.removeFromSuperview(); panel.orderOut(nil); dock.isHidden=hidden || separate
        if !hidden {
            toolScroll.hasHorizontalScroller = separate
            toolScroll.hasVerticalScroller = separate
            let host = separate ? panel.contentView! : dock
            host.addSubview(toolScroll)
            toolConstraints=[toolScroll.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:Self.toolWindowInset),toolScroll.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-Self.toolWindowInset),toolScroll.topAnchor.constraint(equalTo:host.topAnchor),toolScroll.bottomAnchor.constraint(equalTo:host.bottomAnchor)]
            NSLayoutConstraint.activate(toolConstraints)
            if separate { panel.orderFront(nil) }
        }
        buttons["detach"]?.title = showCaptions ? (separate ? fsText("Integrieren", "Dock") : fsText("Separieren", "Detach")) : ""
        buttons["detach"]?.toolTip = separate ? fsText("Werkzeuge integrieren", "Dock tools") : fsText("Werkzeuge in separates Fenster verschieben", "Move tools to separate window")
        resizeCanvas()
        if refitWindow { fitViewerWindow() }
        else { synchronizeWindows(from: window) }
    }
    static let toolWindowInset: CGFloat = 8
    var dockHeight:NSLayoutConstraint?
    var toolConstraints: [NSLayoutConstraint] = []
    let toolScroll = NSScrollView()
    let toolDocument = ToolCanvas(frame:NSRect(x:0,y:0,width:960,height:300))
    var positions: [String:NSPoint] = [:]
    var boxes: [String:NSView] = [:]
    var dragStart = NSPoint.zero
    var dragOrigin = NSPoint.zero
    var layoutKey: String { separate ? "palette" : "dock" }
    var autoplay = true
    var videoEnd: NSObjectProtocol?
    var currentVideoIndex: Int?
    func storeLayout() {
        let d=UserDefaults.standard; d.set(groupOrder,forKey:"sharedGroupOrder"); d.set(positions.mapValues { [Double($0.x),Double($0.y)] },forKey:layoutKey+"Positions"); d.set(Array(hiddenGroups),forKey:"sharedHidden"); d.set(showCaptions,forKey:"sharedCaptions")
    }
    static let standardHiddenGroups: Set<String> = ["Vorschauqualität", "Zoom"]

    func loadLayout() {
        let defaults = UserDefaults.standard
        let legacy = UserDefaults(suiteName: "local.fotosort.integration.no-migration")
        let known = groups.map { $0.0 }
        var order = [String]()
        for name in defaults.stringArray(forKey: "sharedGroupOrder") ?? known {
            if known.contains(name), !order.contains(name) { order.append(name) }
        }
        groupOrder = order + known.filter { !order.contains($0) }
        positions = [:]
        let positionsKey = layoutKey + "Positions"
        for (name, value) in defaults.dictionary(forKey: positionsKey) ?? legacy?.dictionary(forKey: positionsKey) ?? [:] {
            if let point = value as? [Double], point.count == 2, point.allSatisfy({ $0 >= 0 && $0 < 10000 }) {
                positions[name] = NSPoint(x: point[0], y: point[1])
            }
        }
        hiddenGroups = Set(defaults.stringArray(forKey: "sharedHidden") ?? legacy?.stringArray(forKey: "sharedHidden") ?? Array(Self.standardHiddenGroups))
        if !defaults.bool(forKey: "previewQualityHiddenByDefault") {
            hiddenGroups.insert("Vorschauqualität")
            defaults.set(Array(hiddenGroups).sorted(), forKey: "sharedHidden")
            defaults.set(true, forKey: "previewQualityHiddenByDefault")
        }
        showCaptions = defaults.object(forKey: "sharedCaptions") as? Bool ?? legacy?.object(forKey: "sharedCaptions") as? Bool ?? false
    }
    func snap(_ x:CGFloat)->CGFloat { max(8,(x/8).rounded()*8) }
    func free(_ r:NSRect,_ name:String)->Bool { !boxes.contains { $0.key != name && $0.value.frame.insetBy(dx:-4,dy:-4).intersects(r) } }
    func resizeCanvas() {
        let w=boxes.values.map{$0.frame.maxX}.max() ?? 0;let h=boxes.values.map{$0.frame.maxY}.max() ?? 40
        toolDocument.frame.size=NSSize(width:max(40,w+8),height:max(40,h+8))
        dockHeight?.constant=hidden || separate ? 0 : min(integratedDockHeightLimit(),h+8)
        if separate && !hidden {let screen=(window.screen ?? NSScreen.main)?.visibleFrame;let desired=NSSize(width:min(w+8,screen?.width ?? w+8),height:min(h+8,screen?.height ?? h+8));panel.setContentSize(desired);synchronizeWindows(from:window)}
    }
    func drag(_ name:String,_ event:NSEvent,_ phase:Int) {
        guard let box=boxes[name] else{return}; let point=toolDocument.convert(event.locationInWindow,from:nil)
        if phase==0 { dragStart=point; dragOrigin=box.frame.origin; return }
        let center=dragOrigin.x+box.frame.width/2+point.x-dragStart.x
        if phase==1 { box.frame.origin.x=dragOrigin.x+point.x-dragStart.x; box.alphaValue=0.65; return }
        box.alphaValue=1
        if abs(point.x-dragStart.x)<4 {box.frame.origin=dragOrigin; return}
        let others=groupOrder.filter{$0 != name && boxes[$0] != nil}
        var order=groupOrder.filter{$0 != name}
        if let target=others.first(where:{ center < boxes[$0]!.frame.midX }), let i=order.firstIndex(of:target) {order.insert(name,at:i)}
        else if let last=others.last,let i=order.firstIndex(of:last) {order.insert(name,at:i+1)}
        else {order=groupOrder}
        groupOrder=order; rebuildGroups()
    }
    let groups: [(String,[String])] = [
        ("Navigation",["first","back10","back","next","forward10","last"]),
        ("Dateioperationen",["switchState","convert","trash","undo","redo"]),
        ("Bildbearbeitung",["rotate","rotateClockwise","horizontal","vertical","redeye","perspective","horizon","sharpen","color","filter","hdr","retouch","smudge","date","qualityCheck","frame","videoEdit"]),
        ("Anzeigen",["all","keep","red","openFolders"]),
        ("Zoom",["minus","fit","plus","actual"]),
        ("Vorschauqualität",["q1","q2","q3"]),
        ("Fenster und Hilfe",["detach","toggle","full","metadata","manageThemes","help"])]
    let icons: [String:String] = ["videoEdit":"scissors","hdr":"square.stack","manageThemes":"folder.badge.gearshape","horizontal":"arrow.left.and.right","vertical":"arrow.up.and.down","redeye":"eye","perspective":"perspective","filter":"camera.filters","retouch":"eraser","smudge":"hand.draw","color":"slider.horizontal.3","sharpen":"scope","horizon":"level","date":"calendar","qualityCheck":"checkmark.seal","frame":"film","first":"backward.end.fill","back10":"backward.fill","back":"chevron.left","next":"chevron.right","forward10":"forward.fill","last":"forward.end.fill","switchState":"xmark.circle","rotate":"rotate.left","rotateClockwise":"rotate.right","convert":"arrow.triangle.2.circlepath","trash":"trash","reject":"xmark.circle.fill","restore":"arrow.uturn.backward.circle","undo":"arrow.uturn.backward","redo":"arrow.uturn.forward","all":"square.grid.2x2","openFolders":"line.3.horizontal.decrease.circle","keep":"circle.fill","red":"circle.fill","minus":"minus.magnifyingglass","fit":"arrow.up.left.and.arrow.down.right","plus":"plus.magnifyingglass","actual":"1.magnifyingglass","left":"arrow.left","right":"arrow.right","up":"arrow.up","down":"arrow.down","q1":"hare","q2":"photo","q3":"photo.on.rectangle","play":"playpause.fill","full":"macwindow","toggle":"rectangle.bottomthird.inset.filled","detach":"macwindow.on.rectangle","help":"questionmark.circle","metadata":"info.circle"]
    let captions: [String:String] = ["videoEdit":fsText("Videoschnitt", "Video editing"),"hdr":"HDR","manageThemes":fsText("Sonderordner verwalten","Manage theme folders"),"horizontal":fsText("Horizontal spiegeln","Flip horizontally"),"vertical":fsText("Vertikal spiegeln","Flip vertically"),"redeye":fsText("Rote-Augen-Korrektur","Red-eye correction"),"perspective":fsText("Perspektivkorrektur","Perspective correction"),"filter":fsText("Bildfilter","Image filters"),"retouch":fsText("Objekte entfernen · O","Remove objects · O"),"smudge":fsText("Wischfinger · W","Smudge · W"),"color":fsText("Licht und Farbe","Light and color"),"sharpen":fsText("Bild schärfen","Sharpen image"),"horizon":fsText("Horizontkorrektur","Horizon correction"),"date":fsText("Aufnahmedatum korrigieren","Correct capture date"),"qualityCheck":fsText("Druckqualität prüfen","Check print quality"),"frame":fsText("Videostandbild","Capture video frame"),"first":fsText("Anfang", "First"),"back10":fsText("Tag zurück", "Previous day"),"back":fsText("Zurück", "Back"),"next":fsText("Weiter", "Next"),"forward10":fsText("Tag vor", "Next day"),"last":fsText("Ende", "Last"),"switchState":fsText("Status wechseln", "Toggle status"),"rotate":fsText("Rotieren", "Rotate"),"convert":fsText("Umwandeln", "Convert"),"trash":fsText("Papierkorb", "Trash"),"reject":fsText("Aussortieren", "Reject"),"restore":fsText("Zurücklegen", "Restore"),"undo":fsText("Rückgängig", "Undo"),"redo":fsText("Wiederholen", "Redo"),"all":fsText("Alle", "All"),"openFolders":fsText("Verriegelte Ordner ausblenden", "Hide locked folders"),"keep":fsText("Behalten", "Keep"),"red":fsText("Aussortiert", "Rejected"),"minus":fsText("Kleiner", "Zoom out"),"fit":fsText("Einpassen", "Fit"),"plus":fsText("Größer", "Zoom in"),"actual":"100 %","left":fsText("Links", "Left"),"right":fsText("Rechts", "Right"),"up":fsText("Oben", "Up"),"down":fsText("Unten", "Down"),"q1":fsText("Schnell", "Fast"),"q2":"Standard","q3":"Detail","play":"Play / Pause","full":fsText("Vollbild", "Full screen"),"toggle":fsText("Ausblenden", "Hide"),"detach":fsText("Separieren", "Detach"),"help":fsText("Hilfe", "Help"),"metadata":fsText("Metadaten", "Metadata")]
    func makeGroup(_ title:String,_ keys:[String]) -> NSView {
        let box=GroupBox(); box.groupName=title; box.titlePosition = .noTitle; box.boxType = .custom
        box.borderWidth=1.5; box.cornerRadius=7; box.borderColor = .separatorColor
        box.updatePalette()
        let row=NSStackView(); row.orientation = .horizontal; row.spacing=2; row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints=false
        let host=NSView(); box.contentView=host; host.addSubview(row)
        let header=NSStackView(); header.orientation = .horizontal; header.spacing=6; header.translatesAutoresizingMaskIntoConstraints=false
        let handle=GroupHandle(frame:.zero); handle.stringValue="⠿  " + (fsEnglish && title == "Fenster und Hilfe" ? "Windows / Help" : fsGroup(title)); handle.isEditable=false; handle.isSelectable=false; handle.isBordered=false; handle.drawsBackground=false; handle.font = .boldSystemFont(ofSize:12); handle.toolTip=fsText("Gruppe vor oder hinter andere Gruppen ziehen", "Drag group before or after other groups"); handle.onDrag = { [weak self] e,phase in self?.drag(title,e,phase) }
        let close=NSButton(title:"",target:self,action:#selector(hideGroup(_:))); close.identifier=NSUserInterfaceItemIdentifier(title); close.image=NSImage(systemSymbolName:"xmark.circle.fill",accessibilityDescription:fsText("Gruppe ausblenden", "Hide group")); close.isBordered=false; close.toolTip=fsText("Gruppe ausblenden – über Werkzeuge anpassen wieder einblenden", "Hide group – restore via Customize tools")
        handle.setContentCompressionResistancePriority(.required,for:.horizontal); handle.setContentHuggingPriority(.defaultHigh,for:.horizontal); header.addArrangedSubview(handle); header.addArrangedSubview(NSView()); header.addArrangedSubview(close); host.addSubview(header)
        NSLayoutConstraint.activate([header.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:6),header.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-6),header.topAnchor.constraint(equalTo:host.topAnchor,constant:5),close.widthAnchor.constraint(equalToConstant:22)])
        for key in keys {
            guard let command=commands.first(where:{$0.0==key}) else {continue}
            let b=NSButton(title:captions[key] ?? key,target:self,action:#selector(clicked(_:)))
            b.identifier=NSUserInterfaceItemIdentifier(key); b.bezelStyle = .rounded; b.controlSize = .regular
            b.font = NSFont.systemFont(ofSize:11); b.imagePosition = displayedToolCaptions ? .imageAbove : .imageOnly; if !displayedToolCaptions { b.title = "" }
            b.image=NSImage(systemSymbolName:icons[key] ?? "questionmark",accessibilityDescription:command.2)
            b.toolTip=command.2; b.setAccessibilityLabel(command.2)
            if ["keep","red","reject"].contains(key) {
                let color:NSColor = key == "keep" ? .systemGreen : .systemRed
                let dot=NSImage(size:NSSize(width:16,height:16),flipped:false) { rect in
                    color.setFill(); let circle=NSBezierPath(ovalIn:rect.insetBy(dx:2,dy:2)); circle.fill(); NSColor.labelColor.withAlphaComponent(0.55).setStroke(); circle.lineWidth=1; circle.stroke(); return true
                }; dot.isTemplate=false; b.image=dot
            }
            b.setButtonType(["all","keep","red","openFolders","q1","q2","q3"].contains(key) ? .pushOnPushOff : .momentaryPushIn)
            buttons[key]=b; row.addArrangedSubview(b)
            b.heightAnchor.constraint(greaterThanOrEqualToConstant:displayedToolCaptions ? 48 : 32).isActive=true
            if !displayedToolCaptions {b.widthAnchor.constraint(equalToConstant:30).isActive=true}
        }
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:6),row.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-6),row.topAnchor.constraint(equalTo:header.bottomAnchor,constant:5),row.bottomAnchor.constraint(equalTo:host.bottomAnchor,constant:-3)])
        return box
    }


    var integratedToolsWidth: CGFloat = 0
    var preferredIntegratedGroup: String?
    var displayedToolCaptions = false

    func toolGroupWidth(_ name: String, _ keys: [String], captions: Bool) -> CGFloat {
        let titleWidth = (name as NSString).size(withAttributes: [.font: NSFont.boldSystemFont(ofSize: 12)]).width + 74
        return max(titleWidth, CGFloat(keys.count) * (captions ? 160 : 32) + 20)
    }

    func rebuildGroups() {
        for view in toolDocument.subviews { view.removeFromSuperview() }
        boxes.removeAll(); buttons.removeAll()
        let visible = groupOrder.compactMap { name in
            hiddenGroups.contains(name) ? nil : groups.first { $0.0 == name }
        }
        integratedToolsWidth = window.contentRect(forFrameRect: window.frame).width
        let available = integratedToolsWidth - 2 * Self.toolWindowInset
        displayedToolCaptions = showCaptions && (separate ||
            visible.allSatisfy { toolGroupWidth($0.0, $0.1, captions: true) + 16 <= available })
        var rows: [[(String, [String])]] = [visible]
        if !separate {
            let help = "Fenster und Hilfe"
            let priority = preferredIntegratedGroup ?? help
            let ordered = visible.filter { $0.0 == priority }
                + visible.filter { $0.0 == help && $0.0 != priority }
                + visible.filter { $0.0 != priority && $0.0 != help }
            let rowCount = preferredIntegratedGroup == nil ? 1 : 2
            var remaining = Array(repeating: available - 8, count: rowCount)
            var placements: [String: Int] = [:]
            for (name, keys) in ordered {
                let width = toolGroupWidth(name, keys, captions: displayedToolCaptions) + 8
                if let row = remaining.firstIndex(where: { $0 >= width }) {
                    placements[name] = row
                    remaining[row] -= width
                }
            }
            rows = (0..<rowCount).map { row in visible.filter { placements[$0.0] == row } }
        }
        let height: CGFloat = displayedToolCaptions ? 88 : 72
        for (row, groups) in rows.enumerated() {
            var x: CGFloat = 8
            for (name, keys) in groups {
                let box = makeGroup(name, keys)
                let width = toolGroupWidth(name, keys, captions: displayedToolCaptions)
                box.frame = NSRect(x: x, y: 8 + CGFloat(row) * (height + 8), width: width, height: height)
                toolDocument.addSubview(box); boxes[name] = box
                positions[name] = box.frame.origin
                x = box.frame.maxX + 8
            }
        }
        resizeCanvas(); refreshButtons(); storeLayout()
    }

    @objc func openCustomization(_ sender: Any?) {
        let menu=NSMenu(title:fsText("Werkzeuge anpassen", "Customize tools"))
        func item(_ title:String,_ action:Selector,_ value:String="") -> NSMenuItem {
            let m=NSMenuItem(title:title,action:action,keyEquivalent:""); m.target=self; m.representedObject=value; return m
        }
        let labels=item(fsText("Icon-Beschriftungen anzeigen", "Show icon labels"),#selector(toggleCaptions)); labels.state=showCaptions ? .on : .off; menu.addItem(labels)
        menu.addItem(.separator())
        for name in groupOrder {
            let group=NSMenuItem(title:fsGroup(name),action:nil,keyEquivalent:""); let sub=NSMenu(title:fsGroup(name)); group.submenu=sub
            let visible=item(fsText("Gruppe anzeigen", "Show group"),#selector(toggleGroup(_:)),name); visible.state=(separate || hidden ? !hiddenGroups.contains(name) : boxes[name] != nil) ? .on : .off; sub.addItem(visible)
            sub.autoenablesItems=false
            menu.addItem(group)
        }
        menu.addItem(.separator()); menu.addItem(item(fsText("Standardanordnung wiederherstellen", "Restore default layout"),#selector(resetGroups)))
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }
    @objc func hideGroup(_ sender:NSButton) { if let name=sender.identifier?.rawValue { hiddenGroups.insert(name); updateGroups() } }
    func updateGroups() { rebuildGroups(); layoutTools(refitWindow: separate) }
    @objc func toggleCaptions() { showCaptions.toggle(); updateGroups() }
    @objc func toggleGroup(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        let visible = separate || hidden ? !hiddenGroups.contains(name) : boxes[name] != nil
        if visible {
            hiddenGroups.insert(name)
            if preferredIntegratedGroup == name { preferredIntegratedGroup = nil }
        } else {
            hiddenGroups.remove(name)
            preferredIntegratedGroup = name
        }
        updateGroups()
    }
    @objc func moveGroup(_ sender:NSMenuItem) { guard let value=sender.representedObject as? String, let i=groupOrder.firstIndex(of:String(value.dropFirst())) else{return}; let j=i+(value.hasPrefix("-") ? -1 : 1); guard groupOrder.indices.contains(j) else{return}; groupOrder.swapAt(i,j); updateGroups() }
    @objc func resetGroups() { groupOrder=["Navigation","Dateioperationen","Bildbearbeitung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; hiddenGroups=Self.standardHiddenGroups; preferredIntegratedGroup=nil; positions.removeAll(); showCaptions=false; updateGroups() }

    let status = NSTextField(labelWithString: "")
    var viewerPositionHistory = ViewerPositionHistory()
    var restoringViewerPosition = false
    var reviewCursorFolder: URL?
    var viewerStatusNotice: String?
    var photoSession: PhotoEditSession?
    var photoTool: PhotoTool?
    var photoFillControls: PhotoFillControls?
    var photoForeground: PhotoForeground?
    var photoVisionRequest: UUID?
    var index = 0 {
        didSet {
            reviewCursorFolder = nil
            pinnedSelectionAnchor = nil
            selectionExtent = nil
            viewerStatusNotice = nil
        }
    }

    func reportViewerStatus(_ message: String) {
        viewerStatusNotice = message
        status.stringValue = message
    }
    struct PreviewFrame {
        let image: CGImage
        var regionSource: PhotoRegionSource? = nil
    }
    var cache = [Int: PreviewFrame]()
    var pending: Set<Int> = []
    let queue = DispatchQueue(label:"FotoSort.preview", qos:.userInitiated)
    var monitor: Any?
    init(_ paths: [URL], manifestBundle: Bundle = .main,
         readCaptureMedia: @escaping (URL, Bool) async -> LiveVideo = RecordedCaptureTime.media) {
        self.paths = paths
        self.manifestBundle = manifestBundle
        self.readCaptureMedia = readCaptureMedia
        super.init()
        picture.onPhotoPasteOutsideClick = { [weak self] in _ = self?.applyPhotoPaste() }
        openYearProject()
        if let project = yearProject {
            folderLocks = FolderLocks(root: dayURL, portable: project) { [weak self] locked, previous in
                guard let self else { throw CocoaError(.fileWriteNoPermission) }
                try self.updateYearProject { $0.locked = locked; $0.previousLocks = previous }
            }
            removeEmptyDayFoldersOnOpen()
            let lock = mediaLock()
            if lock >= 0 {
                syncReviewBackups(adding: Set(paths), restore: true)
                close(lock)
            }
        } else {
            folderLocks = FolderLocks(root: dayURL)
        }
        separate = true
        hidden = false
        mode = 0
        index = visible.first ?? 0
        if let root = dayURL {
            let last = yearProject?.lastMedia.map { root.appendingPathComponent($0).path }
                ?? (yearProject == nil ? UserDefaults.standard.string(forKey: "lastFile:" + root.path) : nil)
            if let last, let i = paths.firstIndex(where: { $0.standardizedFileURL.path == URL(fileURLWithPath:last).standardizedFileURL.path }),
               navigation.position[i] != nil {
                selectIndex(i)
            }
        }
    }
    let pathField = NSTextField(labelWithString: "")
 @objc func showAbout(){
  let credits=NSMutableAttributedString(string:fsText("Fotos importieren, nach Aufnahmejahr ordnen, sichten und bearbeiten.\n\nEntwickler: Volker Fickert\nApache License 2.0\nNative macOS-Anwendung · Swift / AppKit\nFFmpeg · LGPL 2.1 oder neuer\n\n", "Import, organize, review and edit photos.\n\nDeveloper: Volker Fickert\nApache License 2.0\nNative macOS application · Swift / AppKit\nFFmpeg · LGPL 2.1 or later\n\n"),attributes:[.font:NSFont.systemFont(ofSize:12),.foregroundColor:NSColor.labelColor])
  credits.append(NSAttributedString(string:"GitHub-Repository",attributes:[.link:URL(string:"https://github.com/vfi64/FotoSort")!,.font:NSFont.systemFont(ofSize:12)]))
  let style=NSMutableParagraphStyle();style.alignment = .center
  credits.addAttribute(.paragraphStyle,value:style,range:NSRange(location:0,length:credits.length))
  var options:[NSApplication.AboutPanelOptionKey:Any]=[.applicationName:"FotoSort",.credits:credits]
  if let u=Bundle.main.url(forResource:"Logo",withExtension:"png"),let logo=NSImage(contentsOf:u){options[.applicationIcon]=logo}
  NSApp.orderFrontStandardAboutPanel(options:options)
 }
    @objc func requestControllerUpdate() {
        let name = Notification.Name("local.fotosort.integration.checkForUpdates")
        if let controller = NSRunningApplication.runningApplications(withBundleIdentifier: "local.fotosort.integration").first {
            controller.activate(options: [])
            DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
        } else {
            let alert = NSAlert()
            alert.messageText = fsText("Bitte FotoSort öffnen und dort nach Updates suchen.", "Open FotoSort and check for updates there.")
            fsReadableAlert(alert)
        }
    }
    @objc func openCommandReference(_ item: NSMenuItem) {
        let name = fsText("FotoSort-Befehlsuebersicht", "FotoSort-Command-Reference")
        let format = item.representedObject as? String ?? "html"
        if let url = Bundle.main.url(forResource: name, withExtension: format)
            ?? Bundle.main.url(forResource: name, withExtension: "html"),
           NSWorkspace.shared.open(url) { return }
        reportViewerStatus(fsText("Die Befehlsübersicht konnte nicht geöffnet werden.",
                                  "The command reference could not be opened."))
    }

    @objc func openOfflineHelp() {
        guard let url=Bundle.main.url(forResource:fsEnglish ? "HELP_en" : "HELP_de",withExtension:"html"), NSWorkspace.shared.open(url) else {
            let alert=NSAlert(); alert.messageText=fsText("Offline-Hilfe konnte nicht geöffnet werden.","Offline help could not be opened."); fsReadableAlert(alert); return
        }
    }
    func handleViewerKey(_ event: NSEvent, responder: NSResponder?) -> NSEvent? {
        if let text = responder as? NSTextView, text.isEditable {return event}
        if let field = responder as? NSTextField, field.isEditable { return event }
        if responder is FolderLockButton, event.keyCode == 49 { return event }
        let f=event.modifierFlags.intersection([.command,.control,.option,.shift])
        let k=event.charactersIgnoringModifiers?.lowercased() ?? ""
        var c:String?=nil
        let treeFocused = responder === self.tree
        if f.isEmpty, let comparison = self.photoComparison, (treeFocused || comparison.acceptsNavigationKeys),
           event.keyCode == 123 || event.keyCode == 124 {
            self.stepComparison(event.keyCode == 123 ? -1 : 1)
            return nil
        }
        if let comparison = photoComparison, comparison.isKeyWindow {
            return comparison.handleViewportKey(event) ? nil : event
        }
        let bracket = event.characters ?? k
        if (f == .command || f == [.command, .option]), bracket == "[" || bracket == "]" {
            perform(bracket == "[" ? "positionBack" : "positionForward", repeatKey: event.isARepeat)
            return nil
        }
        if responder === picture, handlePhotoSessionKey(event, flags: f, key: k) { return nil }
        if treeFocused && hasPendingPhotoWork {
            guard resolvePhotoPasteBeforeLeaving({ [weak self] in
                guard let self else { return }
                self.tree.window?.makeFirstResponder(self.tree)
                if self.handleViewerKey(event, responder: self.tree) != nil { self.tree.keyDown(with: event) }
            }) else {
                window.makeFirstResponder(picture)
                return nil
            }
            show()
        }
        if let command = ViewportCommand(event, allowPan: !treeFocused) {
            picture.apply(command)
            return nil
        }
        if treeFocused {
            if f == .command && k == "a" {
                self.tree.selectAll(nil)
                return nil
            }
            if f.isEmpty, event.keyCode == 53, restoreWorkingSelection() { return nil }
            if (f.isEmpty || f == .shift),
               stepCurrentTree(event.keyCode, repeatKey: event.isARepeat, extending: f == .shift) { return nil }
            if (f.isEmpty || f == .shift) && (123...126).contains(event.keyCode) { return event }
            if (f == .command && ["x", "c", "v"].contains(k)) {
                if !event.isARepeat { self.treeTransferCommand(k) }
                return nil
            }
        }
        if f == [.command, .shift], k == "n" {
            if !event.isARepeat { createDayFolderFromSelection() }
            return nil
        }
        if f == .option {
            if event.keyCode == 51 {c="backTheme"}
            else if themeKeys[k] != nil {c="theme:"+k}
        } else if f == [.command,.control] && k == "f" {c="full"}
        else if f == [.command,.option] && event.keyCode == 51 {
            if !event.isARepeat { self.trashReviewSelection(permanently: true) }
            return nil
        }
        else if f == [.command,.option] && k == "v" {
            if !event.isARepeat {self.finderShortcut("v",move:true)};return nil
        }
        else if f == .command {
            if event.keyCode == 51 {
                if !event.isARepeat { self.perform("trash") }
                return nil
            }
            if Self.finderBindings[k] != nil {
                if !event.isARepeat { self.finderShortcut(k) }
                return nil
            }
            if k == "z" {c="undo"}
            else if event.keyCode == 126 {c="first"}
            else if event.keyCode == 125 {c="last"}
        } else if f == [.command,.shift] && k == "z" {c="redo"}
        else if f == .shift {
            if k == "?" {c="help"} else if k == "+" {c="plus"} else if let editing=Self.plainCommand(k,shifted:true) {c=editing}
        } else if f.isEmpty {
            switch event.keyCode {
            case 125, 126:
                self.preserveTreeSelection = false
                self.perform(event.keyCode == 125 ? "next" : "back", repeatKey: event.isARepeat)
                return nil
            case 123: if !treeFocused {c="back10"}
            case 124: if !treeFocused {c="forward10"}
            case 36,76: if treeFocused {if !event.isARepeat {self.renameTreeSelection()};return nil}
            case 49: c="switchState"
            case 122: c="all"
            case 120: c="keep"
            case 99: c="red"
            case 118: c="unreviewed"

            default: c=Self.plainCommand(k)
            }
        }
        if let c = c {
            self.perform(c, repeatKey: event.isARepeat)
            return nil
        }
        return event
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if fsSnapshotDirectory() != nil {
            NSApp.appearance = NSAppearance(named: .darkAqua)
            themeKeys = ["f": "Familie", "g": "Garten", "n": "Natur", "r": "Reisen"]
        }
        logSight("0069 Viewer: Initialisierung beginnt")
        window.title = fsText("FotoSort – Vorschauprototyp (nur Lesen)", "FotoSort – Preview")
        let root = NSView(); window.contentView = root
        window.contentMinSize = NSSize(width:650,height:300)
        let menu = NSMenu()
        let appItem = NSMenuItem(); menu.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        let aboutItem=appMenu.addItem(withTitle:fsText("Über FotoSort","About FotoSort"),action:#selector(showAbout),keyEquivalent:"");aboutItem.target=self;appMenu.addItem(.separator())
        appMenu.addItem(withTitle:fsText("FotoSort beenden", "Quit FotoSort"), action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        let updates = appMenu.insertItem(withTitle: fsText("Nach Updates suchen …", "Check for Updates …"),
            action: #selector(requestControllerUpdate), keyEquivalent: "", at: 1)
        updates.target = self
        let helpItem=NSMenuItem(title:fsText("Hilfe","Help"),action:nil,keyEquivalent:"")
        let helpMenu=NSMenu(title:fsText("Hilfe","Help")); helpItem.submenu=helpMenu
        let offline=helpMenu.addItem(withTitle:fsText("FotoSort-Hilfe","FotoSort Help"),action:#selector(openOfflineHelp),keyEquivalent:""); offline.target=self
        installTreeEditMenu(in: menu)
        installReviewMenu(in: menu)
        let logTitle = fsText("Protokolle", "Logs")
        let logRoot = NSMenuItem(title: logTitle, action: nil, keyEquivalent: "")
        let logMenu = NSMenu(title: logTitle)
        logRoot.submenu = logMenu
        menu.addItem(logRoot)
        for (label, action) in [
            (fsText("Testdiagnose starten", "Start Test Diagnostics"), #selector(startManualDiagnostics)),
            (fsText("Testdiagnose beenden und exportieren …", "Stop and Export Test Diagnostics …"), #selector(stopManualDiagnostics))
        ] {
            logMenu.addItem(withTitle: label, action: action, keyEquivalent: "").target = self
        }
        let shortcutHelp = helpMenu.addItem(withTitle: fsText("Tastaturübersicht", "Keyboard Shortcuts"),
                                           action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "")
        shortcutHelp.representedObject = "help"
        shortcutHelp.target = self
        let printableReference = helpMenu.addItem(withTitle: fsText("Befehlsübersicht …", "Command Reference…"),
                                                  action: #selector(openCommandReference(_:)), keyEquivalent: "")
        printableReference.target = self
        let referenceName = fsText("FotoSort-Befehlsuebersicht", "FotoSort-Command-Reference")
        if Bundle.main.url(forResource: referenceName, withExtension: "pdf") != nil {
            let pdf = helpMenu.addItem(withTitle: fsText("Befehlsübersicht (PDF) …", "Command Reference (PDF)…"),
                                      action: #selector(openCommandReference(_:)), keyEquivalent: "")
            pdf.target = self
            pdf.representedObject = "pdf"
        }

        appMenu.insertItem(withTitle: fsText("FotoSort ausblenden", "Hide FotoSort"),
                           action: #selector(NSApplication.hide(_:)), keyEquivalent: "h", at: appMenu.items.count - 1)
        let windowTitle = fsText("Fenster", "Window")
        let windowMenu = NSMenu(title: windowTitle)
        let windowItem = NSMenuItem(title: windowTitle, action: nil, keyEquivalent: "")
        windowItem.submenu = windowMenu
        windowMenu.addItem(withTitle: fsText("Schließen", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: fsText("Minimieren", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        tree.captureClickPosition = { [weak self] in self?.viewerPosition }
        tree.recordClickPosition = { [weak self] in self?.recordPositionChange(from: $0) }
        tree.selectMediaRows = { [weak self] in self?.selectVisibleMedia(nil) }
        tree.modifySelection = { [weak self] row, modifiers in self?.modifyTreeSelection(row, extending: modifiers == .shift) ?? false }
        tree.finishPlainClick = { [weak self] row in
            guard let self, let node = self.tree.item(atRow: row) as? TreeNode,
                  let id = self.selectionID(node), self.workingAnchor != id else { return }
            self.selectTreeRows([id], anchor: id, preview: id, scroll: false)
        }
        NSApp.mainMenu = menu
        let themeItem=appMenu.addItem(withTitle:fsText("Sonderordner verwalten …", "Manage theme folders …"),action:#selector(manageThemes),keyEquivalent:"");themeItem.target=self
        appMenu.addItem(withTitle: fsText("Präfix „SD-“ für Sonderordner ergänzen …", "Rename theme folders to SD- …"),
                        action: #selector(migrateThemeFolders), keyEquivalent: "").target = self
        let viewItem=NSMenuItem(title:fsText("Ansicht", "View"),action:nil,keyEquivalent:""); menu.addItem(viewItem); let viewMenu=NSMenu(title:fsText("Ansicht", "View")); viewItem.submenu=viewMenu; menu.addItem(windowItem); menu.addItem(helpItem)
        NSApp.windowsMenu = windowMenu
        for (title,key,action) in [(fsText("Werkzeugleiste", "Toolbar"),"",#selector(toggleTools)),(fsText("Leiste integrieren/separieren", "Dock/undock toolbar"),"",#selector(detachTools))] { let item=viewMenu.addItem(withTitle:title,action:action,keyEquivalent:key); item.target=self }
        panel.title=fsText("FotoSort – Werkzeuge", "FotoSort – Tools"); panel.isReleasedWhenClosed=false; panel.hidesOnDeactivate=true; panel.isFloatingPanel=true
        controls.orientation = .vertical; controls.alignment = .leading; controls.spacing=5; controls.translatesAutoresizingMaskIntoConstraints=false
        let defaults = UserDefaults.standard

        groupOrder=["Navigation","Dateioperationen","Bildbearbeitung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; loadLayout(); autoplay=defaults.object(forKey:"autoplay") as? Bool ?? UserDefaults(suiteName:"local.fotosort.integration.no-migration")?.object(forKey:"autoplay") as? Bool ?? true
        panel.delegate=self; window.delegate=self; window.collectionBehavior.insert(.fullScreenPrimary)
        for (title, key, command) in [(fsText("Zurück", "Back"), "[", "positionBack"),
                                      (fsText("Vorwärts", "Forward"), "]", "positionForward")] {
            let item = viewMenu.addItem(withTitle: title, action: #selector(runViewerMenuCommand(_:)), keyEquivalent: key)
            item.representedObject = command
            item.target = self
        }
        viewMenu.addItem(.separator())
        viewMenu.addItem(reviewFilterMenu())
        let search = viewMenu.addItem(withTitle: fsText("Tagesordner suchen …", "Find Day Folder …"),
                                      action: #selector(searchDay), keyEquivalent: "f")
        search.target = self
        let fullScreen = viewMenu.addItem(withTitle: fsText("Vollbild", "Full Screen"),
                                          action: #selector(runViewerMenuCommand(_:)), keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        fullScreen.representedObject = "full"
        fullScreen.target = self
        let compare = viewMenu.addItem(withTitle: fsText("Zwei Fotos vergleichen …", "Compare two photos …"),
                                       action: #selector(compareSelectedPhotos), keyEquivalent: "")
        compare.target = self
        let formatItem=NSMenuItem(title:fsText("Zielformat filtern","Filter target format"),action:nil,keyEquivalent:"");let formatMenu=NSMenu();formatItem.submenu=formatMenu;viewMenu.addItem(formatItem)
        for (i,title) in [fsText("Alle Formate","All formats"),fsText("Zielformat vorhanden","Target format ready"),fsText("Konvertierung erforderlich","Conversion required"),fsText("Nur Live-Videos (iPhone)","Live Photo videos only (iPhone)")].enumerated(){let item=formatMenu.addItem(withTitle:title,action:#selector(chooseFormatFilter(_:)),keyEquivalent:"");item.target=self;item.tag=i;item.state=i==0 ? .on : .off}
        viewMenu.addItem(.separator())
        let sorting = NSMenuItem(title: fsText("Dateibaum sortieren", "Sort file tree"), action: nil, keyEquivalent: "")
        sorting.submenu = fileTreeSortMenu()
        viewMenu.addItem(sorting)
        let onlyOpen = viewMenu.addItem(withTitle: fsText("Verriegelte Ordner ausblenden", "Hide locked folders"), action: #selector(toggleOnlyOpenFolders), keyEquivalent: "")
        onlyOpen.target = self
        let openFolders = viewMenu.addItem(withTitle: fsText("Alle Ordner entriegeln", "Unlock all folders"), action: #selector(openAllFolders), keyEquivalent: "")
        openFolders.target = self
        let restoreFolders = viewMenu.addItem(withTitle: fsText("Vorherige Sperren wiederherstellen", "Restore previous folder locks"), action: #selector(restoreFolderLocks), keyEquivalent: "")
        restoreFolders.target = self
        viewMenu.addItem(.separator())
        let info=viewMenu.addItem(withTitle:fsText("Metadaten integrieren/separieren", "Dock/undock metadata"),action:#selector(toggleMetadata),keyEquivalent:"");info.target=self
        let auto=viewMenu.addItem(withTitle:fsText("Videos automatisch starten", "Autoplay videos"),action:#selector(toggleAutoplay(_:)),keyEquivalent:""); auto.target=self; auto.state=autoplay ? .on : .off
        customize.target=self; customize.action=#selector(openCustomization(_:)); customize.toolTip=fsText("Werkzeuggruppen einblenden, verschieben und Beschriftungen ändern", "Show, move and label tool groups")
        if let screen=NSScreen.main {
            let f=screen.visibleFrame
            let required = groups.reduce(CGFloat(16)) { total, group in
                let width = max(CGFloat(group.0.count)*8+64, CGFloat(group.1.count)*36+16)
                return total + ceil((width+8)/8)*8
            }
            let pw = min(f.width-24, max(300,required)), ph:CGFloat=100
            panel.setFrame(NSRect(x:f.minX+12,y:f.minY+8,width:pw,height:ph),display:false)
            window.setFrame(NSRect(x:f.minX+12,y:f.minY+ph+16,width:pw,height:max(300,f.height-ph-28)),display:false)
        }
        panel.setFrameAutosaveName("FotoSortTools0052");panel.setFrameUsingName("FotoSortTools0052")
        rebuildGroups()
        let customizeItem=viewMenu.addItem(withTitle:fsText("Werkzeuge anpassen …", "Customize tools …"),action:#selector(openCustomization(_:)),keyEquivalent:""); customizeItem.target=self
        toolScroll.translatesAutoresizingMaskIntoConstraints=false; toolScroll.hasHorizontalScroller=true; toolScroll.hasVerticalScroller=true; toolScroll.autohidesScrollers=true
        toolScroll.documentView=toolDocument
        dock.translatesAutoresizingMaskIntoConstraints=false; root.addSubview(dock); dockHeight=dock.heightAnchor.constraint(equalToConstant:132); dockHeight?.isActive=true
        picture.contextProvider = { [weak self] in self?.pictureContext(includeRegion: true) }
        picture.setContentHuggingPriority(.defaultLow, for:.horizontal)
        picture.setContentHuggingPriority(.defaultLow, for:.vertical)
        status.lineBreakMode = .byTruncatingTail
        picture.translatesAutoresizingMaskIntoConstraints = false
        status.translatesAutoresizingMaskIntoConstraints = false
        status.alignment = .center
        root.addSubview(picture); root.addSubview(status)
        sidebar.translatesAutoresizingMaskIntoConstraints=false;sidebar.hasVerticalScroller=true;sidebar.hasHorizontalScroller=false;tree.rowHeight=max(tree.rowHeight, 22);sidebar.scrollerStyle = .legacy;tree.headerView=nil;let column=NSTableColumn(identifier:NSUserInterfaceItemIdentifier("file"));column.width=250;tree.addTableColumn(column);tree.outlineTableColumn=column;tree.delegate=self;tree.dataSource=self;tree.allowsMultipleSelection=true;tree.registerForDraggedTypes([.fileURL]);tree.setDraggingSourceOperationMask([.copy,.move],forLocal:true);tree.contextProvider={[weak self] event in self?.treeContext(event)};tree.target=self;tree.doubleAction=#selector(treeDoubleClick(_:));tree.selectionHighlightStyle = .regular;sidebar.documentView=tree;treeHost.translatesAutoresizingMaskIntoConstraints=false;treeSlot.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(treeSlot);treeHost.addSubview(sidebar);treeModes.translatesAutoresizingMaskIntoConstraints=false;treeHost.addSubview(treeModes);treeMode=max(0,min(2,defaults.object(forKey:"treeMode") as? Int ?? 1));treeModes.selectedSegment=treeMode;treeModes.target=self;treeModes.action=#selector(setTreeMode(_:));treeModes.setToolTip(fsText("Alle Ordner bleiben offen.", "All folders stay open."), forSegment: 0);treeModes.setToolTip(fsText("Nur der aktuelle Ordner ist offen. Beim Weiterblättern schließt sich der vorige.", "Only the current folder stays open. The previous folder closes as you browse."), forSegment: 1);treeModes.setToolTip(fsText("Ordner bleiben offen, bis du sie schließt.", "Folders stay open until you close them."), forSegment: 2);let width=treeSlot.widthAnchor.constraint(equalToConstant:260);treeHostWidth=width;NSLayoutConstraint.activate([width,treeSlot.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:8),treeSlot.topAnchor.constraint(equalTo:picture.topAnchor),treeSlot.bottomAnchor.constraint(equalTo:picture.bottomAnchor),sidebar.leadingAnchor.constraint(equalTo:treeHost.leadingAnchor),sidebar.trailingAnchor.constraint(equalTo:treeHost.trailingAnchor),sidebar.topAnchor.constraint(equalTo:treeModes.bottomAnchor,constant:4),sidebar.bottomAnchor.constraint(equalTo:treeHost.bottomAnchor),treeModes.topAnchor.constraint(equalTo:treeHost.topAnchor),treeModes.leadingAnchor.constraint(equalTo:treeHost.leadingAnchor),treeModes.trailingAnchor.constraint(equalTo:treeHost.trailingAnchor)]);let sideItem=viewMenu.addItem(withTitle:fsText("Dateibaum: Darstellung wechseln","File tree: change layout"),action:#selector(toggleSidebar),keyEquivalent:"");sideItem.target=self
        metadataSide.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(metadataSide)
        let mw=metadataSide.widthAnchor.constraint(equalToConstant:0);metadataWidth=mw
        let ms=NSSegmentedControl(labels:[fsText("Übersicht", "Overview"),fsText("Alle", "All")],trackingMode:.selectOne,target:self,action:#selector(metadataMode(_:)));metadataSideModes=ms;ms.selectedSegment=metadataAll ? 1 : 0;ms.translatesAutoresizingMaskIntoConstraints=false;metadataSide.addSubview(ms)
        let scroll=NSScrollView();scroll.translatesAutoresizingMaskIntoConstraints=false;scroll.hasVerticalScroller=true;metadataSide.addSubview(scroll)
        let mt=NSTextView(frame:NSRect(x:0,y:0,width:260,height:400));mt.isEditable=false;mt.isVerticallyResizable=true;mt.isHorizontallyResizable=false;mt.autoresizingMask=[.width];mt.textContainer?.widthTracksTextView=true;scroll.documentView=mt;metadataSideText=mt
        helpSide.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(helpSide);(helpInlineText,helpInlineEdit)=helpTabs(helpSide)
        NSLayoutConstraint.activate([mw,metadataSide.trailingAnchor.constraint(equalTo:helpSide.leadingAnchor,constant:-4),metadataSide.topAnchor.constraint(equalTo:picture.topAnchor),metadataSide.bottomAnchor.constraint(equalTo:picture.bottomAnchor),ms.topAnchor.constraint(equalTo:metadataSide.topAnchor),ms.leadingAnchor.constraint(equalTo:metadataSide.leadingAnchor),ms.trailingAnchor.constraint(equalTo:metadataSide.trailingAnchor),scroll.topAnchor.constraint(equalTo:ms.bottomAnchor,constant:4),scroll.leadingAnchor.constraint(equalTo:metadataSide.leadingAnchor),scroll.trailingAnchor.constraint(equalTo:metadataSide.trailingAnchor),scroll.bottomAnchor.constraint(equalTo:metadataSide.bottomAnchor)])
        let hw=helpSide.widthAnchor.constraint(equalToConstant:0);helpWidth=hw
        NSLayoutConstraint.activate([hw,helpSide.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-8),helpSide.topAnchor.constraint(equalTo:picture.topAnchor),helpSide.bottomAnchor.constraint(equalTo:picture.bottomAnchor)])
        metadataSide.isHidden=true
        pathField.translatesAutoresizingMaskIntoConstraints=false
        pathField.isSelectable=true; pathField.lineBreakMode = .byTruncatingMiddle
        pathField.font = .systemFont(ofSize:11); pathField.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
        root.addSubview(pathField)
        pdfBar.orientation = .horizontal;pdfBar.alignment = .centerY;pdfBar.spacing=8
        pdfBar.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(pdfBar)
        for (title,tag,de,en) in [("|◀",-2,"Erste Seite","First page"),("◀",-1,"Vorherige Seite","Previous page"),("▶",1,"Nächste Seite","Next page"),("▶|",2,"Letzte Seite","Last page")] {
            if tag==1 {pdfBar.addArrangedSubview(pdfLabel)}
            let b=NSButton(title:title,target:self,action:#selector(pdfNavigate(_:)));b.tag=tag;b.toolTip=fsText(de,en);b.setAccessibilityLabel(fsText(de,en));pdfBar.addArrangedSubview(b)
        }
        for (title,tag,de,en) in [("↶",10,"Aktuelle Seite links drehen","Rotate current page left"),("↷",11,"Aktuelle Seite rechts drehen","Rotate current page right")] {
            let b=NSButton(title:title,target:self,action:#selector(pdfRotateButton(_:)));b.tag=tag;b.toolTip=fsText(de,en);b.setAccessibilityLabel(fsText(de,en));pdfBar.addArrangedSubview(b)
        }
        for (button, action) in [(gifPlayButton, #selector(toggleGIFPlayback)), (gifExportButton, #selector(exportGIFFrame))] {
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
            pdfBar.addArrangedSubview(button)
        }
        let ph=pdfBar.heightAnchor.constraint(equalToConstant:0);pdfHeight=ph;pdfBar.isHidden=true
        NSLayoutConstraint.activate([ph,pdfBar.centerXAnchor.constraint(equalTo:picture.centerXAnchor),pdfBar.bottomAnchor.constraint(equalTo:status.topAnchor)])
        video.translatesAutoresizingMaskIntoConstraints = false
        video.contextProvider={[weak self] in self?.pictureContext()}
        video.controlsStyle = .inline
        video.isHidden = true
        root.addSubview(video)
        NSLayoutConstraint.activate([
            video.topAnchor.constraint(equalTo:picture.topAnchor),
            video.bottomAnchor.constraint(equalTo:picture.bottomAnchor),
            video.leadingAnchor.constraint(equalTo:picture.leadingAnchor),
            video.trailingAnchor.constraint(equalTo:picture.trailingAnchor)])
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo:root.topAnchor,constant:12),
            picture.leadingAnchor.constraint(equalTo:treeSlot.trailingAnchor,constant:4),
            picture.trailingAnchor.constraint(equalTo:metadataSide.leadingAnchor,constant:-4),
            picture.bottomAnchor.constraint(equalTo:pdfBar.topAnchor,constant:-4),
            dock.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:8), dock.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-8),
            dock.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-8),
            status.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),
            status.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-12),
            status.bottomAnchor.constraint(equalTo:pathField.topAnchor,constant:-4),
            pathField.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),
            pathField.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-12),
            pathField.bottomAnchor.constraint(equalTo:dock.topAnchor,constant:-4)])
        tree.allowFocus = { [weak self] in
            guard let self, self.hasPendingPhotoWork else { return true }
            let allowed = self.resolvePhotoPasteBeforeLeaving({ [weak self] in
                guard let self else { return }
                self.show()
                self.tree.window?.makeFirstResponder(self.tree)
            })
            if allowed { self.show() }
            return allowed
        }
        picture.onPhotoToolClick = { [weak self] point, only in self?.usePhotoTool(at: point, selectOnly: only) ?? false }
        showWorkingArea()
        monitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self=self, NSApp.modalWindow == nil, self.window.attachedSheet == nil, self.window.isKeyWindow || self.panel.isKeyWindow || self.metadataPanel?.isKeyWindow == true || self.treePanel?.isKeyWindow == true || self.helpPanel?.isKeyWindow == true || self.photoComparison?.isKeyWindow == true else { return event }
            if event.type != .keyDown {
                if event.window === self.tree.window,
                   self.tree.bounds.contains(self.tree.convert(event.locationInWindow, from: nil)) {
                    if self.hasPendingPhotoWork {
                        guard self.resolvePhotoPasteBeforeLeaving({ [weak self] in
                            self?.show()
                            event.window?.sendEvent(event)
                        }) else { return nil }
                        self.show()
                    }
                    self.lastWorkingAreaWasTree = true
                } else if event.window === self.picture.window,
                          self.picture.bounds.contains(self.picture.convert(event.locationInWindow, from: nil)) {
                    self.lastWorkingAreaWasTree = false
                    self.window.makeFirstResponder(self.picture)
                }
                else if event.window !== self.window, self.hasPendingPhotoWork {
                    guard self.resolvePhotoPasteBeforeLeaving({ [weak self] in
                        self?.show()
                        event.window?.sendEvent(event)
                    }) else { return nil }
                    self.show()
                }
                DispatchQueue.main.async { [weak self] in self?.refreshButtons() }
                return event
            }
            if self.hasPendingPhotoWork, event.keyCode == 50, event.modifierFlags.contains(.command) {
                guard self.resolvePhotoPasteBeforeLeaving({ [weak self] in
                    self?.show()
                    event.window?.sendEvent(event)
                }) else { return nil }
                self.show()
            }
            return self.handleViewerKey(event, responder: NSApp.keyWindow?.firstResponder)
        }
        logSight("0069 Viewer: Constraints installiert")
        layoutTools()
        if !separate { rebuildGroups(); layoutTools() }; synchronizeWindows(from:window); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true); show();setTreeDisplay(1);setMetadataDisplay(1);setHelpDisplay(max(0,min(2,helpDisplay)))
        window.makeKeyAndOrderFront(nil)
        captureTimeStarted = true
        prepareCaptureTimes()
        if let yearProjectError {
            operationError(fsText("Projektstand konnte nicht geöffnet werden. ", "Could not open the project state. ") + yearProjectError)
        } else if fsSnapshotDirectory() == nil {
            offerThemeMigration(onOpening: true)
        }
        if fsSnapshotDirectory() != nil, CommandLine.arguments.contains("--photo-session-snapshots") {
            DispatchQueue.main.async {
                do { try self.capturePhotoSessionDocumentation() }
                catch { fputs(error.localizedDescription + "\n", stderr); exit(1) }
            }
            return
        }
        if fsSnapshotDirectory() != nil {
            self.autoplay=false
            if let still=self.paths.firstIndex(where: {$0.pathExtension.lowercased()=="jpg"}) {self.index=still;self.show()}
            DispatchQueue.main.asyncAfter(deadline:.now()+2) {
                func wrapToolGroups() {
                    let available = self.toolScroll.contentView.bounds.width
                    var next = NSPoint(x: 8, y: 8)
                    for name in self.groupOrder {
                        guard let box = self.boxes[name] else { continue }
                        if next.x > 8, next.x + box.frame.width + 8 > available {
                            next.x = 8
                            next.y += box.frame.height + 8
                        }
                        box.setFrameOrigin(next)
                        next.x = box.frame.maxX + 8
                    }
                    self.resizeCanvas()
                }
                let treeMode = self.treeMode
                let helpMode = self.helpDisplay
                let separate = self.separate
                let hidden = self.hidden
                let hiddenGroups = self.hiddenGroups
                let originalFrame = self.window.frame
                let captions = self.showCaptions
                self.treeMode = 0
                self.treePresentation = FileTreePresentation()
                self.treeNeedsReload = true
                self.setTreeDisplay(1)
                self.setMetadataDisplay(1)
                self.setHelpDisplay(1)
                self.separate = false
                self.hidden = false
                self.hiddenGroups = Self.standardHiddenGroups
                self.showCaptions = false
                self.rebuildGroups()
                self.layoutTools()
                // The overview must show the entire toolbar in one row even
                // when the display used to capture it is narrower.
                let content = self.window.contentRect(forFrameRect: self.window.frame)
                self.window.setContentSize(NSSize(width: max(content.width, self.toolDocument.frame.width + 16),
                                                   height: content.height))
                self.window.contentView?.layoutSubtreeIfNeeded()
                self.toolScroll.contentView.scroll(to: .zero)
                self.toolScroll.reflectScrolledClipView(self.toolScroll.contentView)
                let frames = self.boxes.values.map(\.frame)
                let clip = self.toolScroll.contentView.bounds
                guard !frames.isEmpty, Set(frames.map(\.minY)).count == 1, frames.allSatisfy(clip.contains) else {
                    fputs("Workspace capture requires a complete one-row toolbar.\n", stderr)
                    exit(1)
                }
                self.treeHostWidth?.constant = 320
                self.syncTree()
                self.tree.scrollRowToVisible(0)
                if self.valid, let year = self.dayURL {
                    self.pathField.stringValue = self.paths[self.index].path.replacingOccurrences(
                        of: year.deletingLastPathComponent().path + "/", with: "")
                }
                guard fsSnapshot(self.window, "workspace") else {
                    fputs("Workspace capture failed.\n", stderr)
                    exit(1)
                }
                self.window.setFrame(originalFrame, display: true)
                self.showCaptions = captions
                self.separate = separate
                self.hidden = hidden
                self.hiddenGroups = hiddenGroups
                self.treeMode = treeMode
                self.setHelpDisplay(helpMode)
                self.rebuildGroups()
                self.layoutTools()
                _ = fsSnapshot(self.window,"viewer")
                self.hiddenGroups = Self.standardHiddenGroups
                self.rebuildGroups()
                wrapToolGroups()
                _ = fsSnapshot(self.panel,"toolbar")
                self.hiddenGroups = hiddenGroups
                self.rebuildGroups()
                self.treeMode=0;self.setTreeDisplay(2);self.syncTree()
                self.tree.scrollRowToVisible(0)
                if let w = self.treePanel { _ = fsSnapshot(w, "tree", fitting: self.treeSnapshotHeight) }
                self.setMetadataDisplay(2)
                if let w = self.metadataPanel {
                    _ = fsSnapshot(w, "metadata", fitting: { self.textSnapshotHeight(self.metadataText, in: w) })
                }
                self.setHelpDisplay(2)
                if let w = self.helpPanel {
                    _ = fsSnapshot(w, "help", fitting: { self.textSnapshotHeight(self.helpSeparateText, in: w) })
                }
                if self.valid {
                    let u=self.paths[self.index]
                    for mode in ["redeye","perspective","horizon","sharpen","color","filter"] {
                        _ = chooseCorrection(u,mode=="perspective",horizon:mode=="horizon",sharpening:mode=="sharpen",coloring:mode=="color",filtering:mode=="filter")
                    }
                    if let image = CGImageSourceCreateWithURL(u as CFURL, nil),
                       let source = PhotoRegionSource(u, image: image, identity: try? EditFileIdentity(u)) {
                        _ = chooseImageUpscale(source, parent: self.window)
                    }
                    self.printQuality(u)
                    _ = self.captureDate(u)

                }
                self.manageThemes()
                if let movie = self.paths.firstIndex(where: {$0.pathExtension.lowercased()=="mp4"}) {
                    self.index=movie; self.autoplay=false; self.show()
                    RunLoop.current.run(until:Date(timeIntervalSinceNow:2))
                    if let frame=ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_FRAME"],let im=NSImage(contentsOfFile:frame) {self.picture.image=im;self.label(fsText("Videovorschau", "Video preview"))}
                    _ = fsSnapshot(self.window,"video-preview")
                    if let w = self.metadataPanel {
                        _ = fsSnapshot(w, "video-metadata", fitting: { self.textSnapshotHeight(self.metadataText, in: w) })
                    }
                    if let w = self.treePanel { _ = fsSnapshot(w, "video-tree", fitting: self.treeSnapshotHeight) }
                    self.stopVideo();exit(0)
                } else {exit(0)}
            }
        }
        logSight("0069 Viewer: sichtbar=\(window.isVisible), Rahmen=\(window.frame), Hilfe=\(helpDisplay)")
    }
    private func treeSnapshotHeight() -> CGFloat? {
        guard tree.numberOfRows > 0 else { return nil }
        let visible = sidebar.contentView.documentVisibleRect
        let last = tree.rect(ofRow: tree.numberOfRows - 1)
        let rowsHeight = min(visible.height, max(0, last.maxY - visible.minY))
        return treeHost.bounds.height - sidebar.frame.height + rowsHeight + 16
    }

    private func textSnapshotHeight(_ text: NSTextView?, in window: NSWindow) -> CGFloat? {
        guard let text, let layout = text.layoutManager, let container = text.textContainer,
              let scroll = text.enclosingScrollView, let content = window.contentView else { return nil }
        layout.ensureLayout(for: container)
        let textHeight = layout.usedRect(for: container).maxY + text.textContainerInset.height * 2
        let chrome = max(0, content.bounds.height - scroll.bounds.height)
        return chrome + textHeight + 16
    }

    @objc func toggleAutoplay(_ sender:NSMenuItem) { autoplay.toggle(); UserDefaults.standard.set(autoplay,forKey:"autoplay"); sender.state=autoplay ? .on : .off }
    // AppKit owns the fullscreen frame; auxiliary panels reserve viewport slots.
    var fullScreenTransition = false
    func integratedDockHeightLimit() -> CGFloat {
        let minimumCanvas: CGFloat = boxes.values.contains { $0.frame.minY > 8 } ? 96 : 180
        return max(80, window.contentRect(forFrameRect: window.frame).height - minimumCanvas)
    }

    func updateViewportReservations() {
        let full=window.styleMask.contains(.fullScreen)
        // A hidden bezel tab view otherwise retains alignment margins.
        helpSide.tabViewType=helpDisplay==1 ? .topTabsBezelBorder:.noTabsNoBorder
        treeHostWidth?.constant=treeDisplay==1 ? 260:(full && treeDisplay==2 ? 300:0)
        metadataWidth?.constant=metadataDisplay==1 || (full && metadataDisplay==2) ? 300:0
        helpWidth?.constant=helpDisplay==1 || (full && helpDisplay==2) ? 300:0
        let available=max(80,window.contentRect(forFrameRect:window.frame).height-180)
        dockHeight?.constant=hidden ? 0:(separate ? (full ? min(available,panel.frame.height+4):0):min(integratedDockHeightLimit(),toolDocument.frame.height))
    }
    func synchronizeFullscreenPanels(_ full:Bool) {
        let entries:[(NSPanel?,NSView,Bool)]=[(treePanel,treeSlot,treeDisplay==2),
            (metadataPanel,metadataSide,metadataDisplay==2),(helpPanel,helpSide,helpDisplay==2),
            (panel,dock,separate && !hidden)]
        for (optional,slot,shown) in entries {
            guard let p=optional else{continue}
            if full && shown {
                p.collectionBehavior.subtract([.fullScreenPrimary,.fullScreenNone])
                p.collectionBehavior.insert(.fullScreenAuxiliary)
                if p.parent !== window {window.addChildWindow(p,ordered:.above)}
                let area=window.convertToScreen(slot.convert(slot.bounds,to:nil))
                if p === panel {
                    let width=min(p.frame.width,area.width),height=min(p.frame.height,area.height)
                    p.setFrame(NSRect(x:area.midX-width/2,y:area.minY,width:width,height:height),display:true)
                } else {p.setFrame(area,display:true)}
            } else if p.parent === window {window.removeChildWindow(p)}
        }
    }
    // Explicit mode changes refit; ordinary manual resizing remains free.
    func fitViewerWindow() {
        guard !synchronizingWindows,!fullScreenTransition,let screen=window.screen ?? NSScreen.main else{return}
        updateViewportReservations()
        if !window.styleMask.contains(.fullScreen) {
            var frame=screen.visibleFrame.insetBy(dx:12,dy:12)
            let minimum:CGFloat=650,gap:CGFloat=4
            let right=CGFloat((metadataDisplay==2 ? 1:0)+(helpDisplay==2 ? 1:0))*304
            if frame.width-right>=minimum {frame.size.width-=right}
            if treeDisplay==2 && frame.width-304>=minimum {frame.origin.x+=304;frame.size.width-=304}
            if separate && !hidden {let reserved=min(panel.frame.height+gap,max(0,frame.height-320));frame.origin.y+=reserved;frame.size.height-=reserved}
            synchronizingWindows=true;window.setFrame(frame,display:true);synchronizingWindows=false
            updateViewportReservations()
        }
        window.contentView?.layoutSubtreeIfNeeded();synchronizeWindows(from:window)
    }
    func windowWillEnterFullScreen(_ notification:Notification) {if notification.object as? NSWindow === window {fullScreenTransition=true}}
    func windowDidEnterFullScreen(_ notification:Notification) {if notification.object as? NSWindow === window {fullScreenTransition=false;fitViewerWindow()}}
    func windowWillExitFullScreen(_ notification:Notification) {if notification.object as? NSWindow === window {fullScreenTransition=true}}
    func windowDidExitFullScreen(_ notification:Notification) {
        guard notification.object as? NSWindow === window else{return}
        fullScreenTransition=false;fitViewerWindow()
        // Refit after AppKit has finished restoring the ordinary frame.
        DispatchQueue.main.async { [weak self] in self?.fitViewerWindow() }
    }
    func windowDidFailToEnterFullScreen(_ sender:NSWindow) {if sender === window {fullScreenTransition=false;fitViewerWindow()}}
    func windowDidFailToExitFullScreen(_ sender:NSWindow) {if sender === window {fullScreenTransition=false;fitViewerWindow()}}
    var synchronizingWindows = false
    func synchronizeWindows(from source: NSWindow) {
        guard !synchronizingWindows,!fullScreenTransition else{return};synchronizingWindows=true;defer{synchronizingWindows=false}
        let full=window.styleMask.contains(.fullScreen)
        if !separate && !hidden && integratedToolsWidth != window.contentRect(forFrameRect: window.frame).width {
            rebuildGroups()
        }
        updateViewportReservations();window.contentView?.layoutSubtreeIfNeeded()
        synchronizeFullscreenPanels(full)
        if full {return}
        let screen=(window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        let w:CGFloat=300, gap:CGFloat=4
        var panels:[NSPanel]=[]
        if metadataDisplay==2,let p=metadataPanel {panels.append(p)}
        if helpDisplay==2,let p=helpPanel {panels.append(p)}
        var f=window.frame
        let reserve=CGFloat(panels.count)*(w+gap)
        if !panels.isEmpty {
            let available=screen.width-reserve
            if available >= window.minSize.width {
                f.size.width=min(f.width,available);f.origin.x=max(screen.minX,min(f.minX,screen.maxX-reserve-f.width))
                if f != window.frame {window.setFrame(f,display:true)}
                for (i,p) in panels.enumerated() {let h=min(f.height,screen.height);p.setFrame(NSRect(x:f.maxX+gap+CGFloat(i)*(w+gap),y:max(screen.minY,min(f.maxY-h,screen.maxY-h)),width:w,height:h),display:true)}
            } else {
                // On narrow displays stack auxiliary windows at the left, away from integrated right-hand panels.
                let h=min(f.height,screen.height/CGFloat(panels.count))
                for (i,p) in panels.enumerated() {p.setFrame(NSRect(x:screen.minX,y:screen.maxY-CGFloat(i+1)*h,width:min(w,screen.width),height:h),display:true)}
            }
        }
        if treeDisplay==2,let p=treePanel {
            p.setFrame(NSRect(x:max(screen.minX,f.minX-304),y:f.minY,width:300,height:f.height),display:true)
        }
        if separate && !hidden {let tw=panel.frame.width,th=panel.frame.height;panel.setFrameOrigin(NSPoint(x:max(screen.minX,min(f.midX-tw/2,screen.maxX-tw)),y:max(screen.minY,f.minY-th-4)))}
    }
    func windowDidMove(_ notification:Notification){if let w=notification.object as? NSWindow,w === window {synchronizeWindows(from:w)}}
    func windowDidResize(_ notification:Notification){if let w=notification.object as? NSWindow,w === window {synchronizeWindows(from:w)}}
    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w=notification.object as? NSWindow, !synchronizingWindows,!fullScreenTransition, w === window || (separate && w === panel) else{return}
        synchronizeWindows(from:w)
        positions.removeAll(); rebuildGroups(); layoutTools()
    }
    func windowShouldClose(_ sender:NSWindow)->Bool { if sender === window, !resolvePhotoPasteBeforeLeaving({ [weak self] in self?.window.performClose(nil) }) { return false }; if sender === window && (conversionInProgress || proxyPending || !finishProjectChanges()) {return false}; if sender === helpPanel {setHelpDisplay(0);return false}; if sender === treePanel {setTreeDisplay(0);return false}; if sender === metadataPanel {setMetadataDisplay(0);return false}; if sender === panel { hidden=true; layoutTools(); save(); return false }; if sender === window { photoComparison?.close() }; return true }
    var proxyFolder:URL?
    var proxyToken=UUID()
    var proxyPending=false
    func stopVideo() {
        proxyToken = UUID()
        proxyPending = false
        if let token = videoEnd {
            NotificationCenter.default.removeObserver(token)
            videoEnd = nil
        }
        // Keep the view's player attached while switching media. Releasing it
        // rebuilds the system's remote playback routing context each time.
        if let player = video.player, player.currentItem != nil {
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
        currentVideoIndex = nil
        playing = false
        if let folder = proxyFolder {
            try? FileManager.default.removeItem(at: folder)
            proxyFolder = nil
        }
    }
    func startVideo() {
        guard valid,isVideo,!proxyPending else{return}
        stopVideo();let u=paths[index];let asset=AVURLAsset(url:u);let turns=imageTurns(u)
        let token=UUID();proxyToken=token;proxyPending=true
        video.isHidden=true;picture.isHidden=false
        label(fsText("Wiedergabe wird vorbereitet …", "Preparing playback …"))
        if ["avi","wmv","mkv","webm"].contains(u.pathExtension.lowercased()) {prepareProxy(u,token);return}
        Task { @MainActor [weak self] in
            let playable = (try? await asset.load(.isPlayable)) ?? false
            guard let self=self,self.proxyToken==token,self.valid,self.paths[self.index]==u else{return}
            let composition = playable && turns != 0 ? await playbackComposition(asset,turns) : nil
            guard self.proxyToken==token,self.valid,self.paths[self.index]==u else{return}
            if playable && (turns==0 || composition != nil) {
                self.proxyPending=false;self.playAsset(asset,composition)
            } else {self.prepareProxy(u,token)}
        }
    }
    func prepareProxy(_ u:URL,_ token:UUID) {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("FotoSort-play-"+UUID().uuidString,isDirectory:true)
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            var result:URL?
            do {try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700]);result=try renderConversion(u,folder,"mp4").first} catch { }
            DispatchQueue.main.async { [weak self] in
                guard let self=self,self.proxyToken==token,self.valid,self.paths[self.index]==u else {try? FileManager.default.removeItem(at:folder);return}
                self.proxyPending=false
                guard let result=result else {try? FileManager.default.removeItem(at:folder);self.label(fsText("Wiedergabe nicht verfügbar – U zum Konvertieren", "Playback unavailable – U to convert"));self.request(self.index);return}
                self.proxyFolder=folder;self.playAsset(AVURLAsset(url:result),nil)
            }
        }
    }
    func playAsset(_ asset: AVURLAsset, _ composition: AVMutableVideoComposition?) {
        let item = AVPlayerItem(asset: asset)
        item.videoComposition = composition
        let player = video.player ?? AVPlayer()
        if video.player == nil { video.player = player }
        player.actionAtItemEnd = .pause
        player.replaceCurrentItem(with: item)
        currentVideoIndex = index
        picture.isHidden = true
        video.isHidden = false
        videoEnd = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
            object: item, queue: .main) { [weak self] _ in self?.playing = false }
        player.play()
        playing = true
        label("Video")
    }
    @objc func toggleTools() { perform("toggle") }
    @objc func detachTools() { perform("detach") }
    @objc func zoomIn() { picture.zoom = min(4,picture.zoom * 1.25) }
    @objc func zoomOut() { picture.zoom = max(1,picture.zoom / 1.25) }
    @objc func resetZoom() { picture.pan = .zero; picture.zoom = 1 }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if conversionInProgress || proxyPending || NSApp.modalWindow != nil || window.attachedSheet != nil {return .terminateCancel}
        guard resolvePhotoPasteBeforeLeaving({ NSApp.terminate(nil) }),
              finishProjectChanges(terminating: true) else { return .terminateCancel }
        save();stopVideo()
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { !conversionInProgress }
    func moveDay(_ delta: Int) {
        guard valid, let i = directoryStep(paths, visible, index, delta, year: dayURL, themes: knownThemes),
              i != index else { return }
        let target = paths[i]
        let go = { [weak self] in self?.showPhotoPasteDestination(target) }
        guard resolvePhotoPasteBeforeLeaving({ go() }) else { return }
        go()
    }
    func showPhotoPasteDestination(_ file: URL) {
        if let position = paths.firstIndex(of: file), visible.contains(position) { index = position }
        show()
    }
    func move(_ delta: Int, keepOnDeparture: Bool = false) {
        let v = visible
        guard !v.isEmpty else { return }
        let start = workingAnchor.flatMap { anchor -> Int? in
            guard case .file(let url) = anchor else { return nil }
            if paths.indices.contains(index), paths[index] == url { return index }
            return paths.firstIndex(of: url)
        } ?? index
        let next = v[max(0, min(v.count - 1, (navigation.position[start] ?? 0) + delta))]
        if next != start {
            let target = paths[next]
            guard resolvePhotoPasteBeforeLeaving({ [weak self] in self?.showPhotoPasteDestination(target) }) else { return }
            if keepOnDeparture, !keepBeforeBrowsing(at: start) { return }
            index = next
            show()
        } else if pinnedSelectionAnchor != nil {
            index = next
            show()
        } else if treeDisplay != 0 { syncTree() }
    }
    func show(revealingRejection: URL? = nil, rememberPosition: Bool = true) {
        stopAnimatedGIF()
        // Commands that select a new image outside the usual browsing paths
        // still give the pending paste a chance to be saved or discarded.
        if let source = photoWorkSource, !valid || paths[index] != source.url {
            let target = valid ? paths[index] : nil
            let targetIndex = index
            if let original = paths.firstIndex(of: source.url) {
                index = original
                preserveTreeSelection = false
                let proceed = { [weak self] in
                    guard let self else { return }
                    if let target { self.showPhotoPasteDestination(target) }
                    else { self.index = -1; self.show() }
                }
                if !resolvePhotoPasteBeforeLeaving(proceed) { syncTree(); return }
                index = targetIndex
            } else {
                reportPhotoAction(fsText("Die Arbeitsdatei ist nicht mehr verfügbar.", "The working file is no longer available."))
                return
            }
        }
        if !valid || paths[index] != gifURL { gifPlayback = nil; gifURL = nil }
        pdfBar.isHidden=true;pdfHeight?.constant=0;pdfCount=0
        if !valid || paths[index].pathExtension.lowercased() != "pdf" {pdfURL=nil;pdfIndex=0}
        syncTree(revealingRejection: revealingRejection, rememberPosition: rememberPosition)
        updateComparisonButtons()
        updateMetadata()
        refreshButtons()
        if !valid || picture.regionSource?.url != paths[index] {
            closePhotoTool()
            photoVisionRequest = nil
            picture.regionSource = nil
        }
        if !valid { picture.image=nil; stopVideo(); video.isHidden=true; picture.isHidden=false; window.title="FotoSort"; window.representedURL=nil; pathField.stringValue=""; pathField.toolTip=nil; status.stringValue=liveVideoFilterNotice ?? fsText("Keine passenden Medien", "No matching media"); return }
        window.title = "FotoSort – " + paths[index].lastPathComponent
        window.representedURL = paths[index]
        pathField.stringValue = paths[index].path
        pathField.toolTip = paths[index].path
        if let session = photoSession, session.source.url == paths[index] {
            do { try showPhotoSession(session) } catch { operationError(error.localizedDescription) }
            return
        }
        if isVideo && currentVideoIndex == index { return }
        playing=false; resetZoom()
        cache = cache.filter { abs($0.key-index)<=2 }
        picture.image = nil
        stopVideo()
        video.isHidden=true; picture.isHidden=false
        if paths[index].pathExtension.lowercased()=="pdf" {if !showPDF(paths[index]) {label(fsText("PDF nicht lesbar", "PDF unreadable"))};return}
        if showAnimatedGIF(at: paths[index]) { return }
        if isVideo && autoplay { if let frame=cache[index] {display(frame.image,"RAM-Cache", regionSource: frame.regionSource)} else {request(index)};startVideo(); return }
        if let source = cache[index]?.regionSource, !source.identity.matches(source.url) { cache[index] = nil }
        if let frame = cache[index] { display(frame.image, "RAM-Cache", regionSource: frame.regionSource) } else { label(fsText("Lädt …", "Loading …")); request(index) }
        let v=visible; if let pos=navigation.position[index] { for d in [1,-1,2,-2] where v.indices.contains(pos+d) { request(v[pos+d]) } }
    }
    func label(_ text:String) { status.stringValue = liveVideoFilterNotice ?? viewerStatusNotice ?? "\(reviewStatus(paths[index]).symbol) \(reviewStatus(paths[index]).title) · \(mediaDay(paths[index]).lastPathComponent) · \(fsText("Gesamt","Total")) \((navigation.position[index] ?? 0)+1)/\(visible.count) · \(paths[index].pathExtension.uppercased()) · \(text) · \(fsText("Leertaste","Space")): \(fsText("Aussortieren / zurücklegen","Reject / restore"))" }
    func display(_ im:CGImage,_ text:String, regionSource: PhotoRegionSource? = nil, gifFrame: Bool = false) {
        guard valid, video.isHidden, photoSession == nil, gifPlayback == nil || gifFrame else { return }
        picture.regionSource = regionSource
        picture.drawPhotoTransparency = (regionSource != nil || gifFrame) && [.first, .last, .premultipliedFirst, .premultipliedLast].contains(im.alphaInfo)
        picture.image = NSImage(cgImage:im,size:NSSize(width:im.width,height:im.height)); label(text)
    }
    func request(_ i:Int) {
        guard paths.indices.contains(i), cache[i]==nil, !pending.contains(i) else { return }
        pending.insert(i); let url=paths[i]; let size=quality; let gen=generation
        queue.async { [weak self] in
            let start=DispatchTime.now().uptimeNanoseconds
            let frame: PreviewFrame? = autoreleasepool {
                if ["mov","mp4","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"].contains(url.pathExtension.lowercased()) {
                    let g=AVAssetImageGenerator(asset:AVURLAsset(url:url)); g.appliesPreferredTrackTransform=true
                    g.maximumSize=CGSize(width:size,height:size)
                    let done=DispatchSemaphore(value:0)
                    var result:CGImage?
                    Task { result = try? await g.image(at:.zero).image; done.signal() }
                    done.wait(); return (result ?? ffmpegFrame(url,maxSize:size)).flatMap{turnedImage($0,imageTurns(url))}.map { PreviewFrame(image: $0) }
                }
                if url.pathExtension.lowercased()=="pdf" {
                    guard let doc=PDFDocument(url:url), !doc.isLocked, let page=doc.page(at:0) else{return nil}
                    let thumb=page.thumbnail(of:NSSize(width:size,height:size),for:.mediaBox);var rect=CGRect(origin:.zero,size:thumb.size);return thumb.cgImage(forProposedRect:&rect,context:nil,hints:nil).flatMap{turnedImage($0,imageTurns(url))}.map { PreviewFrame(image: $0) }
                }
                let identity = try? EditFileIdentity(url)
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = photoThumbnail(source, url: url, maxSize: size) else { return nil }
                return PreviewFrame(image: image, regionSource: PhotoRegionSource(url, image: source, identity: identity))
            }
            let ms=Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
            DispatchQueue.main.async { [weak self] in
                guard let self=self, self.generation==gen else { return }; self.pending.remove(i)
                guard self.valid, let pos=self.navigation.position[i], let current=self.navigation.position[self.index], abs(pos-current)<=2 else { return }
                if let frame {
                    self.cache[i] = frame
                    if i == self.index && self.paths[i].pathExtension.lowercased() != "pdf" {
                        self.display(frame.image, String(format: fsText("Dekodierung %.1f ms", "Decoding %.1f ms"), ms),
                                     regionSource: frame.regionSource)
                    }
                }
                else if i==self.index { self.label(self.isVideo ? fsText("Videovorschau nicht verfügbar – T für Wiedergabe", "Video preview unavailable – T to play") : fsText("Vorschau nicht verfügbar", "Preview unavailable")) }
            }
        }
    }
}


// Keep native alert buttons and modality; give long information a readable text column.
@discardableResult func fsReadableAlert(_ alert:NSAlert) -> NSApplication.ModalResponse {
    if alert.accessoryView == nil && !alert.informativeText.isEmpty {
        let width:CGFloat = min(540, max(280, (NSScreen.main?.visibleFrame.width ?? 800)-140))
        let label=NSTextField(wrappingLabelWithString:alert.informativeText)
        label.font=NSFont.systemFont(ofSize:13)
        label.isSelectable=true
        label.preferredMaxLayoutWidth=width
        let height=label.cell?.cellSize(forBounds:NSRect(x:0,y:0,width:width,height:10000)).height ?? 100
        label.frame=NSRect(x:0,y:0,width:width,height:ceil(height)+8)
        alert.informativeText=""
        alert.accessoryView=label
    }
    if fsSnapshotDirectory() != nil {
        let stable=[fsText("Aufnahmedatum der neuen Kopie","Capture date of new copy"):"date",fsText("Sonderordner verwalten","Manage theme folders"):"themes",fsText("Fotobuch-Druckqualität","Photo book print quality"):"quality"]
        let name=stable[alert.messageText] ?? alert.messageText.replacingOccurrences(of:"[^a-zA-Z0-9]+",with:"-",options:.regularExpression)
        alert.layout()
        let w=alert.window;w.center()
        let timer=Timer(timeInterval:0.4,repeats:false) { _ in
            _ = fsSnapshot(w,stable[alert.messageText] ?? ("dialog-"+name))
            NSApp.stopModal(withCode:.alertSecondButtonReturn)
        }
        RunLoop.main.add(timer,forMode:.modalPanel)
        _ = runDecisionAlert(alert);timer.invalidate();w.orderOut(nil);return .alertSecondButtonReturn
    }
    return runDecisionAlert(alert)
}


// Documentation-only capture; never reads the desktop or other applications.
func fsSnapshotDirectory() -> URL? {
    guard CommandLine.arguments.contains("--documentation-snapshots"), let p=ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_DIR"], !p.isEmpty else{return nil}
    return URL(fileURLWithPath:p,isDirectory:true)
}
@discardableResult func fsSnapshot(_ window: NSWindow, _ name: String, fitting height: (() -> CGFloat?)? = nil) -> Bool {
    guard let dir=fsSnapshotDirectory(),let view=window.contentView else{return false}
    window.makeKeyAndOrderFront(nil)
    view.layoutSubtreeIfNeeded();window.displayIfNeeded()
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.15))
    view.layoutSubtreeIfNeeded();view.displayIfNeeded()
    var rect = view.bounds
    if let height = height?(), height.isFinite, height > 0, height < rect.height {
        let fitted = ceil(height)
        if !view.isFlipped { rect.origin.y = rect.maxY - fitted }
        rect.size.height = fitted
    }
    guard rect.width>0,rect.height>0,let bitmap=view.bitmapImageRepForCachingDisplay(in:rect) else{return false}
    view.cacheDisplay(in:rect,to:bitmap)
    guard let image=bitmap.cgImage, let context=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return false}
    let background=window.backgroundColor.usingColorSpace(.deviceRGB) ?? NSColor.windowBackgroundColor.usingColorSpace(.deviceRGB) ?? NSColor.darkGray
    context.setFillColor(background.cgColor)
    let area=CGRect(x:0,y:0,width:CGFloat(image.width),height:CGFloat(image.height))
    context.fill(area);context.draw(image,in:area)
    guard let opaque=context.makeImage(),let data=NSBitmapImageRep(cgImage:opaque).representation(using:.png,properties:[:]) else{return false}
    do {try data.write(to:dir.appendingPathComponent(name+".png"),options:.atomic);return true} catch {NSLog("Snapshot failed: %@",name);return false}
}
