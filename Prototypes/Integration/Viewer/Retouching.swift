import Foundation
import CoreGraphics
import CoreImage
import CoreML
import CryptoKit

enum RetouchError: LocalizedError {
    case invalidMask, emptySelection, noContext, missingModel, invalidModel, sourceChanged, cancelled

    var errorDescription: String? {
        switch self {
        case .invalidMask: return fsText("Die Auswahl konnte nicht gelesen werden.", "The selection could not be read.")
        case .emptySelection: return fsText("Markieren Sie zuerst ein Objekt.", "Select an object first.")
        case .noContext: return fsText("Lassen Sie etwas Hintergrund unmarkiert, damit die Fläche ergänzt werden kann.", "Leave some background unselected so the area can be filled.")
        case .missingModel: return fsText("Das lokale Retuschemodell fehlt. Öffnen Sie FotoSort aus dem vollständigen App-Paket.", "The local retouch model is missing. Open FotoSort from the complete application bundle.")
        case .invalidModel: return fsText("Das lokale Retuschemodell liefert kein gültiges Bild.", "The local retouch model did not produce a valid image.")
        case .sourceChanged: return fsText("Das Bild wurde inzwischen geändert. Öffnen Sie die Retusche erneut.", "The image has changed. Open the retouch tool again.")
        case .cancelled: return fsText("Retusche abgebrochen.", "Retouch cancelled.")
        }
    }
}

// Pixel rows have the same top-left origin as CGImage. UI points use lower-left.
struct RetouchMask {
    let width: Int
    let height: Int
    private(set) var pixels: [UInt8]

    init(width: Int, height: Int) throws {
        guard width > 0, height > 0, width <= 4096, height <= 4096 else { throw RetouchError.invalidMask }
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height)
    }

    init(image: CGImage, width: Int, height: Int) throws {
        try self.init(width: width, height: height)
        let ok = pixels.withUnsafeMutableBytes { data -> Bool in
            guard let context = CGContext(data: data.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { throw RetouchError.invalidMask }
        pixels = pixels.map { $0 >= 128 ? 255 : 0 }
    }

    var selectedCount: Int { pixels.reduce(0) { $0 + ($1 > 0 ? 1 : 0) } }

    var selectedBounds: CGRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for i in pixels.indices where pixels[i] > 0 {
            let x = i % width, y = i / width
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    mutating func clear() { pixels = [UInt8](repeating: 0, count: pixels.count) }

    mutating func combine(_ other: RetouchMask, subtract: Bool = false) throws {
        guard width == other.width, height == other.height else { throw RetouchError.invalidMask }
        for i in pixels.indices where other.pixels[i] > 0 { pixels[i] = subtract ? 0 : 255 }
    }

    mutating func paint(from start: CGPoint, to end: CGPoint, radius: CGFloat, erase: Bool = false) {
        guard start.x.isFinite, start.y.isFinite, end.x.isFinite, end.y.isFinite, radius.isFinite, radius > 0 else { return }
        let a = CGPoint(x: start.x * CGFloat(width - 1), y: (1 - start.y) * CGFloat(height - 1))
        let b = CGPoint(x: end.x * CGFloat(width - 1), y: (1 - end.y) * CGFloat(height - 1))
        let distance = hypot(b.x - a.x, b.y - a.y)
        let steps = max(1, Int(ceil(distance / max(1, radius * 0.35))))
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            let center = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            let x0 = max(0, Int(floor(center.x - radius))), x1 = min(width - 1, Int(ceil(center.x + radius)))
            let y0 = max(0, Int(floor(center.y - radius))), y1 = min(height - 1, Int(ceil(center.y + radius)))
            if x0 > x1 || y0 > y1 { continue }
            for y in y0...y1 { for x in x0...x1 {
                if hypot(CGFloat(x) - center.x, CGFloat(y) - center.y) <= radius {
                    pixels[y * width + x] = erase ? 0 : 255
                }
            }}
        }
    }

    func image() throws -> CGImage {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw RetouchError.invalidMask }
        return image
    }
}

final class RetouchCancellation {
    private let lock = NSLock()
    private var stopped = false
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
    func check() throws {
        lock.lock(); let value = stopped; lock.unlock()
        if value { throw RetouchError.cancelled }
    }
}

func retouchSourceDigest(_ url: URL) throws -> String {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var digest = SHA256()
    while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty { digest.update(data: chunk) }
    return digest.finalize().map { String(format: "%02x", $0) }.joined()
}

func retouchModelURL() -> URL? {
    let executable = Bundle.main.executableURL?.deletingLastPathComponent()
    let candidates = [Bundle.main.resourceURL?.appendingPathComponent("LaMa.mlmodelc"),
        executable?.appendingPathComponent("LaMa.mlmodelc"),
        executable?.deletingLastPathComponent().appendingPathComponent("Resources/LaMa.mlmodelc")]
    return candidates.compactMap { $0 }.first { url in
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }
}

struct RetouchRequest {
    let mask: RetouchMask
    let sourceDigest: String
    let turns: Int
    let mirror: UInt8
    let renderedImage: CGImage

    func validate(_ url: URL) throws {
        guard try retouchSourceDigest(url) == sourceDigest,
              imageTurns(url) == turns, imageMirror(url) == mirror else { throw RetouchError.sourceChanged }
    }
}

// Core ML inference and image geometry live here; no windows or event handling.
final class RetouchEngine {
    let modelURL: URL
    let contextPadding: CGFloat
    private let lock = NSLock()
    private var loaded: MLModel?
    private let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])

    init(modelURL: URL, contextPadding: CGFloat = 0.65) { self.modelURL = modelURL; self.contextPadding = contextPadding }

    private func model() throws -> MLModel {
        if let model = loaded { return model }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let model = try MLModel(contentsOf: modelURL, configuration: configuration)
        for key in ["image", "mask"] {
            guard let constraint = model.modelDescription.inputDescriptionsByName[key]?.imageConstraint,
                  constraint.pixelsWide == 800, constraint.pixelsHigh == 800 else { throw RetouchError.invalidModel }
        }
        loaded = model
        return model
    }

    func render(_ source: CGImage, mask: RetouchMask, cancellation: RetouchCancellation = RetouchCancellation()) throws -> CGImage {
        try cancellation.check()
        guard let selected = mask.selectedBounds else { throw RetouchError.emptySelection }
        guard mask.selectedCount < Int(Double(mask.width * mask.height) * 0.98) else { throw RetouchError.noContext }
        lock.lock(); defer { lock.unlock() }
        try cancellation.check()
        let bounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let sx = CGFloat(source.width) / CGFloat(mask.width), sy = CGFloat(source.height) / CGFloat(mask.height)
        let selectedPixels = CGRect(x: selected.minX * sx, y: selected.minY * sy,
                                    width: selected.width * sx, height: selected.height * sy)
        let horizontalEdge = selectedPixels.minX <= 0 || selectedPixels.maxX >= bounds.width
        let verticalEdge = selectedPixels.minY <= 0 || selectedPixels.maxY >= bounds.height
        // A corner mirrors the hole in both axes; retain enough surrounding context.
        let padding = max(32, max(selectedPixels.width, selectedPixels.height) * contextPadding *
                          (horizontalEdge && verticalEdge ? 2 : 1))
        // A virtual crop keeps edge/corner selections inside the model image.
        // Mirror actual photo pixels AND their mask; no display border becomes context.
        let touchesEdge = selectedPixels.minX <= 0 || selectedPixels.minY <= 0 ||
            selectedPixels.maxX >= bounds.width || selectedPixels.maxY >= bounds.height
        let expanded = selectedPixels.insetBy(dx: -padding, dy: -padding).integral
        let requested = touchesEdge ? expanded : expanded.intersection(bounds)
        let roi = CGRect(x: requested.minX, y: bounds.height - requested.maxY,
                         width: requested.width, height: requested.height)
        let fullMask = CIImage(cgImage: try mask.image()).transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        let original = CIImage(cgImage: source)
        func reflected(_ input: CIImage) -> CIImage {
            let x = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * bounds.width, ty: 0)
            let y = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 2 * bounds.height)
            let tile = input.composited(over: input.transformed(by: x))
                .composited(over: input.transformed(by: y))
                .composited(over: input.transformed(by: x).transformed(by: y))
                .cropped(to: CGRect(x: 0, y: 0, width: 2 * bounds.width, height: 2 * bounds.height))
            // CIAffineTile defaults to 0.4 scale; photo context must remain 1:1.
            return tile.applyingFilter("CIAffineTile", parameters: ["inputTransform": CGAffineTransform.identity])
        }
        let scale = 800 / max(roi.width, roi.height)
        let offsetX = (800 - roi.width * scale) / 2, offsetY = (800 - roi.height * scale) / 2
        let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                         tx: offsetX - roi.minX * scale, ty: offsetY - roi.minY * scale)
        let square = CGRect(x: 0, y: 0, width: 800, height: 800)
        let modelImage: CIImage, modelMask: CIImage
        if touchesEdge {
            modelImage = reflected(original).cropped(to: roi).transformed(by: transform).clampedToExtent().cropped(to: square)
            modelMask = reflected(fullMask).cropped(to: roi).transformed(by: transform).clampedToExtent().cropped(to: square)
        } else {
            // Preserve the accepted interior-crop pipeline, including its context extent.
            guard let maskImage = context.createCGImage(fullMask, from: bounds),
                  let imageCrop = source.cropping(to: requested), let maskCrop = maskImage.cropping(to: requested) else { throw RetouchError.invalidMask }
            let placement = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offsetX, ty: offsetY)
            modelImage = CIImage(cgImage: imageCrop).clampedToExtent().transformed(by: placement).cropped(to: square)
            modelMask = CIImage(cgImage: maskCrop).transformed(by: placement)
                .composited(over: CIImage(color: .black).cropped(to: square)).cropped(to: square)
        }
        let network = try model()
        var values: [String: MLFeatureValue] = [:]
        for (name, image) in [("image", modelImage), ("mask", modelMask)] {
            guard let constraint = network.modelDescription.inputDescriptionsByName[name]?.imageConstraint else { throw RetouchError.invalidModel }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferCreate(kCFAllocatorDefault, 800, 800, constraint.pixelFormatType,
                [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer) == kCVReturnSuccess,
                let buffer = buffer else { throw RetouchError.invalidModel }
            context.render(image, to: buffer)
            values[name] = MLFeatureValue(pixelBuffer: buffer)
        }
        try cancellation.check()
        let prediction = try network.prediction(from: MLDictionaryFeatureProvider(dictionary: values))
        try cancellation.check()
        guard let output = prediction.featureValue(for: "output")?.imageBufferValue,
              CVPixelBufferGetWidth(output) == 800, CVPixelBufferGetHeight(output) == 800 else { throw RetouchError.invalidModel }
        let content = CGRect(x: offsetX, y: offsetY, width: roi.width * scale, height: roi.height * scale)
        let patch = CIImage(cvPixelBuffer: output).cropped(to: content)
            .transformed(by: CGAffineTransform(a: 1/scale, b: 0, c: 0, d: 1/scale,
                tx: -offsetX/scale + roi.minX, ty: -offsetY/scale + roi.minY))
        let foreground = patch.composited(over: original)
        let blended = foreground.applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": original, "inputMaskImage": fullMask])
        guard let result = context.createCGImage(blended, from: bounds),
              result.width == source.width, result.height == source.height else { throw RetouchError.invalidModel }
        try cancellation.check()
        return result
    }
}
