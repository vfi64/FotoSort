import AppKit
import CoreVideo
import ImageIO
import PDFKit
import UniformTypeIdentifiers

func photoOrientationSelfTest(videoFixture: URL? = nil) throws {
    func check(_ passes: Bool, _ message: String) throws {
        guard passes else { throw editOutputError(message, message) }
    }
    let app = NSApplication.shared
    let day = try JSONDecoder().decode(String.self, from: Data(contentsOf: Bundle.main.url(forResource: "day", withExtension: "json")!))
    let source = try JSONDecoder().decode(String.self, from: Data(contentsOf: Bundle.main.url(forResource: "source", withExtension: "json")!))
    let folder = URL(fileURLWithPath: day, isDirectory: true).appendingPathComponent("01-02", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let bitmap = CGContext(data: nil, width: 48, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for (i, shade) in [0.08, 0.30, 0.60, 0.90].enumerated() {
        bitmap.setFillColor(red: shade, green: shade, blue: shade, alpha: 1)
        bitmap.fill(CGRect(x: i % 2 * 24, y: i / 2 * 16, width: 24, height: 16))
    }
    let date = "2024:01:02 11:22:33"
    func make(_ name: String, _ type: UTType, withDepth: Bool = false) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let writer = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        let metadata: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: date]]
        CGImageDestinationAddImage(writer, bitmap.makeImage()!, metadata as CFDictionary)
        if withDepth {
            let depth: [CFString: Any] = [
                kCGImageAuxiliaryDataInfoData: Data(repeating: 0x3c, count: 24 * 16 * 2),
                kCGImageAuxiliaryDataInfoDataDescription: ["Width": 24, "Height": 16, "BytesPerRow": 48,
                                                         "PixelFormat": Int(kCVPixelFormatType_DisparityFloat16)],
            ]
            CGImageDestinationAddAuxiliaryDataInfo(writer, kCGImageAuxiliaryDataTypeDisparity, depth as CFDictionary)
        }
        try check(CGImageDestinationFinalize(writer), "create \(name) fixture")
        return url
    }
    let jpeg = try make("A.jpg", .jpeg)
    let png = try make("B.png", .png)
    let tiff = try make("C.tiff", .tiff)
    let heic = try make("D.heic", .heic)
    let gif = try make("E.gif", .gif)
    let depthHEIC = try make("F.heic", .heic, withDepth: true)
    let pdf = folder.appendingPathComponent("G.pdf")
    let document = PDFDocument()
    document.insert(PDFPage(image: NSImage(cgImage: bitmap.makeImage()!, size: .zero))!, at: 0)
    try check(document.write(to: pdf), "create synthetic PDF page")
    let video = videoFixture.map { folder.appendingPathComponent($0.lastPathComponent) }
    if let videoFixture, let video { try FileManager.default.copyItem(at: videoFixture, to: video) }
    let archive = URL(fileURLWithPath: source, isDirectory: true).appendingPathComponent(jpeg.lastPathComponent)
    try FileManager.default.copyItem(at: jpeg, to: archive)
    let original = try Data(contentsOf: archive)
    try storeOrigin(jpeg, "2025/01-02")

    let directJPEGFile = try make("Direct.jpg", .jpeg)
    let cropPNG = folder.appendingPathComponent("DirectCrop.png")
    let cropBitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4,
                                      bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                      colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let cropWriter = CGImageDestinationCreateWithURL(cropPNG as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(cropWriter, cropBitmap.cgImage!, [:] as CFDictionary)
    try check(CGImageDestinationFinalize(cropWriter), "Create compatible PNG for a direct-folder replacement")
    let viewer = Viewer([jpeg, png, tiff, heic, gif, depthHEIC, pdf] + (video.map { [$0] } ?? []))
    viewer.window.contentView?.addSubview(viewer.picture)
    viewer.index = 0
    viewer.lastWorkingAreaWasTree = false
    viewer.show()
    try check(viewer.window.makeFirstResponder(viewer.picture), "activate image focus")

    func press(_ code: UInt16, _ key: String, _ flags: NSEvent.ModifierFlags = [], using target: Viewer? = nil) throws {
        let activeViewer = target ?? viewer
        var alert = false
        let closeAlert = Timer(timeInterval: 0.02, repeats: true) { _ in
            if app.modalWindow != nil { alert = true; app.stopModal(withCode: .alertSecondButtonReturn) }
        }
        RunLoop.current.add(closeAlert, forMode: .modalPanel)
        defer { closeAlert.invalidate() }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                     windowNumber: activeViewer.window.windowNumber, context: nil,
                                     characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
        let consumed = activeViewer.handleViewerKey(event, responder: activeViewer.window.firstResponder) == nil
        try check(consumed && !alert && !activeViewer.conversionInProgress && activeViewer.window.attachedSheet == nil,
                  "\(key.uppercased()) must apply immediately without opening an edit or save dialog")
    }
    func imageSource(_ file: URL) -> CGImageSource { CGImageSourceCreateWithURL(file as CFURL, nil)! }
    func properties(_ file: URL) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(imageSource(file), 0, nil) as? [CFString: Any] ?? [:]
    }
    func orientation(_ file: URL) -> Int { properties(file)[kCGImagePropertyOrientation] as? Int ?? 1 }
    func sample(_ image: CGImage) -> [CGFloat] {
        let bitmap = NSBitmapImageRep(cgImage: image)
        let xs = [image.width / 4, image.width * 3 / 4], ys = [image.height / 4, image.height * 3 / 4]
        let shades = ys.flatMap { y in
            xs.map { x in bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!.redComponent }
        }
        let sorted = shades.sorted()
        // ImageIO and Core Image can use different transfer curves. Compare the four
        // distinguishable patches by their order, retaining the exact pixel dimensions.
        guard zip(sorted, sorted.dropFirst()).allSatisfy({ $1 - $0 > 0.05 }) else { return [] }
        return [CGFloat(image.width), CGFloat(image.height)] + shades.map { CGFloat(sorted.firstIndex(of: $0)!) }
    }
    func matches(_ a: [CGFloat], _ b: [CGFloat]) -> Bool {
        !a.isEmpty && a == b
    }
    func pixels(_ values: [CGFloat], _ tag: Int) -> [CGFloat] {
        let quadrants = [
            [0, 1, 2, 3], [1, 0, 3, 2], [3, 2, 1, 0], [2, 3, 0, 1],
            [0, 2, 1, 3], [2, 0, 3, 1], [3, 1, 2, 0], [1, 3, 0, 2]
        ]
        guard !values.isEmpty else { return [] }
        return (tag >= 5 ? [values[1], values[0]] : [values[0], values[1]]) + quadrants[tag - 1].map { values[$0 + 2] }
    }
    // Finish reading the fixture before the first atomic replacement of its path.
    let jpegPixels = sample(CGImageSourceCreateImageAtIndex(imageSource(jpeg), 0, nil)!)
    var previewCheck = 0
    func expect(_ file: URL, _ tag: Int, preview: Bool = false) throws {
        try check(orientation(file) == tag && imageTurns(file) == 0 && imageMirror(file) == 0,
                  "\(file.lastPathComponent): expected embedded orientation \(tag), got \(orientation(file))")
        let raw = file == jpeg ? jpegPixels : sample(CGImageSourceCreateImageAtIndex(imageSource(file), 0, nil)!)
        let expected = pixels(raw, tag)
        let actual = sample(photoThumbnail(file, maxSize: 64)!)
        try check(matches(actual, expected), "decode file orientation \(file.lastPathComponent) \(tag): \(actual) vs \(expected)")
        if preview {
            previewCheck += 1
            let deadline = Date().addingTimeInterval(2)
            var displayedPixels: [CGFloat]? = nil
            repeat {
                let displayed = viewer.picture.image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                displayedPixels = displayed.map(sample)
                if let displayedPixels, matches(displayedPixels, expected), viewer.window.representedURL == file { return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            } while Date() < deadline
            let representedPath = viewer.window.representedURL?.path ?? "nil"
            try check(false, "Preview check \(previewCheck), \(file.lastPathComponent), expected EXIF tag \(tag): "
                      + "expected pixels \(expected), last displayed pixels \(displayedPixels.map { String(describing: $0) } ?? "nil"), "
                      + "representedURL \(representedPath), status \(viewer.status.stringValue)")
        }
    }

    try check(viewer.transition(0, ReviewStatus.kept.rawValue), "mark the original working photo reviewed")
    viewer.undo.append(.state(viewer.historyFile(0), ReviewStatus.unreviewed.rawValue, ReviewStatus.kept.rawValue))
    let datesBefore = try FileManager.default.attributesOfItem(atPath: jpeg.path)
    let profileBefore = CGImageSourceCreateImageAtIndex(imageSource(jpeg), 0, nil)?.colorSpace?.copyICCData() as Data?
    try press(15, "r")
    try expect(jpeg, 8, preview: true)
    try press(6, "z", .command)
    try expect(jpeg, 1, preview: true)
    try press(6, "z", [.command, .shift])
    try expect(jpeg, 8, preview: true)
    try press(15, "R", .shift)
    try expect(jpeg, 1, preview: true)
    try press(6, "z", .command)
    try expect(jpeg, 8)
    try press(6, "z", .command)
    try expect(jpeg, 1)
    try press(15, "R", .shift)
    try expect(jpeg, 6, preview: true)
    try press(7, "x")
    try expect(jpeg, 5, preview: true)
    try press(16, "y")
    try expect(jpeg, 8, preview: true)
    let datesAfter = try FileManager.default.attributesOfItem(atPath: jpeg.path)
    for key in [FileAttributeKey.creationDate, .modificationDate] {
        try check(datesBefore[key] as? Date == datesAfter[key] as? Date, "preserve JPEG \(key)")
    }
    let profileAfter = CGImageSourceCreateImageAtIndex(imageSource(jpeg), 0, nil)?.colorSpace?.copyICCData() as Data?
    try check(profileBefore != nil && profileAfter == profileBefore, "preserve JPEG color profile")
    let rotated = try Data(contentsOf: jpeg)
    let scanMarker = Data([0xff, 0xda])
    let originalScan = original.range(of: scanMarker)!.lowerBound
    let rotatedScan = rotated.range(of: scanMarker)!.lowerBound
    try check(original[originalScan...] == rotated[rotatedScan...], "JPEG compressed scan bytes remain identical")
    let exif = properties(jpeg)[kCGImagePropertyExifDictionary] as? [CFString: Any]
    try check(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == date &&
              savedOrigin(jpeg) == "2025/01-02" && viewer.reviewStatus(jpeg) == .kept &&
              MediaReview.read(jpeg).contains(.kept) && (try Data(contentsOf: archive)) == original,
              "capture date, origin, review and source archive are preserved")

    for tag in [5, 6, 1] { try press(6, "z", .command); try expect(jpeg, tag, preview: true) }
    try press(6, "z", .command)
    try check(viewer.reviewStatus(jpeg) == .unreviewed, "undo from before atomic replacement still finds the working photo")
    try press(6, "z", [.command, .shift])
    try check(viewer.reviewStatus(jpeg) == .kept, "redo from before atomic replacement still finds the working photo")
    for tag in [6, 5, 8] { try press(6, "z", [.command, .shift]); try expect(jpeg, tag) }
    for _ in 0..<4 { try press(15, "r") }
    for _ in 0..<2 { try press(7, "x") }
    for _ in 0..<2 { try press(16, "y") }
    try expect(jpeg, 8)

    try setImageTurns(jpeg, 1)
    try toggleImageMirror(jpeg, false)
    let legacy = photoThumbnail(jpeg, maxSize: 64)!
    try press(7, "x")
    try check(matches(sample(photoThumbnail(jpeg, maxSize: 64)!), pixels(sample(legacy), 2)) &&
              orientation(jpeg) == 3 && imageTurns(jpeg) == 0 && imageMirror(jpeg) == 0, "compose the existing embedded and legacy rotations without doubling")
    try press(6, "z", .command)
    try check(orientation(jpeg) == 8 && imageTurns(jpeg) == 1 && imageMirror(jpeg) == 1,
              "undo also restores the original legacy transform")

    for (i, file) in [png, tiff, heic].enumerated() {
        viewer.selectIndex(i + 1)
        try press(15, "r")
        try expect(file, 8)
        try press(15, "R", .shift)
        try expect(file, 1)
        try press(15, "R", .shift)
        try expect(file, 6)
        try press(7, "x")
        try expect(file, 5)
        try press(16, "y")
        try expect(file, 8)
    }
    let tree = viewer.tree
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("orientation-tree"))
    tree.addTableColumn(column)
    tree.outlineTableColumn = column
    tree.dataSource = viewer
    tree.delegate = viewer
    viewer.sidebar.frame = NSRect(x: 0, y: 0, width: 300, height: 420)
    viewer.sidebar.documentView = tree
    viewer.window.contentView?.addSubview(viewer.sidebar)
    viewer.treeDisplay = 1
    viewer.selectIndex(1)
    viewer.syncTree()
    viewer.revealFolder(png.deletingLastPathComponent(), expand: true)
    let row = tree.row(forItem: viewer.nodes[1])
    try check(row >= 0, "expose PNG in the file tree")
    tree.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    viewer.lastWorkingAreaWasTree = true
    try check(viewer.window.makeFirstResponder(tree), "activate file-tree focus")
    try press(15, "R", .shift)
    try expect(png, 1)
    let menu = NSMenu()
    viewer.installTreeEditMenu(in: menu)
    let horizontal = menu.items.compactMap(\.submenu).flatMap(\.items).compactMap(\.submenu)
        .flatMap(\.items).first { $0.representedObject as? String == "horizontal" }!
    try check(app.sendAction(horizontal.action!, to: horizontal.target, from: horizontal), "flip through the main menu")
    try expect(png, 2)
    let vertical = NSButton()
    vertical.identifier = NSUserInterfaceItemIdentifier("vertical")
    viewer.clicked(vertical)
    try expect(png, 3, preview: true)
    viewer.lastWorkingAreaWasTree = false
    viewer.window.makeFirstResponder(viewer.picture)

    let heicPreview = sample(photoThumbnail(heic, maxSize: 64)!)
    let jpegFromHEIC = try renderConversion(heic, folder, "jpg")[0]
    try check(matches(sample(photoThumbnail(jpegFromHEIC, maxSize: 64)!), heicPreview),
              "HEIC conversion retains the applied orientation")
    viewer.selectIndex(4)
    let gifBytes = try Data(contentsOf: gif)
    try press(7, "x")
    try press(15, "r")
    try check(imageTurns(gif) == 3, "R rotates a preview-only GIF counterclockwise")
    try press(6, "z", .command)
    try check(imageTurns(gif) == 0, "Undo reverses counterclockwise preview rotation")
    try press(6, "z", [.command, .shift])
    try check(imageTurns(gif) == 3, "Redo restores counterclockwise preview rotation")
    try press(15, "R", .shift)
    try check(imageTurns(gif) == 0, "Shift-R and R cancel a preview-only rotation")
    try check(viewer.viewerStatusNotice?.contains(fsText("Nur in FotoSort gespiegelt.", "Flipped only in FotoSort.")) == true,
              "only the remaining mirror is announced when rotations cancel")
    try press(7, "x")
    for _ in 0..<4 { try press(15, "r") }
    try check(imageTurns(gif) == 0 && viewer.viewerStatusNotice == nil,
              "four preview rotations clear the orientation notice")
    try press(7, "x")
    try press(15, "R", .shift)
    try check(try Data(contentsOf: gif) == gifBytes && imageTurns(gif) == 1 && imageMirror(gif) == 1,
              "unsupported GIF keeps its file bytes while preview orientation changes")
    let expected = photoThumbnail(gif, maxSize: 64)!
    let converted = try renderConversion(gif, folder, "png")[0]
    try check(matches(sample(photoThumbnail(converted, maxSize: 64)!), sample(expected)), "U conversion applies preview-only orientation")
    func disparity(_ file: URL) -> Data? {
        CGImageSourceCopyAuxiliaryDataInfoAtIndex(imageSource(file), 0, kCGImageAuxiliaryDataTypeDisparity)
            .flatMap { ($0 as NSDictionary)[kCGImageAuxiliaryDataInfoData as String] as? Data }
    }
    let depthBefore = disparity(depthHEIC)
    try check(depthBefore != nil, "synthetic HEIC contains disparity data")
    let depthBytes = try Data(contentsOf: depthHEIC)
    viewer.selectIndex(5)
    try press(15, "R", .shift)
    try check(disparity(depthHEIC) == depthBefore, "rotating HEIC retains disparity data")
    if imageTurns(depthHEIC) == 1 {
        try check(try Data(contentsOf: depthHEIC) == depthBytes && viewer.viewerStatusNotice != nil,
                  "preserve HEIC container and explain preview-only fallback")
    } else {
        try expect(depthHEIC, 6, preview: true)
    }
    viewer.selectIndex(3)
    let refusedBytes = try Data(contentsOf: heic)
    let beforeRefusal = sample(photoThumbnail(heic, maxSize: 64)!)
    let refuseHEIC: OrientationImageCopy = { _, _, _, error in
        let info = [kCFErrorDescriptionKey as String: "modifyHEIC failed"] as CFDictionary
        error?.pointee = Unmanaged.passRetained(CFErrorCreate(nil, kCFErrorDomainOSStatus, 1, info))
        return false
    }
    let closeRefusal = Timer(timeInterval: 0.02, repeats: true) { _ in
        if app.modalWindow != nil { app.stopModal(withCode: .alertSecondButtonReturn) }
    }
    RunLoop.current.add(closeRefusal, forMode: .modalPanel)
    defer { closeRefusal.invalidate() }
    var expectedPixels = beforeRefusal
    for (action, tag) in [(PhotoOrientationAction.rotateLeft, 8), (.horizontal, 2), (.vertical, 4), (.rotateRight, 6)] {
        viewer.orientPhoto(action, copyImage: refuseHEIC)
        expectedPixels = pixels(expectedPixels, tag)
        try check(matches(sample(photoThumbnail(heic, maxSize: 64)!), expectedPixels),
                  "HEIC orientation still applies after ImageIO refuses the lossless edit: \(action)")
        try check(try Data(contentsOf: heic) == refusedBytes, "refused HEIC keeps every original byte")
        try check(viewer.viewerStatusNotice?.contains(fsText("Nur in FotoSort", "only in FotoSort")) == true,
                  "HEIC fallback is announced")
    }
    closeRefusal.invalidate()
    try press(6, "z", .command)
    try check(matches(sample(photoThumbnail(heic, maxSize: 64)!), pixels(expectedPixels, 8)),
              "Undo reverses a restored HEIC fallback rotation")
    try press(6, "z", [.command, .shift])
    try check(matches(sample(photoThumbnail(heic, maxSize: 64)!), expectedPixels),
              "Redo restores a HEIC fallback rotation")
    try check(conversionKind(heic) == "jpg", "U offers JPEG for the rotated HEIC")
    let convertedRefusal = try renderConversion(heic, folder, "jpg")[0]
    let exportedPixels = sample(photoThumbnail(convertedRefusal, maxSize: 64)!)
    try check(matches(exportedPixels, expectedPixels),
              "HEIC fallback JPEG orientation: expected \(expectedPixels), got \(exportedPixels)")
    viewer.selectIndex(6)
    viewer.show()
    let pdfBytes = try Data(contentsOf: pdf)
    try press(15, "r")
    try check(pdfPageTurns(pdf, 0) == 3, "R rotates the selected PDF page counterclockwise")
    try press(6, "z", .command)
    try check(pdfPageTurns(pdf, 0) == 0, "Undo restores the unrotated PDF page")
    try press(6, "z", [.command, .shift])
    try press(15, "R", .shift)
    try check(pdfPageTurns(pdf, 0) == 0 && (try Data(contentsOf: pdf)) == pdfBytes,
              "Shift-R cancels the redone PDF rotation while retaining file bytes")
    func checkVideoRotation(_ video: URL, using target: Viewer) throws {
        target.selectIndex(target.paths.firstIndex(of: video)!)
        target.show()
        defer { target.stopVideo() }
        try check(target.editingAvailable("rotate") && target.editingAvailable("rotateClockwise"),
                  "Both video rotations are available in the active viewer")
        let videoBytes = try Data(contentsOf: video)
        try press(15, "r", using: target)
        try check(imageTurns(video) == 3, "R rotates MOV playback counterclockwise")
        try press(6, "z", .command, using: target)
        try check(imageTurns(video) == 0, "Undo restores original MOV playback orientation")
        try press(6, "z", [.command, .shift], using: target)
        try check(imageTurns(video) == 3, "Redo restores counterclockwise MOV playback")
        try press(15, "R", .shift, using: target)
        try check(imageTurns(video) == 0 && (try Data(contentsOf: video)) == videoBytes,
                  "Shift-R cancels the redone MOV rotation while retaining file bytes")
    }
    if let video { try checkVideoRotation(video, using: viewer) }
    let directViewer = Viewer([directJPEGFile, png, heic, cropPNG] + (video.map { [$0] } ?? []))
    directViewer.directFolder = folder.resolvingSymlinksInPath()
    directViewer.dayURL = directViewer.directFolder
    directViewer.folderLocks = FolderLocks(root: directViewer.directFolder)
    directViewer.window.contentView?.addSubview(directViewer.picture)
    directViewer.selectIndex(0)
    directViewer.lastWorkingAreaWasTree = false
    directViewer.show()
    try check(directViewer.window.makeFirstResponder(directViewer.picture), "activate direct-folder image focus")
    try check(directViewer.checkedMedia(directJPEGFile),
              "Direct fixture is a safe edit path: \(directJPEGFile.path) / \(comparisonPath(directJPEGFile))")
    try check(directViewer.valid, "Direct fixture is visible: \(directViewer.visible)")
    try check(directViewer.editingTargetIndex == 0, "Direct JPEG is the selected edit target")
    let directJPEG = sample(photoThumbnail(directJPEGFile, maxSize: 64)!)
    try press(15, "r", using: directViewer)
    try expect(directJPEGFile, 8)
    try press(6, "z", .command, using: directViewer)
    try expect(directJPEGFile, 1)
    try press(6, "z", [.command, .shift], using: directViewer)
    try press(7, "x", using: directViewer)
    try check(matches(sample(photoThumbnail(directJPEGFile, maxSize: 64)!), pixels(pixels(directJPEG, 8), 2)),
              "Direct folder rotation can be redone and mirrored")
    directViewer.selectIndex(1)
    let directPNG = sample(photoThumbnail(png, maxSize: 64)!)
    try press(16, "y", using: directViewer)
    try check(matches(sample(photoThumbnail(png, maxSize: 64)!), pixels(directPNG, 4)),
              "Direct folder PNG mirrors through the same command")
    directViewer.selectIndex(2)
    let directHEIC = sample(photoThumbnail(heic, maxSize: 64)!)
    directViewer.orientPhoto(.rotateRight, copyImage: refuseHEIC)
    try check(matches(sample(photoThumbnail(heic, maxSize: 64)!), pixels(directHEIC, 6)) &&
              (try Data(contentsOf: heic)) == refusedBytes,
              "Direct folder HEIC fallback preserves container bytes")
    directViewer.selectIndex(3)
    let cropSource = PhotoRegionSource(cropPNG, image: imageSource(cropPNG), identity: try EditFileIdentity(cropPNG))!
    let fullImage = CGRect(origin: .zero, size: cropSource.pixelSize)
    let halfSize = CGPoint(x: fullImage.midX, y: fullImage.midY)
    let cropRegion = PhotoRegion(from: .zero, to: halfSize, in: fullImage)!
    let preparedCrop = folder.appendingPathComponent("PreparedCrop.png")
    let candidate = try EditedPhoto(cropSource, region: cropRegion)
    try check(candidate.prepareReplacementPNG(at: preparedCrop), "Direct test PNG meets the replacement checks")
    var responses: [NSApplication.ModalResponse] = [.alertThirdButtonReturn, .alertSecondButtonReturn]
    let confirmReplacement = Timer(timeInterval: 0.025, repeats: true) { _ in
        guard app.modalWindow != nil else { return }
        app.stopModal(withCode: responses.isEmpty ? .alertSecondButtonReturn : responses.removeFirst())
    }
    RunLoop.main.add(confirmReplacement, forMode: .modalPanel)
    defer { confirmReplacement.invalidate() }
    directViewer.editMedia("crop", photoEdit: .crop(cropSource, cropRegion))
    let saveDeadline = Date().addingTimeInterval(5)
    while directViewer.conversionInProgress, Date() < saveDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    let cropped = photoThumbnail(cropPNG, maxSize: 64)
    try check(!directViewer.conversionInProgress && responses.isEmpty &&
              cropped?.width == Int(halfSize.x) && cropped?.height == Int(halfSize.y),
              "Direct PNG crop must replace the selected file. Remaining dialogs: \(responses.count); result: \(cropped?.width ?? 0) × \(cropped?.height ?? 0)")
    if let video {
        try checkVideoRotation(video, using: directViewer)
        print("VIDEO ORIENTATION PASS")
    }
    print("PHOTO_ORIENTATION_PASS")
}
