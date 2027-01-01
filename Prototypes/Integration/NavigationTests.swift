import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

// Linked into the viewer: every function under test is the production function.
func navigationSelfTest() throws {
    let fm = FileManager.default
    let raw = fm.temporaryDirectory.appendingPathComponent("FotoSort-navigation-" + UUID().uuidString)
    try fm.createDirectory(at: raw, withIntermediateDirectories: true)
    let base = raw.resolvingSymlinksInPath()
    defer { try? fm.removeItem(at: base) }
    var count = 0
    func check(_ condition: Bool, _ id: String, _ description: String) throws {
        guard condition else { throw NSError(domain: "NavigationSelfTest", code: 1,
            userInfo: [NSLocalizedDescriptionKey: id + " " + description]) }
        count += 1
        print("PASS: \(id) \(description)")
    }
    let keys = ["x": "AAA-topic", "y": "ZZZ-topic"]
    // Volatile argument domain affects this process only; never writes user prefs.
    themePrefs.setVolatileDomain(["keys": keys, "known": ["Retired-topic"]],
                                forName: UserDefaults.argumentDomain)
    themeKeys = keys
    let source = base.appendingPathComponent("source")
    let target = base.appendingPathComponent("target")
    let year = target.appendingPathComponent("2020")
    let day = year.appendingPathComponent("02-06")
    let day2 = year.appendingPathComponent("03-01")
    let red = day.appendingPathComponent("aussortiert")
    let topic = year.appendingPathComponent("AAA-topic")
    let empty = year.appendingPathComponent("ZZZ-topic")
    for folder in [source, red, day2, topic, empty] {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let first = day.appendingPathComponent("a.jpg")
    let second = day.appendingPathComponent("z.jpg")
    let rejected = red.appendingPathComponent("b.jpg")
    let nextDay = day2.appendingPathComponent("c.jpg")
    let themed = topic.appendingPathComponent("family.jpg")
    for file in [first, second, rejected, nextDay, themed] { try Data([1]).write(to: file) }
    let online = safeSightRoot(day, target, source)
    let disconnected = base.appendingPathComponent("disconnected")
    try fm.moveItem(at: source, to: disconnected)
    let offline = safeWorkYear(year, target, source) && safeSightRoot(day, target, source)
    let unsafeOffline = safeSightRoot(day, target, year.appendingPathComponent("missing"))
    let linkedParent = base.appendingPathComponent("archive-alias")
    try fm.createSymbolicLink(at: linkedParent, withDestinationURL: target)
    let unsafeAlias = safeSightRoot(day, target, linkedParent.appendingPathComponent("missing"))
    try fm.moveItem(at: disconnected, to: source)
    try check(online && offline && !unsafeOffline && !unsafeAlias && safeSightRoot(day, target, source),
              "T01", "working project remains safe with an offline source and after reconnection")
    try check(!safeSightRoot(day, target, target), "T02", "archive equals target rejected")
    try check(!safeSightRoot(day, base, source), "T03", "incorrect target ancestry rejected")
    try check(!safeSightRoot(day, source, target), "T04", "unrelated target rejected")
    let link = year.appendingPathComponent("02-07")
    try fm.createSymbolicLink(at: link, withDestinationURL: source)
    try check(!safeSightRoot(link, target, source), "T05", "symbolic day rejected")
    try check(navCommand(126, false, false, false) == "back", "T06a", "up arrow")
    try check(navCommand(125, false, false, false) == "next", "T06b", "down arrow")
    try check(navCommand(49, false, false, false) == "switchState", "T06c", "space")
    try check(navCommand(49, true, false, false) == "switchState", "T07", "shift-space switches state")
    try check(navCommand(125, false, true, false) == "last", "T08", "command-down")
    try check(navCommand(126, false, false, true) == "back10", "T09", "control-up")
    try check(sightState(first) == 3, "T10", "untouched media is unreviewed")
    try check(sightState(rejected) == 2, "T11", "rejected state")
    try check(mediaDay(rejected).path == day.path, "T13", "rejected media belongs to day")
    try check(orderedIndices([rejected, second, nextDay], 0) == [0, 1, 2], "T14", "rejected before kept")
    try check(navCommand(123, false, false, false) == nil && navCommand(124, false, false, false) == nil,
              "T15", "unmodified horizontal arrows unused")
    try check(nextBeforeMove([2, 0, 1], 0) == 1, "T16", "previous successor")
    try check(nextBeforeMove([2, 0, 1], 1) == nil, "T17", "end of year")
    try check(nextBeforeMove([2, 0, 1], 2) == 0, "T18", "first successor")
    let before = [first, second, nextDay]
    let successor = nextBeforeMove(orderedIndices(before, 0), 0)
    var after = before
    after[0] = red.appendingPathComponent("a.jpg")
    try check(successor == 1 && orderedIndices(after, 0).contains(1), "T19", "successor survives state move")
    try check(nextBeforeMove(orderedIndices(before, 0), 1) == 2, "T20", "day boundary")
    let paths = [first, rejected, nextDay, themed]
    try check(orderedIndices(paths, 0).first == 3, "T23", "custom topic reachable")
    try check(orderedIndices(paths, 0) == [3, 1, 0, 2], "T25", "topics before days")
    try check(rmdir(topic.path) != 0, "T26", "nonempty fixture directory retained")
    try check(rmdir(empty.path) == 0, "T27", "empty fixture directory removable")
    let restored = day.appendingPathComponent("family.jpg")
    try fm.moveItem(at: themed, to: restored)
    try check(rmdir(topic.path) == 0, "T28", "fixture directory empty after return move")
    try fm.createDirectory(at: topic, withIntermediateDirectories: false)
    try fm.moveItem(at: restored, to: themed)
    let alias = base.appendingPathComponent("alias-year")
    try fm.createSymbolicLink(at: alias, withDestinationURL: year)
    try check(comparisonPath(alias) == comparisonPath(year), "T30", "canonical alias comparison")
    try check(themeFile(themed, alias), "T31", "topic classification through year alias")
    let mixed = [year.appendingPathComponent("ZZZ-topic/b.jpg"), themed, first,
                 topic.appendingPathComponent("z.jpg"), nextDay]
    let order = orderedIndices(mixed, 0)
    try check(order == [1, 3, 0, 2, 4], "T33", "common tree order")
    try check(nextBeforeMove(order, 0) == 2 && nextBeforeMove(order, 3) == 0, "T34", "forward transitions")
    try check(directoryStep(mixed, order, 0, 1) == 2 && directoryStep(mixed, order, 2, -1) == 0,
              "T35", "day-topic boundary")
    try check(directoryStep(mixed, order, 3, 1) == 0 && directoryStep(mixed, order, 0, -1) == 1,
              "T36", "topic transitions")
    try check(directoryStep(mixed, order, 4, 1) == nil && directoryStep(mixed, order, 1, -1) == nil,
              "T37", "directory bounds")
    try check(themePrefs.dictionary(forKey: "keys") as? [String: String] == keys &&
              locallyKnownThemes.contains("Retired-topic"), "V01", "isolated configured and historical topics")
    try check(themeFile(topic.appendingPathComponent("aussortiert/a.jpg"), year), "V02", "rejected topic media")
    try check(!themeFile(first, year) && !themeFile(base.appendingPathComponent("AAA-topic/a.jpg"), year) &&
              !themeFile(target.appendingPathComponent("2021/AAA-topic/a.jpg"), year),
              "V03", "topic ancestry and year limits")
    try check(themeCandidate(first, topic, 0).lastPathComponent == "a.jpg" &&
              themeCandidate(first, topic, 1).lastPathComponent == "a_1.jpg", "V04", "collision names")
    try check(themeCandidate(day.appendingPathComponent("no-extension"), topic, 2).lastPathComponent == "no-extension_2",
              "V05", "extensionless collision name")
    try check(orderedIndices(paths, 1).isEmpty && orderedIndices(paths, 3) == [3, 0, 2] && orderedIndices(paths, 2) == [1], "V06", "state filters")
    try check(orderedIndices([], 0).isEmpty && directoryStep([], [], 0, 1) == nil &&
              nextBeforeMove([], 0) == nil, "V07", "empty navigation")
    try check(orderedIndices([year.appendingPathComponent("Retired-topic/a.jpg"), first], 0) == [0, 1],
              "V08", "historical topic order")
    let adjacentArchive = target.appendingPathComponent("Originals", isDirectory: true)
    try fm.createDirectory(at: adjacentArchive, withIntermediateDirectories: false)
    try check(!safeSightRoot(day, target, day) && !safeSightRoot(day, target, base) &&
              safeSightRoot(day, target, adjacentArchive),
              "V09", "an archive inside the working year is rejected but a neighboring archive is allowed")
    try check(navCommand(123, true, false, false) == "left" && navCommand(124, true, false, false) == "right" &&
              navCommand(126, true, false, false) == "up" && navCommand(125, true, false, false) == "down",
              "V10", "shift navigation")
    try check(navCommand(125, false, false, true) == "forward10" && navCommand(126, false, true, false) == "first" &&
              navCommand(49, false, true, false) == nil && navCommand(49, false, false, true) == nil,
              "V11", "modifier bounds")
    try check(defaultThemes.values.allSatisfy { themeFile(year.appendingPathComponent($0 + "/a.jpg"), year) },
              "V12", "existing default topic recognition")
    let fd = try MediaReview.openWorkingFile(first)
    defer { close(fd) }
    try MediaReview.kept.union(.bookmarked).write(fd)
    try check(sightState(first) == 1 && orderedIndices([first,second,rejected], 1) == [0] &&
              orderedIndices([first,second,rejected], 3) == [1] &&
              orderedIndices([first,second,rejected], 4) == [0], "V13", "review status and bookmark filters are independent")
    let keptCopy = day.appendingPathComponent("copy.jpg")
    try fm.copyItem(at: first, to: keptCopy)
    try check(MediaReview.read(keptCopy) == [.kept,.bookmarked], "V14", "working-file copies retain decisions")
    let early = Date(timeIntervalSince1970: 100), late = Date(timeIntervalSince1970: 200)
    let timed = ViewerNavigation(paths: [first, second, nextDay, keptCopy], year: year, mode: 0,
                                 includes: { _ in true }, isLocked: { _ in false },
                                 captureTimes: [first: late, second: early, nextDay: early])
    try check(timed.visible == [1,0,3,2], "V15", "capture time orders only siblings and leaves other dates in place")
    try check(RecordedCaptureTime.exifDate("2025:07:02 11:30:00", offset: "+02:00") ==
              RecordedCaptureTime.exifDate("2025:07:02 09:30:00", offset: "+00:00") &&
              RecordedCaptureTime.exifDate("2025:02:30 09:30:00", offset: nil) == nil,
              "V16", "capture time offsets and invalid dates")
    let initial = PhotoYearProject(themes: ["Portable"], locked: ["02-06"], previousLocks: ["03-01"],
                                   dayGroups: ["02-06": "Reise"], lastMedia: "02-06/a.jpg")
    _ = try PhotoYearProject.update(in: year, initial: initial) { _ in }
    let relocated = base.appendingPathComponent("moved/2020")
    try fm.createDirectory(at: relocated.deletingLastPathComponent(), withIntermediateDirectories: false)
    try fm.copyItem(at: year, to: relocated)
    let migratedState = try PhotoYearProject.read(in: relocated)
    let movedFile = relocated.appendingPathComponent("02-06/a.jpg")
    try check(migratedState == initial && ReviewStatus.forFile(movedFile, flags: MediaReview.read(movedFile)) == .kept &&
              MediaReview.read(movedFile).bookmarked, "V17", "project and review survive copying the year")
    let marker = relocated.appendingPathComponent(PhotoYearProject.markerName)
    let future = Data("{\"version\":99}".utf8)
    try future.write(to: marker)
    do {
        _ = try PhotoYearProject.update(in: relocated, initial: initial) { $0.lastMedia = nil }
        throw CocoaError(.fileWriteUnknown)
    } catch let error as CocoaError where error.code == .fileReadCorruptFile || error.code == .fileReadUnknown {
        // Foundation may report an unknown read error for a missing required field.
    } catch is DecodingError {
        // An unknown schema must not be overwritten even if required fields are missing.
    }
    try check((try Data(contentsOf: marker)) == future, "V18", "an unknown project version is preserved")
    let left = PreviewView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    let right = PreviewView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    left.image = NSImage(size: NSSize(width: 800, height: 600))
    right.image = NSImage(size: NSSize(width: 1100, height: 600))
    let offset = NSPoint(x: 0.4, y: -0.5)
    left.applyViewport(zoom: 2, offset: offset)
    right.applyViewport(zoom: left.zoom, offset: left.normalizedPan)
    try check(right.zoom == 2 && abs(right.normalizedPan.x - offset.x) < 0.001 &&
              abs(right.normalizedPan.y - offset.y) < 0.001, "V19", "comparison viewports synchronize across aspect ratios")
    let aliased = ViewerNavigation(paths: [first, alias.appendingPathComponent("02-06/z.jpg")],
                                   year: alias, mode: 0, includes: { _ in true }, isLocked: { _ in false },
                                   populate: { node in _ = node(day); _ = node(alias.appendingPathComponent("02-06")) })
    try check(aliased.root.children.map(\.title) == ["02-06"] && aliased.visible.count == 2 &&
              aliased.nodes[0]?.parent === aliased.nodes[1]?.parent, "V20", "aliased paths share the day branch below the year")
    let liveFilterViewer = Viewer([first])
    liveFilterViewer.formatFilter = 3
    let ordinaryMovie = day.appendingPathComponent("ordinary.mov")
    try Data([1]).write(to: ordinaryMovie)
    liveFilterViewer.paths = [first, ordinaryMovie]
    try check(liveFilterViewer.visible.isEmpty, "L01", "the Live Photo filter excludes ordinary movies")
    try liveVideoFilterSelfTest(in: base, check: check)
    let viewer = Viewer([])
    let tools = viewer.groups.flatMap { $0.1 }
    let visuals = tools.map { key in
        let color = key == "keep" ? "green" : (["red", "reject"].contains(key) ? "red" : "default")
        return (viewer.icons[key] ?? "missing") + ":" + color
    }
    try check(Set(visuals).count == tools.count && tools.allSatisfy {
        guard let symbol = viewer.icons[$0] else { return false }
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil
    }, "B01", "all tools use unique symbol and color pairs")
    try check(viewer.groups.first { $0.0 == "Bildbearbeitung" }?.1.starts(with: ["rotate", "rotateClockwise"]) == true,
              "B02", "both rotations are adjacent")
    viewer.toolScroll.translatesAutoresizingMaskIntoConstraints = false
    viewer.separate = false
    viewer.hidden = false
    viewer.showCaptions = false
    viewer.groupOrder = viewer.groups.map { $0.0 }
    viewer.hiddenGroups = Viewer.standardHiddenGroups
    var fits = true
    for width: CGFloat in [1488, 650] {
        viewer.window.setContentSize(NSSize(width: width, height: 700))
        viewer.dock.frame.size = NSSize(width: width, height: 320)
        viewer.rebuildGroups()
        viewer.layoutTools(refitWindow: false)
        viewer.dock.layoutSubtreeIfNeeded()
        let visible = viewer.toolScroll.contentView.bounds
        fits = fits && !viewer.toolScroll.hasHorizontalScroller &&
            viewer.buttons["help"] != nil && viewer.boxes["Zoom"] == nil &&
            viewer.boxes.values.allSatisfy { $0.frame.minY == 8 && $0.frame.maxX <= visible.maxX }
    }
    let choice = NSMenuItem()
    choice.representedObject = "Zoom"
    viewer.toggleGroup(choice)
    viewer.dock.layoutSubtreeIfNeeded()
    try check(fits && viewer.buttons["fit"] != nil && viewer.buttons["help"] != nil &&
              viewer.boxes.values.contains { $0.frame.minY > 8 }, "B03",
              "one row at 1488 and 650 points by default, two allowed after Zoom is shown")
    let canvas = CGContext(data: nil, width: 480, height: 220, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    canvas.setFillColor(red: 0.2, green: 0.25, blue: 0.3, alpha: 1)
    canvas.fill(CGRect(x: 0, y: 0, width: 480, height: 220))
    var seed: UInt64 = 452
    func random(_ bound: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1
        return Int((seed >> 32) % UInt64(bound))
    }
    for _ in 0..<140 {
        canvas.setFillColor(red: CGFloat(random(100))/100, green: CGFloat(random(100))/100,
                            blue: CGFloat(random(100))/100, alpha: 1)
        canvas.fillEllipse(in: CGRect(x: random(480), y: random(220), width: 6 + random(34), height: 6 + random(34)))
    }
    let scene = canvas.makeImage()!
    let leftImage = scene.cropping(to: CGRect(x: 0, y: 0, width: 330, height: 220))!
    let rightImage = scene.cropping(to: CGRect(x: 150, y: 0, width: 330, height: 220))!
    func write(_ images: [CGImage], format: UTType, to url: URL) throws {
        guard let output = CGImageDestinationCreateWithURL(url as CFURL, format.identifier as CFString, images.count, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let timing = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.15]] as CFDictionary
        for image in images { CGImageDestinationAddImage(output, image, format == .gif ? timing : nil) }
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
    }
    let leftURL = base.appendingPathComponent("left.png")
    let rightURL = base.appendingPathComponent("right.png")
    let gifURL = base.appendingPathComponent("animation.gif")
    try write([leftImage], format: .png, to: leftURL)
    try write([rightImage], format: .png, to: rightURL)
    try write([leftImage, rightImage], format: .gif, to: gifURL)
    let animation = GIFPlayback(gifURL)
    let firstFrame = animation?.next(maxSize: 200)
    let secondFrame = animation?.next(maxSize: 200)
    let repeatFrame = animation?.next(maxSize: 200)
    try check(animation?.frameCount == 2 && abs((firstFrame?.1 ?? 0) - 0.15) < 0.01 &&
              (firstFrame?.0.dataProvider?.data as Data?) != (secondFrame?.0.dataProvider?.data as Data?) &&
              (firstFrame?.0.dataProvider?.data as Data?) == (repeatFrame?.0.dataProvider?.data as Data?),
              "B04", "GIF plays distinct timed frames and loops")
    let stitched = try PhotoStitch.render([rightURL, leftURL])
    viewer.directFolder = base
    viewer.dayURL = base
    let panorama = base.appendingPathComponent("panorama.png")
    viewer.mode = 1 // Only reviewed media. The newly saved file must still be revealed.
    try viewer.saveStitchedImage(stitched, to: panorama)
    try check(abs(stitched.width - 480) <= 8 && abs(stitched.height - 220) <= 8 &&
              viewer.paths.map(\.path) == [panorama.path] && viewer.window.representedURL?.path == panorama.path &&
              viewer.nodes[viewer.index] != nil,
              "B05", "stitch saves and reveals a new panorama immediately")
    let hdrOutput = base.appendingPathComponent("merged.heic")
    let hdrCopy = base.appendingPathComponent("merged.jpg")
    try write([leftImage], format: .heic, to: hdrOutput)
    try write([rightImage], format: .jpeg, to: hdrCopy)
    viewer.mode = 1
    viewer.formatFilter = 1
    viewer.revealMergedPhotos([hdrOutput, hdrCopy])
    viewer.revealMergedPhotos([hdrOutput, hdrCopy])
    guard viewer.paths.map(\.path) == [panorama.path, hdrOutput.path, hdrCopy.path] &&
              viewer.window.representedURL?.path == hdrOutput.path && viewer.nodes[1] != nil && viewer.nodes[2] != nil else {
        throw NSError(domain: "NavigationSelfTest", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "B05 both HDR outputs must be revealed despite active filters, without duplicates"
        ])
    }
    let aliasFile = base.appendingPathComponent("linked.png")
    try fm.createSymbolicLink(at: aliasFile, withDestinationURL: leftURL)
    let lock = viewer.mediaLock()
    if lock >= 0 { close(lock) }
    let nestedMedia = base.appendingPathComponent("nested/photo.png")
    try fm.createDirectory(at: nestedMedia.deletingLastPathComponent(), withIntermediateDirectories: true)
    try write([leftImage], format: .png, to: nestedMedia)
    try check(viewer.checkedMedia(leftURL) && !viewer.checkedMedia(aliasFile) && viewer.checkedMedia(nestedMedia) &&
              lock >= 0 && !fm.fileExists(atPath: base.appendingPathComponent(".fotosort-import.lock").path),
              "B06", "direct editing accepts only non-linked files in the chosen folder and leaves no project lock")
    let partial = base.appendingPathComponent("partial.gif")
    // Three by two red canvas, then one green pixel at a nonzero offset.
    try Data(base64Encoded: "R0lGODlhAwACAIAAAP8AAAD/ACH5BAQKAAAALAAAAAADAAIAAAIFBEEQBFEAIfkEBAoAAAAsAQABAAEAAQAAAgJMAQA7")!.write(to: partial)
    let png = base.appendingPathComponent("frame.png")
    let jpg = base.appendingPathComponent("frame.jpg")
    let frames = GIFPlayback(partial)!
    try frames.exportFrame(at: 1, to: png)
    try frames.exportFrame(at: 1, to: jpg)
    let pngFrame = CGImageSourceCreateWithURL(png as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    let jpgFrame = CGImageSourceCreateWithURL(jpg as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    let pixelContext = CGContext(data: nil, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 12,
                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if let pngFrame { pixelContext.draw(pngFrame, in: CGRect(x: 0, y: 0, width: 3, height: 2)) }
    let bytes = Data(bytes: pixelContext.data!, count: 24)
    try check(pngFrame?.width == 3 && pngFrame?.height == 2 && jpgFrame?.width == 3 && jpgFrame?.height == 2 &&
              bytes[0] > 200 && bytes[1] < 40 && bytes[16] < 40 && bytes[17] > 200,
              "B07", "GIF export reconstructs the whole frame at native size")
    try check(PhotoStitch.accepts([leftURL, rightURL]) && !PhotoStitch.accepts([leftURL]) &&
              !PhotoStitch.accepts([leftURL, base.appendingPathComponent("document.pdf")]),
              "B08", "stitch context action requires multiple image files")
    print("NAVIGATION VIEWER PASS \(count)")
}

private func writeLiveVideoFixture(_ url: URL, type: AVFileType, identifier: String? = nil) throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: type)
    if let identifier {
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataContentIdentifier
        item.value = identifier as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        writer.metadata = [item]
    }
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 64,
        AVVideoHeightKey: 48
    ])
    let adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 64,
        kCVPixelBufferHeightKey as String: 48
    ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    writer.startSession(atSourceTime: .zero)
    let deadline = Date(timeIntervalSinceNow: 3)
    while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
        Thread.sleep(forTimeInterval: 0.002)
    }
    var buffer: CVPixelBuffer?
    guard input.isReadyForMoreMediaData, let pool = adapter.pixelBufferPool,
          CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer) == kCVReturnSuccess,
          let buffer else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    CVPixelBufferLockBaseAddress(buffer, [])
    if let memory = CVPixelBufferGetBaseAddress(buffer) { memset(memory, 96, CVPixelBufferGetDataSize(buffer)) }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    guard adapter.append(buffer, withPresentationTime: .zero) else {
        throw writer.error ?? CocoaError(.fileWriteUnknown)
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: 1, timescale: 2))
    let complete = DispatchSemaphore(value: 0)
    writer.finishWriting { complete.signal() }
    guard complete.wait(timeout: .now() + 5) == .success, writer.status == .completed else {
        throw writer.error ?? CocoaError(.fileWriteUnknown)
    }
}

private final class LiveVideoReadCount {
    private let lock = NSLock()
    private var reads = 0

    func record() { lock.withLock { reads += 1 } }
    var value: Int { lock.withLock { reads } }
}

private func liveVideoFilterSelfTest(in base: URL, check: (Bool, String, String) throws -> Void) throws {
    let fm = FileManager.default
    let fixture = base.appendingPathComponent("live-filter")
    let source = fixture.appendingPathComponent("source")
    let target = fixture.appendingPathComponent("target")
    let year = target.appendingPathComponent("2020")
    let days = ["01-02", "01-03", "01-04", "01-05"].map { year.appendingPathComponent($0) }
    let info = fixture.appendingPathComponent("Manifest.bundle/Contents")
    let resources = info.appendingPathComponent("Resources")
    for folder in days + [source, resources] {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    try PropertyListEncoder().encode(["CFBundleIdentifier": "org.fotosort.livefilter-fixture"])
        .write(to: info.appendingPathComponent("Info.plist"))
    for (name, folder) in [("source", source), ("target", target), ("day", year)] {
        try JSONEncoder().encode(folder.path).write(to: resources.appendingPathComponent(name + ".json"))
    }
    guard let bundle = Bundle(url: info.deletingLastPathComponent()) else { throw CocoaError(.fileReadUnknown) }

    let live = days.enumerated().map { $0.element.appendingPathComponent("clip-\($0.offset).mov") }
    for file in live { try writeLiveVideoFixture(file, type: .mov, identifier: UUID().uuidString) }
    let ordinary = days[0].appendingPathComponent("normal.mov")
    let mp4 = days[0].appendingPathComponent("normal.mp4")
    let broken = days[0].appendingPathComponent("broken.MOV")
    let photo = days[0].appendingPathComponent("photo.jpg")
    try writeLiveVideoFixture(ordinary, type: .mov)
    try writeLiveVideoFixture(mp4, type: .mp4)
    try Data("invalid MOV".utf8).write(to: broken)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
                                  bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    guard let bitmap, let pixels = bitmap.bitmapData else { throw CocoaError(.fileWriteUnknown) }
    memset(pixels, 150, bitmap.bytesPerRow * bitmap.pixelsHigh)
    guard let jpeg = bitmap.representation(using: .jpeg, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try jpeg.write(to: photo)

    let files = live + [ordinary, mp4, broken, photo]
    let counter = LiveVideoReadCount()
    let captureDate = Date(timeIntervalSince1970: 1_577_952_000)
    let viewer = Viewer(files, manifestBundle: bundle) { url, checkLive in
        if url.pathExtension == "jpg" { return LiveVideo(captureTime: captureDate, isLive: false) }
        if checkLive { counter.record() }
        return await RecordedCaptureTime.media(url, checkLiveVideo: checkLive)
    }
    defer { viewer.stopVideo(); viewer.projectWriteTimer?.invalidate() }
    viewer.tree.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Media")))
    viewer.tree.outlineTableColumn = viewer.tree.tableColumns.first
    viewer.tree.dataSource = viewer
    viewer.tree.allowsMultipleSelection = true
    viewer.tree.selectMediaRows = { [weak viewer] in viewer?.selectVisibleMedia(nil) }
    viewer.treeMode = 2
    let manifest = year.appendingPathComponent(PhotoYearProject.markerName)
    let originalProject = try Data(contentsOf: manifest)
    let filter = NSMenuItem()
    filter.tag = LiveVideo.filterTag
    let all = NSMenuItem()

    func shown() -> Set<URL> { Set(viewer.visible.map { viewer.paths[$0] }) }
    func waitForScan() {
        let deadline = Date(timeIntervalSinceNow: 8)
        while viewer.captureTimeWork != nil && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
    }

    viewer.captureTimeStarted = true
    viewer.prepareCaptureTimes()
    viewer.chooseFormatFilter(filter)
    try check(viewer.searchingLiveVideos && !viewer.status.stringValue.isEmpty && shown().isEmpty,
              "L02", "selecting the filter during the shared scan shows a pending state")
    waitForScan()
    let currentProject = try Data(contentsOf: manifest)
    try check(viewer.captureTimeWork == nil && shown() == Set(live) && viewer.valid && counter.value == 6 &&
              viewer.pendingLastMedia == nil && currentProject == originalProject,
              "L03", "the scan recognizes only marked MOVs, refreshes the tree and does not write the project")
    viewer.chooseFormatFilter(all)
    let allShown = shown()
    viewer.formatFilter = 1
    let ready = shown()
    viewer.formatFilter = 2
    try check(allShown == Set(files) && ready == [mp4, photo] && shown() == Set(live + [ordinary, broken]),
              "L04", "the three original format filters retain their selections")
    viewer.chooseFormatFilter(filter)
    viewer.mode = ReviewFilter.unreviewed.rawValue
    try check(shown() == Set(live), "L05", "the live filter combines with unreviewed status")

    viewer.folderLocks.toggle(days[3])
    viewer.invalidateNavigation()
    viewer.show(rememberPosition: false)
    guard let last = viewer.paths.firstIndex(of: live[2]), let collapsed = viewer.nodes[last]?.parent else {
        throw CocoaError(.fileReadUnknown)
    }
    viewer.tree.collapseItem(collapsed)
    let wasCollapsed = !viewer.tree.isItemExpanded(collapsed)
    viewer.tree.selectAll(nil)
    try check(wasCollapsed && Set(viewer.selectedWorkingFiles()) == Set(live.prefix(3)),
              "L06", "Select All includes collapsed days and skips a locked day")
    viewer.runWorkingCommand(.review(nil), treeFocused: true)
    let moved = zip(days, live).prefix(3).map { day, file in
        day.appendingPathComponent("aussortiert").appendingPathComponent(file.lastPathComponent)
    }
    try check(moved.allSatisfy { fm.fileExists(atPath: $0.path) } &&
              Array(live.prefix(3)).allSatisfy { !fm.fileExists(atPath: $0.path) } &&
              [live[3], photo, ordinary, mp4, broken].allSatisfy { fm.fileExists(atPath: $0.path) } &&
              viewer.undo.count == 1 && viewer.captureTimeWork == nil && counter.value == 6,
              "L07", "one review action rejects exactly the three unlocked live videos without rereading")
    viewer.mode = ReviewFilter.rejected.rawValue
    try check(shown() == Set(moved), "L08", "the live filter combines with rejected status")
    viewer.mode = ReviewFilter.all.rawValue
    viewer.history(true)
    try check(shown() == Set(live.prefix(3)) && live.allSatisfy { fm.fileExists(atPath: $0.path) } &&
              viewer.undo.isEmpty && viewer.captureTimeWork == nil && counter.value == 6,
              "L09", "one Undo restores and immediately filters the same videos without rereading")

    let renamed = days[0].appendingPathComponent("renamed.mov")
    let relocated = days[1].appendingPathComponent(renamed.lastPathComponent)
    guard let index = viewer.paths.firstIndex(of: live[0]) else { throw CocoaError(.fileReadUnknown) }
    try viewer.commitFileRename(index, to: renamed)
    try fm.moveItem(at: renamed, to: relocated)
    viewer.paths[index] = relocated
    let immediatelyVisible = shown().contains(relocated)
    waitForScan()
    try check(immediatelyVisible && shown().contains(relocated) && counter.value == 6,
              "L10", "same-volume rename and move use the existing file identity")

    try Data(contentsOf: ordinary).write(to: relocated, options: .atomic)
    viewer.chooseFormatFilter(filter)
    waitForScan()
    try check(!shown().contains(relocated) && counter.value == 7,
              "L11", "a replacement at the same path is scanned as a new ordinary movie")
    viewer.mode = ReviewFilter.rejected.rawValue
    viewer.chooseFormatFilter(filter)
    let empty = shown().isEmpty && viewer.tree.numberOfRows == 0 &&
        viewer.status.stringValue == fsText("Keine passenden Live-Videos gefunden", "No matching Live Photo videos found")
    viewer.mode = ReviewFilter.all.rawValue
    viewer.chooseFormatFilter(all)
    try check(empty && shown().contains(photo) && shown().contains(ordinary),
              "L12", "an empty live filter explains the empty tree and All formats restores other media")

    let renamedPhoto = days[0].appendingPathComponent("renamed.jpg")
    guard let photoIndex = viewer.paths.firstIndex(of: photo) else { throw CocoaError(.fileReadUnknown) }
    try viewer.commitFileRename(photoIndex, to: renamedPhoto)
    try check(viewer.captureTimes[renamedPhoto] == captureDate && viewer.captureTimeWork == nil,
              "L13", "the capture date survives renaming immediately without rereading")

    let photo2 = days[1].appendingPathComponent("photo.jpg")
    let photo3 = days[2].appendingPathComponent("photo.jpg")
    try jpeg.write(to: photo2)
    try jpeg.write(to: photo3)
    viewer.paths = [renamedPhoto, photo2, photo3]
    waitForScan()
    viewer.selectReviewCursor(.folder(days[1]))
    viewer.show(rememberPosition: false)
    guard let thirdDay = viewer.nodes[2]?.parent else { throw CocoaError(.fileReadUnknown) }
    viewer.tree.expandItem(thirdDay)
    viewer.chooseFormatFilter(filter)
    let foldersWereHidden = viewer.tree.numberOfRows == 0
    viewer.chooseFormatFilter(all)
    let selectedFolder = viewer.treeSelectedNodes().first.flatMap(viewer.treeTargetFolder)
    try check(foldersWereHidden && viewer.workingAnchor == .folder(days[1]) &&
              selectedFolder?.path == days[1].path,
              "L14", "leaving an empty live filter restores the previous working folder")
    try check(viewer.nodes[2]?.parent.map(viewer.tree.isItemExpanded) == true,
              "L15", "manual expansion survives a filter that hides all folders")
}
