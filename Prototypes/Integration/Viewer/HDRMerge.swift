import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum HDRMergeError: LocalizedError {
    case selection, decode(String), exposure, incompatible, motion, processing

    var errorDescription: String? {
        switch self {
        case .selection: return fsText("Wähle zwei bis fünf Fotos einer Belichtungsreihe.", "Select two to five photos from one exposure bracket.")
        case .decode(let name): return fsText("Foto konnte nicht geöffnet werden: ", "Could not open photo: ") + name
        case .exposure: return fsText("Die Fotos brauchen unterscheidbare Belichtungswerte in den EXIF-Daten.", "The photos need distinct exposure values in their EXIF metadata.")
        case .incompatible: return fsText("Die Aufnahmen brauchen gleiche Bildabmessungen und sollten unmittelbar nacheinander entstanden sein.", "The photos need matching dimensions and should have been taken in quick succession.")
        case .motion: return fsText("Die Motive unterscheiden sich zu stark oder die Aufnahmen lassen sich nicht sicher ausrichten.", "The scenes differ too much or the photos cannot be aligned reliably.")
        case .processing: return fsText("Das HDR-Bild konnte nicht verarbeitet werden.", "The HDR image could not be processed.")
        }
    }
}

struct HDRMerge {
    enum Output { case hdr, photoBook }
    private struct Frame {
        let image: CGImage
        let logExposure: Double?
        let bias: Double?
        let dateText: String?
        let time: Date?
    }
    private struct Offset { let x: Int; let y: Int }
    private struct Buffer {
        let pixels: [UInt8]
        let width: Int
        let height: Int

        func index(_ x: Int, _ y: Int) -> Int { (y * width + x) * 4 }
        func peak(_ x: Int, _ y: Int) -> Int {
            let i = index(x, y)
            return Int(max(pixels[i], max(pixels[i + 1], pixels[i + 2])))
        }
    }

    struct Result {
        let reference: CGImage
        let radiance: CIImage
        let printImage: CGImage
        let captureDate: String?
    }

    private static let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let decode: [Float] = (0...255).map {
        let s = Float($0) / 255
        return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }
    private let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .cacheIntermediates: false])

    private func read(_ url: URL) throws -> Frame {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
              let height = properties[kCGImagePropertyPixelHeight as String] as? Int,
              width >= 32, height >= 32 else { throw HDRMergeError.decode(url.lastPathComponent) }
        // Bound memory use for large bursts when several decoded frames coexist.
        guard width <= 12000, height <= 12000, width * height <= 25_000_000 else {
            throw HDRMergeError.decode(url.lastPathComponent + fsText(" · höchstens 25 MP pro Aufnahme", " · at most 25 MP per frame"))
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(width, height)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw HDRMergeError.decode(url.lastPathComponent) }
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
        func value(_ key: CFString) -> Double? {
            guard let x = exif?[key as String] as? NSNumber, x.doubleValue.isFinite else { return nil }
            return x.doubleValue
        }
        let iso = (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue ?? 100
        var logExposure: Double?
        if let time = value(kCGImagePropertyExifExposureTime), let aperture = value(kCGImagePropertyExifFNumber),
           time > 0, aperture > 0, iso > 0 { logExposure = log2(time * iso / (100 * aperture * aperture)) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let date = exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String
        return Frame(image: image, logExposure: logExposure, bias: value(kCGImagePropertyExifExposureBiasValue), dateText: date, time: date.flatMap(formatter.date(from:)))
    }

    private static func buffer(_ image: CGImage, width: Int, height: Int) throws -> Buffer {
        guard let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                     space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw HDRMergeError.processing }
        bitmap.interpolationQuality = .medium
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let bytes = bitmap.data else { throw HDRMergeError.processing }
        return Buffer(pixels: Array(UnsafeBufferPointer(start: bytes.assumingMemoryBound(to: UInt8.self), count: width * height * 4)), width: width, height: height)
    }

    private static func score(_ reference: Buffer, _ candidate: Buffer, offset: Offset, gain: Float, step: Int) -> Float {
        let xMin = max(0, offset.x), xMax = min(reference.width, reference.width + offset.x)
        let yMin = max(0, offset.y), yMax = min(reference.height, reference.height + offset.y)
        var comparable = 0, mismatch = 0
        for y in stride(from: yMin, to: yMax, by: step) {
            for x in stride(from: xMin, to: xMax, by: step) {
                let a = reference.peak(x, y), b = candidate.peak(x-offset.x, y-offset.y)
                guard (26...240).contains(a), (26...240).contains(b) else { continue }
                let ratio = decode[a] / (decode[b] * gain)
                comparable += 1
                if ratio < 0.69 || ratio > 1.46 { mismatch += 1 }
            }
        }
        let minimum = max(16, ((xMax-xMin) * (yMax-yMin)) / (step*step*55))
        return comparable >= minimum ? Float(mismatch) / Float(comparable) : .infinity
    }

    private static func alignment(reference: Buffer, candidate: Buffer, smallReference: Buffer, smallCandidate: Buffer, gain: Float) throws -> Offset {
        let limitX = max(1, smallReference.width / 9), limitY = max(1, smallReference.height / 9)
        var best = Offset(x: 0, y: 0)
        var error = score(smallReference, smallCandidate, offset: best, gain: gain, step: 3)
        for y in -limitY...limitY {
            for x in -limitX...limitX {
                let offset = Offset(x: x, y: y)
                let difference = score(smallReference, smallCandidate, offset: offset, gain: gain, step: 3)
                if difference < error { best = offset; error = difference }
            }
        }
        let scaleX = Double(reference.width) / Double(smallReference.width)
        let scaleY = Double(reference.height) / Double(smallReference.height)
        let center = Offset(x: Int((Double(best.x) * scaleX).rounded()), y: Int((Double(best.y) * scaleY).rounded()))
        best = center
        let radius = Int(max(scaleX, scaleY).rounded(.up)) + 1
        let strideSize = max(3, max(reference.width, reference.height) / 140)
        error = score(reference, candidate, offset: best, gain: gain, step: strideSize)
        // Coarse full-resolution search limits runtime even for the largest supported frames.
        for y in stride(from: center.y-radius, through: center.y+radius, by: max(1, radius/4)) {
            for x in stride(from: center.x-radius, through: center.x+radius, by: max(1, radius/4)) {
                let offset = Offset(x: x, y: y)
                let difference = score(reference, candidate, offset: offset, gain: gain, step: strideSize)
                if difference < error { best = offset; error = difference }
            }
        }
        let fine = best
        for y in fine.y-2...fine.y+2 {
            for x in fine.x-2...fine.x+2 {
                let offset = Offset(x: x, y: y)
                let difference = score(reference, candidate, offset: offset, gain: gain, step: strideSize)
                if difference < error { best = offset; error = difference }
            }
        }
        guard error < 0.14 else { throw HDRMergeError.motion }
        return best
    }

    func merge(_ files: [URL]) throws -> Result {
        guard (2...5).contains(files.count), Set(files).count == files.count else { throw HDRMergeError.selection }
        let input = try files.map(read)
        let w = input[0].image.width, h = input[0].image.height
        let times = input.compactMap(\.time)
        guard input.allSatisfy({ $0.image.width == w && $0.image.height == h }),
              (times.max()?.timeIntervalSince(times.min() ?? .distantPast) ?? 0) <= 90 else { throw HDRMergeError.incompatible }
        func usable(_ values: [Double]) -> Bool {
            guard values.count == input.count, let first = values.min(), let last = values.max() else { return false }
            return (0.65...12).contains(last - first)
        }
        let physical = input.compactMap(\.logExposure), bias = input.compactMap(\.bias)
        let exposures = usable(physical) ? physical : bias
        guard usable(exposures) else { throw HDRMergeError.exposure }
        let ordered = zip(input, exposures).sorted { $0.1 < $1.1 }
        let middle = (ordered.count - 1) / 2
        let small = min(1, 150 / Double(max(w, h)))
        let smallW = max(1, Int((Double(w) * small).rounded())), smallH = max(1, Int((Double(h) * small).rounded()))
        let buffers = try ordered.map { try Self.buffer($0.0.image, width: w, height: h) }
        let smallReference = try Self.buffer(ordered[middle].0.image, width: smallW, height: smallH)
        let gains = ordered.map { Float(exp2(ordered[middle].1 - $0.1)) }
        let offsets = try ordered.indices.map { index -> Offset in
            if index == middle { return Offset(x: 0, y: 0) }
            let smallCandidate = try Self.buffer(ordered[index].0.image, width: smallW, height: smallH)
            return try Self.alignment(reference: buffers[middle], candidate: buffers[index], smallReference: smallReference,
                                      smallCandidate: smallCandidate, gain: gains[index])
        }
        return try render(buffers, offsets, gains, reference: ordered[middle].0)
    }

    private func render(_ buffers: [Buffer], _ offsets: [Offset], _ gains: [Float], reference: Frame) throws -> Result {
        let left = offsets.map(\.x).max()!, top = offsets.map(\.y).max()!
        let width = buffers[0].width + offsets.map(\.x).min()! - left
        let height = buffers[0].height + offsets.map(\.y).min()! - top
        guard width >= 32, height >= 32 else { throw HDRMergeError.motion }
        let w = (0...255).map { x -> Float in
            let level = Self.decode[x]
            return max(0.00001, min(1, level / 0.05) * max(0, min(1, (0.99 - level) / 0.32)))
        }
        var rgb = [UInt8](repeating: 255, count: width * height * 4)
        var linear = [UInt16](repeating: Float16(1).bitPattern, count: width * height * 4)
        let printCurve: [UInt8] = (0...8192).map {
            let v = Float($0) / 8192
            let gamma = v <= 0.0031308 ? 12.92*v : 1.055*pow(v, 1/2.4)-0.055
            return UInt8((gamma * 255).rounded().clamped(to: 0...255))
        }
        for y in 0..<height {
            for x in 0..<width {
                var r: Float = 0, g: Float = 0, b: Float = 0, sum: Float = 0
                for i in buffers.indices {
                    let pixels = buffers[i].pixels
                    let j = buffers[i].index(x + left - offsets[i].x, y + top - offsets[i].y)
                    let red = Int(pixels[j]), green = Int(pixels[j+1]), blue = Int(pixels[j+2])
                    let weight = w[max(red, max(green, blue))]
                    let gain = gains[i] * weight
                    r += Self.decode[red] * gain; g += Self.decode[green] * gain; b += Self.decode[blue] * gain; sum += weight
                }
                r /= sum; g /= sum; b /= sum
                let peak = max(r, max(g, b))
                let mapped = 0.62 + 0.38 * (1 - exp(-max(0, peak-0.62) / 0.38))
                let shoulder = min(1, mapped / max(peak, 0.00001))
                let j = (y * width + x) * 4
                linear[j] = Float16(r).bitPattern; linear[j+1] = Float16(g).bitPattern; linear[j+2] = Float16(b).bitPattern
                rgb[j] = printCurve[Int((r * shoulder * 8192).rounded().clamped(to: 0...8192))]
                rgb[j+1] = printCurve[Int((g * shoulder * 8192).rounded().clamped(to: 0...8192))]
                rgb[j+2] = printCurve[Int((b * shoulder * 8192).rounded().clamped(to: 0...8192))]
            }
        }
        let bounds = CGRect(x: left, y: top, width: width, height: height)
        guard let referenceImage = reference.image.cropping(to: bounds), let printProvider = CGDataProvider(data: Data(rgb) as CFData),
              let print = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                  space: Self.srgb, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: printProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { throw HDRMergeError.processing }
        let data = linear.withUnsafeBytes { Data($0) }
        let radiance = CIImage(bitmapData: data, bytesPerRow: width * 8, size: bounds.size, format: .RGBAh, colorSpace: Self.linear)
        return Result(reference: referenceImage, radiance: radiance, printImage: print, captureDate: reference.dateText)
    }

    func write(_ result: Result, output: Output, to url: URL) throws {
        var metadata: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.95]
        if let date = result.captureDate { metadata[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: date] }
        switch output {
        case .hdr:
            guard let pq = CGColorSpace(name: CGColorSpace.itur_2100_PQ) else { throw HDRMergeError.processing }
            let properties = metadata.reduce(into: [String: Any]()) { $0[$1.key as String] = $1.value }
            let image = result.radiance.settingProperties(properties)
            try context.writeHEIF10Representation(of: image, to: url, colorSpace: pq, options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.95])
        case .photoBook:
            guard let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw HDRMergeError.processing }
            CGImageDestinationAddImage(writer, result.printImage, metadata as CFDictionary)
            guard CGImageDestinationFinalize(writer) else { throw HDRMergeError.processing }
        }
    }
}

private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float { min(range.upperBound, max(range.lowerBound, self)) }
}
