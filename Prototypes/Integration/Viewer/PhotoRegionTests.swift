import AppKit
import ImageIO
import UniformTypeIdentifiers

func photoRegionSelfTest() throws {
    func expect(_ passes: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try passes() else { throw editOutputError(message, message) }
    }
    let fileManager = FileManager.default
    let manifest = Bundle.main.url(forResource: "day", withExtension: "json")!
    let year = URL(fileURLWithPath: try JSONDecoder().decode(String.self, from: Data(contentsOf: manifest)), isDirectory: true)
    let day = year.appendingPathComponent("01-02", isDirectory: true)
    try fileManager.createDirectory(at: day, withIntermediateDirectories: false)
    let file = day.appendingPathComponent("Photo.png")
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 3,
                                   bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                   colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    for y in 0..<3 {
        for x in 0..<4 {
            bitmap.setColor(NSColor(srgbRed: CGFloat(x) / 3, green: CGFloat(y) / 2, blue: 0.4, alpha: 1), atX: x, y: y)
        }
    }
    let original = bitmap.cgImage!
    func write(_ url: URL, type: UTType, tag: Int? = nil, image: CGImage = original) throws {
        let writer = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, image, tag.map { [kCGImagePropertyOrientation: $0] as CFDictionary })
        try expect(CGImageDestinationFinalize(writer), "Write synthetic source image")
    }
    func source(_ url: URL) throws -> PhotoRegionSource {
        let image = CGImageSourceCreateWithURL(url as CFURL, nil)!
        guard let source = PhotoRegionSource(url, image: image, identity: try EditFileIdentity(url)) else {
            throw editOutputError("Expected a single image", "Expected a single image")
        }
        return source
    }
    func color(_ image: CGImage, x: Int, y: Int) -> [CGFloat] {
        let color = NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
        return [color.redComponent, color.greenComponent, color.blueComponent]
    }
    func closeColor(_ a: [CGFloat], _ b: [CGFloat]) -> Bool {
        zip(a, b).allSatisfy { abs($0 - $1) < 0.015 }
    }

    let viewport = CGRect(x: 0, y: 0, width: 140, height: 110)
    let frameSize = fittedMediaSize(CGSize(width: 4, height: 3), in: viewport, zoom: 2)
    let frame = CGRect(x: viewport.midX - frameSize.width / 2 - 20,
                       y: viewport.midY - frameSize.height / 2 + 5, width: frameSize.width, height: frameSize.height)
    let rectangle = PhotoRegion(from: CGPoint(x: frame.minX + frame.width / 4, y: frame.maxY - frame.height / 3),
                                to: CGPoint(x: frame.minX + frame.width * 3 / 4, y: frame.minY), in: frame)!
    try expect(rectangle.pixels(width: 4, height: 3) == CGRect(x: 1, y: 1, width: 2, height: 2),
               "Point-based selection maps exactly through fit, zoom, panning and Retina-independent coordinates")
    let clipped = PhotoRegion(from: CGPoint(x: frame.midX, y: frame.midY),
                              to: CGPoint(x: frame.minX - 10, y: frame.maxY + 10), in: frame)!
    try expect(clipped.fraction == CGRect(x: 0, y: 0, width: 0.5, height: 0.5), "Reverse drag clamps to image edges")

    let orientation: [[(Int, Int)]] = [
        [(0, 0), (1, 0)], [(3, 0), (2, 0)], [(3, 2), (2, 2)], [(0, 2), (1, 2)],
        [(0, 0), (0, 1)], [(0, 2), (0, 1)], [(3, 2), (3, 1)], [(3, 0), (3, 1)],
    ]
    for tag in 1...8 {
        let orientedFile = day.appendingPathComponent("EXIF-\(tag).tiff")
        try write(orientedFile, type: .tiff, tag: tag)
        let size = tag <= 4 ? CGSize(width: 4, height: 3) : CGSize(width: 3, height: 4)
        let bounds = CGRect(origin: .zero, size: size)
        let region = PhotoRegion(from: CGPoint(x: 0, y: size.height),
                                 to: CGPoint(x: 2, y: size.height - 1), in: bounds)!
        let crop = try CroppedPhoto(source(orientedFile), region: region)
        try expect(crop.image.width == 2 && crop.image.height == 1, "EXIF \(tag) uses oriented pixel dimensions")
        for (x, expected) in orientation[tag - 1].enumerated() {
            try expect(closeColor(color(crop.image, x: x, y: 0), color(original, x: expected.0, y: expected.1)),
                       "EXIF \(tag) crop picks the expected source pixel \(x)")
        }
        if tag == 1 {
            try toggleImageMirror(orientedFile, true)
            try setImageTurns(orientedFile, 1)
            let rotated = PhotoRegion(from: CGPoint(x: 0, y: 4), to: CGPoint(x: 1, y: 3),
                                      in: CGRect(x: 0, y: 0, width: 3, height: 4))!
            let crop = try CroppedPhoto(source(orientedFile), region: rotated)
            try expect(closeColor(color(crop.image, x: 0, y: 0), color(original, x: 3, y: 2)),
                       "Legacy rotation and mirror compose with EXIF before cropping")
        }
    }

    let animation = day.appendingPathComponent("Animated.gif")
    let gif = CGImageDestinationCreateWithURL(animation as CFURL, UTType.gif.identifier as CFString, 2, nil)!
    for _ in 0..<2 { CGImageDestinationAddImage(gif, original, nil) }
    try expect(CGImageDestinationFinalize(gif), "Create a multi-frame GIF")
    let multi = CGImageSourceCreateWithURL(animation as CFURL, nil)!
    try expect(PhotoRegionSource(animation, image: multi, identity: try EditFileIdentity(animation)) == nil,
               "Animated images do not offer a region")
    let heic = day.appendingPathComponent("Selection.heic")
    try write(heic, type: .heic)
    let prepared = day.appendingPathComponent("Prepared.png")
    try CroppedPhoto(source(heic), region: rectangle).writePNG(to: prepared)
    try expect(try !CroppedPhoto(source(heic), region: rectangle)
               .prepareReplacementPNG(at: day.appendingPathComponent("HEIC-replacement.png")),
               "HEIC keeps its auxiliary data in the working file and offers only copy")
    let annotated = day.appendingPathComponent("Annotated.png")
    try write(annotated, type: .png, tag: 6)
    try expect(try !CroppedPhoto(source(annotated), region: rectangle)
               .prepareReplacementPNG(at: day.appendingPathComponent("Annotated-replacement.png")),
               "A PNG with metadata that cannot round-trip offers only copy")

    _ = NSApplication.shared
    try write(file, type: .png)
    let originalBytes = try Data(contentsOf: file)
    let captureDate = Date(timeIntervalSince1970: 1_700_000_000)
    try fileManager.setAttributes([.creationDate: captureDate, .modificationDate: captureDate], ofItemAtPath: file.path)
    let fd = try MediaReview.openWorkingFile(file)
    try MediaReview.kept.write(fd)
    close(fd)
    try storeOrigin(file, "2025/01-02")
    let viewer = Viewer([file])
    viewer.mode = ReviewFilter.all.rawValue
    viewer.video.isHidden = true
    let view = viewer.picture
    view.frame = CGRect(x: 0, y: 0, width: 240, height: 220)
    viewer.window.contentView?.addSubview(view)
    viewer.request(0)

    func awaitCondition(_ satisfied: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while !satisfied() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        return satisfied()
    }
    try expect(awaitCondition { view.image != nil }, "Load the picture through its real preview path")

    func drag() {
        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [],
                               timestamp: 0, windowNumber: viewer.window.windowNumber,
                               context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: event(.leftMouseDown, CGPoint(x: 60, y: 50)))
        view.mouseDragged(with: event(.leftMouseDragged, CGPoint(x: 180, y: 170)))
        view.mouseUp(with: event(.leftMouseUp, CGPoint(x: 180, y: 170)))
    }
    func hasCrop(_ menu: NSMenu?) -> Bool {
        menu?.items.contains { $0.action == #selector(Viewer.cropPhotoRegionFromMenu(_:)) } == true
    }
    try expect(!hasCrop(viewer.pictureContext(includeRegion: true)), "No rectangle, no crop menu")
    drag()
    try expect(hasCrop(viewer.pictureContext(includeRegion: true)) && !hasCrop(viewer.pictureContext()),
               "Only the picture context with an active rectangle offers cropping")
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    viewer.copyPhotoRegion(to: pasteboard)
    let copied = pasteboard.data(forType: .png).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    try expect(copied?.width == 2 && copied?.height == 3 && NSImage(pasteboard: pasteboard) != nil,
               "Clipboard contains an interoperable PNG in full-resolution selection pixels")

    func save(_ choices: [NSApplication.ModalResponse]) throws {
        var pending = choices
        var issue: String?
        let timer = Timer(timeInterval: 0.025, repeats: true) { _ in
            guard let window = NSApp.modalWindow else { return }
            if pending.isEmpty { issue = "Unexpected extra dialog: " + window.title }
            NSApp.stopModal(withCode: pending.isEmpty ? .alertSecondButtonReturn : pending.removeFirst())
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        viewer.cropPhotoRegionFromMenu(NSMenuItem())
        try expect(awaitCondition { !viewer.conversionInProgress }, "Crop completes in the viewer")
        try expect(pending.isEmpty && issue == nil, issue ?? "Expected the requested save dialogs")
    }
    try save([.alertSecondButtonReturn])
    try expect(try Data(contentsOf: file) == originalBytes && viewer.paths.count == 1 && view.region != nil,
               "Cancelling does not change the file or discard the rectangle")
    try save([.alertFirstButtonReturn, .alertFirstButtonReturn])
    let copy = day.appendingPathComponent("Photo-crop.png")
    try expect(try Data(contentsOf: file) == originalBytes && fileManager.fileExists(atPath: copy.path),
               "Create copy leaves the input alone")
    try expect(savedOrigin(copy) == "2025/01-02" && MediaReview.read(copy).kept,
               "The crop copy keeps review and origin")

    viewer.selectIndex(viewer.paths.firstIndex(of: file)!)
    viewer.show()
    try expect(awaitCondition { view.image != nil }, "Return to the working file")
    drag()
    let candidate = try CroppedPhoto(source(file), region: view.region!)
    try expect(candidate.prepareReplacementPNG(at: prepared), "A compatible PNG proves metadata and profile preservation")
    try save([.alertThirdButtonReturn, .alertSecondButtonReturn])
    try expect(try Data(contentsOf: file) != originalBytes && MediaReview.read(file).kept &&
               savedOrigin(file) == "2025/01-02", "Replacing keeps the working path, review and origin")
    let dates = try fileManager.attributesOfItem(atPath: file.path)
    try expect(dates[.creationDate] as? Date == captureDate && dates[.modificationDate] as? Date == captureDate,
               "Replacing preserves filesystem dates")
    try viewer.flushProjectChanges()
    let project = try PhotoYearProject.read(in: year)
    let backup = project?.reviewBackup(for: file, in: year)
    let replacedFD = try MediaReview.openWorkingFile(file)
    defer { close(replacedFD) }
    try expect(backup?.flags(in: replacedFD).kept == true, "The portable backup matches the replaced bytes")
    print("PHOTO REGION SELFTEST PASS")
}
