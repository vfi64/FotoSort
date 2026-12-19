import Foundation
import Darwin
import CryptoKit
import ImageIO

struct ExportEntry { let source: URL; let relative: String; let bytes: Int64; let unreviewed: Bool }
struct ExportPlan {
    let root: URL; let destination: URL; let entries: [ExportEntry]; let omitted: Int
    var bytes: Int64 { entries.reduce(0) { $0 + $1.bytes } }
}
final class ExportCancellation {
    private let lock = NSLock(); private var stopped = false
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
}
enum PhotoExport {
    static func problem(_ de: String, _ en: String) -> NSError { NSError(domain: "FotoSort.Export", code: 1, userInfo: [NSLocalizedDescriptionKey: fsText(de,en)]) }
    static func overlaps(_ a: URL, _ b: URL) -> Bool { a.path == b.path || a.path.hasPrefix(b.path == "/" ? "/" : b.path+"/") || b.path.hasPrefix(a.path == "/" ? "/" : a.path+"/") }
    static func ready(_ u: URL) -> Bool { ["jpg","jpeg","png","heic","mp4"].contains(u.pathExtension.lowercased()) }
    static func absent(_ u: URL) -> Bool { var s = stat(); return lstat(u.path,&s) != 0 && errno == ENOENT }
    static func plan(root: URL, archive: URL, work: URL, parent: URL, format: Int = 0, selection: ReviewFilter = .all, period: CapturePeriod? = nil) throws -> ExportPlan {
        guard let r = canonicalExisting(root), let a = canonicalExisting(archive), let w = canonicalExisting(work), let p = canonicalExisting(parent), r.path == root.standardizedFileURL.path, p.path == parent.standardizedFileURL.path, !overlaps(p,a), !overlaps(p,w), (0...2).contains(format) else { throw problem("Unsichere oder überlappende Pfade", "Unsafe or overlapping paths") }
        let destination = p.appendingPathComponent("FotoSort-"+r.lastPathComponent)
        guard absent(destination) else { throw problem("Exportordner existiert bereits. Anderen Zielordner wählen.", "Export folder already exists. Choose another destination.") }
        let files: [URL]
        if let period {
            guard (try? CapturePeriod.read(in: r)) == period else { throw problem("Zeitraumprojekt stimmt nicht mit dem Ziel überein", "The date-range project does not match the destination") }
            files = try period.years.flatMap { try yearMedia(r.appendingPathComponent(String($0)), period: period) }
        } else { files = try yearMedia(r) }
        var entries = [ExportEntry](); var names = Set<String>()
        var directoryClaims = [String: String]()
        var periodNames = [String: String]()
        var statesByYear: [URL: PhotoYearProject] = [:]
        func state(for year: URL) throws -> PhotoYearProject {
            if let state = statesByYear[year] { return state }
            let state = try PhotoYearProject.read(in: year) ?? PhotoYearProject(themes: locallyKnownThemes)
            statesByYear[year] = state
            return state
        }
        for raw in files {
            let u = URL(fileURLWithPath: raw.path).standardizedFileURL
            let rootPath = (r.path as NSString).standardizingPath
            let mediaPath = (u.path as NSString).standardizingPath
            let prefix = rootPath == "/" ? "/" : rootPath + "/"
            if (format == 1 && !ready(u)) || (format == 2 && ready(u)) { continue }
            guard mediaPath.hasPrefix(prefix), let resolved = canonicalExisting(u), (resolved.path as NSString).standardizingPath == mediaPath, try u.resourceValues(forKeys:[.isSymbolicLinkKey,.isRegularFileKey]).isSymbolicLink != true, try u.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else { throw problem("Unsicherer Medienpfad (Pfadgrenze oder Dateityp)", "Unsafe media path (boundary or file type)") }
            var components = String(mediaPath.dropFirst(prefix.count)).split(separator: "/").map(String.init)
            let areaIndex = period == nil ? 0 : 1
            guard components.indices.contains(areaIndex) else { continue }
            let year = period == nil ? r : r.appendingPathComponent(components[0], isDirectory: true)
            let project = try state(for: year)
            let flags = MediaReview.read(u, backup: project.reviewBackup(for: u, in: year))
            guard selection.contains(u, flags: flags) else { continue }
            if components.count > areaIndex + 1 {
                let area = year.appendingPathComponent(components[areaIndex], isDirectory: true)
                var output = components[areaIndex]
                if let resolved = periodNames[area.path] {
                    output = resolved
                } else {
                    switch yearFolderKind(area, in: year, themes: project.themes) {
                    case .period:
                        let days = groupedDayFolders(area, in: year, themes: project.themes).compactMap {
                            dateKey($0.lastPathComponent, year: year.lastPathComponent)
                        }
                        output = periodTitle(area, days: days, connector: fsText("bis", "until"))
                    case .theme:
                        output = themeFolder(themeDisplayName(area.lastPathComponent), in: year).lastPathComponent
                    case .day, .system: break
                    }
                    periodNames[area.path] = output
                }
                let folderKey = workNameKey((Array(components.prefix(areaIndex)) + [output]).joined(separator: "/"))
                guard output.utf8.count <= 255, directoryClaims[folderKey].map({ $0 == area.path }) ?? true else {
                    throw problem("Namenskonflikt oder zu langer Ordnername im Export: " + output,
                                  "Conflicting or too long export folder name: " + output)
                }
                directoryClaims[folderKey] = area.path
                components[areaIndex] = output
            }
            let rel = components.joined(separator: "/")
            let key = workNameKey(rel)
            guard names.insert(key).inserted, let size = try u.resourceValues(forKeys:[.fileSizeKey]).fileSize else { throw problem("Namenskonflikt oder fehlende Dateigröße", "Name conflict or missing file size") }
            entries.append(ExportEntry(source:u,relative:rel,bytes:Int64(size),unreviewed: ReviewStatus.forFile(u, flags: flags) == .unreviewed))
        }
        return ExportPlan(root:r,destination:destination,entries:entries,omitted:files.count-entries.count)
    }
    static func digest(_ u: URL, _ cancel: ExportCancellation) throws -> SHA256.Digest {
        let fd = open(u.path,O_RDONLY|O_NOFOLLOW); guard fd >= 0 else { throw problem("Datei nicht lesbar", "File unreadable") }
        let h = FileHandle(fileDescriptor:fd,closeOnDealloc:true); defer { try? h.close() }; var hash = SHA256()
        while true { if cancel.cancelled { throw problem("Abgebrochen", "Cancelled") }; let data = try h.read(upToCount:1024*1024) ?? Data(); if data.isEmpty { break }; hash.update(data:data) }
        return hash.finalize()
    }
    static func execute(_ plan: ExportPlan, cancel: ExportCancellation, progress: (Int)->Void) throws {
        let fm = FileManager.default; let parent = plan.destination.deletingLastPathComponent()
        guard !plan.entries.isEmpty, canonicalExisting(parent)?.path == parent.path, absent(plan.destination) else { throw problem("Kein Export möglich oder Zielkonflikt", "No export possible or destination conflict") }
        let stage = parent.appendingPathComponent(".fotosort-export-"+UUID().uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var published = false; defer { if !published { try? fm.removeItem(at:stage) } }
        for (i,e) in plan.entries.enumerated() {
            guard !cancel.cancelled, canonicalExisting(e.source)?.path == e.source.path, try e.source.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]).isRegularFile == true, try e.source.resourceValues(forKeys:[.fileSizeKey]).fileSize.map(Int64.init) == e.bytes else { throw problem("Abbruch oder geänderte Quelle", "Cancelled or source changed") }
            let out = stage.appendingPathComponent(e.relative); try fm.createDirectory(at:out.deletingLastPathComponent(),withIntermediateDirectories:true)
            guard absent(out) else { throw problem("Namenskonflikt", "Name conflict") }
            let before = try digest(e.source,cancel); try fm.copyItem(at:e.source,to:out)
            guard try digest(out,cancel) == before, try digest(e.source,cancel) == before else { throw problem("SHA-256-Prüfung fehlgeschlagen", "SHA-256 verification failed") }
            progress(i+1)
        }
        guard !cancel.cancelled, canonicalExisting(parent)?.path == parent.path, renamex_np(stage.path,plan.destination.path,UInt32(RENAME_EXCL)) == 0 else { throw problem("Abbruch oder Zielkonflikt; nichts überschrieben", "Cancelled or destination conflict; nothing overwritten") }
        published = true
    }
}

func exportSelfTest() throws {
    let fm=FileManager.default;let base=fm.temporaryDirectory.appendingPathComponent("FotoSort-export-test-"+UUID().uuidString)
    try fm.createDirectory(at:base,withIntermediateDirectories:false);defer{try? fm.removeItem(at:base)}
    let b=canonicalExisting(base)!;let archive=b.appendingPathComponent("archive"),work=b.appendingPathComponent("work"),parent=b.appendingPathComponent("out"),root=work.appendingPathComponent("2020"),day=root.appendingPathComponent("01-02"),red=day.appendingPathComponent("aussortiert")
    for u in [archive,parent,red] {try fm.createDirectory(at:u,withIntermediateDirectories:true)}
    let data=Data("synthetic export fixture".utf8);let original=day.appendingPathComponent("a.jpg")
    for u in [day.appendingPathComponent("b.pdf"),red.appendingPathComponent("c.png"),day.appendingPathComponent(".hidden.jpg")] {try data.write(to:u)}
    let bitmap = CGContext(data: nil, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    bitmap.setFillColor(red: 0.1, green: 0.4, blue: 0.7, alpha: 1)
    bitmap.fill(CGRect(x: 0, y: 0, width: 16, height: 8))
    let jpeg = CGImageDestinationCreateWithURL(original as CFURL, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(jpeg, bitmap.makeImage()!, [kCGImagePropertyOrientation: 5] as CFDictionary)
    guard CGImageDestinationFinalize(jpeg) else { throw PhotoExport.problem("JPEG-Testbild fehlt", "Failed to make JPEG fixture") }
    let photoBytes = try Data(contentsOf: original)
    try fm.createSymbolicLink(at:day.appendingPathComponent("link.jpg"),withDestinationURL:original)
    func require(_ ok:Bool, _ label:String)throws {if !ok {throw PhotoExport.problem("Exporttest: "+label,"Export test: "+label)}}
    print("EXPORT FIXTURE root=\(root.path.debugDescription) canonical=\(String(describing: canonicalExisting(root)?.path))")
    for u in try yearMedia(root) { print("EXPORT FIXTURE media=\(u.path.debugDescription) canonical=\(String(describing: canonicalExisting(u)?.path))") }
    func flags(_ flags: MediaReview, at url: URL) throws {
        let fd = try MediaReview.openWorkingFile(url)
        defer { close(fd) }
        try flags.write(fd)
    }
    try flags([.kept, .bookmarked], at: original)
    try flags(.bookmarked, at: day.appendingPathComponent("b.pdf"))
    let counts = [[3,1,1,1,2], [2,1,1,0,1], [1,0,0,1,1]]
    for (format, expected) in counts.enumerated() {
        for (index, count) in expected.enumerated() {
            let selection = ReviewFilter(rawValue: index)!
            let plan = try PhotoExport.plan(root:root,archive:archive,work:work,parent:parent,format:format,selection:selection)
            try require(plan.entries.count == count, "filter \(format) / \(selection)")
        }
    }
    let originalFD = try MediaReview.openWorkingFile(original)
    let decision = try MediaReviewBackup([.kept, .bookmarked], fd: originalFD)
    close(originalFD)
    _ = try PhotoYearProject.update(in: root, initial: PhotoYearProject()) {
        $0.reviews = ["01-02/a.jpg": decision]
    }
    let withoutAttributes = day.appendingPathComponent(".without-attributes")
    try photoBytes.write(to: withoutAttributes)
    try require(rename(withoutAttributes.path, original.path) == 0, "replace the fixture without xattrs")
    try require(MediaReview.read(original).isEmpty, "export fixture has no review attribute")
    let book = try PhotoExport.plan(root: root, archive: archive, work: work, parent: parent, selection: .photoBook)
    try require(book.entries.count == 2 && book.entries.filter { $0.unreviewed }.count == 1
                && book.entries.allSatisfy { !$0.source.pathComponents.contains("aussortiert") },
                "photo book export excludes rejected and counts unreviewed independently of legacy bookmarks")
    let restored = try PhotoExport.plan(root: root, archive: archive, work: work, parent: parent, selection: .kept)
    try require(restored.entries.map(\.source) == [original], "export keeps decisions from the portable project")
    let p=try PhotoExport.plan(root:root,archive:archive,work:work,parent:parent,format:1,selection:.bookmarked)
    let c=ExportCancellation();c.cancel();var refused=false;do{try PhotoExport.execute(p,cancel:c){_ in}}catch{refused=true};try require(refused && PhotoExport.absent(p.destination),"cancellation")
    try PhotoExport.execute(p,cancel:ExportCancellation()){_ in}
    let export = p.destination.appendingPathComponent("01-02/a.jpg")
    let copied = try Data(contentsOf: export), unchanged = try Data(contentsOf: original)
    try require(copied == photoBytes && unchanged == photoBytes, "copy and original")
    let exportedImage = CGImageSourceCreateWithURL(export as CFURL, nil)!
    let properties = CGImageSourceCopyPropertiesAtIndex(exportedImage, 0, nil) as? [CFString: Any]
    try require(properties?[kCGImagePropertyOrientation] as? Int == 5, "export retains rotation and mirroring")
    refused=false;do{_ = try PhotoExport.plan(root:root,archive:archive,work:work,parent:parent,format:1,selection:.bookmarked)}catch{refused=true};try require(refused,"conflict or overlap")
    refused=false;do{_ = try PhotoExport.plan(root:root,archive:archive,work:work,parent:work,format:1,selection:.bookmarked)}catch{refused=true};try require(refused,"conflict or overlap")
    let trip = root.appendingPathComponent("Sommerreise")
    let first = trip.appendingPathComponent("07-02-Ausflug")
    let last = trip.appendingPathComponent("07-06")
    for folder in [first, last] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
    try data.write(to: first.appendingPathComponent("Reise.jpg"))
    let secondExport = b.appendingPathComponent("second")
    try fm.createDirectory(at: secondExport, withIntermediateDirectories: false)
    let theme = root.appendingPathComponent("SD-Sommerreise")
    let legacyTheme = root.appendingPathComponent("Familie")
    let singleDay = root.appendingPathComponent("08-01-bis-08-03-Alt/08-02")
    for folder in [theme, legacyTheme, singleDay] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
    try data.write(to: theme.appendingPathComponent("Thema.jpg"))
    try data.write(to: legacyTheme.appendingPathComponent("Familie.jpg"))
    try data.write(to: singleDay.appendingPathComponent("Tag.jpg"))
    _ = try PhotoYearProject.update(in: root) { $0.themes.insert("Familie") }
    let range = try PhotoExport.plan(root: root, archive: archive, work: work, parent: secondExport, format: 1)
    let exportedPaths = Set(range.entries.map(\.relative))
    let connector = fsText("bis", "until")
    try require(exportedPaths.contains("07-02-\(connector)-07-06-Sommerreise/07-02-Ausflug/Reise.jpg"),
                "dated export folder uses first and last day, including an empty day")
    try require(exportedPaths.contains("SD-Sommerreise/Thema.jpg") && exportedPaths.contains("SD-Familie/Familie.jpg"),
                "prefixed and legacy theme folders retain a distinct export name")
    try require(exportedPaths.contains("08-02-Alt/08-02/Tag.jpg"), "single-day period replaces the old range prefix")
    let conflict = root.appendingPathComponent("SD-Familie")
    try fm.createDirectory(at: conflict, withIntermediateDirectories: true)
    try data.write(to: conflict.appendingPathComponent("Anderes.jpg"))
    refused = false
    do { _ = try PhotoExport.plan(root: root, archive: archive, work: work, parent: secondExport, format: 1) }
    catch { refused = error.localizedDescription.contains("SD-Familie") }
    try require(refused, "reject a legacy/prefixed theme collision during export planning")
    print("EXPORT SELFTEST PASS: fifteen combinations, symlink, hidden, cancellation, copy, original, conflict, overlap")
}
