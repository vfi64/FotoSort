import Foundation
import CoreGraphics
import CoreImage

struct SmudgeStroke {
    let points: [CGPoint] // normalized, lower-left, independent of preview resolution
    let radius: CGFloat // fraction of the shorter image side
    let strength: CGFloat
}

// A local, deterministic brush. Sampling is restricted to actual image pixels.
final class SmudgeEngine {
    private let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])

    func render(_ source: CGImage, strokes: [SmudgeStroke], cancellation: RetouchCancellation = RetouchCancellation()) throws -> CGImage {
        try cancellation.check()
        let width = source.width, height = source.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let color = CGColorSpace(name: CGColorSpace.sRGB)!
        pixels.withUnsafeMutableBytes {
            context.render(CIImage(cgImage: source), toBitmap: $0.baseAddress!, rowBytes: width * 4,
                           bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .RGBA8, colorSpace: color)
        }
        for stroke in strokes {
            try cancellation.check()
            guard stroke.radius.isFinite, stroke.radius > 0, stroke.radius <= 1,
                  stroke.strength.isFinite, (0...1).contains(stroke.strength),
                  stroke.points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) }) else { throw RetouchError.invalidMask }
            guard stroke.points.count > 1, stroke.strength > 0 else { continue }
            let radius = max(1, stroke.radius * CGFloat(min(width, height)))
            func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * CGFloat(width - 1), y: (1 - p.y) * CGFloat(height - 1)) }
            for i in 1..<stroke.points.count {
                let a = pixel(stroke.points[i - 1]), b = pixel(stroke.points[i])
                let distance = hypot(b.x - a.x, b.y - a.y)
                guard distance > 0 else { continue }
                let steps = max(1, Int(ceil(distance / max(1, radius * 0.2))))
                let dx = (b.x - a.x) / CGFloat(steps), dy = (b.y - a.y) / CGFloat(steps)
                for step in 1...steps {
                    try cancellation.check()
                    let center = CGPoint(x: a.x + dx * CGFloat(step), y: a.y + dy * CGFloat(step))
                    let x0 = max(0, Int(floor(center.x - radius))), x1 = min(width - 1, Int(ceil(center.x + radius)))
                    let y0 = max(0, Int(floor(center.y - radius))), y1 = min(height - 1, Int(ceil(center.y + radius)))
                    let patchWidth = x1 - x0 + 1, patchHeight = y1 - y0 + 1
                    var patch = [UInt8](repeating: 0, count: patchWidth * patchHeight * 4)
                    // Read the entire brush footprint before writing, avoiding directional feedback.
                    for y in y0...y1 { for x in x0...x1 {
                        let d = hypot(CGFloat(x) - center.x, CGFloat(y) - center.y) / radius
                        let blend = d < 1 ? stroke.strength * pow(1 - d * d, 2) : 0
                        let sx = max(0, min(CGFloat(width - 1), CGFloat(x) - dx))
                        let sy = max(0, min(CGFloat(height - 1), CGFloat(y) - dy))
                        let lx = Int(floor(sx)), ly = Int(floor(sy)), hx = min(width - 1, lx + 1), hy = min(height - 1, ly + 1)
                        let fx = sx - CGFloat(lx), fy = sy - CGFloat(ly)
                        for c in 0..<4 {
                            let v00 = CGFloat(pixels[(ly * width + lx) * 4 + c]), v10 = CGFloat(pixels[(ly * width + hx) * 4 + c])
                            let v01 = CGFloat(pixels[(hy * width + lx) * 4 + c]), v11 = CGFloat(pixels[(hy * width + hx) * 4 + c])
                            let sample = (v00 * (1 - fx) + v10 * fx) * (1 - fy) + (v01 * (1 - fx) + v11 * fx) * fy
                            let value = CGFloat(pixels[(y * width + x) * 4 + c]) * (1 - blend) + sample * blend
                            patch[((y - y0) * patchWidth + x - x0) * 4 + c] = UInt8(max(0, min(255, value.rounded())))
                        }
                    }}
                    for y in y0...y1 {
                        let destination = (y * width + x0) * 4, start = (y - y0) * patchWidth * 4
                        pixels.replaceSubrange(destination..<(destination + patchWidth * 4), with: patch[start..<(start + patchWidth * 4)])
                    }
                }
            }
        }
        try cancellation.check()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let result = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: width * 4, space: color, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { throw RetouchError.invalidMask }
        return result
    }
}
