import CoreImage

struct LightSample {
    let bins: [[Int]]
    let neutralChannels: [Double]?

    init?(_ image: CGImage, estimateWhiteBalance: Bool = false) {
        let size = 128
        let color = CGColorSpace(name: CGColorSpace.sRGB)!
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let rendered = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: size, height: size,
                                          bitsPerComponent: 8, bytesPerRow: size * 4, space: color,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                              CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard rendered else { return nil }

        var bins = Array(repeating: Array(repeating: 0, count: 256), count: 4)
        var neutralCount = 0
        var totals = [0.0, 0.0, 0.0]
        for offset in stride(from: 0, to: bytes.count, by: 4) where bytes[offset + 3] == 255 {
            let red = Int(bytes[offset]), green = Int(bytes[offset + 1]), blue = Int(bytes[offset + 2])
            let luminance = Int(0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue))
            bins[0][red] += 1
            bins[1][green] += 1
            bins[2][blue] += 1
            bins[3][luminance] += 1
            if estimateWhiteBalance, (64...215).contains(luminance),
               max(red, green, blue) - min(red, green, blue) <= 27 {
                neutralCount += 1
                totals[0] += pow(Double(red) / 255, 2.2)
                totals[1] += pow(Double(green) / 255, 2.2)
                totals[2] += pow(Double(blue) / 255, 2.2)
            }
        }
        self.bins = bins
        neutralChannels = neutralCount >= max(32, bins[3].reduce(0, +) / 20) ? totals : nil
    }
}

struct LightOptimization: Equatable {
    let exposure: Double
    let shadows: Double
    let highlights: Double
    let neutralGains: [Double]?

    init?(sample: LightSample) {
        let luminance = sample.bins[3]
        let count = luminance.reduce(0, +)
        guard count > 0 else { return nil }
        func quantile(_ fraction: Double) -> Double {
            var cumulative = 0
            for (value, occurrences) in luminance.enumerated() {
                cumulative += occurrences
                if Double(cumulative) >= Double(count) * fraction { return Double(value) / 255 }
            }
            return 1
        }
        let low = quantile(0.1), middle = quantile(0.5), high = quantile(0.985)
        let requestedEV = max(-0.45, min(0.65, 0.65 * log2(0.46 / max(0.02, middle))))
        let headroom = max(0, -2.0 * log2(max(0.05, high)))
        exposure = min(requestedEV, headroom)
        shadows = min(0.24, max(0, (0.25 - low) * 0.8))
        highlights = min(0.16, max(0, (high - 0.82) * 0.8))
        neutralGains = sample.neutralChannels.map { channels in
            let reference = channels.reduce(0, +) / 3
            return channels.map { min(1.09, max(0.91, reference / $0)) }
        }
    }

    func apply(to input: CIImage, strength: Double, whiteBalance: Bool) -> CIImage {
        guard strength > 0 else { return input }
        let bounds = input.extent
        var image = input
        if exposure != 0 { image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": exposure * strength]) }
        if shadows != 0 || highlights != 0 {
            image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": shadows * strength, "inputHighlightAmount": 1 - highlights * strength,
            ])
        }
        if whiteBalance, let gains = neutralGains {
            let adjusted = gains.map { 1 + ($0 - 1) * strength }
            image = image.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: adjusted[0], y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: adjusted[1], z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: adjusted[2], w: 0),
            ])
        }
        return image.cropped(to: bounds)
    }
}
