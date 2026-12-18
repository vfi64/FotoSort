import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

final class PreviewView: NSView {
    override var acceptsFirstResponder: Bool { true }
    var image: NSImage? { didSet { needsDisplay = true } }
    var zoom: CGFloat = 1 { didSet { clampPan(); needsDisplay = true } }
    var pan = NSPoint.zero
    var onViewportChange: (() -> Void)?
    private var panLimit: NSPoint {
        guard let im = image, im.size.width > 0, im.size.height > 0 else { return .zero }
        let scale = min(bounds.width/im.size.width,bounds.height/im.size.height)*zoom
        return NSPoint(x: max(0,(im.size.width*scale-bounds.width)/2), y: max(0,(im.size.height*scale-bounds.height)/2))
    }
    func clampPan() {
        let limit = panLimit
        pan.x = min(limit.x,max(-limit.x,pan.x)); pan.y = min(limit.y,max(-limit.y,pan.y))
    }
    var normalizedPan: NSPoint {
        let limit = panLimit
        return NSPoint(x: limit.x > 0 ? pan.x / limit.x : 0, y: limit.y > 0 ? pan.y / limit.y : 0)
    }
    func applyViewport(zoom: CGFloat, offset: NSPoint) {
        self.zoom = zoom
        let limit = panLimit
        pan = NSPoint(x: offset.x * limit.x, y: offset.y * limit.y)
        clampPan()
        needsDisplay = true
    }
    func shift(_ x:CGFloat,_ y:CGFloat) { pan.x += x; pan.y += y; clampPan(); needsDisplay = true }
    func actualSize() { guard let im=image else{return}; zoom=max(1,1/min(bounds.width/im.size.width,bounds.height/im.size.height)) }
    var contextProvider: (() -> NSMenu?)?
    private var dragged = false
    override func menu(for event:NSEvent)->NSMenu? { contextProvider?() }
    override func mouseDown(with event:NSEvent) { dragged=false; if event.clickCount==2 { if zoom>1 { zoom=1; pan = .zero } else { actualSize() }; if onViewportChange != nil && zoom > 4 { zoom = 4 }; onViewportChange?() } }
    override func mouseUp(with event:NSEvent) { if !dragged && event.clickCount==1, let menu=contextProvider?() { NSMenu.popUpContextMenu(menu,with:event,for:self) } }
    override func mouseDragged(with event:NSEvent) { dragged=true; shift(event.deltaX,-event.deltaY); onViewportChange?() }
    override func scrollWheel(with event:NSEvent) { if event.modifierFlags.contains(.command) { zoom=min(4,max(1,zoom*(1+event.scrollingDeltaY*0.02))) } else { shift(event.scrollingDeltaX,-event.scrollingDeltaY) }; onViewportChange?() }
    override func magnify(with event:NSEvent) { zoom = min(4,max(1,zoom*(1+event.magnification))); onViewportChange?() }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill(); NSBezierPath(rect: bounds).fill()
        guard let image = image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = min(bounds.width/image.size.width, bounds.height/image.size.height) * zoom
        let w = image.size.width * scale, h = image.size.height * scale
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        image.draw(in: NSRect(x: (bounds.width-w)/2+pan.x, y: (bounds.height-h)/2+pan.y, width:w,height:h), from:.zero, operation:.sourceOver, fraction:1)
        NSGraphicsContext.restoreGraphicsState()
    }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); clampPan(); needsDisplay = true }
}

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
    let folder: URL?
    let group: String?
    let kind: FolderRowKind?
    var displayTitle: String
    var sortDate: String?
    var children = [TreeNode]()
    weak var parent: TreeNode?
    init(_ title: String, _ index: Int? = nil, folder: URL? = nil, group: String? = nil, kind: FolderRowKind? = nil) {
        self.title = title; self.index = index; self.folder = folder; self.group = group; self.kind = kind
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
    final class BlueRow:NSTableRowView {override func drawSelection(in dirtyRect:NSRect){if isSelected {NSColor(srgbRed:0.23,green:0.40,blue:0.66,alpha:1).setFill();NSBezierPath(rect:bounds).fill()}}}
final class ContextOutline: NSOutlineView {
    var contextProvider: ((NSEvent)->NSMenu?)?
    override func menu(for event:NSEvent)->NSMenu? {contextProvider?(event)}
    var selectMediaRows: (() -> Void)?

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
    let tree=ContextOutline();let sidebar=NSScrollView();var treeRoots=[TreeNode]();var nodes=[Int:TreeNode]();var treeNeedsReload = true { didSet { if treeNeedsReload { navigationCache = nil } } };var syncing=false;var sidebarWidth:NSLayoutConstraint?; var treePanel:NSPanel?; let treeHost=NSView(); var treeDisplay=1; var treeHostWidth:NSLayoutConstraint?; var treeHostConstraints=[NSLayoutConstraint](); let treeModes=NSSegmentedControl(labels:[fsText("Alle", "All"),fsText("Aktuell", "Current"),fsText("Manuell", "Manual")],trackingMode:.selectOne,target:nil,action:nil); var treeMode=1; var expandedDays=Set<String>()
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
        guard let target=manifestURL("target"),let source=manifestURL("source") else{return false}
        return safeWorkYear(year, target, source)
    }
    func dayNamePrompt(_ title:String,_ initial:String)->String? {
        let a=NSAlert();a.messageText=title;a.informativeText=viewingPeriod == nil ? fsText("Aufnahmetag im Format MM-TT","Capture day in MM-DD format") : fsText("Aufnahmetag im Format MM-TT, innerhalb des Projektzeitraums.","Capture day in MM-DD format, inside the project date range.");a.addButton(withTitle:fsText("Bestätigen","Confirm"));a.addButton(withTitle:fsText("Abbrechen","Cancel"))
        let field=NSTextField(string:initial);field.frame=NSRect(x:0,y:0,width:220,height:24);a.accessoryView=field
        guard fsReadableAlert(a) == .alertFirstButtonReturn else{return nil}
        guard validDayName(field.stringValue) else{operationError(fsText("Ungültiger Aufnahmetag","Invalid capture day"));return nil};return field.stringValue
    }
    @objc func dayFolderAction(_ item:NSMenuItem) {
        guard !conversionInProgress,let year=dayURL,safeYear(year),let folder=item.representedObject as? URL else{return}
        let alert = NSAlert()
        alert.messageText = fsText("Leeren Tagesordner entfernen?", "Remove empty day folder?")
        alert.informativeText = folder.lastPathComponent
        alert.addButton(withTitle: fsText("Entfernen", "Remove"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let fd = mediaLock()
        guard fd >= 0 else { operationError(FolderMoveError.changed.localizedDescription); return }
        defer { close(fd) }
        guard safeYear(year), validDayName(folder.lastPathComponent), treeSafeFolder(folder),
              !folderContainsLocks(folder), rmdir(folder.path) == 0 else {
            operationError(fsText("Nur leere, offene Tagesordner können entfernt werden.",
                                  "Only empty, unlocked day folders can be removed."))
            return
        }
        treeNeedsReload = true
        syncTree()
    }

    func treeFolder(_ node: TreeNode) -> URL? {
        if let i=node.index,paths.indices.contains(i) { return paths[i].deletingLastPathComponent() }
        return node.folder
    }
    func treeSafeFolder(_ folder: URL) -> Bool {
        guard let year=dayURL, let target=manifestURL("target"), let source=manifestURL("source"),
              let area=workingArea(folder, in:year), safeSightRoot(area,target,source), isWorkingDirectory(folder) else { return false }
        return !folder.deletingLastPathComponent().pathComponents.dropFirst(year.pathComponents.count).contains("aussortiert")
    }
    func addMediaActions(_ menu:NSMenu,_ u:URL) {
            let ext=u.pathExtension.lowercased()
            let image=imageRotationExtensions.contains(ext), movie=videoRotationExtensions.contains(ext)
            let actions = image ? ["rotate","horizontal","vertical","redeye","perspective","horizon","sharpen","color","filter","retouch","smudge","date","qualityCheck"] : movie ? ["videoEdit","rotate","frame","play"] : ext == "pdf" ? ["rotate"] : []
            for key in actions + (conversionKind(u) != nil ? ["convert"] : []) {
                if let command=commands.first(where:{$0.0==key}) {
                    let item=NSMenuItem(title:command.2,action:#selector(treeEdit(_:)),keyEquivalent:"")
                    item.target=self;item.representedObject=["url":u,"action":key] as [String:Any];menu.addItem(item)
                }
            }
    }
    func pictureContext()->NSMenu? {
        guard !conversionInProgress,valid,paths.indices.contains(index),checkedMedia(paths[index]) else{return nil}
        let menu=NSMenu();menu.autoenablesItems=false;addMediaActions(menu,paths[index]);return menu.items.isEmpty ? nil:menu
    }
    func treeContext(_ event:NSEvent)->NSMenu? {
        let row=tree.row(at:tree.convert(event.locationInWindow,from:nil));guard !conversionInProgress,row>=0,let node=tree.item(atRow:row) as? TreeNode,node.kind != .separator else{return nil}
        let menu=NSMenu();menu.autoenablesItems=false
        if node.kind == .year, let year = dayURL {
            let create = menu.addItem(withTitle: fsText("Neues Zeitraumverzeichnis …", "New Date-Range Folder …"),
                                      action: #selector(createYearFolder(_:)), keyEquivalent: "")
            create.target = self
            create.representedObject = year
            create.isEnabled = safeYear(year)
        }
        if node.kind == .year || node.kind == .period,
           let folder = node.kind == .year ? dayURL : node.folder {
            let item = menu.addItem(withTitle: fsText("Neues Tagesverzeichnis …", "New Day Folder …"),
                                    action: #selector(createDayFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = folder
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
            guard files.count == chosenDays.count else { return menu.items.isEmpty ? nil : menu }
            if photoComparisonSelection != nil {
                let compare = menu.addItem(withTitle: fsText("Zwei Fotos vergleichen …", "Compare two photos …"),
                                           action: #selector(compareSelectedPhotos), keyEquivalent: "")
                compare.target = self
            }
            if canMergeHDRSelection {
                let hdr = menu.addItem(withTitle: fsText("Zu HDR zusammenführen …", "Merge to HDR …"), action: #selector(mergeSelectedHDR(_:)), keyEquivalent: "")
                hdr.target = self
                menu.addItem(.separator())
            }
            for (title,key) in [(fsText("Auswahl ausschneiden","Cut selection"),"x"),(fsText("Auswahl kopieren","Copy selection"),"c"),(fsText("Auswahl duplizieren","Duplicate selection"),"d"),(fsText("Auswahl in Papierkorb","Trash selection"),"delete")] {let m=NSMenuItem(title:title,action:#selector(batchMenu(_:)),keyEquivalent:"");m.target=self;m.representedObject=key;menu.addItem(m)};return menu
        }
        func add(_ title:String,_ action:Selector,_ url:URL) {let item=NSMenuItem(title:title,action:action,keyEquivalent:"");item.target=self;item.representedObject=url;menu.addItem(item)}
        if let i=node.index,paths.indices.contains(i),checkedMedia(paths[i]) {
            let u=paths[i]
            addMediaActions(menu,u)
            if !menu.items.isEmpty {menu.addItem(.separator())}
            add(fsText("Ausschneiden", "Cut"), #selector(treeCut(_:)), u)
            add(fsText("Kopieren","Copy"),#selector(treeCopy(_:)),u)
            add(fsText("Duplizieren","Duplicate"),#selector(treeDuplicate(_:)),u)
            add(fsText("Umbenennen …","Rename …"),#selector(treeRename(_:)),u)
            add(fsText("Verschieben …","Move …"),#selector(treeMove(_:)),u)
            add(fsText("In Papierkorb verschieben","Move to Trash"),#selector(treeTrash(_:)),u)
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
                add(fsText("Umbenennen …", "Rename …"), #selector(renameTreeFolder(_:)), folder)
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
    @objc func batchMenu(_ item:NSMenuItem) {
        guard let key=item.representedObject as? String else{return};let urls=selectedWorkingFiles();guard urls.count==tree.selectedRowIndexes.count else{return}
        switch key {
        case "x", "c": writeWorkingFileClipboard(urls, cut: key == "x")
        case "d": batchTransfer(urls, nil, false, true)
        case "delete": batchTrash(urls)
        default: break
        }
    }
    func selectedWorkingFiles()->[URL] {
        tree.selectedRowIndexes.compactMap { row in
            guard let n=tree.item(atRow:row) as? TreeNode,let i=n.index,paths.indices.contains(i),checkedMedia(paths[i]) else{return nil};return paths[i]
        }
    }
    @discardableResult
    func batchTransfer(_ urls:[URL],_ folder:URL?,_ move:Bool,_ duplicate:Bool) -> Bool {
        guard !urls.isEmpty,urls.allSatisfy({checkedMedia($0) && paths.contains($0)}),folder.map(canPlaceMedia) ?? duplicate else {
            operationError(fsText("Unsichere Auswahl","Unsafe selection"));return false
        }
        if !duplicate, let folder, isYearTarget(folder) { return placeFilesInYear(urls, move: move) }
        if !duplicate,let folder=folder {
            let destinations=urls.map{folder.appendingPathComponent($0.lastPathComponent).path}
            guard Set(destinations).count == destinations.count,destinations.allSatisfy({!FileManager.default.fileExists(atPath:$0)}) else {operationError(fsText("Zielkonflikt. Nichts übertragen.","Destination conflict. Nothing transferred."));return false}
        }
        let historyStart = undo.count
        var succeeded = true
        for u in urls where !treeTransfer(u, folder ?? u.deletingLastPathComponent(), move, duplicate) {
            succeeded = false
        }
        if move, undo.count > historyStart + 1 {
            let entries = Array(undo[historyStart...])
            undo.removeSubrange(historyStart...)
            undo.append(.batch(entries))
        }
        return succeeded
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
    func trashReviewSelection() {
        guard let target = operationTarget() else { return }
        switch target {
        case .tree(let files): batchTrash(files)
        case .picture: trashMedia()
        }
    }

    func finderShortcut(_ key:String, move:Bool=false) {
        guard !conversionInProgress else{return}
        let node=tree.selectedRow >= 0 ? tree.item(atRow:tree.selectedRow) as? TreeNode : nil
        let focused=NSApp.keyWindow?.firstResponder === tree
        let current:URL? = valid && paths.indices.contains(index) ? paths[index] : nil
        let folder = focused && node != nil ? node.flatMap(treeTargetFolder) : current?.deletingLastPathComponent()
        let item=NSMenuItem()
        if key == "v" {
            guard let folder=folder, canPlaceMedia(in: folder) else{return}
            pasteWorkingFiles(into: folder, move: move)
            return
        }
        if focused,tree.selectedRowIndexes.count > 1 {
            let urls=selectedWorkingFiles();guard urls.count == tree.selectedRowIndexes.count else{return}
            switch key {
            case "c": writeWorkingFileClipboard(urls, cut: false)
            case "d": batchTransfer(urls,nil,false,true)
            case "r": NSWorkspace.shared.activateFileViewerSelecting(urls)
            case "delete": batchTrash(urls)
            default: break
            };return
        }
        if focused, let node, node.index == nil {
            if let selectedFolder = treeTargetFolder(node) {
                if key == "delete" && node.kind == .theme { openThemeFolders(focusing: selectedFolder.lastPathComponent) }
                if key == "r" { NSWorkspace.shared.activateFileViewerSelecting([selectedFolder]) }
            }
            return
        }
        guard let u=current,checkedMedia(u) else{return}
        item.representedObject=u
        switch key {
        case "c": treeCopy(item)
        case "d": treeDuplicate(item)
        case "r": NSWorkspace.shared.activateFileViewerSelecting([u])
        case "delete": trashMedia()
        default: break
        }
    }
    @objc func treeReveal(_ item:NSMenuItem){if let u=item.representedObject as? URL,treeSafeFolder(u) || (dayURL?.path == u.path && safeYear(u)){NSWorkspace.shared.activateFileViewerSelecting([u])}}
    @objc func treeCut(_ item: NSMenuItem) {
        guard let file = item.representedObject as? URL, checkedMedia(file) else { return }
        writeWorkingFileClipboard([file], cut: true)
    }
    @objc func treeCopy(_ item:NSMenuItem) {
        guard let file = item.representedObject as? URL, checkedMedia(file) else { return }
        writeWorkingFileClipboard([file], cut: false)
    }
    func treeSelect(_ item:NSMenuItem)->Bool {guard !conversionInProgress,let u=item.representedObject as? URL,checkedMedia(u),let i=paths.firstIndex(of:u) else{return false};selectIndex(i);show();return true}
    @objc func treeEdit(_ item:NSMenuItem){
        guard !conversionInProgress,let data=item.representedObject as? [String:Any],let u=data["url"] as? URL,let action=data["action"] as? String,checkedMedia(u),let i=paths.firstIndex(of:u) else{return}
        selectIndex(i);show();perform(action)
    }
    @objc func treeRename(_ item:NSMenuItem){if treeSelect(item){renameSelected()}}
    @objc func treeTrash(_ item:NSMenuItem){if treeSelect(item){trashMedia()}}
    @objc func treeDuplicate(_ item:NSMenuItem){if let u=item.representedObject as? URL {treeTransfer(u,u.deletingLastPathComponent(),false,true)}}
    @objc func treePaste(_ item:NSMenuItem) {
        guard let folder = item.representedObject as? URL else { return }
        pasteWorkingFiles(into: folder)
    }
    @objc func treeMove(_ item:NSMenuItem){guard let u=item.representedObject as? URL,checkedMedia(u) else{return};let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.allowsMultipleSelection=false;p.directoryURL=u.deletingLastPathComponent();guard p.runModal() == .OK,let folder=p.url else{return};treeTransfer(u,folder,true,false)}
    @discardableResult
    func treeTransfer(_ from:URL,_ folder:URL,_ move:Bool,_ duplicate:Bool) -> Bool {
        if !duplicate, isYearTarget(folder) { return placeFilesInYear([from], move: move) }
        guard !conversionInProgress, checkedMedia(from), !folderLocks.skips(from),
              let i = paths.firstIndex(of: from), canPlaceMedia(in: folder) else {
            operationError(fsText("Nur Arbeitsdateien und offene Ziele im aktuellen Fotojahr sind erlaubt.",
                                  "Only working files and unlocked destinations in the current photo year are allowed."))
            return false
        }
        if move, let year = dayURL, !isThemeMedia(from, in: year),
           isThemeMedia(folder.appendingPathComponent(from.lastPathComponent), in: year) {
            if let dest = themeMove(i, folder.appendingPathComponent(from.lastPathComponent), false) {
                undo.append(.theme(historyFile(i), from, dest))
                redo.removeAll()
                showTransferredFile(i)
                return true
            }
            return false
        }
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt","Destination locked"));return false};defer{close(fd)}
        guard checkedMedia(from),canPlaceMedia(in: folder) else{return false}
        let fm=FileManager.default;var dest=folder.appendingPathComponent(from.lastPathComponent)
        if duplicate {let stem=from.deletingPathExtension().lastPathComponent;var n=1;repeat {let name=stem+" Kopie"+(n==1 ? "":" \(n)");dest=folder.appendingPathComponent(name).appendingPathExtension(from.pathExtension);n+=1} while fm.fileExists(atPath:dest.path)}
        guard dest != from,!fm.fileExists(atPath:dest.path) else{operationError(fsText("Ziel existiert bereits. Nichts überschrieben.","Destination exists. Nothing overwritten."));return false}
        do {
            if move {
                stopVideo()
                guard renamex_np(from.path, dest.path, UInt32(RENAME_EXCL)) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                paths[i] = dest
                undo.append(.move(historyFile(i), from, dest))
                redo.removeAll()
                syncReviewBackups(adding: [dest], removing: [from])
                removeEmptiedDay(for: from)
            }
            else {let staging=folder.appendingPathComponent(".fotosort-copy-"+UUID().uuidString);defer{try? fm.removeItem(at:staging)};try fm.copyItem(at:from,to:staging)
                if let year = dayURL, isThemeMedia(dest, in: year), !isThemeMedia(from, in: year),
                   let day = captureDayFolder(from, in: year, themes: knownThemes),
                   let key = dateKey(day.lastPathComponent, year: year.lastPathComponent) {
                    try storeOrigin(staging, year.lastPathComponent + "/" + key)
                }
                guard renamex_np(staging.path,dest.path,UInt32(RENAME_EXCL))==0 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))};paths.append(dest)}
            logSight((move ? "TREE MOVE " : "TREE COPY ") + from.path + " -> " + dest.path)
            generation += 1
            cache.removeAll()
            pending.removeAll()
            showTransferredFile(move ? i : paths.count - 1)
            return true
        }catch{operationError(fsText("Dateivorgang fehlgeschlagen: ","File operation failed: ")+error.localizedDescription);return false}
    }
    private func showTransferredFile(_ transferred: Int) {
        preserveTreeSelection = false
        treeNeedsReload = true
        if navigation.position[transferred] != nil {
            selectIndex(transferred)
        } else if !valid {
            index = visible.first ?? -1
        }
        show()
    }
    func outlineView(_ outlineView:NSOutlineView,numberOfChildrenOfItem item:Any?)->Int {(item as? TreeNode)?.children.count ?? treeRoots.count}
    func outlineView(_ outlineView:NSOutlineView,child index:Int,ofItem item:Any?)->Any {((item as? TreeNode)?.children ?? treeRoots)[index]}
    func outlineView(_ outlineView:NSOutlineView,isItemExpandable item:Any)->Bool { !( (item as? TreeNode)?.children.isEmpty ?? true ) }
    func outlineView(_ outlineView:NSOutlineView,shouldSelectItem item:Any)->Bool {
        guard let node = item as? TreeNode else { return false }
        return node.kind != .separator
    }
    func outlineView(_ outlineView:NSOutlineView,rowViewForItem item:Any)->NSTableRowView? {BlueRow()}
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
        if reviewCursorFolder != nil { index = -1 }
        if NSApp.keyWindow?.firstResponder === tree { lastWorkingAreaWasTree = true }
        let chosen = treeSelectedNodes()
        preserveTreeSelection = chosen.count > 1 || chosen.contains { $0.index == nil }
        refreshButtons()
        guard chosen.count == 1, let node = chosen.first else { return }
        let selection = node.index ?? node.folder.flatMap { folder in
            visible.first { paths[$0].path.hasPrefix(folder.path + "/") }
        }
        if let i = selection, navigation.position[i] != nil, i != index || !valid { selectIndex(i); show() }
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
            requestFolderRename(folder)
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
    func syncTree(revealingRejection: URL? = nil) {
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
        }
        if treeNeedsReload {
            let active = treeFiles
            var openedGroups = Set<String>()
            func remember(_ node: TreeNode) {
                if tree.isItemExpanded(node) {
                    if let folder = node.folder { opened.insert(folder.path) }
                    if let group = node.group { openedGroups.insert(group) }
                }
                for child in node.children where child.index == nil { remember(child) }
            }
            let previousFolders = preserveTreeSelection ? treeSelectedNodes().compactMap(treeTargetFolder) : []
            if let oldYear = treeRoots.first {
                remember(oldYear)
                tree.deselectAll(nil); tree.collapseItem(oldYear, collapseChildren: true)
            }
            let year = navigation.root
            nodes = navigation.nodes
            treeRoots = [year]
            treeNeedsReload = false
            let rootPath = dayURL.map(comparisonPath)
            func restore(_ branch: TreeNode) {
                if branch.folder.map({ opened.contains($0.path) }) == true || branch.group.map(openedGroups.contains) == true { tree.expandItem(branch) }
                for child in branch.children where child.index == nil { restore(child) }
            }
            tree.reloadData(); tree.expandItem(year)
            if treeMode == 2 { restore(year) }
            if !previousFolders.isEmpty {
                var wanted = IndexSet()
                for folder in previousFolders {
                    let isYear = comparisonPath(folder) == rootPath
                    if !isYear { revealFolder(folder) }
                    if let item = isYear ? year : treeNode(for: folder, below: year) {
                        let row = tree.row(forItem: item)
                        if row >= 0 { wanted.insert(row) }
                    }
                }
                tree.selectRowIndexes(wanted, byExtendingSelection: false)
                preserveTreeSelection = !wanted.isEmpty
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
        if preserveTreeSelection && !tree.selectedRowIndexes.isEmpty { return }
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
        if row >= 0 && !(tree.selectedRowIndexes.count > 1 && tree.selectedRowIndexes.contains(row)) {
            tree.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            itemToReveal = n
        }
        scheduleLastMedia(paths[index])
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
        pdfBar.isHidden=false;pdfHeight?.constant=30
        pdfLabel.stringValue=fsText("Seite", "Page")+" \(pdfIndex+1) / \(pdfCount)"
        for case let b as NSButton in pdfBar.arrangedSubviews {b.isEnabled=abs(b.tag)>2 || (b.tag<0 ? pdfIndex>0 : pdfIndex+1<pdfCount)}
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

    indirect enum Edit { case batch([Edit]); case move(HistoryFile, URL, URL); case state(HistoryFile,Int,Int); case bookmark(HistoryFile,Bool,Bool); case name(HistoryFile,URL,URL); case theme(HistoryFile,URL,URL); case rotation(HistoryFile); case mirror(HistoryFile,Bool); case photoOrientation(HistoryFile,PhotoOrientationState,PhotoOrientationState); case pdfRotation(HistoryFile,Int,Bool); case folder(FolderMoveEdit); case folderRename(FolderRenameEdit); case dayGroups(DayGroups, DayGroups) }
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
    var captureTimeWork: Task<Void, Never>?
    var captureTimeGeneration = 0
    var captureTimeStarted = false
    var navigation: ViewerNavigation {
        if let navigationCache { return navigationCache }
        let prepared = ViewerNavigation(paths: paths, year: dayURL, mode: mode, includes: { url in
            formatFilter == 0 || targetReady(url) == (formatFilter == 1)
        }, isLocked: folderLocks.skips, review: reviewFlags, themes: knownThemes, captureTimes: captureTimes,
           presentation: treePresentation, groups: dayGroups(), lockedFolder: folderLocks.isLocked,
           classify: folderKind, populate: populateTreeFolders)
        navigationCache = prepared
        return prepared
    }
    func invalidateNavigation() {
        treeNeedsReload = true
    }
    var treeFiles: [Int] { navigation.treeFiles }
    @objc func chooseFormatFilter(_ sender:NSMenuItem) { formatFilter=sender.tag; for item in sender.menu?.items ?? [] {item.state=item.tag==formatFilter ? .on : .off};if !valid {index=visible.first ?? index};show() }
    var visible: [Int] { navigation.visible }
    func selectIndex(_ i:Int) {guard paths.indices.contains(i) else{return};index=i}

    var valid: Bool { reviewCursorFolder == nil && navigation.position[index] != nil }
    var buttons: [String:NSButton] = [:]
    let commands: [(String,String,String)] = [
      ("manageThemes","",fsText("Sonderverzeichnisse verwalten","Manage theme folders")),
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
("horizon","",fsText("Horizontkorrektur · H","Horizon correction · H")),
("date","",fsText("Aufnahmedatum korrigieren · A","Correct capture date · A")),
("qualityCheck","",fsText("Druckqualität prüfen · Q","Check print quality · Q")),
("frame","",fsText("Videostandbild · V","Capture video frame · V")),
("videoEdit","✂",fsText("Video kürzen und zuschneiden · Z", "Trim and crop video · Z")),
      ("first","⏮",fsText("Erstes Bild · ⌘↑", "First image · ⌘↑")),("back10","← Tag",fsText("Vorheriger Tag · ←", "Previous day · ←")),("back","◀",fsText("Zurück · ↑", "Previous · ↑")),("next","▶",fsText("Weiter · ↓", "Next · ↓")),("forward10","Tag →",fsText("Nächster Tag · →", "Next day · →")),("last","⏭",fsText("Letztes Bild · ⌘↓", "Last image · ⌘↓")),("switchState","⊘",fsText("Aussortieren / zurücklegen · Leertaste", "Reject / restore · Space")),("convert","U",fsText("Format umwandeln · U", "Convert format · U")),("rotate","↻",fsText("90° im Uhrzeigersinn · R", "90° clockwise · R")),("trash","⌘⌫",fsText("Papierkorb · ⌘⌫", "Trash · ⌘⌫")),("undo","↶",fsText("Rückgängig · ⌘Z", "Undo · ⌘Z")),("redo","↷",fsText("Wiederholen · ⌘⇧Z", "Redo · ⌘⇧Z")),
      ("all","Alle",fsText("Alle · F1", "All · F1")),("keep","🟢",fsText("Gesichtete · F2", "Reviewed · F2")),("red","🔴",fsText("Aussortierte · F3", "Rejected · F3")),("openFolders","",fsText("Verriegelte Ordner ausblenden", "Hide locked folders")),("minus","−",fsText("Verkleinern · −", "Zoom out · −")),("fit","Einpassen",fsText("Einpassen · 0", "Fit · 0")),("plus","+",fsText("Vergrößern · +", "Zoom in · +")),("actual","100%",fsText("100 Prozent · Doppelklick", "100 percent · Double-click")),("left","←",fsText("Ausschnitt links · ⇧←", "Pan left · ⇧←")),("right","→",fsText("Ausschnitt rechts · ⇧→", "Pan right · ⇧→")),("up","↑",fsText("Ausschnitt oben · ⇧↑", "Pan up · ⇧↑")),("down","↓",fsText("Ausschnitt unten · ⇧↓", "Pan down · ⇧↓")),
      ("q1","1",fsText("Schnelle Vorschau · 1", "Fast preview · 1")),("q2","2","Standard · 2"),("q3","3","Detail · 3"),("play","⏯",fsText("Video starten/pausieren · T", "Play/pause video · T")),("full","⛶",fsText("Vollbild · F / ⌃⌘F", "Full screen · F / ⌃⌘F")),("toggle",fsText("Leiste", "Toolbar"),fsText("Werkzeugleiste: separat / integriert / aus · I", "Toolbar: separate / docked / off · I")),("detach","↗",fsText("Werkzeugleiste integrieren/separieren (Icon)", "Dock/undock toolbar (icon)")),("help","?",fsText("Tastaturübersicht · ?", "Keyboard shortcuts · ?")),("metadata","i",fsText("Metadaten: rechts / separat / aus · M", "Metadata: right / separate / off · M")),("rename","",fsText("Umbenennen · Doppelklick im Dateibaum", "Rename · Double-click in file tree")),("tree","",fsText("Dateibaum: integriert / separat / aus · D", "File tree: docked / separate / off · D"))]

    // Stable bindings independent of translated labels.
    static let plainBindings: [(String,String)] = [
        ("r","rotate"),("u","convert"),("t","play"),("f","full"),
        ("e","redeye"),("p","perspective"),("h","horizon"),("s","sharpen"),("c","color"),
        ("b","filter"),("o","retouch"),("w","smudge"),("a","date"),("q","qualityCheck"),("z","videoEdit"),("v","frame"),("x","horizontal"),("y","vertical"),
        ("+","plus"),("=","plus"),("-","minus"),("0","fit"),("1","q1"),("2","q2"),("3","q3"),
        ("?","help"),("i","toggle"),("m","metadata"),("d","tree")]
    static let plainShortcuts = Dictionary(uniqueKeysWithValues: plainBindings)
    static func plainCommand(_ key:String, shifted:Bool=false)->String? {
        let key=key.lowercased()
        return shifted ? nil : plainShortcuts[key]
    }
    static let finderBindings = ["c":"c","v":"v","d":"d","r":"r"]
    static let panBindings: [UInt16:String] = [123:"left",124:"right",126:"up",125:"down"]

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
        func rows(_ keys:[String]){for key in keys {if let c=commands.first(where:{$0.0==key}) {if key == "rename" {line(fsText("Doppelklick","Double-click"),fsText("Im Dateibaum umbenennen","Rename in file tree"));continue};let parts=c.2.components(separatedBy:" · ");let binding=Self.plainBindings.first(where:{$0.1==key})?.0.uppercased();line(key == "full" ? "F / ⌃⌘F" : (binding ?? (parts.count>1 ? parts[1] : "Symbol")),parts[0])}}}
        for (name,keys) in groups where name != "Bildbearbeitung" && name != "Zoom" {
            heading(fsGroup(name));rows(keys.filter({$0 != "full" && $0 != "detach"}) + (name == "Dateioperationen" ? ["rotate","rename"] : name == "Fenster und Hilfe" ? ["tree"] : []))
        }
        note(fsText("↑ oder ↓ einzeln markiert das verlassene Medium als gesichtet. Gedrückt halten blättert danach nur weiter.", "Press Up or Down once to mark the item you leave as reviewed. Holding the key only browses after the first step."))
        heading(fsText("Ansicht und Suche", "View and search"))
        line("⌘F", fsText("Tagesordner suchen", "Find day folder"))
        line("F / ⌃⌘F", fsText("Vollbild", "Full screen"))
        for (key, title) in [
            ("F1 / ⌘1", fsText("Alle", "All")),
            ("F2 / ⌘2", fsText("Gesichtete", "Reviewed")),
            ("F3 / ⌘3", fsText("Aussortierte", "Rejected")),
            ("F4 / ⌘4", fsText("Ungesichtete", "Unreviewed"))
        ] { line(key, title) }
        heading(fsText("Finder-Tastenkombinationen","Finder shortcuts"));line("⌘C",fsText("Arbeitsdatei kopieren","Copy working file"));line("⌘V",fsText("Hier einsetzen","Paste here"));line("⌥⌘V",fsText("Hierher verschieben","Move here"));line("⌘D",fsText("Duplizieren","Duplicate"));line("⌘R",fsText("Im Finder zeigen","Show in Finder"));line("⌘⌫",fsText("Papierkorb (mit Rückfrage)","Trash (with confirmation)"));line("↩",fsText("Im Dateibaum umbenennen","Rename in file tree"))
        heading(fsText("Sonderverzeichnisse","Theme folders"));for k in themeKeys.keys.sorted(){line("⌥"+k.uppercased(),themeKeys[k] ?? "")};line("⌥⌫",fsText("Ins Tagesverzeichnis zurück","Return to day folder"));note(fsText("FotoSort-Menü oder Ordnersymbol: Sonderverzeichnisse verwalten","FotoSort menu or folder icon: Manage theme folders"))
        heading(fsText("Videowiedergabe","Video playback"));line("T",fsText("Start / Pause","Play / pause"))
        helpInlineText?.textStorage?.setAttributedString(result);helpSeparateText?.textStorage?.setAttributedString(result)
        result.mutableString.setString("")
        heading(fsGroup("Zoom"));rows(["minus","fit","plus","actual","left","right","up","down","full"])
        heading(fsText("Bildbearbeitung","Image editing"));rows((groups.first(where:{$0.0=="Bildbearbeitung"})?.1 ?? []).filter{$0 != "rotate"})
        heading(fsText("Originalschutz","Original protection"));note(fsText("Drehen und Spiegeln: sofort wirksam (Orientierungsmetadaten). Korrekturkopien nur nach Bestätigung ersetzen. Objektentfernung: O. Wischfinger: in beiden Bildern mit linker Maustaste nacharbeiten; Ergebnis rechts.","Rotation and mirroring immediately affect the working file (orientation metadata). Other edited copies are replaced only after confirmation. Object removal: O. Smudge: left-drag in either image; result on the right."))
        helpInlineEdit?.textStorage?.setAttributedString(result);helpSeparateEdit?.textStorage?.setAttributedString(result)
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
    lazy var dayURL: URL? = manifestURL("day")
    func manifestURL(_ name:String)->URL? {guard let u=Bundle.main.url(forResource:name,withExtension:"json"),let data=try? Data(contentsOf:u),let p=try? JSONDecoder().decode(String.self,from:data) else{return nil};return URL(fileURLWithPath:p)}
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
        guard let t=manifestURL("target") else{return -1}
        let fd=open(t.appendingPathComponent(".fotosort-import.lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
        guard fd>=0 else{return -1};if flock(fd,LOCK_EX|LOCK_NB) != 0 {close(fd);return -1};return fd
    }

    func rotateMedia(_ i:Int,_ clockwise:Bool,_ page:Int?=nil)->Bool {
        guard paths.indices.contains(i) else{return false}
        let u=paths[i], fm=FileManager.default, ext=u.pathExtension.lowercased()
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
    func batchTrash(_ urls:[URL]) {
        guard !conversionInProgress,!urls.isEmpty,urls.allSatisfy({checkedMedia($0) && paths.contains($0)}) else{return}
        let a=NSAlert();a.messageText=fsText("Ausgewählte Arbeitsdateien in den Papierkorb?","Move selected working files to Trash?");a.informativeText="\(urls.count)";a.addButton(withTitle:fsText("Abbrechen","Cancel"));a.addButton(withTitle:fsText("Papierkorb","Trash"));guard fsReadableAlert(a) == .alertSecondButtonReturn else{return}
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt","Destination locked"));return};defer{close(fd)}
        stopVideo();var failures=0
        for u in urls {guard checkedMedia(u) else{failures+=1;continue};do {try FileManager.default.trashItem(at:u,resultingItemURL:nil);paths.removeAll{$0==u};removeEmptiedDay(for: u);logSight("TRASH "+u.path)}catch{failures+=1;logSight("TRASH ERROR "+error.localizedDescription)}}
        generation+=1;cache.removeAll();pending.removeAll();treeNeedsReload=true;index=paths.isEmpty ? -1 : min(max(0,index),paths.count-1);show()
        if failures>0 {operationError(fsText("Nicht alle Dateien verschoben: ","Some files were not moved: ")+String(failures))}
    }
    func trashMedia() {
        guard valid else{return};let u=paths[index];guard checkedMedia(u) else{operationError(fsText("Unsicherer Zielpfad", "Unsafe destination path"));return}
        let a=NSAlert();a.messageText=fsText("Datei in den Papierkorb verschieben?", "Move file to Trash?");a.informativeText=u.path+"\nNur die Zieldatei wird entfernt. Kein endgültiges Löschen. Frühere Änderungen an vorhandenen Dateien bleiben rückgängig zu machen.";a.addButton(withTitle:fsText("Abbrechen", "Cancel"));a.addButton(withTitle:fsText("In Papierkorb verschieben", "Move to Trash"));guard fsReadableAlert(a) == .alertSecondButtonReturn else{return}
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return};defer{close(fd)}
        guard checkedMedia(u) else{operationError(fsText("Datei nicht mehr sicher erreichbar", "File no longer safely accessible"));return}
        let next=nextBeforeMove(visible,index).map{paths[$0]};let previous=visible.firstIndex(of:index).flatMap{$0>0 ? paths[visible[$0-1]]:nil}
        do {stopVideo();try FileManager.default.trashItem(at:u,resultingItemURL:nil);logSight("TRASH "+u.path);paths.remove(at:index);removeEmptiedDay(for: u);generation+=1;cache.removeAll();pending.removeAll();if let i=(next ?? previous).flatMap({paths.firstIndex(of:$0)}) {selectIndex(i)} else {index = -1};show()}catch{operationError("Papierkorb fehlgeschlagen: \(error)")}
    }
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
        let ppi=printResolution(width,height,a,b);guard ppi.isFinite else{return}
        let rating=ppi>=300 ? fsText("Sehr gut", "Very good"):(ppi>=200 ? fsText("Gut", "Good"):(ppi>=150 ? fsText("Eingeschränkt", "Limited"):fsText("Niedrig", "Low")))
        let result=NSAlert();result.messageText=rating+" · "+String(format:"%.0f ppi",ppi);result.informativeText=fsText("Bei 300 ppi: ","At 300 ppi: ")+String(format:"%.1f × %.1f cm",width*2.54/300,height*2.54/300)+"\n"+fsText("Richtwerte: 300 / 200 / 150 ppi. Beschnitt, Druckverfahren und Bildschärfe können das Ergebnis beeinflussen.", "Guidelines: 300 / 200 / 150 ppi. Cropping, printing process and image sharpness may affect results.");fsReadableAlert(result)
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
    func editMedia(_ requested:String? = nil) {
        guard valid,!conversionInProgress else{return}
        let u=paths[index],ext=u.pathExtension.lowercased(),movie=videoRotationExtensions.contains(ext)
        guard movie || imageRotationExtensions.contains(ext),checkedMedia(u) else{return}
        let time=video.player?.currentTime().seconds ?? 0
        var seconds=time.isFinite ? max(0,time):0
        video.player?.pause();playing=false
        let modes = movie ? ["videoEdit","frame"] : ["horizontal","vertical","rotateRight","date","quality","redeye","perspective","horizon","sharpen","color","filter","retouch","smudge"]
        let mode:String
        if let requested=requested {guard modes.contains(requested) else{return};mode=requested}
        else {
            let choose=NSAlert();choose.messageText=fsText("Medium bearbeiten","Edit media")
            let options = movie ? [fsText("Video kürzen und zuschneiden", "Trim and crop video"),fsText("Standbild","Capture frame")] : [fsText("Horizontal spiegeln","Flip horizontally"),fsText("Vertikal spiegeln","Flip vertically"),fsText("90° im Uhrzeigersinn", "90° clockwise"),fsText("Aufnahmedatum korrigieren","Correct capture date"),fsText("Druckqualität prüfen","Check print quality"),fsText("Rote Augen korrigieren","Correct red eyes"),fsText("Perspektive korrigieren","Correct perspective"),fsText("Horizont korrigieren","Correct horizon"),fsText("Bild schärfen","Sharpen image"),fsText("Licht und Farbe","Light and color"),fsText("Bildfilter","Image filters"),fsText("Objekte entfernen","Remove objects"),fsText("Manuelle Retusche – Wischfinger","Manual retouching – Smudge")]
            let picker=NSPopUpButton(frame:NSRect(x:0,y:0,width:320,height:32),pullsDown:false);picker.addItems(withTitles:options);choose.accessoryView=picker
            choose.addButton(withTitle:fsText("Weiter","Continue"));choose.addButton(withTitle:fsText("Abbrechen","Cancel"));guard fsReadableAlert(choose) == .alertFirstButtonReturn,modes.indices.contains(picker.indexOfSelectedItem) else{return};mode=modes[picker.indexOfSelectedItem]
        }
        if mode=="videoEdit" { editVideo();return }
        if let action = PhotoOrientationAction(rawValue: mode) { orientPhoto(action); return }
        guard let sourceIdentity = try? EditFileIdentity(u) else {operationError(fsText("Unsichere Arbeitsdatei", "Unsafe working file"));return}
        if mode=="quality" {printQuality(u);return}
        let correctionMode=["redeye","perspective","horizon","sharpen","color","filter"].contains(mode)
        let correction=correctionMode ? chooseCorrection(u,mode=="perspective",horizon:mode=="horizon",sharpening:mode=="sharpen", coloring:mode=="color",filtering:mode=="filter"):nil
        if correctionMode && correction==nil{return}
        let retouch = mode=="retouch" ? chooseRetouch(u):(mode=="smudge" ? chooseSmudge(u):nil)
        if ["retouch","smudge"].contains(mode) && retouch==nil{return}
        if mode=="date" {
            guard let chosen = captureDate(u) else{return};seconds=chosen
        }
        let editSeconds=seconds
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return}
        let fm=FileManager.default,parent=u.deletingLastPathComponent(),staging=parent.appendingPathComponent(".fotosort-edit-"+UUID().uuidString,isDirectory:true)
        guard checkedMedia(u) else{close(fd);return}
        do{try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}catch{close(fd);operationError(error.localizedDescription);return}
        let tmp=staging.appendingPathComponent(u.deletingPathExtension().lastPathComponent+"-"+mode+".png")
        conversionInProgress=true
        let wait=NSAlert();wait.messageText=fsText("Vorschau wird erstellt …", "Preparing preview …");wait.addButton(withTitle:fsText("Bitte warten", "Please wait")).isEnabled=false;wait.beginSheetModal(for:window,completionHandler:nil)
        DispatchQueue.global(qos:.userInitiated).async {
            let failure:String?;do{try editCopy(u,tmp,mode,editSeconds,correction,retouch);failure=nil}catch{failure=error.localizedDescription}
            DispatchQueue.main.async {
                self.window.endSheet(wait.window)
                defer{try? fm.removeItem(at:staging);close(fd);self.conversionInProgress=false;self.show()}
                if let failure=failure{self.operationError(failure);return}
                guard let image=NSImage(contentsOf:tmp) else{return}
                let view=NSImageView(frame:NSRect(x:0,y:0,width:440,height:300));view.image=image;view.imageScaling = .scaleProportionallyUpOrDown
                guard let destination = chooseEditDestination(source:u,suggested:tmp.lastPathComponent,
                    canReplace:mode != "frame" && editableImageTypes[u.pathExtension.lowercased()] != nil,preview:view), self.checkedMedia(u) else{return}
                let dest=destination.url
                do {
                    var output=tmp
                    if destination.replacesSource {
                        output=staging.appendingPathComponent("replacement."+u.pathExtension)
                        try encodedEditImage(tmp,replacing:u,to:output)
                    }
                    guard sourceIdentity.matches(u) else {throw editOutputError("Quelldatei geändert", "Source file changed")}
                    try preserveEditedAttributes(from:u,to:output)
                    if let _=destination.existing {guard self.checkedMedia(dest) else{throw editOutputError("Unsicheres Ziel", "Unsafe destination")}}
                    try commitEditOutput(output,source:u,identity:sourceIdentity,destination:destination)
                    self.logSight("EDIT SAVED "+dest.path)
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
            dialog.informativeText=fsText("Wählen Sie Seiten, Bildformat und Auflösung. Das Original bleibt unverändert.", "Choose pages, image format and resolution. The original remains unchanged.")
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
            do {
                func problem(_ s:String)->NSError {NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:s])}
                temporary=try renderConversion(u,staging,kind,pdfPage:pdfPage,pdfDPI:pdfDPI)
                DispatchQueue.main.async {alert.informativeText=fsText("Ausgabe wird geprüft und gespeichert …", "Validating and saving output …");spinner.isIndeterminate=false;spinner.minValue=0;spinner.maxValue=Double(temporary.count);spinner.doubleValue=0}
                let attrs=try fm.attributesOfItem(atPath:u.path);var dates=[FileAttributeKey:Any]();dates[.creationDate]=attrs[.creationDate];dates[.modificationDate]=attrs[.modificationDate]
                for tmp in temporary {try fm.setAttributes(dates,ofItemAtPath:tmp.path);let dest=parent.appendingPathComponent(tmp.lastPathComponent);guard !fm.fileExists(atPath:dest.path) else{throw problem("Zieldatei existiert bereits: "+dest.lastPathComponent)}}
                for tmp in temporary {let dest=parent.appendingPathComponent(tmp.lastPathComponent);guard renamex_np(tmp.path,dest.path,UInt32(RENAME_EXCL))==0 else{throw problem(fsText("Veröffentlichung fehlgeschlagen; kein Überschreiben", "Publishing failed; no overwrite"))};published.append(dest);let count=published.count;DispatchQueue.main.async{spinner.doubleValue=Double(count)}}
            }catch{failure=error.localizedDescription}
            // Only our private staging directory is removed; published files are never deleted.
            try? fm.removeItem(at:staging);close(fd)
            DispatchQueue.main.async {self.window.endSheet(alert.window);self.conversionInProgress=false;self.paths.append(contentsOf:published);self.generation+=1;self.cache.removeAll();self.pending.removeAll();for dest in published{self.logSight("CONVERT \(u.path) -> \(dest.path)")};if let first=published.first,let i=self.paths.firstIndex(of:first){self.index=i};self.show();if let failure=failure{self.operationError(failure)}}
        }
    }

    func transition(_ i:Int,_ value:Int)->Bool {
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
                        return fail(fsText("Aussortieren ist hier nur in Tages- und Sonderverzeichnissen möglich.",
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
        group("FotoSort",[("Status",reviewStatus(u).title),(fsText("Zielformat", "Target format"),conversionKind(u))])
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
    func filter(_ m:Int) { guard ReviewFilter(rawValue:m) != nil else{return}; mode=m; if !valid { index=visible.first ?? index }; save(); show() }
    private func reviewCursor(after selected: Set<Int>, rejecting: Bool) -> ReviewCursor? {
        reviewSuccessor(in: visible, selected: selected, rejecting: rejecting,
                        isRejected: { reviewStatus(paths[$0]) == .rejected },
                        folder: { mediaDay(paths[$0]) })
    }

    private func selectReviewCursor(_ cursor: ReviewCursor) {
        preserveTreeSelection = false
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

    func change(_ value: Int, advance: Bool) {
        guard valid, !conversionInProgress else { return }
        let i = index
        let old = reviewStatus(paths[i]).rawValue
        let source = paths[i]
        let rejecting = old != value && value == ReviewStatus.rejected.rawValue
        let successor = advance ? reviewCursor(after: [i], rejecting: rejecting) : nil
        let openingComparison = rejecting && photoComparison?.urls.first == source
        let nextPair = openingComparison ? photoComparison.flatMap {
            comparisonPair(startingAt: $0.urls[1], step: 0)
        } : nil
        if old != value {
            guard transition(i, value) else { show(); return }
            undo.append(.state(historyFile(i), old, value))
            redo.removeAll()
        }
        if let successor { selectReviewCursor(successor) }
        if openingComparison {
            if let nextPair, let promoted = paths.firstIndex(of: nextPair[0]) {
                photoComparison?.display(nextPair)
                index = promoted
            } else {
                photoComparison?.close()
            }
        }
        if !advance && !valid { mode = 0 }
        let day = mediaDay(source)
        let reveal = rejecting && valid && index != i && mediaDay(paths[index]).path == day.path
            ? day.appendingPathComponent("aussortiert", isDirectory: true) : nil
        save()
        show(revealingRejection: reveal)
    }
    func renameFile(_ i:Int,_ dest:URL)->Bool {
        guard paths.indices.contains(i) else{return false};let from=paths[i]
        guard checkedMedia(from),
              dest.deletingLastPathComponent().standardizedFileURL.path == from.deletingLastPathComponent().standardizedFileURL.path,
              dest.pathExtension == from.pathExtension else{operationError(fsText("Unsicherer Zielpfad", "Unsafe destination path"));return false}
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return false};defer{close(fd)}
        guard checkedMedia(from) else{return false};stopVideo()
        guard renamex_np(from.path,dest.path,UInt32(RENAME_EXCL))==0 else{operationError("Umbenennen fehlgeschlagen; kein Überschreiben: \(errno)");return false}
        paths[i]=dest;generation+=1;cache.removeAll();pending.removeAll();logSight("RENAME \(from.path) -> \(dest.path)");return true
    }
    func renameSelected(){
        guard valid else{return};let i=index,from=paths[i];guard checkedMedia(from) else{operationError(fsText("Unsicherer Zielpfad", "Unsafe destination path"));return}
        let a=NSAlert();a.messageText=fsText("Datei umbenennen", "Rename file");a.informativeText=fsText("Die Dateiendung bleibt erhalten.", "The file extension is preserved.");a.addButton(withTitle:fsText("Umbenennen", "Rename"));a.addButton(withTitle:fsText("Abbrechen", "Cancel"))
        let field=NSTextField(string:from.deletingPathExtension().lastPathComponent);field.frame=NSRect(x:0,y:0,width:340,height:24);a.accessoryView=field;a.window.initialFirstResponder=field
        guard fsReadableAlert(a) == .alertFirstButtonReturn else{return};let name=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty,!name.hasPrefix("."),!name.contains("/"),!name.contains(":"),!name.unicodeScalars.contains(where:{$0.value<32}) else{operationError(fsText("Ungültiger Dateiname", "Invalid filename"));return}
        let dest=from.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(from.pathExtension);guard dest != from else{return}
        if renameFile(i,dest){undo.append(.name(historyFile(i),from,dest));redo.removeAll();index=i;show()}
    }
    func themeMove(_ i:Int,_ destination:URL,_ chooseName:Bool)->URL? {
        guard paths.indices.contains(i),let year=dayURL,safeYear(year) else{return nil}
        let from=paths[i].standardizedFileURL, requested=destination.standardizedFileURL
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return nil};defer{close(fd)}
        let outward=isThemeMedia(requested,in:year), inward=isThemeMedia(from,in:year)
        guard outward || inward else {
            operationError(fsText("Quelle und Ziel liegen außerhalb eines Sonderverzeichnisses.",
                                  "Neither the source nor the destination is in a theme folder."))
            return nil
        }
        guard from.deletingLastPathComponent().path != requested.deletingLastPathComponent().path else {
            reportSameTheme(requested.deletingLastPathComponent())
            return nil
        }
        guard checkedMedia(from) else {
            operationError(fsText("Die Quelldatei ist nicht sicher erreichbar.", "The source file cannot be accessed safely."))
            return nil
        }
        guard !folderLocks.skips(from), !folderLocks.skips(requested) else {
            operationError(fsText("Der Quell- oder Zielordner ist verriegelt.", "The source or destination folder is locked."))
            return nil
        }
        guard let area = workingArea(outward ? from : requested, in: year) else {
            operationError(fsText("Die Datei liegt außerhalb des Arbeitsbereichs des Fotojahrs.",
                                  "The file is outside the working area of the photo year."))
            return nil
        }
        let parent=requested.deletingLastPathComponent()
        let date = captureDayFolder(outward ? from : requested, in: year, themes: knownThemes) ?? area
        guard outward ? checkedMedia(from) : [date.path,date.appendingPathComponent("aussortiert").path].contains(parent.path) else{operationError(fsText("Ungültiger Themenvorgang", "Invalid theme operation"));return nil}
        var created: [URL] = []
        do {
            if !outward { try prepareThemeReturn(parent, in: year, created: &created) }
            guard treeSafeFolder(parent) else { throw FolderMoveError.unsafe }
            if outward && !inward {try storeOrigin(from,year.lastPathComponent+"/"+(dateKey(date.lastPathComponent, year: year.lastPathComponent) ?? date.lastPathComponent))}
            stopVideo();var dest=requested;var n=0
            while renamex_np(from.path,dest.path,UInt32(RENAME_EXCL)) != 0 {
                let err=errno;guard chooseName,err==EEXIST,n<10000 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(err))};n+=1;dest=themeCandidate(from,parent,n)
            }
            paths[i]=dest;removeEmptiedDay(for: from);generation+=1;cache.removeAll();pending.removeAll();logSight("THEME \(from.path) -> \(dest.path)")
            return dest
        } catch {for folder in created.reversed() { _ = rmdir(folder.path) };operationError("Themensortierung fehlgeschlagen: \(error)");return nil}
    }

    func returnDay(_ u:URL,_ year:URL)->URL? {
        let prefix=year.lastPathComponent+"/"
        func valid(_ day:String)->Bool {
            if viewingPeriod == nil && (day == "Datum_unbekannt" || day == "Andere-Jahre") { return true }
            return validDayName(day)
        }
        func resolve(_ name: String) -> URL? {
            let direct = year.appendingPathComponent(name, isDirectory: true)
            let key = dateKey(name, year: year.lastPathComponent) ?? name
            let candidates = (directDayLocations(in: year, themes: knownThemes)[key] ?? [])
                + (groupedDayLocations(in: year, themes: knownThemes)[key] ?? [])
            guard candidates.count > 1 else { return candidates.first ?? direct }
            let alert = NSAlert()
            alert.messageText = fsText("Tagesverzeichnis auswählen", "Choose a Day Folder")
            alert.informativeText = u.lastPathComponent
            alert.addButton(withTitle: fsText("Zurücklegen", "Restore"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
            picker.addItems(withTitles: candidates.map { String($0.path.dropFirst(year.path.count + 1)) })
            alert.accessoryView = picker
            guard fsReadableAlert(alert) == .alertFirstButtonReturn,
                  candidates.indices.contains(picker.indexOfSelectedItem) else { return nil }
            return candidates[picker.indexOfSelectedItem]
        }
        if let saved=savedOrigin(u),saved.hasPrefix(prefix) {let d=String(saved.dropFirst(prefix.count));if valid(d){return resolve(d)}}
        let a=NSAlert();a.messageText=fsText("Ursprünglichen Aufnahmetag bestätigen", "Confirm original capture date");a.informativeText=u.lastPathComponent + (viewingPeriod == nil ? " – MM-TT, Andere-Jahre oder Datum_unbekannt" : fsText(" – MM-TT innerhalb des Projektzeitraums", " – MM-DD within the project date range"));a.addButton(withTitle:fsText("Bestätigen", "Confirm"));a.addButton(withTitle:fsText("Abbrechen", "Cancel"))
        let field=NSTextField(string:"");field.frame=NSRect(x:0,y:0,width:300,height:24);a.accessoryView=field
        if let src=CGImageSourceCreateWithURL(u as CFURL,nil),let p=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any],let ex=p[kCGImagePropertyExifDictionary as String] as? [String:Any],let raw=ex[kCGImagePropertyExifDateTimeOriginal as String] as? String,raw.count >= 10 {
            let day = String(raw.prefix(10)).replacingOccurrences(of: ":", with: "-")
            let short = String(day.suffix(5))
            if captureDay(short) == day { field.stringValue = short }
        }
        guard fsReadableAlert(a) == .alertFirstButtonReturn,valid(field.stringValue) else{return nil};return resolve(field.stringValue)
    }
    @objc func returnSelectedThemes(_ item: NSMenuItem) {
        if let files = item.representedObject as? [URL] { returnThemes(files) }
    }

    func backTheme() {
        guard let target = operationTarget() else { return }
        returnThemes(target.files)
    }

    private func returnThemes(_ files: [URL]) {
        guard !conversionInProgress, let year = dayURL,
              !files.isEmpty, files.allSatisfy({ isThemeMedia($0, in: year) }) else { return }
        var moves: [(Int, URL, URL)] = []
        for source in files {
            guard let i = paths.firstIndex(of: source), let day = returnDay(source, year) else { return }
            moves.append((i, source, day.appendingPathComponent(source.lastPathComponent)))
        }
        let cursor = reviewCursor(after: Set(moves.map { $0.0 }), rejecting: false)
        let edits = moves.compactMap { i, source, destination -> Edit? in
            guard let result = themeMove(i, destination, true) else { return nil }
            return .theme(historyFile(i), source, result)
        }
        guard !edits.isEmpty else { return }
        undo.append(edits.count == 1 ? edits[0] : .batch(edits))
        redo.removeAll()
        treeNeedsReload = true
        if let cursor { selectReviewCursor(cursor) }
        show()
    }

    private func reportSameTheme(_ folder: URL) {
        operationError(fsText("Die Datei liegt bereits in „\(folder.lastPathComponent)“.",
                              "The file is already in “\(folder.lastPathComponent)”."))
    }

    func assignTheme(_ key: String) {
        guard !conversionInProgress, let target = operationTarget(), let name = themeKeys[key],
              validThemeName(name), let year = dayURL else { return }
        let folder = year.appendingPathComponent(name, isDirectory: true)
        guard isWorkingDirectory(folder) else {
            operationError(fsText("Lege das Sonderverzeichnis zuerst über „Sonderverzeichnisse verwalten …“ an.",
                                  "Create the theme folder in “Manage theme folders …” first."))
            openThemeFolders(focusing: name)
            return
        }
        switch target {
        case .tree(let files):
            moveSelectedFilesToTheme(files, folder)
        case .picture(let source):
            guard let i = paths.firstIndex(of: source) else { return }
            let cursor = reviewCursor(after: [i], rejecting: true)
            guard let destination = themeMove(i, folder.appendingPathComponent(source.lastPathComponent), true) else { return }
            undo.append(.theme(historyFile(i), source, destination))
            redo.removeAll()
            if let cursor { selectReviewCursor(cursor) }
            show()
        }
    }

    func moveSelectedFilesToTheme(_ files: [URL], _ folder: URL) {
        guard !conversionInProgress, let year = dayURL, !files.isEmpty else { return }
        let indices = files.compactMap { paths.firstIndex(of: $0) }
        guard indices.count == files.count else { return }
        let probe = folder.appendingPathComponent("probe")
        guard isThemeMedia(probe, in: year) else {
            operationError(fsText("Das Ziel ist kein Sonderverzeichnis.", "The destination is not a theme folder."))
            return
        }
        let folderPath = comparisonPath(folder)
        guard !files.contains(where: { comparisonPath($0.deletingLastPathComponent()) == folderPath }) else {
            reportSameTheme(folder)
            return
        }
        guard !files.contains(where: folderLocks.skips), !folderLocks.skips(probe) else {
            operationError(fsText("Der Quell- oder Zielordner ist verriegelt.", "The source or destination folder is locked."))
            return
        }
        let cursor = reviewCursor(after: Set(indices), rejecting: true)
        let moved = batchTransfer(files, folder, true, false)
        guard moved || zip(indices, files).contains(where: { paths[$0.0] != $0.1 }) else { return }
        if let cursor { selectReviewCursor(cursor) }
        show()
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

    private func operationTarget() -> OperationTarget? {
        let treeFocused = reviewUsesTreeSelection()
        return OperationTarget.resolve(treeFocused: treeFocused,
                                       selected: treeFocused ? selectedWorkingFiles() : [],
                                       rowCount: tree.selectedRowIndexes.count,
                                       displayed: !treeFocused && valid ? paths[index] : nil)
    }

    func switchSelectedReviewState(requested: ReviewStatus? = nil) {
        guard !conversionInProgress, let operation = operationTarget() else { return }
        guard case .tree(let selection) = operation else {
            change(requested?.rawValue ?? (reviewStatus(paths[index]) == .rejected ? 1 : 2), advance: true)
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
        guard let cursor = reviewCursor(after: Set(indices), rejecting: target == .rejected) else { return }
        var edits: [Edit] = []
        for (i, status) in zip(indices, statuses) {
            guard (target == .rejected) != (status == .rejected) else { continue }
            if transition(i, target.rawValue) { edits.append(.state(historyFile(i), status.rawValue, target.rawValue)) }
        }
        guard !edits.isEmpty else { return }
        undo.append(.batch(edits))
        redo.removeAll()
        treeNeedsReload = true
        selectReviewCursor(cursor)
        save()
        show()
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
        case let .batch(edits):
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
        case let .rotation(file):
            guard let n = historyIndex(file) else { skipMissing(); return }
            i = n
            ok = rotateMedia(n, !reverse)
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
        if ["first", "last", "next", "back", "back10", "forward10"].contains(c) { preserveTreeSelection = false }
        if Self.singleMediaEditingCommands.contains(c) {
            guard !repeatKey, prepareEditingTarget(c) else { return }
        }
        switch c {
        case "first": move(-paths.count); case "last": move(paths.count); case "back10": moveDay(-1); case "forward10": moveDay(1)
        case "back", "next": move(c == "next" ? 1 : -1, keepOnDeparture: !repeatKey)
        case "backTheme": if !repeatKey {backTheme()}
        case "manageThemes": if !repeatKey {manageThemes()}
        case let key where key.hasPrefix("theme:"): if !repeatKey {assignTheme(String(key.dropFirst(6)))}
        case "rotate": if !repeatKey && valid {if paths[index].pathExtension.lowercased()=="pdf" {rotatePDFCurrent(true)} else if imageRotationExtensions.contains(paths[index].pathExtension.lowercased()) {editMedia("rotateRight")} else if rotateMedia(index,true) {undo.append(.rotation(historyFile(index)));redo.removeAll();show()}}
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
        case "undo": if !repeatKey { history(true) }; case "redo": if !repeatKey { history(false) }
        case "markKept":
            guard !repeatKey else { return }
            if reviewUsesTreeSelection() {
                let files = selectedWorkingFiles()
                guard files.count == 1, let selected = paths.firstIndex(of: files[0]) else { return }
                index = selected
            }
            if valid, reviewStatus(paths[index]) == .unreviewed {
                change(ReviewStatus.kept.rawValue, advance: false)
            }
        case "toggleBookmark": if !repeatKey { toggleBookmarkedMedia() }
        case "all": filter(0); case "keep": filter(1); case "red": filter(2)
        case "unreviewed": filter(3); case "bookmarked": filter(4)
        case "openFolders": if !repeatKey { toggleOnlyOpenFolders() }
        case "minus": zoomOut(); case "plus": zoomIn(); case "fit": resetZoom(); case "actual": picture.actualSize()
        case "left": picture.shift(40,0); case "right": picture.shift(-40,0); case "up": picture.shift(0,-40); case "down": picture.shift(0,40)
        case "q1","q2","q3": quality = c == "q1" ? 512 : (c == "q2" ? 1600 : 2560); generation += 1; cache.removeAll(); pending.removeAll(); show()
        case "play": if !repeatKey && valid && isVideo { if video.player?.timeControlStatus == .playing { video.player?.pause(); playing=false } else { picture.isHidden=true; video.isHidden=false; if video.player == nil { startVideo() } else { video.player?.play(); playing=true } } }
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

    static let singleMediaEditingCommands: Set<String> = ["rotate", "horizontal", "vertical", "redeye", "perspective", "horizon", "sharpen", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "frame", "videoEdit", "convert", "editCopy"]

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
        if key == "convert" { return conversionKind(paths[i]) != nil }
        if key == "rotate" { return ext == "pdf" || imageRotationExtensions.contains(ext) || videoRotationExtensions.contains(ext) }
        if key == "editCopy" { return imageRotationExtensions.contains(ext) || videoRotationExtensions.contains(ext) }
        return ["frame", "videoEdit"].contains(key) ? videoRotationExtensions.contains(ext) : imageRotationExtensions.contains(ext)
    }

    @discardableResult
    func prepareEditingTarget(_ key: String) -> Bool {
        guard editingAvailable(key), let target = editingTargetIndex else { return false }
        if target != index { selectIndex(target); show() }
        return true
    }
    func refreshButtons() { for (key,b) in buttons { b.state = ((key == "openFolders" && treePresentation.onlyOpen) || (key == ["all","keep","red","unreviewed","bookmarked"][mode]) || (key == (quality==512 ? "q1":quality==1600 ? "q2":"q3"))) ? .on : .off; b.isEnabled = !(["switchState","next","play"].contains(key) && !valid) && !(key=="play" && !isVideo); if key=="convert" {b.isEnabled=valid && conversionKind(paths[index]) != nil};if ["horizontal", "vertical", "redeye", "perspective", "horizon", "sharpen", "color", "filter", "retouch", "smudge", "date", "qualityCheck", "frame", "videoEdit", "rotate", "convert", "editCopy"].contains(key) {b.isEnabled=editingAvailable(key)};if key=="trash" {b.isEnabled=valid}; if key=="hdr" {b.isEnabled=canMergeHDRSelection}; if key=="switchState",valid {b.contentTintColor=reviewStatus(paths[index]) != .rejected ? .systemRed:.systemGreen;b.toolTip=(reviewStatus(paths[index]) != .rejected ? fsText("Aussortieren · Leertaste", "Reject · Space"):fsText("Zurücklegen · Leertaste", "Restore · Space"))} } }
    func layoutTools() {
        NSLayoutConstraint.deactivate(toolConstraints); toolScroll.removeFromSuperview(); panel.orderOut(nil); dock.isHidden=hidden || separate
        if !hidden {
            let host = separate ? panel.contentView! : dock
            host.addSubview(toolScroll)
            toolConstraints=[toolScroll.leadingAnchor.constraint(equalTo:host.leadingAnchor),toolScroll.trailingAnchor.constraint(equalTo:host.trailingAnchor),toolScroll.topAnchor.constraint(equalTo:host.topAnchor),toolScroll.bottomAnchor.constraint(equalTo:host.bottomAnchor)]
            NSLayoutConstraint.activate(toolConstraints)
            if separate { panel.orderFront(nil) }
        }
        buttons["detach"]?.title = showCaptions ? (separate ? fsText("Integrieren", "Dock") : fsText("Separieren", "Detach")) : ""
        buttons["detach"]?.toolTip = separate ? fsText("Werkzeuge integrieren", "Dock tools") : fsText("Werkzeuge in separates Fenster verschieben", "Move tools to separate window")
        resizeCanvas()
        fitViewerWindow()
    }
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
    private static let standardHiddenGroups: Set<String> = ["Vorschauqualität"]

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
        hiddenGroups = Set(defaults.stringArray(forKey: "sharedHidden") ?? legacy?.stringArray(forKey: "sharedHidden") ?? [])
        if !defaults.bool(forKey: "previewQualityHiddenByDefault") {
            hiddenGroups.formUnion(Self.standardHiddenGroups)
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
        dockHeight?.constant=hidden || separate ? 0 : min(max(80,window.contentRect(forFrameRect:window.frame).height-180),h+8)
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
        ("Bildbearbeitung",["rotate","horizontal","vertical","redeye","perspective","horizon","sharpen","color","filter","hdr","retouch","smudge","date","qualityCheck","frame","videoEdit"]),
        ("Anzeigen",["all","keep","red","openFolders"]),
        ("Zoom",["minus","fit","plus","actual"]),
        ("Vorschauqualität",["q1","q2","q3"]),
        ("Fenster und Hilfe",["detach","toggle","full","metadata","manageThemes","help"])]
    let icons: [String:String] = ["videoEdit":"scissors","hdr":"square.stack","manageThemes":"folder.badge.gearshape","horizontal":"arrow.left.and.right","vertical":"arrow.up.and.down","redeye":"eye","perspective":"perspective","filter":"camera.filters","retouch":"eraser","smudge":"hand.draw","color":"slider.horizontal.3","sharpen":"scope","horizon":"level","date":"calendar","qualityCheck":"checkmark.seal","frame":"film","first":"backward.end.fill","back10":"backward.fill","back":"chevron.left","next":"chevron.right","forward10":"forward.fill","last":"forward.end.fill","switchState":"xmark.circle","rotate":"rotate.right","convert":"arrow.triangle.2.circlepath","trash":"trash","reject":"xmark.circle.fill","restore":"arrow.uturn.backward.circle","undo":"arrow.uturn.backward","redo":"arrow.uturn.forward","all":"square.grid.2x2","openFolders":"line.3.horizontal.decrease.circle","keep":"circle.fill","red":"circle.fill","minus":"minus.magnifyingglass","fit":"arrow.up.left.and.arrow.down.right","plus":"plus.magnifyingglass","actual":"1.magnifyingglass","left":"arrow.left","right":"arrow.right","up":"arrow.up","down":"arrow.down","q1":"hare","q2":"photo","q3":"photo.on.rectangle","play":"playpause.fill","full":"arrow.up.left.and.arrow.down.right","toggle":"rectangle.bottomthird.inset.filled","detach":"macwindow.on.rectangle","help":"questionmark.circle","metadata":"info.circle"]
    let captions: [String:String] = ["videoEdit":fsText("Videoschnitt", "Video editing"),"hdr":"HDR","manageThemes":fsText("Sonderverzeichnisse verwalten","Manage theme folders"),"horizontal":fsText("Horizontal spiegeln","Flip horizontally"),"vertical":fsText("Vertikal spiegeln","Flip vertically"),"redeye":fsText("Rote-Augen-Korrektur","Red-eye correction"),"perspective":fsText("Perspektivkorrektur","Perspective correction"),"filter":fsText("Bildfilter","Image filters"),"retouch":fsText("Objekte entfernen · O","Remove objects · O"),"smudge":fsText("Wischfinger · W","Smudge · W"),"color":fsText("Licht und Farbe","Light and color"),"sharpen":fsText("Bild schärfen","Sharpen image"),"horizon":fsText("Horizontkorrektur","Horizon correction"),"date":fsText("Aufnahmedatum korrigieren","Correct capture date"),"qualityCheck":fsText("Druckqualität prüfen","Check print quality"),"frame":fsText("Videostandbild","Capture video frame"),"first":fsText("Anfang", "First"),"back10":fsText("Tag zurück", "Previous day"),"back":fsText("Zurück", "Back"),"next":fsText("Weiter", "Next"),"forward10":fsText("Tag vor", "Next day"),"last":fsText("Ende", "Last"),"switchState":fsText("Status wechseln", "Toggle status"),"rotate":fsText("Rotieren", "Rotate"),"convert":fsText("Umwandeln", "Convert"),"trash":fsText("Papierkorb", "Trash"),"reject":fsText("Aussortieren", "Reject"),"restore":fsText("Zurücklegen", "Restore"),"undo":fsText("Rückgängig", "Undo"),"redo":fsText("Wiederholen", "Redo"),"all":fsText("Alle", "All"),"openFolders":fsText("Verriegelte Ordner ausblenden", "Hide locked folders"),"keep":fsText("Behalten", "Keep"),"red":fsText("Aussortiert", "Rejected"),"minus":fsText("Kleiner", "Zoom out"),"fit":fsText("Einpassen", "Fit"),"plus":fsText("Größer", "Zoom in"),"actual":"100 %","left":fsText("Links", "Left"),"right":fsText("Rechts", "Right"),"up":fsText("Oben", "Up"),"down":fsText("Unten", "Down"),"q1":fsText("Schnell", "Fast"),"q2":"Standard","q3":"Detail","play":"Play / Pause","full":fsText("Vollbild", "Full screen"),"toggle":fsText("Ausblenden", "Hide"),"detach":fsText("Separieren", "Detach"),"help":fsText("Hilfe", "Help"),"metadata":fsText("Metadaten", "Metadata")]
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
            b.font = NSFont.systemFont(ofSize:11); b.imagePosition = showCaptions ? .imageAbove : .imageOnly; if !showCaptions { b.title = "" }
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
            b.heightAnchor.constraint(greaterThanOrEqualToConstant:showCaptions ? 48 : 32).isActive=true
            if !showCaptions {b.widthAnchor.constraint(equalToConstant:30).isActive=true}
        }
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:6),row.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-6),row.topAnchor.constraint(equalTo:header.bottomAnchor,constant:5),row.bottomAnchor.constraint(equalTo:host.bottomAnchor,constant:-3)])
        return box
    }


    func rebuildGroups() {
        for v in toolDocument.subviews { v.removeFromSuperview() }; boxes.removeAll(); buttons.removeAll()
        var x:CGFloat=8
        for name in groupOrder where !hiddenGroups.contains(name) {
            guard let g=groups.first(where:{$0.0==name}) else{continue}
            let box=makeGroup(g.0,g.1)
            let titleWidth=(name as NSString).size(withAttributes:[.font:NSFont.boldSystemFont(ofSize:12)]).width+62
            let width=max(titleWidth+12,CGFloat(g.1.count)*(showCaptions ? 160:32)+20)
            let r=NSRect(x:x,y:8,width:width,height:showCaptions ? 88:72)
            box.frame=r;toolDocument.addSubview(box);boxes[name]=box;positions[name]=r.origin;x=r.maxX+8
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
            let visible=item(fsText("Gruppe anzeigen", "Show group"),#selector(toggleGroup(_:)),name); visible.state=hiddenGroups.contains(name) ? .off : .on; sub.addItem(visible)
            sub.autoenablesItems=false
            menu.addItem(group)
        }
        menu.addItem(.separator()); menu.addItem(item(fsText("Standardanordnung wiederherstellen", "Restore default layout"),#selector(resetGroups)))
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }
    @objc func hideGroup(_ sender:NSButton) { if let name=sender.identifier?.rawValue { hiddenGroups.insert(name); updateGroups() } }
    func updateGroups() { rebuildGroups(); layoutTools() }
    @objc func toggleCaptions() { showCaptions.toggle(); updateGroups() }
    @objc func toggleGroup(_ sender:NSMenuItem) { guard let name=sender.representedObject as? String else{return}; if hiddenGroups.contains(name) { hiddenGroups.remove(name) } else { hiddenGroups.insert(name) }; updateGroups() }
    @objc func moveGroup(_ sender:NSMenuItem) { guard let value=sender.representedObject as? String, let i=groupOrder.firstIndex(of:String(value.dropFirst())) else{return}; let j=i+(value.hasPrefix("-") ? -1 : 1); guard groupOrder.indices.contains(j) else{return}; groupOrder.swapAt(i,j); updateGroups() }
    @objc func resetGroups() { groupOrder=["Navigation","Dateioperationen","Bildbearbeitung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; hiddenGroups=Self.standardHiddenGroups; positions.removeAll(); showCaptions=false; updateGroups() }

    let status = NSTextField(labelWithString: "")
    private var reviewCursorFolder: URL?
    var viewerStatusNotice: String?
    var index = 0 { didSet { reviewCursorFolder = nil; viewerStatusNotice = nil } }

    func reportViewerStatus(_ message: String) {
        viewerStatusNotice = message
        status.stringValue = message
    }
    var cache: [Int: CGImage] = [:]
    var pending: Set<Int> = []
    let queue = DispatchQueue(label:"FotoSort.preview", qos:.userInitiated)
    var monitor: Any?
    init(_ paths: [URL]) {
        self.paths = paths
        super.init()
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
    @objc func openOfflineHelp() {
        guard let url=Bundle.main.url(forResource:fsEnglish ? "HELP_en" : "HELP_de",withExtension:"html"), NSWorkspace.shared.open(url) else {
            let alert=NSAlert(); alert.messageText=fsText("Offline-Hilfe konnte nicht geöffnet werden.","Offline help could not be opened."); fsReadableAlert(alert); return
        }
    }
    func handleViewerKey(_ event: NSEvent, responder: NSResponder?) -> NSEvent? {
        if let text = responder as? NSTextView, text.isEditable {return event}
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
        if self.photoComparison?.isKeyWindow == true { return event }
        if treeFocused {
            if f == .command && k == "a" {
                self.tree.selectAll(nil)
                return nil
            }
            if f.isEmpty, self.stepCurrentTree(event.keyCode, repeatKey: event.isARepeat) { return nil }
            if (f.isEmpty || f == .shift) && (123...126).contains(event.keyCode) { return event }
            if (f == .command && ["x", "c", "v"].contains(k)) {
                if !event.isARepeat { self.treeTransferCommand(k) }
                return nil
            }
        }
        if f == .option {
            if event.keyCode == 51 {c="backTheme"}
            else if themeKeys[k] != nil {c="theme:"+k}
        } else if f == [.command,.control] && k == "f" {c="full"}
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
            c=Self.panBindings[event.keyCode]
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
        appMenu.insertItem(withTitle: fsText("FotoSort ausblenden", "Hide FotoSort"),
                           action: #selector(NSApplication.hide(_:)), keyEquivalent: "h", at: appMenu.items.count - 1)
        let windowTitle = fsText("Fenster", "Window")
        let windowMenu = NSMenu(title: windowTitle)
        let windowItem = NSMenuItem(title: windowTitle, action: nil, keyEquivalent: "")
        windowItem.submenu = windowMenu
        windowMenu.addItem(withTitle: fsText("Schließen", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: fsText("Minimieren", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        tree.selectMediaRows = { [weak self] in self?.selectVisibleMedia(nil) }
        NSApp.mainMenu = menu
        let themeItem=appMenu.addItem(withTitle:fsText("Sonderverzeichnisse verwalten …", "Manage theme folders …"),action:#selector(manageThemes),keyEquivalent:"");themeItem.target=self
        let viewItem=NSMenuItem(title:fsText("Ansicht", "View"),action:nil,keyEquivalent:""); menu.addItem(viewItem); let viewMenu=NSMenu(title:fsText("Ansicht", "View")); viewItem.submenu=viewMenu; menu.addItem(windowItem); menu.addItem(helpItem)
        NSApp.windowsMenu = windowMenu
        for (title,key,action) in [(fsText("Werkzeugleiste", "Toolbar"),"",#selector(toggleTools)),(fsText("Leiste integrieren/separieren", "Dock/undock toolbar"),"",#selector(detachTools))] { let item=viewMenu.addItem(withTitle:title,action:action,keyEquivalent:key); item.target=self }
        panel.title=fsText("FotoSort – Werkzeuge", "FotoSort – Tools"); panel.isReleasedWhenClosed=false; panel.hidesOnDeactivate=true; panel.isFloatingPanel=true
        controls.orientation = .vertical; controls.alignment = .leading; controls.spacing=5; controls.translatesAutoresizingMaskIntoConstraints=false
        let defaults = UserDefaults.standard

        groupOrder=["Navigation","Dateioperationen","Bildbearbeitung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; loadLayout(); autoplay=defaults.object(forKey:"autoplay") as? Bool ?? UserDefaults(suiteName:"local.fotosort.integration.no-migration")?.object(forKey:"autoplay") as? Bool ?? true
        panel.delegate=self; window.delegate=self; window.collectionBehavior.insert(.fullScreenPrimary)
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
        for (i,title) in [fsText("Alle Formate","All formats"),fsText("Zielformat vorhanden","Target format ready"),fsText("Konvertierung erforderlich","Conversion required")].enumerated(){let item=formatMenu.addItem(withTitle:title,action:#selector(chooseFormatFilter(_:)),keyEquivalent:"");item.target=self;item.tag=i;item.state=i==0 ? .on : .off}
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
        picture.contextProvider={[weak self] in self?.pictureContext()}
        picture.setContentHuggingPriority(.defaultLow, for:.horizontal)
        picture.setContentHuggingPriority(.defaultLow, for:.vertical)
        status.lineBreakMode = .byTruncatingTail
        picture.translatesAutoresizingMaskIntoConstraints = false
        status.translatesAutoresizingMaskIntoConstraints = false
        status.alignment = .center
        root.addSubview(picture); root.addSubview(status)
        sidebar.translatesAutoresizingMaskIntoConstraints=false;sidebar.hasVerticalScroller=true;sidebar.hasHorizontalScroller=true;sidebar.scrollerStyle = .legacy;tree.headerView=nil;let column=NSTableColumn(identifier:NSUserInterfaceItemIdentifier("file"));column.width=250;tree.addTableColumn(column);tree.outlineTableColumn=column;tree.delegate=self;tree.dataSource=self;tree.allowsMultipleSelection=true;tree.registerForDraggedTypes([.fileURL]);tree.setDraggingSourceOperationMask([.copy,.move],forLocal:true);tree.contextProvider={[weak self] event in self?.treeContext(event)};tree.target=self;tree.doubleAction=#selector(treeDoubleClick(_:));tree.selectionHighlightStyle = .regular;sidebar.documentView=tree;treeHost.translatesAutoresizingMaskIntoConstraints=false;treeSlot.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(treeSlot);treeHost.addSubview(sidebar);treeModes.translatesAutoresizingMaskIntoConstraints=false;treeHost.addSubview(treeModes);treeMode=max(0,min(2,defaults.object(forKey:"treeMode") as? Int ?? 1));treeModes.selectedSegment=treeMode;treeModes.target=self;treeModes.action=#selector(setTreeMode(_:));let width=treeSlot.widthAnchor.constraint(equalToConstant:260);treeHostWidth=width;NSLayoutConstraint.activate([width,treeSlot.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:8),treeSlot.topAnchor.constraint(equalTo:picture.topAnchor),treeSlot.bottomAnchor.constraint(equalTo:picture.bottomAnchor),sidebar.leadingAnchor.constraint(equalTo:treeHost.leadingAnchor),sidebar.trailingAnchor.constraint(equalTo:treeHost.trailingAnchor),sidebar.topAnchor.constraint(equalTo:treeModes.bottomAnchor,constant:4),sidebar.bottomAnchor.constraint(equalTo:treeHost.bottomAnchor),treeModes.topAnchor.constraint(equalTo:treeHost.topAnchor),treeModes.leadingAnchor.constraint(equalTo:treeHost.leadingAnchor),treeModes.trailingAnchor.constraint(equalTo:treeHost.trailingAnchor)]);let sideItem=viewMenu.addItem(withTitle:fsText("Dateibaum: Darstellung wechseln","File tree: change layout"),action:#selector(toggleSidebar),keyEquivalent:"");sideItem.target=self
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
        showWorkingArea()
        monitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self=self, NSApp.modalWindow == nil, self.window.attachedSheet == nil, self.window.isKeyWindow || self.panel.isKeyWindow || self.metadataPanel?.isKeyWindow == true || self.treePanel?.isKeyWindow == true || self.helpPanel?.isKeyWindow == true || self.photoComparison?.isKeyWindow == true else { return event }
            if event.type != .keyDown {
                if event.window === self.tree.window,
                   self.tree.bounds.contains(self.tree.convert(event.locationInWindow, from: nil)) {
                    self.lastWorkingAreaWasTree = true
                } else if event.window === self.picture.window,
                          self.picture.bounds.contains(self.picture.convert(event.locationInWindow, from: nil)) {
                    self.lastWorkingAreaWasTree = false
                    self.window.makeFirstResponder(self.picture)
                }
                DispatchQueue.main.async { [weak self] in self?.refreshButtons() }
                return event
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
                self.treeMode = 0
                self.treePresentation = FileTreePresentation()
                self.treeNeedsReload = true
                self.setTreeDisplay(1)
                self.setMetadataDisplay(1)
                self.setHelpDisplay(1)
                self.separate = false
                self.hidden = false
                self.hiddenGroups = Self.standardHiddenGroups
                self.rebuildGroups()
                self.layoutTools()
                wrapToolGroups()
                self.treeHostWidth?.constant = 320
                self.syncTree()
                self.tree.scrollRowToVisible(0)
                if self.valid, let year = self.dayURL {
                    self.pathField.stringValue = self.paths[self.index].path.replacingOccurrences(
                        of: year.deletingLastPathComponent().path + "/", with: "")
                }
                _ = fsSnapshot(self.window, "workspace")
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
    func updateViewportReservations() {
        let full=window.styleMask.contains(.fullScreen)
        // A hidden bezel tab view otherwise retains alignment margins.
        helpSide.tabViewType=helpDisplay==1 ? .topTabsBezelBorder:.noTabsNoBorder
        treeHostWidth?.constant=treeDisplay==1 ? 260:(full && treeDisplay==2 ? 300:0)
        metadataWidth?.constant=metadataDisplay==1 || (full && metadataDisplay==2) ? 300:0
        helpWidth?.constant=helpDisplay==1 || (full && helpDisplay==2) ? 300:0
        let available=max(80,window.contentRect(forFrameRect:window.frame).height-180)
        dockHeight?.constant=hidden ? 0:(separate ? (full ? min(available,panel.frame.height+4):0):min(available,toolDocument.frame.height))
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
    func windowShouldClose(_ sender:NSWindow)->Bool { if sender === window && (conversionInProgress || proxyPending || !finishProjectChanges()) {return false}; if sender === helpPanel {setHelpDisplay(0);return false}; if sender === treePanel {setTreeDisplay(0);return false}; if sender === metadataPanel {setMetadataDisplay(0);return false}; if sender === panel { hidden=true; layoutTools(); save(); return false }; if sender === window { photoComparison?.close() }; return true }
    var proxyFolder:URL?
    var proxyToken=UUID()
    var proxyPending=false
    func stopVideo() { proxyToken=UUID();proxyPending=false; if let token=videoEnd { NotificationCenter.default.removeObserver(token); videoEnd=nil }; video.player?.pause(); video.player=nil; currentVideoIndex=nil; if let folder=proxyFolder {try? FileManager.default.removeItem(at:folder);proxyFolder=nil} }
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
    func playAsset(_ asset:AVURLAsset,_ composition:AVMutableVideoComposition?) {let item=AVPlayerItem(asset:asset);item.videoComposition=composition;let player=AVPlayer(playerItem:item); video.player=player; currentVideoIndex=index; picture.isHidden=true; video.isHidden=false; player.actionAtItemEnd = .pause; if let item=player.currentItem { videoEnd=NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in self?.playing=false } }; player.play(); playing=true; label("Video") }
    @objc func toggleTools() { perform("toggle") }
    @objc func detachTools() { perform("detach") }
    @objc func zoomIn() { picture.zoom = min(4,picture.zoom * 1.25) }
    @objc func zoomOut() { picture.zoom = max(1,picture.zoom / 1.25) }
    @objc func resetZoom() { picture.pan = .zero; picture.zoom = 1 }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if conversionInProgress || proxyPending || NSApp.modalWindow != nil || window.attachedSheet != nil {return .terminateCancel}
        guard finishProjectChanges(terminating: true) else { return .terminateCancel }
        save();stopVideo()
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { !conversionInProgress }
    func moveDay(_ delta:Int) {guard valid,let i=directoryStep(paths,visible,index,delta,year:dayURL,themes:knownThemes) else{return};index=i;show()}
    func move(_ delta: Int, keepOnDeparture: Bool = false) {
        let v = visible
        guard !v.isEmpty else { return }
        let next = v[max(0, min(v.count - 1, (navigation.position[index] ?? 0) + delta))]
        if next != index {
            if keepOnDeparture, !keepBeforeBrowsing() { return }
            index = next
            show()
        }
        else if treeDisplay != 0 { syncTree() }
    }
    func show(revealingRejection: URL? = nil) {
        pdfBar.isHidden=true;pdfHeight?.constant=0;pdfCount=0
        if !valid || paths[index].pathExtension.lowercased() != "pdf" {pdfURL=nil;pdfIndex=0}
        syncTree(revealingRejection: revealingRejection)
        updateComparisonButtons()
        updateMetadata()
        refreshButtons()
        if !valid { picture.image=nil; stopVideo(); video.isHidden=true; picture.isHidden=false; window.title="FotoSort"; window.representedURL=nil; pathField.stringValue=""; pathField.toolTip=nil; status.stringValue=fsText("Keine passenden Medien", "No matching media"); return }
        window.title = "FotoSort – " + paths[index].lastPathComponent
        window.representedURL = paths[index]
        pathField.stringValue = paths[index].path
        pathField.toolTip = paths[index].path
        if isVideo && currentVideoIndex == index { return }
        playing=false; resetZoom()
        cache = cache.filter { abs($0.key-index)<=2 }
        picture.image = nil
        stopVideo()
        video.isHidden=true; picture.isHidden=false
        if paths[index].pathExtension.lowercased()=="pdf" {if !showPDF(paths[index]) {label(fsText("PDF nicht lesbar", "PDF unreadable"))};return}
        if isVideo && autoplay { if let im=cache[index] {display(im,"RAM-Cache")} else {request(index)};startVideo(); return }
        if let im=cache[index] { display(im,"RAM-Cache") } else { label(fsText("Lädt …", "Loading …")); request(index) }
        let v=visible; if let pos=navigation.position[index] { for d in [1,-1,2,-2] where v.indices.contains(pos+d) { request(v[pos+d]) } }
    }
    func label(_ text:String) { status.stringValue = viewerStatusNotice ?? "\(reviewStatus(paths[index]).symbol) \(reviewStatus(paths[index]).title) · \(mediaDay(paths[index]).lastPathComponent) · \(fsText("Gesamt","Total")) \((navigation.position[index] ?? 0)+1)/\(visible.count) · \(paths[index].pathExtension.uppercased()) · \(text) · \(fsText("Leertaste","Space")): \(fsText("Aussortieren / zurücklegen","Reject / restore"))" }
    func display(_ im:CGImage,_ text:String) {
        guard valid, video.isHidden else { return }
        picture.image = NSImage(cgImage:im,size:NSSize(width:im.width,height:im.height)); label(text)
    }
    func request(_ i:Int) {
        guard paths.indices.contains(i), cache[i]==nil, !pending.contains(i) else { return }
        pending.insert(i); let url=paths[i]; let size=quality; let gen=generation
        queue.async { [weak self] in
            let start=DispatchTime.now().uptimeNanoseconds
            let im:CGImage? = autoreleasepool {
                if ["mov","mp4","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"].contains(url.pathExtension.lowercased()) {
                    let g=AVAssetImageGenerator(asset:AVURLAsset(url:url)); g.appliesPreferredTrackTransform=true
                    g.maximumSize=CGSize(width:size,height:size)
                    let done=DispatchSemaphore(value:0)
                    var result:CGImage?
                    Task { result = try? await g.image(at:.zero).image; done.signal() }
                    done.wait(); return (result ?? ffmpegFrame(url,maxSize:size)).flatMap{turnedImage($0,imageTurns(url))}
                }
                if url.pathExtension.lowercased()=="pdf" {
                    guard let doc=PDFDocument(url:url), !doc.isLocked, let page=doc.page(at:0) else{return nil}
                    let thumb=page.thumbnail(of:NSSize(width:size,height:size),for:.mediaBox);var rect=CGRect(origin:.zero,size:thumb.size);return thumb.cgImage(forProposedRect:&rect,context:nil,hints:nil).flatMap{turnedImage($0,imageTurns(url))}
                }
                return photoThumbnail(url, maxSize: size)
            }
            let ms=Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
            DispatchQueue.main.async { [weak self] in
                guard let self=self, self.generation==gen else { return }; self.pending.remove(i)
                guard self.valid, let pos=self.navigation.position[i], let current=self.navigation.position[self.index], abs(pos-current)<=2 else { return }
                if let im=im { self.cache[i]=im; if i==self.index && self.paths[i].pathExtension.lowercased() != "pdf" { self.display(im,String(format:fsText("Dekodierung %.1f ms","Decoding %.1f ms"),ms)) } }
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
        let stable=[fsText("Aufnahmedatum der neuen Kopie","Capture date of new copy"):"date",fsText("Sonderverzeichnisse verwalten","Manage theme folders"):"themes",fsText("Fotobuch-Druckqualität","Photo book print quality"):"quality"]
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
