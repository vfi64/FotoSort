import AppKit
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
    let unsafeOffline = safeSightRoot(day, target, target.appendingPathComponent("missing"))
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
    try check(!safeSightRoot(day, target, day) && !safeSightRoot(day, target, base),
              "V09", "nested archives rejected")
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
