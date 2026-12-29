import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

if CommandLine.arguments.contains("--video-editor-snapshot"), CommandLine.arguments.contains("--documentation-snapshots"),
   let index=CommandLine.arguments.firstIndex(of:"--video-editor-snapshot"),CommandLine.arguments.indices.contains(index+1) {
    _ = NSApplication.shared;NSApp.setActivationPolicy(.regular);NSApp.finishLaunching()
    do {
        let source=URL(fileURLWithPath:CommandLine.arguments[index+1])
        let editor=try VideoEditor(source:source);editor.window.center();editor.window.makeKeyAndOrderFront(nil)
        RunLoop.current.run(until:Date(timeIntervalSinceNow:1.5))
        let generator = AVAssetImageGenerator(asset: editor.asset)
        generator.appliesPreferredTrackTransform = true
        let frame = try generator.copyCGImage(at: .zero, actualTime: nil)
        editor.poster.image = NSImage(cgImage: frame, size: .zero)
        editor.poster.isHidden = false
        editor.overlay.crop = CGRect(x: 0.09, y: 0.10, width: 0.82, height: 0.80)
        editor.overlay.changed?()
        editor.overlay.needsDisplay = true
        _ = fsSnapshot(editor.window,"video-editor")
        _ = chooseEditDestination(source:source,suggested:"Video-cut.mp4",canReplace:true)
        editor.window.orderOut(nil);exit(0)
    } catch {fputs("VIDEO SNAPSHOT FAIL: \(error)\n",stderr);exit(1)}
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--video-hdr-selftest" {
    do {
        try videoHDRSelfTest(sound: URL(fileURLWithPath: CommandLine.arguments[2]),
                             directory: URL(fileURLWithPath: CommandLine.arguments[3]))
        exit(0)
    } catch { fputs("HDR VIDEO FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--command-reference-selftest"] {
    do { try commandReferenceSelfTest(); exit(0) }
    catch { fputs("COMMAND REFERENCE FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 5 && CommandLine.arguments[1] == "--video-still-selftest" {
    do {
        try videoStillSelfTest(URL(fileURLWithPath: CommandLine.arguments[2]),
                               directory: URL(fileURLWithPath: CommandLine.arguments[3]),
                               decoder: URL(fileURLWithPath: CommandLine.arguments[4]))
        exit(0)
    } catch { fputs("VIDEO STILL FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--video-edit-selftest" {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.regular); NSApp.finishLaunching()
    do { try videoEditSelfTest(URL(fileURLWithPath:CommandLine.arguments[2]),URL(fileURLWithPath:CommandLine.arguments[3])); exit(0) }
    catch { fputs("VIDEO EDIT FAIL: \(error)\n",stderr);exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--photo-region-selftest"] {
    do { try photoRegionSelfTest(); exit(0) }
    catch { fputs("PHOTO REGION FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--edit-workflow-selftest"] {
    _ = NSApplication.shared
    do { try editWorkflowSelfTest(); exit(0) }
    catch { fputs("EDIT WORKFLOW FAIL: \(error)\n", stderr); exit(1) }
}
if (2...3).contains(CommandLine.arguments.count), CommandLine.arguments[1] == "--photo-orientation-selftest" {
    let video = CommandLine.arguments.dropFirst(2).first.map { URL(fileURLWithPath: $0) }
    do { try photoOrientationSelfTest(videoFixture: video); exit(0) }
    catch { print(error.localizedDescription); exit(1) }
}
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--build39-selftest" {
    do { try build39SelfTest(CommandLine.arguments[2]); exit(0) }
    catch { fputs("BUILD 39 FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--tree-operations-selftest"] {
    do { try treeOperationsSelfTest(); exit(0) }
    catch { fputs("TREE OPERATIONS FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if (3...4).contains(CommandLine.arguments.count), CommandLine.arguments[1] == "--tree-scenario-selftest" {
    let mode = CommandLine.arguments.count == 4 ? Int(CommandLine.arguments[3]) ?? -1 : 0
    do { try treeScenarioSelfTest(CommandLine.arguments[2], treeMode: mode); exit(0) }
    catch { fputs("TREE SCENARIO FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--hdr-selftest"] {
    do { try hdrMergeSelfTest(); exit(0) }
    catch { fputs("HDR FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--working-position-selftest"] {
    do { try workingPositionMatrix(); exit(0) }
    catch { fputs("WORKING POSITION FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments == [CommandLine.arguments[0], "--folder-move-selftest"] {
    do { try folderMoveSelfTest(); exit(0) }
    catch { fputs("FOLDER MOVE FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--folder-locks-selftest" {
    do { try folderLocksSelfTest(); try fileTreePresentationSelfTest(); exit(0) }
    catch { fputs("FOLDER LOCKS FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--navigation-selftest" {
    do { try navigationSelfTest(); exit(0) }
    catch { fputs("NAVIGATION FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--conversion-selftest" {
    let input = URL(fileURLWithPath: CommandLine.arguments[2])
    let output = URL(fileURLWithPath: CommandLine.arguments[3])
    guard let kind = conversionKind(input) else { exit(1) }
    do {
        let files = try renderConversion(input, output, kind) {
            print("SKIPPED AUDIO: " + $0.joined(separator: ", "))
        }
        print("PASS: Viewer-Konvertierung \(files.map(\.lastPathComponent))")
        exit(0)
    } catch {
        fputs(error.localizedDescription + "\n", stderr)
        exit(1)
    }
}
if (CommandLine.arguments.count==5 || CommandLine.arguments.count==6) && CommandLine.arguments[1]=="--edit-selftest" {try editCopy(URL(fileURLWithPath:CommandLine.arguments[2]),URL(fileURLWithPath:CommandLine.arguments[3]),CommandLine.arguments[4],CommandLine.arguments.count==6 ? Double(CommandLine.arguments[5])! : 0);exit(0)}
if CommandLine.arguments.count==2 && CommandLine.arguments[1]=="--print-selftest" {guard abs(printResolution(3000,2400,25.4,20.32)-300)<0.0001,abs(printResolution(3000,2400,50.8,20.32)-150)<0.0001 else{exit(1)};print("PRINT PASS");exit(0)}
if CommandLine.arguments.contains("--documentation-snapshots"),
   let argument = CommandLine.arguments.firstIndex(of: "--editor-snapshot-only"),
   CommandLine.arguments.indices.contains(argument + 1), fsSnapshotDirectory() != nil {
    let sourceURL = URL(fileURLWithPath: CommandLine.arguments[argument + 1])
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.regular)
    NSApp.finishLaunching()
    _ = chooseCorrection(sourceURL, false, coloring: true)
    _ = chooseCorrection(sourceURL, false, sharpening: true)
    if let input = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
       let source = PhotoRegionSource(sourceURL, image: input, identity: try? EditFileIdentity(sourceURL)) {
        let parent = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 650),
                             styleMask: [.titled], backing: .buffered, defer: false)
        _ = chooseImageUpscale(source, parent: parent)
    }
    exit(0)
}

if CommandLine.arguments.contains("--upscale-selftest") {
    var edit = ImageUpscale(width: 1601, height: 1203)
    _ = edit.set("3000", for: .width)
    guard edit.width == 3000, edit.height == Int((1203.0 * 3000 / 1601).rounded()) else { exit(1) }
    _ = edit.set("137,0", for: .percent)
    guard edit.factor == 1.37 else { exit(1) }
    let unchanged = edit
    for invalid in ["", "-3", "abc", "inf"] { _ = edit.set(invalid, for: .width) }
    guard edit == unchanged else { exit(1) }
    _ = edit.set("25.4", for: .centimetres)
    guard edit.width == 3000 else { exit(1) }
    _ = edit.set("2406", for: .height)
    guard edit.height == 2406, edit.width == 3202 else { exit(1) }
    var large = ImageUpscale(width: 8000, height: 6000)
    guard large.set("400", for: .percent), CompositeImageLimit.permits(width: large.width, height: large.height),
          (1.36...1.37).contains(large.maximumFactor), ImageUpscale(width: 12000, height: 9000).maximumFactor == 1 else { exit(1) }
    edit = ImageUpscale(width: 161, height: 123)
    _ = edit.set("137", for: .percent)
    edit.sharpening = 50
    let context = CIContext()
    let flat = CIImage(color: CIColor(red: 0.6, green: 0.6, blue: 0.6)).cropped(to: CGRect(x: 0, y: 0, width: 161, height: 123))
    for method in UpscaleInterpolation.allCases {
        edit.interpolation = method
        let image = edit.render(flat)
        guard image.extent == edit.extent, let pixels = context.createCGImage(image, from: edit.extent) else { exit(1) }
        guard pixels.width == edit.width, pixels.height == edit.height else { exit(1) }
        var a = [UInt8](repeating: 0, count: 4), b = a
        let color = CGColorSpace(name: CGColorSpace.sRGB)
        context.render(image, toBitmap: &a, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: color)
        context.render(image, toBitmap: &b, rowBytes: 4, bounds: CGRect(x: edit.width/2, y: edit.height/2, width: 1, height: 1), format: .RGBA8, colorSpace: color)
        guard a[3] == 255, zip(a,b).allSatisfy({ abs(Int($0.0)-Int($0.1)) <= 1 }) else { exit(1) }
    }
    do {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("upscale-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.png")
        let output = folder.appendingPathComponent("output.png")
        let profile = CGColorSpace(name: CGColorSpace.displayP3)!
        let sourcePixels = context.createCGImage(flat, from: flat.extent, format: .RGBA8, colorSpace: profile)!
        let writer = CGImageDestinationCreateWithURL(source as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, sourcePixels, nil)
        guard CGImageDestinationFinalize(writer),
              let decoder = CGImageSourceCreateWithURL(source as CFURL, nil),
              let identity = try? EditFileIdentity(source),
              let region = PhotoRegionSource(source, image: decoder, identity: identity) else { exit(1) }
        let original = try Data(contentsOf: source)
        let rendered = try EditedPhoto(.upscale(region, edit))
        try rendered.writeCopy(to: output, format: .png)
        guard rendered.image.width == edit.width, rendered.image.height == edit.height,
              original == (try Data(contentsOf: source)), UpscaleProvenance.factor(at: output) == nil else { exit(1) }
        try UpscaleProvenance.write(2, to: output)
        let doubled = (UpscaleProvenance.factor(at: output) ?? 1) * 2
        try UpscaleProvenance.write(doubled, to: output)
        guard UpscaleProvenance.factor(at: output) == 4 else { exit(1) }
    } catch { print("UPSCALE FAIL: \(error)"); exit(1) }
    print("UPSCALE PASS: coupled sizes, cap, both filters, dimensions and uniform edges")
    exit(0)
}
if CommandLine.arguments.contains("--comparison-benchmark") {
    let context = CIContext()
    let extent = CGRect(x: 0, y: 0, width: 6000, height: 4000)
    let fixture = CIFilter(name: "CICheckerboardGenerator", parameters: [kCIInputWidthKey: 23])!.outputImage!.cropped(to: extent)
    let full = context.createCGImage(fixture, from: extent)!
    for edge in [1200, CorrectionComparisonMode.maximumPreviewEdge] {
        let factor = CGFloat(edge) / extent.width
        let reduced = CIImage(cgImage: full).transformed(by: .init(scaleX: factor, y: factor))
        let input = context.createCGImage(reduced, from: reduced.extent.integral)!
        for (name, initial) in [("C", Correction(coloring: true)), ("B", Correction(filterIndex: 2, filtering: true)),
                                ("S", Correction(sharpening: true))] {
            var timings: [Double] = []
            for index in 0..<31 {
                let elapsed = autoreleasepool {
                    var correction = initial
                    correction.colorValues[0] = Double(index) / 30
                    correction.filterIntensity = Double(index + 1) / 31
                    correction.previewScale = factor
                    let start = ProcessInfo.processInfo.systemUptime
                    guard let output = correction.render(CIImage(cgImage: input)),
                          correction.outputImage(output, source: input, context: context) != nil else { exit(1) }
                    return (ProcessInfo.processInfo.systemUptime - start) * 1000
                }
                if index > 0 { timings.append(elapsed) }
            }
            print("COMPARISON \(name) \(edge) median_ms=\(timings.sorted()[15])")
        }
    }
    exit(0)
}
if CommandLine.arguments.count==2 && CommandLine.arguments[1]=="--correction-selftest" {
    for image in [CGRect(x: 0, y: 30, width: 120, height: 60),
                  CGRect(x: 40, y: 0, width: 40, height: 120),
                  CGRect(x: -72, y: -54, width: 240, height: 240)] {
        let visible = ComparisonSplit.visibleImage(image, in: CGRect(x: 0, y: 0, width: 120, height: 120))
        for fraction: CGFloat in [0, 0.25, 0.5, 0.75, 1] {
            var split = ComparisonSplit()
            let x = visible.minX + visible.width * fraction
            split.move(to: x, in: visible)
            guard abs(split.fraction - fraction) < 0.001,
                  split.hits(CGPoint(x: x, y: visible.midY), in: visible) else {
                print("CORRECTION FAIL split geometry"); exit(1)
            }
        }
    }
    do {
        let rect = CGRect(x: 0, y: 0, width: 120, height: 40)
        let ci = CIContext()
        let red = ci.createCGImage(CIImage(color: .red).cropped(to: rect), from: rect)!
        let blue = ci.createCGImage(CIImage(color: .blue).cropped(to: rect), from: rect)!
        for fraction: CGFloat in [0.25, 0.5, 0.75] {
            let buffer = CGContext(data: nil, width: 120, height: 40, bitsPerComponent: 8, bytesPerRow: 480,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: buffer, flipped: false)
            ComparisonSplit(fraction: fraction).draw(before: red, after: blue, frame: rect, bounds: rect,
                                                      in: buffer, labels: ("", ""))
            NSGraphicsContext.restoreGraphicsState()
            let pixels = buffer.data!.assumingMemoryBound(to: UInt8.self)
            let left = (Int(120*fraction) - 8) * 4
            let right = (Int(120*fraction) + 8) * 4
            guard pixels[left] >= 254, pixels[left+2] <= 1, pixels[right] <= 1, pixels[right+2] >= 254 else {
                print("CORRECTION FAIL split pixels"); exit(1)
            }
        }
    }
    let defaults = UserDefaults(suiteName: "local.fotosort.split-test." + UUID().uuidString)!
    defaults.set(100, forKey: CorrectionComparisonMode.key)
    guard CorrectionComparisonMode.saved(in: defaults) == .sideBySide else { exit(1) }
    CorrectionComparisonMode.split.save(in: defaults)
    guard CorrectionComparisonMode.saved(in: defaults) == .split else { exit(1) }
    defaults.removeObject(forKey: CorrectionComparisonMode.key)
    let bounds=CGRect(x:0,y:0,width:100,height:100)
    // Use whole 8-bit levels for exact before/after comparison across Core Image renderers.
    let background = CIImage(color: CIColor(red: 178.0/255, green: 131.0/255, blue: 102.0/255)).cropped(to: bounds)
    let red=CIImage(color:CIColor(red:1,green:0,blue:0)).cropped(to:CGRect(x:47,y:47,width:6,height:6))
    let remote=CIImage(color:CIColor(red:1,green:0,blue:0)).cropped(to:CGRect(x:2,y:2,width:5,height:5))
    let input=remote.composited(over:red.composited(over:background))
    let eye=Correction(points:[CGPoint(x:0.5,y:0.5)],radius:0.08,intensity:1,automatic:false)
    guard let straight=Correction(horizon:0).render(input),straight.extent==input.extent,let tilted=Correction(horizon:0.2).render(input),tilted.extent.width<input.extent.width,tilted.extent.height<input.extent.height else {print("HORIZON FAIL");exit(1)}
    let quad=Correction(perspective:true,points:[CGPoint(x:0.1,y:0.9),CGPoint(x:0.9,y:0.9),CGPoint(x:0.9,y:0.1),CGPoint(x:0.1,y:0.1)])
    guard let e=eye.render(input),let q=quad.render(input),e.extent==input.extent,q.extent.width>70,q.extent.width<90,Correction(perspective:true,points:Array(repeating:.zero,count:4)).render(input)==nil else{print("CORRECTION FAIL geometry or render");exit(1)}
    // Geometry from the reported false proposal, alongside a broad facade candidate.
    let small=[CGPoint(x:0.159,y:0.505),CGPoint(x:0.443,y:0.500),CGPoint(x:0.513,y:0.067),CGPoint(x:0.097,y:0.066)]
    let facade=[CGPoint(x:0.205,y:0.909),CGPoint(x:0.799,y:0.906),CGPoint(x:0.917,y:0.055),CGPoint(x:0.085,y:0.055)]
    let invalid=[facade[1],facade[0],facade[2],facade[3]]
    guard Correction.perspectiveProposal(in:input,candidates:[small])==nil,
          Correction.perspectiveProposal(in:input,candidates:[small,invalid,facade])?.points==facade else {
        print("PERSPECTIVE PROPOSAL FAIL: expected a broad valid candidate or no proposal");exit(1)
    }
    guard let fullFrame = Correction.fullImagePerspective.render(input), fullFrame.extent == input.extent else {
        print("PERSPECTIVE FALLBACK FAIL: the full frame must stay visible");exit(1)
    }
    print("PERSPECTIVE PROPOSAL PASS")
    let context=CIContext();let color=CGColorSpace(name:CGColorSpace.sRGB)!
    func sample(_ image:CIImage,_ x:Int,_ y:Int)->[UInt8] {
        var pixel=[UInt8](repeating:0,count:4)
        pixel.withUnsafeMutableBytes {context.render(image,toBitmap:$0.baseAddress!,rowBytes:4,bounds:CGRect(x:x,y:y,width:1,height:1),format:.RGBA8,colorSpace:color)}
        return pixel
    }
    let patches = [0.2, 0.5, 0.8].enumerated().reduce(CIImage.empty()) { image, patch in
        let band = CGRect(x: patch.offset * 10, y: 0, width: 10, height: 10)
        let gray = patch.element
        return CIImage(color: CIColor(red: gray, green: gray, blue: gray)).cropped(to: band).composited(over: image)
    }
    let baseline = [5, 15, 25].map { Int(sample(patches, $0, 5)[0]) }
    for (band, control) in [5, 16, 4].enumerated() {
        for shift in [-1.0, 1.0] {
            var grade = Correction(coloring: true)
            grade.colorValues[control] = shift
            guard let rendered = grade.render(patches) else { print("TONAL RANGES FAIL: missing render"); exit(1) }
            let delta = zip([5, 15, 25].map { Int(sample(rendered, $0, 5)[0]) }, baseline).map { $0 - $1 }
            guard Double(delta[band]) * shift >= 4,
                  delta.enumerated().allSatisfy({ $0.offset == band || abs($0.element) < abs(delta[band]) }) else {
                print("TONAL RANGES FAIL: band \(band), adjustment \(shift), changes \(delta)"); exit(1)
            }
        }
    }
    print("TONAL RANGES PASS")
    let dark = CIImage(color: CIColor(red: 0.28, green: 0.25, blue: 0.22)).cropped(to: bounds)
    let wideGamut = CGColorSpace(name: CGColorSpace.displayP3)!
    guard let source = context.createCGImage(dark, from: dark.extent, format: .RGBA8, colorSpace: wideGamut),
          let lightSample = LightSample(source, estimateWhiteBalance: true),
          let auto = LightOptimization(sample: lightSample), auto.exposure > 0, auto.neutralGains != nil else {
        print("AUTO ENHANCE FAIL: dark neutral fixture"); exit(1)
    }
    let unchanged = sample(dark, 50, 50)
    let half = sample(auto.apply(to: dark, strength: 0.5, whiteBalance: false), 50, 50)
    let full = sample(auto.apply(to: dark, strength: 1, whiteBalance: false), 50, 50)
    let balanced = sample(auto.apply(to: dark, strength: 1, whiteBalance: true), 50, 50)
    guard sample(auto.apply(to: dark, strength: 0, whiteBalance: true), 50, 50) == unchanged,
          half[1] > unchanged[1], full[1] > half[1],
          Int(balanced[0]) - Int(balanced[2]) < Int(full[0]) - Int(full[2]),
          let output = Correction(coloring: true).outputImage(dark, source: source, context: context),
          output.colorSpace?.copyICCData() as Data? == wideGamut.copyICCData() as Data? else {
        print("AUTO ENHANCE FAIL: strength, optional balance or ICC profile"); exit(1)
    }
    let saturated = CIImage(color: CIColor(red: 0.5, green: 0.16, blue: 0.1)).cropped(to: bounds)
    guard let vivid = context.createCGImage(saturated, from: bounds),
          let vividSample = LightSample(vivid, estimateWhiteBalance: true), vividSample.neutralChannels == nil else {
        print("AUTO ENHANCE FAIL: strongly colored fixture is not neutral"); exit(1)
    }
    print("AUTO ENHANCE PASS: strength, optional white balance, RGB profile")
    do {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("FotoSort-color-test-" + UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: scratch) }
        let profileSource = scratch.appendingPathComponent("original.png")
        let profileCopy = scratch.appendingPathComponent("copy.png")
        guard let writer = CGImageDestinationCreateWithURL(profileSource as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            print("COLOR COPY FAIL: create fixture"); exit(1)
        }
        CGImageDestinationAddImage(writer, source, nil)
        guard CGImageDestinationFinalize(writer) else { print("COLOR COPY FAIL: write fixture"); exit(1) }
        let original = try Data(contentsOf: profileSource)
        try setImageTurns(profileSource, 1)
        try editCopy(profileSource, profileCopy, "color", 0, Correction(coloring: true, optimization: auto))
        guard let reader = CGImageSourceCreateWithURL(profileCopy as CFURL, nil),
              let copy = CGImageSourceCreateImageAtIndex(reader, 0, nil),
              copy.colorSpace?.copyICCData() as Data? == wideGamut.copyICCData() as Data?,
              try Data(contentsOf: profileSource) == original else {
            print("COLOR COPY FAIL: ICC profile or original bytes"); exit(1)
        }
    } catch { print("COLOR COPY FAIL: \(error)"); exit(1) }
    print("COLOR COPY PASS: rotated Display P3 profile and unchanged original")
    let before=sample(input,50,50),after=sample(e,50,50)
    let outside=sample(e,3,3),outsideBefore=sample(input,3,3)
    let skin=sample(e,20,20),skinBefore=sample(input,20,20)
    print("CORRECTION center \(before) -> \(after); remote \(outsideBefore) -> \(outside); background \(skinBefore) -> \(skin)")
    guard before[0]>220,after[0]<30,outside==outsideBefore,skin==skinBefore,context.createCGImage(q,from:q.extent) != nil else{print("CORRECTION FAIL pixel checks");exit(1)}
    print("CORRECTION PASS");exit(0)
}
let manifest = Bundle.main.url(forResource:"paths",withExtension:"json")!
let paths = try JSONDecoder().decode([String].self,from:Data(contentsOf:manifest)).map { URL(fileURLWithPath:$0) }
let app=NSApplication.shared
if let icon = fotoSortBundleIcon() { app.applicationIconImage = icon }
let viewer=Viewer(paths)
app.setActivationPolicy(.regular); app.delegate=viewer; app.run()
