import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

func hdrMergeSelfTest() throws {
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("FotoSort-HDR-" + UUID().uuidString)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: folder) }
    let standard = CGColorSpace(name: CGColorSpace.sRGB)!
    let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    let width = 196, height = 136

    func check(_ condition: Bool, _ label: String) throws {
        guard condition else { throw NSError(domain: "FotoSort HDR test", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
        print("HDR PASS \(label)")
    }

    func frame(_ name: String, ev: Double, shift: Int, unrelated: Bool = false) throws -> URL {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4,
                                space: standard, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            for x in 0..<width {
                let a = x + shift
                let pattern = (a/9 + y/7) % 4
                let top = y < height/2
                let scene = unrelated ? (pattern == 0 ? 0.9 : 0.025) : (top ? 0.07 + 0.042*Double(pattern) : 0.5 + 0.44*Double(pattern))
                let exposure = min(1, max(0, scene * exp2(ev)))
                let s = exposure <= 0.0031308 ? 12.92*exposure : 1.055*pow(exposure, 1/2.4)-0.055
                for c in 0..<3 { bytes[(y*width+x)*4+c] = UInt8((s * 255).rounded()) }
            }
        }
        let destination = folder.appendingPathComponent(name + ".jpg")
        let writer = CGImageDestinationCreateWithURL(destination as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        let exif: [CFString: Any] = [kCGImagePropertyExifExposureTime: exp2(ev)/120, kCGImagePropertyExifFNumber: 8,
                                    kCGImagePropertyExifISOSpeedRatings: [100], kCGImagePropertyExifDateTimeOriginal: "2026:12:14 10:30:00"]
        CGImageDestinationAddImage(writer, context.makeImage()!, [kCGImagePropertyExifDictionary: exif, kCGImageDestinationLossyCompressionQuality: 1] as CFDictionary)
        try check(CGImageDestinationFinalize(writer), "fixture \(name)")
        return destination
    }

    let dark = try frame("dark", ev: -2, shift: -3)
    let normal = try frame("normal", ev: 0, shift: 0)
    let light = try frame("light", ev: 2, shift: 4)
    let same = try frame("another-normal", ev: 0, shift: 0)
    let other = try frame("other-scene", ev: -1, shift: 0, unrelated: true)
    let merger = HDRMerge()
    do { _ = try merger.merge([normal, same]); throw HDRMergeError.processing }
    catch HDRMergeError.exposure { print("HDR PASS rejects duplicate exposures") }
    do { _ = try merger.merge([dark, normal, other]); throw HDRMergeError.processing }
    catch HDRMergeError.motion { print("HDR PASS rejects unrelated scene") }
    let originalInput = try [dark, normal, light].map { try Data(contentsOf: $0) }
    let result = try merger.merge([light, dark, normal])
    try check(result.radiance.extent.width < CGFloat(width) && result.radiance.extent.width > CGFloat(width - 18), "aligns translated frames and crops their overlap")
    let viewer = CIContext(options: [.workingColorSpace: linear])
    func maximum(_ image: CIImage) -> Float {
        let bounds = image.extent
        var pixels = [Float](repeating: 0, count: Int(bounds.width*bounds.height)*4)
        pixels.withUnsafeMutableBytes {
            viewer.render(image, toBitmap: $0.baseAddress!, rowBytes: Int(bounds.width)*16, bounds: bounds, format: .RGBAf, colorSpace: linear)
        }
        return stride(from: 0, to: pixels.count, by: 4).map { pixels[$0] }.max() ?? 0
    }
    try check(maximum(result.radiance) > 1.4, "merges highlight values above SDR white")
    let heic = folder.appendingPathComponent("result.heic"), jpeg = folder.appendingPathComponent("print.jpg")
    try merger.write(result, output: .hdr, to: heic)
    try merger.write(result, output: .photoBook, to: jpeg)
    let reopened = CIImage(contentsOf: heic, options: [.expandToHDR: true])
    try check(reopened.map(maximum) ?? 0 > 1.15, "HDR HEIF round trip preserves highlight headroom")
    let printCopy = CGImageSourceCreateWithURL(jpeg as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    try check(printCopy?.width == Int(result.radiance.extent.width) && printCopy?.colorSpace?.name == CGColorSpace.sRGB, "sRGB JPEG at aligned resolution")
    func verticalContrast(_ image: CIImage) -> Float {
        let w = Int(image.extent.width), h = Int(image.extent.height)
        var pixels = [Float](repeating: 0, count: w*h*4)
        pixels.withUnsafeMutableBytes {
            viewer.render(image, toBitmap: $0.baseAddress!, rowBytes: w*16, bounds: image.extent, format: .RGBAf, colorSpace: linear)
        }
        let low = stride(from: w*4*(h/4), to: w*4*(h/4+1), by: 4).map { pixels[$0] }.reduce(0,+)
        let high = stride(from: w*4*(3*h/4), to: w*4*(3*h/4+1), by: 4).map { pixels[$0] }.reduce(0,+)
        return high - low
    }
    let contrastHDR = reopened.map(verticalContrast) ?? 0
    let contrastJPEG = printCopy.map { verticalContrast(CIImage(cgImage: $0)) } ?? 0
    try check(contrastHDR * contrastJPEG > 0, "HDR and print outputs have matching orientation")
    try check(try [dark, normal, light].map { try Data(contentsOf: $0) } == originalInput, "inputs unchanged")
    print("HDR SELFTEST PASS")
}
