import AppKit
import CoreImage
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
    func write(_ url: URL, type: UTType, tag: Int? = nil, image: CGImage = original, capture: String? = nil) throws {
        let writer = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        var metadata: [CFString: Any] = [:]
        if let tag { metadata[kCGImagePropertyOrientation] = tag }
        if let capture { metadata[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: capture] }
        CGImageDestinationAddImage(writer, image, metadata as CFDictionary)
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
        let crop = try EditedPhoto(source(orientedFile), region: region)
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
            let crop = try EditedPhoto(source(orientedFile), region: rotated)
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
    try EditedPhoto(source(heic), region: rectangle).writeCopy(to: prepared, format: .png)
    try expect(try !EditedPhoto(source(heic), region: rectangle)
               .prepareReplacementPNG(at: day.appendingPathComponent("HEIC-replacement.png")),
               "HEIC keeps its auxiliary data in the working file and offers only copy")
    let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    let colorSource = CGContext(data: nil, width: 96, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                space: p3, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    colorSource.setFillColor(red: 0.8, green: 0.2, blue: 0.6, alpha: 1)
    colorSource.fill(CGRect(x: 0, y: 0, width: 96, height: 64))
    let datedImage = colorSource.makeImage()!
    let stamp = "2026:03:14 15:09:26"
    let formatSources: [(UTType, String, [PhotoCopyFormat])] = [
        (.jpeg, "jpg", [.jpeg, .heic]), (.heic, "heic", [.heic, .jpeg]), (.png, "png", [.png]),
        (.tiff, "tiff", [.png]),
    ]
    for (type, suffix, formats) in formatSources {
        let input = day.appendingPathComponent("Format.\(suffix)")
        try write(input, type: type, tag: 6, image: datedImage, capture: stamp)
        try expect(PhotoCopyFormat.choices(for: input) == formats, "Offer the formats for the current target")
        let crop = try EditedPhoto(source(input), region: rectangle)
        for format in formats {
            let output = day.appendingPathComponent("From-\(suffix).\(format.type.preferredFilenameExtension!)")
            do { try crop.writeCopy(to: output, format: format) }
            catch { throw editOutputError("From \(suffix) to \(format): \(error)", "From \(suffix) to \(format): \(error)") }
            let copy = CGImageSourceCreateWithURL(output as CFURL, nil)!
            let props = CGImageSourceCopyPropertiesAtIndex(copy, 0, nil) as! [CFString: Any]
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
            try expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == stamp &&
                       props[kCGImagePropertyPixelWidth] as? Int == crop.image.width &&
                       props[kCGImagePropertyPixelHeight] as? Int == crop.image.height &&
                       (props[kCGImagePropertyOrientation] as? Int ?? 1) == 1,
                       "Format conversion keeps oriented dimensions and EXIF capture time")
        }
    }

    var placement = PhotoPlacement(center: CGPoint(x: 3, y: 2), size: CGSize(width: 4, height: 2))
    let corner = CGPoint(x: 5, y: 3)
    let movedCorner = CGPoint(x: 7, y: 6)
    let resized = placement.changing(.resize(x: 1, y: 1), from: corner, to: movedCorner, proportional: false)
    try expect(resized.size == CGSize(width: 6, height: 5) && resized.point(x: -3, y: -2.5) == CGPoint(x: 1, y: 1),
               "Free resize keeps the opposite corner fixed")
    let scaled = placement.changing(.resize(x: 1, y: 1), from: corner, to: movedCorner, proportional: true)
    try expect(scaled.size.width == 2 * scaled.size.height, "Shift preserves the original proportions")
    placement = placement.changing(.rotate, from: CGPoint(x: 6, y: 2), to: CGPoint(x: 3, y: 5), proportional: false)
    try expect(abs(placement.angle - .pi / 2) < 0.001 && placement.center == CGPoint(x: 3, y: 2),
               "Rotation keeps the center fixed")
    let moved = placement.changing(.move, from: .zero, to: CGPoint(x: -2, y: 1), proportional: false)
    try expect(moved.center == CGPoint(x: 1, y: 3) && moved.angle == placement.angle, "Moving preserves rotation")

    let annotated = day.appendingPathComponent("Annotated.png")
    try write(annotated, type: .png, tag: 6)
    try expect(try !EditedPhoto(source(annotated), region: rectangle)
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
    let pasteTitle = fsText("Bild einfügen", "Paste Image")
    try expect(viewer.pictureContext(includeRegion: true)?.items.contains { $0.title == pasteTitle } == true,
               "The still-image menu contains a pixel-paste command before drawing a rectangle")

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

    func formatPicker(in view: NSView) -> NSPopUpButton? {
        if let picker = view as? NSPopUpButton { return picker }
        return view.subviews.lazy.compactMap { formatPicker(in: $0) }.first
    }

    func save(_ choices: [NSApplication.ModalResponse], format: PhotoCopyFormat? = nil,
              action: (() -> Void)? = nil, line: UInt = #line) throws {
        var pending = choices
        var issue: String?
        var picked = false
        let timer = Timer(timeInterval: 0.025, repeats: true) { _ in
            guard let window = NSApp.modalWindow else { return }
            if pending.isEmpty { issue = "Unexpected extra dialog: " + window.title }
            if let format, let content = window.contentView, let picker = formatPicker(in: content) {
                picked = picker.itemTitles.contains(format.title) && picker.numberOfItems == 2
                picker.selectItem(withTitle: format.title)
                picker.sendAction(picker.action, to: picker.target)
            }
            NSApp.stopModal(withCode: pending.isEmpty ? .alertSecondButtonReturn : pending.removeFirst())
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        if let action { action() } else { viewer.savePhotoSession() }
        try expect(awaitCondition { !viewer.conversionInProgress }, "The photo edit completes in the viewer")
        try expect(pending.isEmpty && issue == nil && (format == nil || picked),
                   issue ?? "Expected save dialogs and format choice at line \(line). Remaining dialogs: \(pending.count)")
    }
    viewer.cropPhotoRegionFromMenu(NSMenuItem())
    try expect(try Data(contentsOf: file) == originalBytes && viewer.photoSession?.hasChanges == true,
               "Cropping starts an in-memory session")
    try save([.alertSecondButtonReturn])
    try expect(try Data(contentsOf: file) == originalBytes && viewer.paths.count == 1 && viewer.photoSession?.hasChanges == true,
               "Cancelling save retains the in-memory crop")
    try save([.alertFirstButtonReturn, .alertFirstButtonReturn])
    let copy = day.appendingPathComponent("Photo-edit.png")
    try expect(try Data(contentsOf: file) == originalBytes && fileManager.fileExists(atPath: copy.path),
               "Create copy leaves the input alone")
    try expect(savedOrigin(copy) == "2025/01-02" && MediaReview.read(copy).kept,
               "The crop copy keeps review and origin")

    viewer.selectIndex(viewer.paths.firstIndex(of: file)!)
    viewer.show()
    try expect(awaitCondition { view.image != nil }, "Return to the working file")
    drag()
    let candidate = try EditedPhoto(source(file), region: view.region!)
    try expect(candidate.prepareReplacementPNG(at: prepared), "A compatible PNG proves metadata and profile preservation")
    viewer.cropPhotoRegionFromMenu(NSMenuItem())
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
    try expect(awaitCondition { view.image != nil && view.regionSource?.url == file }, "Load the replaced image")
    viewer.beginPhotoPaste(from: pasteboard)
    try expect(view.photoPaste?.source.url == file && view.photoPaste?.imageSize == CGSize(width: 2, height: 3),
               "The full clipboard pixel region can be placed into the same photo")
    var largePaste = view.photoPaste!
    largePaste.placement.size = CGSize(width: 100, height: 100)
    let gripX = largePaste.placement.center.applying(view.imageToView(largePaste.source.pixelSize)).x
    guard case .rotate? = view.pasteHandle(at: CGPoint(x: gripX, y: view.bounds.maxY - 24), in: largePaste) else {
        throw editOutputError("An oversized paste must keep the rotation handle reachable",
                              "An oversized paste must keep the rotation handle reachable")
    }
    func press(_ code: UInt16, _ characters: String, flags: NSEvent.ModifierFlags = []) -> Bool {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                     windowNumber: viewer.window.windowNumber, context: nil,
                                     characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        return viewer.handleViewerKey(event, responder: view) == nil
    }
    let center = view.photoPaste!.placement.center
    try expect(press(123, "\u{f702}") && view.photoPaste?.placement.center.x == center.x - 1,
               "Left nudges the floating image one image pixel")
    try expect(press(124, "\u{f703}", flags: .shift) && view.photoPaste?.placement.center.x == center.x + 9,
               "Shift-Right nudges the floating image ten image pixels")
    try expect(press(125, "\u{f701}", flags: .shift) && view.photoPaste?.placement.center.y == center.y - 10,
               "Shift-Down nudges the floating image ten image pixels")
    try expect(press(53, "\u{1b}") && view.photoPaste == nil,
               "Escape clears the floating image through the normal key handler")
    viewer.selectIndex(viewer.paths.firstIndex(of: copy)!)
    viewer.show()
    try expect(awaitCondition { view.image != nil && view.regionSource?.url == copy }, "Load the other image")
    viewer.beginPhotoPaste(from: pasteboard)
    try save([.alertFirstButtonReturn]) { viewer.selectTreeRows([.file(file)], anchor: .file(file), preview: .file(file)) }
    try expect(view.photoPaste?.source.url == copy && viewer.paths[viewer.index] == copy,
               "Cancelling a photo switch keeps the same target and placement")
    view.photoPaste?.placement.size = CGSize(width: 0.75, height: 0.75)
    let clickedPaste = view.photoPaste!
    let inside = clickedPaste.placement.center.applying(view.imageToView(clickedPaste.source.pixelSize))
    let outside = CGPoint(x: view.imageFrame.minX + view.imageFrame.width * 0.1,
                          y: view.imageFrame.minY + view.imageFrame.height * 0.1)
    try expect(view.pasteHandle(at: outside, in: clickedPaste) == nil, "Fixture click is outside the paste and its handles")
    func click(_ point: CGPoint, flags: NSEvent.ModifierFlags = []) {
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: flags,
                               timestamp: 0, windowNumber: viewer.window.windowNumber, context: nil,
                               eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: event(.leftMouseDown))
        view.mouseUp(with: event(.leftMouseUp))
    }
    click(inside)
    try expect(view.photoPaste != nil && viewer.photoSession == nil,
               "Clicking the floating image leaves it available for placement")
    click(outside, flags: .option)
    try expect(view.photoPaste != nil && viewer.photoSession == nil,
               "Option-click outside keeps the layer floating for panning")
    let beforePlacement = try Data(contentsOf: copy)
    click(outside)
    try expect(try view.photoPaste == nil && viewer.photoSession?.hasChanges == true &&
               Data(contentsOf: copy) == beforePlacement,
               "Clicking outside places the layer without saving the working file")
    try save([.alertSecondButtonReturn])
    try expect(viewer.photoSession?.source.url == copy, "Cancelling save keeps the placed image")
    try save([.alertFirstButtonReturn, .alertFirstButtonReturn])
    let pasted = day.appendingPathComponent("Photo-edit-edit.png")
    try expect(view.photoPaste == nil && fileManager.fileExists(atPath: pasted.path) &&
               savedOrigin(pasted) == "2025/01-02" && MediaReview.read(pasted).kept,
               "Pasting into another photo saves a single copy and preserves origin and review")

    let jpeg = day.appendingPathComponent("Format.jpg")
    viewer.paths.append(jpeg)
    viewer.selectIndex(viewer.paths.count - 1)
    viewer.show()
    try expect(awaitCondition { view.image != nil && view.regionSource?.url == jpeg }, "Load a JPEG target")
    let jpegBytes = try Data(contentsOf: jpeg)
    viewer.beginPhotoPaste(from: pasteboard)
    try expect(press(36, "\r") && view.photoPaste == nil && viewer.photoSession?.hasChanges == true,
               "Return places the floating image inside the session")
    try save([.alertFirstButtonReturn, .alertFirstButtonReturn], format: .heic)
    let chosenCopy = day.appendingPathComponent("Format-edit.heic")
    let otherFormat = day.appendingPathComponent("Format-edit.jpg")
    try expect(fileManager.fileExists(atPath: chosenCopy.path) && !fileManager.fileExists(atPath: otherFormat.path) &&
               Data(contentsOf: jpeg) == jpegBytes, "Choosing the alternate format writes exactly one copy")

    let greenSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let patch = CGContext(data: nil, width: 3, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                          space: greenSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    patch.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
    patch.fill(CGRect(x: 0, y: 0, width: 3, height: 3))
    let clippedLayer = PhotoPaste(source: try source(file), image: patch.makeImage()!, anchor: CGPoint(x: 1, y: 1))
    let clippedResult = try EditedPhoto(.paste(clippedLayer))
    let unchanged = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
    try expect(clippedResult.image.width == unchanged.width && clippedResult.image.height == unchanged.height,
               "An overhanging layer keeps the original canvas dimensions")
    let cornerColor = color(clippedResult.image, x: clippedResult.image.width - 1, y: clippedResult.image.height - 1)
    try expect(cornerColor[1] > 0.8 && cornerColor[0] < 0.2 && cornerColor[2] < 0.2,
               "The layer colours the bottom-right pixel: \(cornerColor)")
    try expect(closeColor(color(clippedResult.image, x: 0, y: 0), color(unchanged, x: 0, y: 0)),
               "Pixels outside the placement are unchanged")

    // Fill uses actual pixels and four-way connectivity, with independent tolerance and smoothing.
    let strip = CGContext(data: nil, width: 5, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                          space: greenSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for (x, level) in [0.2, 0.2, 0.4, 0.9, 0.2].enumerated() {
        strip.setFillColor(red: level, green: level, blue: level, alpha: 1)
        strip.fill(CGRect(x: x, y: 0, width: 1, height: 1))
    }
    let stripImage = strip.makeImage()!
    let exact = photoFillMask(stripImage, x: 0, y: 0, options: .init(tolerance: 0, contiguous: true, smooth: false))!
    let broad = photoFillMask(stripImage, x: 0, y: 0, options: .init(tolerance: 30, contiguous: true, smooth: false))!
    let allSimilar = photoFillMask(stripImage, x: 0, y: 0, options: .init(tolerance: 0, contiguous: false, smooth: false))!
    let smooth = photoFillMask(stripImage, x: 0, y: 0, options: .init(tolerance: 0, contiguous: true, smooth: true))!
    try expect(exact.value(1, 0) == 255 && exact.value(2, 0) == 0 && exact.value(4, 0) == 0 &&
               broad.value(2, 0) == 255 && broad.value(4, 0) == 0 && allSimilar.value(4, 0) == 255 &&
               smooth.value(2, 0) > 0 && smooth.value(2, 0) < 255, "Bucket tolerance, connectivity and smoothing")
    let alphaSource = day.appendingPathComponent("Transparent.png")
    try write(alphaSource, type: .png, image: colorSource.makeImage()!)
    let originalAlphaSource = try Data(contentsOf: alphaSource)
    let working = try PhotoEditSession(source(alphaSource))
    let selected = PhotoMask(width: 96, height: 64, rect: CGRect(x: 0, y: 0, width: 40, height: 20))
    let inverse = selected.inverted()
    try expect(inverse.value(0, 0) == 0 && inverse.value(40, 0) == 255 &&
               inverse.value(0, 20) == 255, "Invert selects the complement of the rectangle")
    let layer1 = PhotoPaste(source: working.source, image: patch.makeImage()!, anchor: CGPoint(x: 3, y: 55))
    let layer2 = PhotoPaste(source: working.source, image: patch.makeImage()!, anchor: CGPoint(x: 13, y: 52))
    try expect(try working.paste(layer1) && working.paste(layer2), "Place two separate floating images")
    try expect(try working.history(undo: true) && working.history(undo: true) && !working.hasChanges,
               "Two undos return to the original revision")
    try expect(try working.history(undo: false) && working.history(undo: false) && working.hasChanges,
               "Two redos restore the pasted edits")
    try PhotoEditSession.copy(selected, from: working.image(), to: pasteboard)
    let cut = try PhotoClipboard.image(from: pasteboard)
    try expect(cut.width == 40 && cut.height == 20 && !PhotoEditSession.hasTransparency(cut),
               "Cut copies the original pixels to the clipboard")
    try expect(try working.fill(selected, color: nil), "Cut makes the selected pixels transparent")
    let transparent = try working.image()
    let topPixel = NSBitmapImageRep(cgImage: transparent).colorAt(x: 11, y: 12)!
    let lowerPixel = NSBitmapImageRep(cgImage: transparent).colorAt(x: 53, y: 42)!
    try expect(topPixel.alphaComponent < 0.01 && lowerPixel.alphaComponent > 0.99,
               "Transparent editing affects only the selected rectangle")
    let edited = try EditedPhoto(.session(working.source, transparent))
    try expect(edited.copyFormats == [.png, .heic, .jpeg], "Transparent edit offers verified alpha formats and explicit JPEG flattening")
    for format in edited.copyFormats {
        let output = day.appendingPathComponent("Alpha-\(format.rawValue).\(format.fileExtension(for: alphaSource))")
        try edited.writeCopy(to: output, format: format)
        let image = CGImageSourceCreateWithURL(output as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }!
        let pixel = NSBitmapImageRep(cgImage: image).colorAt(x: 11, y: 12)!.usingColorSpace(.sRGB)!
        try expect(format == .jpeg ? pixel.redComponent > 0.95 && pixel.greenComponent > 0.95 && pixel.blueComponent > 0.95
                                   : pixel.alphaComponent < 0.06, "Output uses the expected transparency or white background: \(format.title)")
    }
    try expect(try Data(contentsOf: alphaSource) == originalAlphaSource, "Regional edits and format copies leave the source intact")

    guard let fixture = Bundle.main.url(forResource: "redeye-synthetic", withExtension: "png"),
          let portraitSource = CGImageSourceCreateWithURL(fixture as CFURL, nil),
          let portrait = CGImageSourceCreateImageAtIndex(portraitSource, 0, nil),
          let foreground = try PhotoForeground(portrait), let mask = try foreground.mask(),
          let clicked = try foreground.mask(at: CGPoint(x: 768, y: 450)) else {
        throw editOutputError("Vision found no subject in the synthetic portrait.", "Vision found no subject in the synthetic portrait.")
    }
    try expect(mask.value(768, 450) > 220 && clicked.value(768, 450) > 220 && mask.value(25, 30) < 30,
               "Vision selects the synthetic portrait and omits the far background")
    print("PHOTO SESSION PASS mask, fill, cut, placement history, PNG/HEIC alpha, JPEG white, Vision portrait")
    print("PHOTO REGION SELFTEST PASS")
}
