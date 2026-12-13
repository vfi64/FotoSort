import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@main struct RetouchRegression {
    static func main() {
        do { try run() }
        catch { fputs("RETOUCH_REGRESSION_FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
    }
    static func run() throws {
        guard CommandLine.arguments.count == 3 else { throw RetouchError.invalidModel }
        _ = NSApplication.shared
        let modelURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let folder = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("retouch-"+UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        var ids = Set<String>()
        func check(_ ok: Bool, _ id: String, _ detail: String) throws {
            guard ok, ids.insert(id).inserted else { throw NSError(domain: "RetouchRegression", code: 1,
                userInfo: [NSLocalizedDescriptionKey: id+" "+detail]) }
            print("PASS: \(id) \(detail)")
        }
        let viewer = Viewer([])
        try check(viewer.commands.contains { $0.0 == "retouch" }, "RT01", "production viewer action registered")
        let photo = folder.appendingPathComponent("photo.png"), movie = folder.appendingPathComponent("movie.mp4")
        try check(Viewer([photo]).editingAvailable("retouch"), "RT02", "retouch available for images")
        try check(!Viewer([movie]).editingAvailable("retouch"), "RT03", "retouch unavailable for videos")
        let context = CIContext(), color = CGColorSpace(name: CGColorSpace.sRGB)!
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 400)
        let clean = CIFilter(name: "CILinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: 0),
            "inputPoint1": CIVector(x: 800, y: 400), "inputColor0": CIColor(red: 0.1, green: 0.4, blue: 0.6),
            "inputColor1": CIColor(red: 0.8, green: 0.8, blue: 0.4)])!.outputImage!.cropped(to: bounds)
        let red = CIImage(color: CIColor(red: 0.95, green: 0.05, blue: 0.05)).cropped(to: CGRect(x: 250, y: 100, width: 100, height: 100))
        let input = context.createCGImage(red.composited(over: clean), from: bounds)!
        func save(_ image: CGImage, _ url: URL) throws {
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw RetouchError.invalidModel }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw RetouchError.invalidModel }
        }
        func sample(_ image: CIImage, _ x: Int, _ y: Int) -> [UInt8] {
            var value = [UInt8](repeating: 0, count: 4)
            value.withUnsafeMutableBytes { context.render(image, toBitmap: $0.baseAddress!, rowBytes: 4,
                bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: color) }
            return value
        }
        func pixels(_ image: CGImage) -> [UInt8] {
            var data = [UInt8](repeating: 0, count: image.width*image.height*4)
            data.withUnsafeMutableBytes { context.render(CIImage(cgImage: image), toBitmap: $0.baseAddress!, rowBytes: image.width*4,
                bounds: CGRect(x: 0, y: 0, width: image.width, height: image.height), format: .RGBA8, colorSpace: color) }
            return data
        }
        var brush = try RetouchMask(width: 20, height: 10)
        brush.paint(from: CGPoint(x: 0.25, y: 0.8), to: CGPoint(x: 0.75, y: 0.8), radius: 1.5)
        let painted = brush.selectedCount
        let maskImage = CIImage(cgImage: try brush.image())
        try check(painted > 15 && sample(maskImage, 5, 7)[0] > 200 && sample(maskImage, 5, 1)[0] == 0,
                  "RT04", "continuous brush and coordinate orientation")
        brush.paint(from: CGPoint(x: 0.25, y: 0.8), to: CGPoint(x: 0.5, y: 0.8), radius: 2, erase: true)
        try check(brush.selectedCount > 0 && brush.selectedCount < painted, "RT05", "eraser preserves remaining selection")
        let snapshot = brush
        var combined = try RetouchMask(width: 20, height: 10)
        try combined.combine(snapshot); try combined.combine(snapshot, subtract: true)
        try check(combined.selectedCount == 0 && snapshot.selectedCount > 0, "RT06", "mask snapshots and subtraction")
        let maskCI = CIImage(color: .white).cropped(to: CGRect(x: 240, y: 90, width: 120, height: 120))
            .composited(over: CIImage(color: .black).cropped(to: bounds))
        let mask = try RetouchMask(image: context.createCGImage(maskCI, from: bounds)!, width: 800, height: 400)
        let engine = RetouchEngine(modelURL: modelURL)
        let start = Date(), result = try engine.render(input, mask: mask)
        print("INFERENCE_SECONDS", Date().timeIntervalSince(start))
        let originalPixel = sample(CIImage(cgImage: input), 300, 150), editedPixel = sample(CIImage(cgImage: result), 300, 150)
        try check(Int(originalPixel[0])-max(Int(originalPixel[1]),Int(originalPixel[2])) > 100 &&
                  Int(editedPixel[0])-max(Int(editedPixel[1]),Int(editedPixel[2])) < 30, "RT07", "real model removes red object")
        let expected = sample(clean, 300, 150)
        try check(zip(editedPixel.prefix(3), expected.prefix(3)).allSatisfy { abs(Int($0)-Int($1)) < 65 },
                  "RT08", "fill remains near known gradient background")
        try check(result.width == input.width && result.height == input.height, "RT09", "full resolution and aspect preserved")
        let before = pixels(input), after = pixels(result)
        var outsideMax = 0
        for index in mask.pixels.indices where mask.pixels[index] == 0 {
            for channel in 0..<4 { outsideMax = max(outsideMax, abs(Int(before[index*4+channel])-Int(after[index*4+channel]))) }
        }
        try check(outsideMax <= 1, "RT10", "all pixels outside selection preserved")
        try save(input, photo)
        let originalData = try Data(contentsOf: photo), digest = try retouchSourceDigest(photo)
        let request = RetouchRequest(mask: mask, sourceDigest: digest, turns: imageTurns(photo),
            mirror: imageMirror(photo), renderedImage: result)
        let destination = folder.appendingPathComponent("edited.png")
        try editCopy(photo, destination, "retouch", 0, nil, request)
        let decodedSource = CGImageSourceCreateWithURL(destination as CFURL, nil)!
        let decoded = CGImageSourceCreateImageAtIndex(decodedSource, 0, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(decodedSource, 0, nil) as! [CFString: Any]
        try check(decoded.width == result.width && decoded.height == result.height &&
            zip(pixels(decoded), after).allSatisfy { abs(Int($0)-Int($1)) <= 1 } &&
            properties[kCGImagePropertyOrientation] as? Int == 1, "RT11", "production PNG export matches cached full-resolution preview")
        try check(try Data(contentsOf: photo) == originalData && retouchSourceDigest(photo) == digest,
                  "RT12", "export leaves original bytes unchanged")
        try save(context.createCGImage(clean, from: bounds)!, photo)
        let refused = folder.appendingPathComponent("refused.png")
        do { try editCopy(photo, refused, "retouch", 0, nil, request); throw NSError(domain: "Changed source accepted", code: 1) }
        catch RetouchError.sourceChanged { try check(!FileManager.default.fileExists(atPath: refused.path), "RT13", "changed image rejected before export") }
        try originalData.write(to: photo)
        try setImageTurns(photo, 1)
        do { try request.validate(photo); throw NSError(domain: "Changed rotation accepted", code: 1) }
        catch RetouchError.sourceChanged { try check(true, "RT14", "changed rotation invalidates preview") }
        try setImageTurns(photo, 0); try toggleImageMirror(photo, true)
        do { try request.validate(photo); throw NSError(domain: "Changed mirror accepted", code: 1) }
        catch RetouchError.sourceChanged { try check(true, "RT15", "changed mirror invalidates preview") }
        try toggleImageMirror(photo, true)
        let cancelled = RetouchCancellation(); cancelled.cancel()
        do { _ = try engine.render(input, mask: mask, cancellation: cancelled); throw NSError(domain: "Cancellation ignored", code: 1) }
        catch RetouchError.cancelled { try check(true, "RT16", "cancelled work rejected") }
        let empty = try RetouchMask(width: 20, height: 10)
        do { _ = try engine.render(input, mask: empty); throw NSError(domain: "Empty selection accepted", code: 1) }
        catch RetouchError.emptySelection { try check(true, "RT17", "empty selection rejected") }
        var full = empty; full.paint(from: .zero, to: CGPoint(x: 1, y: 1), radius: 100)
        do { _ = try engine.render(input, mask: full); throw NSError(domain: "Full selection accepted", code: 1) }
        catch RetouchError.noContext { try check(true, "RT18", "selection without background rejected") }
        var missingRejected = false
        do { _ = try RetouchEngine(modelURL: folder.appendingPathComponent("Missing.mlmodelc")).render(input, mask: mask) }
        catch { missingRejected = true }
        try check(missingRejected, "RT19", "missing model fails closed")
        var requestRejected = false
        do { try editCopy(photo, refused, "retouch") } catch { requestRejected = true }
        try check(requestRejected && !FileManager.default.fileExists(atPath: refused.path), "RT20", "retouch export requires a reviewed request")
        let jpeg = folder.appendingPathComponent("photo.jpg")
        let jpegWriter = CGImageDestinationCreateWithURL(jpeg as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(jpegWriter, input, nil)
        guard CGImageDestinationFinalize(jpegWriter) else { throw RetouchError.invalidMask }
        // Exercise the same export boundary as B, including previously edited PNGs.
        for filter in 1...13 {
            var valid = true
            for source in [photo, jpeg, destination] { for intensity in [0.5, 1.0] {
                let unchanged = try Data(contentsOf: source)
                let reader = CGImageSourceCreateWithURL(source as CFURL, nil)!
                let size = CGImageSourceCopyPropertiesAtIndex(reader, 0, nil) as! [CFString: Any]
                let maximum = max(size[kCGImagePropertyPixelWidth] as! Int, size[kCGImagePropertyPixelHeight] as! Int)
                let sourceImage = CGImageSourceCreateThumbnailAtIndex(reader, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maximum] as CFDictionary)!
                let correction = Correction(filterIndex: filter, filterIntensity: intensity, filtering: true)
                let expectedCI = correction.render(CIImage(cgImage: sourceImage))!
                let expected = context.createCGImage(expectedCI, from: expectedCI.extent)!
                let saved = folder.appendingPathComponent("filter-\(filter)-\(intensity)-"+source.lastPathComponent+".png")
                do { try editCopy(source, saved, "filter", 0, correction) }
                catch { print("FILTER_EXPORT_ERROR", filter, intensity, source.lastPathComponent, error.localizedDescription); throw error }
                let outputSource = CGImageSourceCreateWithURL(saved as CFURL, nil)!
                let outputImage = CGImageSourceCreateImageAtIndex(outputSource, 0, nil)!
                let metadata = CGImageSourceCopyPropertiesAtIndex(outputSource, 0, nil) as! [CFString: Any]
                let sourceUnchanged = try Data(contentsOf: source) == unchanged
                valid = valid && outputImage.width == sourceImage.width && outputImage.height == sourceImage.height &&
                    pixels(outputImage) != pixels(sourceImage) &&
                    zip(pixels(outputImage), pixels(expected)).allSatisfy { abs(Int($0)-Int($1)) <= 1 } &&
                    metadata[kCGImagePropertyOrientation] as? Int == 1 && sourceUnchanged
                if filter == 1 && intensity == 1 {
                    let gray = sample(CIImage(cgImage: outputImage), 300, 150)
                    valid = valid && abs(Int(gray[0])-Int(gray[1])) <= 1 && abs(Int(gray[1])-Int(gray[2])) <= 1
                }
            }}
            try check(valid, String(format: "RT%02d", 20+filter), "filter \(filter) PNG/JPEG/edited-PNG exports at two intensities match rendered effect and preserve source")
        }
        let mono = folder.appendingPathComponent("filter-1-1.0-photo.png.png"), sepia = folder.appendingPathComponent("mono-sepia.png")
        let monoBytes = try Data(contentsOf: mono)
        try editCopy(mono, sepia, "filter", 0, Correction(filterIndex: 4, filtering: true))
        let sepiaImage = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(sepia as CFURL, nil)!, 0, nil)!
        let warm = sample(CIImage(cgImage: sepiaImage), 300, 150)
        try check(warm[0] > warm[1] && warm[1] > warm[2] && Data(contentsOf: mono) == monoBytes,
                  "RT34", "monochrome PNG can be saved again as sepia without changing previous copy")
        let invalid = folder.appendingPathComponent("invalid-mode.png")
        var invalidRejected = false
        do { try editCopy(photo, invalid, "unsupported", 0, Correction(filterIndex: 1, filtering: true)) }
        catch { invalidRejected = true }
        try check(invalidRejected && !FileManager.default.fileExists(atPath: invalid.path), "RT35", "unsupported edit mode remains rejected")
        guard ids.count == 35 else { throw RetouchError.invalidModel }
        print("RETOUCH_REGRESSION_PASS")
    }
}
