import CoreImage
import Darwin

enum CompositeImageLimit {
    static let maxEdge = 24_000
    static let maxPixels = 90_000_000

    static func permits(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && width <= maxEdge && height <= maxEdge && width * height <= maxPixels
    }
}

enum UpscaleInterpolation: Int, CaseIterable {
    case lanczos, bicubic
}

struct ImageUpscale: Equatable {
    let sourceWidth: Int
    let sourceHeight: Int
    var factor: Double
    var interpolation: UpscaleInterpolation = .lanczos
    var sharpening = 0.0

    init(width: Int, height: Int) {
        sourceWidth = width
        sourceHeight = height
        factor = 1
        factor = min(2, maximumFactor)
    }

    var maximumFactor: Double {
        guard CompositeImageLimit.permits(width: sourceWidth, height: sourceHeight) else { return 1 }
        let edgeLimit = Double(CompositeImageLimit.maxEdge) / Double(max(sourceWidth, sourceHeight))
        let areaLimit = sqrt(Double(CompositeImageLimit.maxPixels) / (Double(sourceWidth) * Double(sourceHeight)))
        var upper = min(4, edgeLimit, areaLimit)
        if CompositeImageLimit.permits(width: Int((Double(sourceWidth) * upper).rounded()),
                                       height: Int((Double(sourceHeight) * upper).rounded())) { return upper }
        var lower = 1.0
        for _ in 0..<38 {
            let middle = (upper + lower) / 2
            if CompositeImageLimit.permits(width: Int((Double(sourceWidth) * middle).rounded()),
                                           height: Int((Double(sourceHeight) * middle).rounded())) {
                lower = middle
            } else { upper = middle }
        }
        return lower
    }

    var width: Int { Int((Double(sourceWidth) * factor).rounded()) }
    var height: Int { Int((Double(sourceHeight) * factor).rounded()) }
    var extent: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }
    var isLarger: Bool { width > sourceWidth || height > sourceHeight }

    enum Field: Int, CaseIterable {
        case percent, width, height, centimetres
    }

    mutating func set(_ value: String, for field: Field) -> Bool {
        guard let number = Double(value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")),
              number.isFinite, number > 0 else { return false }
        let proposed: Double
        switch field {
        case .percent: proposed = number / 100
        case .width: proposed = number.rounded() / Double(sourceWidth)
        case .height: proposed = number.rounded() / Double(sourceHeight)
        case .centimetres: proposed = number * 300 / 2.54 / Double(sourceWidth)
        }
        factor = min(maximumFactor, max(1, proposed))
        return proposed > maximumFactor
    }

    func render(_ input: CIImage, before: Bool = false) -> CIImage {
        let local = input.transformed(by: .init(translationX: -input.extent.minX, y: -input.extent.minY))
        let sx = CGFloat(width) / local.extent.width, sy = CGFloat(height) / local.extent.height
        let clamped = local.clampedToExtent()
        if before {
            return clamped.transformed(by: .init(scaleX: sx, y: sy)).cropped(to: extent)
        }
        let filter = interpolation == .lanczos ? "CILanczosScaleTransform" : "CIBicubicScaleTransform"
        let scaled = clamped.applyingFilter(filter, parameters: [kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy])
        if sharpening <= 0 { return scaled.cropped(to: extent) }
        return scaled.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: min(4, factor),
                                                                  kCIInputIntensityKey: sharpening / 100])
            .cropped(to: extent)
    }
}

enum UpscaleProvenance {
    static let key = "local.fotosort.upscaled"

    static func factor(at url: URL) -> Double? {
        var bytes = [UInt8](repeating: 0, count: 64)
        let count = getxattr(url.path, key, &bytes, bytes.count, 0, XATTR_NOFOLLOW)
        guard count > 0, let text = String(bytes: bytes.prefix(count), encoding: .utf8),
              let value = Double(text), value.isFinite, value > 1 else { return nil }
        return value
    }

    static func write(_ value: Double, to url: URL) throws {
        guard value.isFinite, value > 1 else { return }
        let bytes = Array(String(value).utf8)
        let status = bytes.withUnsafeBytes { setxattr(url.path, key, $0.baseAddress, bytes.count, 0, XATTR_NOFOLLOW) }
        guard status == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
