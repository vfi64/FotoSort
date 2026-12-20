import AppKit
import CoreImage
import Vision

/// Image coordinates use pixel edges and a top-left origin, like PhotoRegion.
struct PhotoMask {
    let width: Int
    let height: Int
    let bounds: CGRect
    private let coverage: Data?

    init(width: Int, height: Int, rect: CGRect, coverage: Data? = nil) {
        self.width = width
        self.height = height
        let image = CGRect(x: 0, y: 0, width: width, height: height)
        self.bounds = rect.integral.intersection(image)
        self.coverage = coverage
    }

    var hasPixels: Bool { !bounds.isEmpty }

    func inverted() -> Self {
        var pixels = Data(count: width * height)
        pixels.withUnsafeMutableBytes { raw in
            let output = raw.bindMemory(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width { output[y * width + x] = 255 - value(x, y) }
            }
        }
        return Self.raster(width: width, height: height, pixels: pixels)
    }

    func value(_ x: Int, _ y: Int) -> UInt8 {
        if let coverage, (0..<width).contains(x), (0..<height).contains(y) {
            return coverage[y * width + x]
        }
        return coverage == nil && bounds.contains(CGPoint(x: x, y: y)) ? 255 : 0
    }

    static func raster(width: Int, height: Int, pixels: Data) -> Self {
        var left = width, top = height, right = 0, bottom = 0
        pixels.withUnsafeBytes { raw in
            let values = raw.bindMemory(to: UInt8.self)
            for y in 0..<height {
                let row = y * width
                for x in 0..<width where values[row + x] != 0 {
                    left = min(left, x); right = max(right, x + 1)
                    top = min(top, y); bottom = y + 1
                }
            }
        }
        let bounds = left < right && top < bottom
            ? CGRect(x: left, y: top, width: right - left, height: bottom - top) : .zero
        return Self(width: width, height: height, rect: bounds, coverage: pixels)
    }

    func coreImage(at origin: CGPoint = .zero) -> CIImage? {
        if let coverage {
            guard let provider = CGDataProvider(data: coverage as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { return nil }
            return CIImage(cgImage: image, options: [.colorSpace: NSNull()])
                .transformed(by: CGAffineTransform(translationX: origin.x, y: origin.y))
        }
        let rect = ciRect(bounds).offsetBy(dx: origin.x, dy: origin.y)
        return CIImage(color: .white).cropped(to: rect).composited(over:
            CIImage(color: .black).cropped(to: CGRect(origin: origin, size: CGSize(width: width, height: height))))
    }

    func ciRect(_ topLeft: CGRect) -> CGRect {
        CGRect(x: topLeft.minX, y: CGFloat(height) - topLeft.maxY, width: topLeft.width, height: topLeft.height)
    }

    func outline() -> NSBezierPath {
        if coverage == nil { return NSBezierPath(rect: bounds) }
        let path = NSBezierPath()
        guard hasPixels else { return path }
        let stride = max(1, (max(width, height) + 639) / 640)
        func selected(_ x: Int, _ y: Int) -> Bool {
            value(min(x + stride / 2, width - 1), min(y + stride / 2, height - 1)) >= 128 && x < width && y < height && x >= 0 && y >= 0
        }
        func line(_ x: Int, _ y: Int, _ endX: Int, _ endY: Int) {
            path.move(to: CGPoint(x: x, y: y))
            path.line(to: CGPoint(x: endX, y: endY))
        }
        for y in Swift.stride(from: 0, to: height, by: stride) {
            for x in Swift.stride(from: 0, to: width, by: stride) where selected(x, y) {
                let right = min(width, x + stride), bottom = min(height, y + stride)
                if !selected(x, y - stride) { line(x, y, right, y) }
                if !selected(x, y + stride) { line(x, bottom, right, bottom) }
                if !selected(x - stride, y) { line(x, y, x, bottom) }
                if !selected(x + stride, y) { line(right, y, right, bottom) }
            }
        }
        return path
    }
}

struct PhotoFillOptions {
    var tolerance = 20
    var contiguous = true
    var smooth = true
}

func photoFillMask(_ image: CGImage, x: Int, y: Int, options: PhotoFillOptions) -> PhotoMask? {
    let width = image.width, height = image.height
    guard (0..<width).contains(x), (0..<height).contains(y),
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let rgba = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let start = y * width + x
    let limit = min(100, max(0, options.tolerance)) * 255 / 100
    func similar(_ index: Int) -> Bool {
        for channel in 0..<4 where abs(Int(rgba[index * 4 + channel]) - Int(rgba[start * 4 + channel])) > limit {
            return false
        }
        return true
    }
    var mask = Data(count: width * height)
    mask.withUnsafeMutableBytes { raw in
        let result = raw.bindMemory(to: UInt8.self)
        if options.contiguous {
            var queue = [Int32(start)]
            result[start] = 255
            var next = 0
            func visit(_ entry: Int) {
                guard result[entry] == 0, similar(entry) else { return }
                result[entry] = 255
                queue.append(Int32(entry))
            }
            while next < queue.count {
                let current = Int(queue[next])
                next += 1
                if current % width > 0 { visit(current - 1) }
                if current % width < width - 1 { visit(current + 1) }
                if current >= width { visit(current - width) }
                if current + width < result.count { visit(current + width) }
            }
        } else {
            for index in result.indices where similar(index) { result[index] = 255 }
        }
    }
    if options.smooth {
        let original = mask
        original.withUnsafeBytes { source in
            mask.withUnsafeMutableBytes { destination in
                let pixels = source.bindMemory(to: UInt8.self)
                let output = destination.bindMemory(to: UInt8.self)
                for row in 0..<height {
                    let center = row * width
                    let above = max(0, row - 1) * width
                    let below = min(height - 1, row + 1) * width
                    for column in 0..<width {
                        let value = Int(pixels[center + column]) * 4
                        let horizontal = Int(pixels[center + max(0, column - 1)]) + Int(pixels[center + min(width - 1, column + 1)])
                        let vertical = Int(pixels[above + column]) + Int(pixels[below + column])
                        output[center + column] = UInt8((value + horizontal + vertical) / 8)
                    }
                }
            }
        }
    }
    return .raster(width: width, height: height, pixels: mask)
}

struct PhotoForeground {
    private let handler: VNImageRequestHandler
    private let observation: VNInstanceMaskObservation
    let width: Int
    let height: Int

    init?(_ image: CGImage) throws {
        handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
        observation = result
        width = image.width
        height = image.height
    }

    func mask(at point: CGPoint? = nil) throws -> PhotoMask? {
        let labels = observation.instanceMask
        CVPixelBufferLockBaseAddress(labels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(labels, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(labels) == kCVPixelFormatType_OneComponent8,
              let base = CVPixelBufferGetBaseAddress(labels)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(labels), h = CVPixelBufferGetHeight(labels), row = CVPixelBufferGetBytesPerRow(labels)
        let instance: Int?
        if let point {
            let x = min(w - 1, max(0, Int(point.x * CGFloat(w) / CGFloat(width))))
            let y = min(h - 1, max(0, Int(point.y * CGFloat(h) / CGFloat(height))))
            instance = Int(base[y * row + x])
        } else {
            var counts = [Int](repeating: 0, count: 256)
            for y in 0..<h { for x in 0..<w { counts[Int(base[y * row + x])] += 1 } }
            instance = observation.allInstances.max { counts[$0] < counts[$1] }
        }
        guard let instance, observation.allInstances.contains(instance) else { return nil }
        let scaled = try observation.generateScaledMaskForImage(forInstances: IndexSet(integer: instance), from: handler)
        CVPixelBufferLockBaseAddress(scaled, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(scaled, .readOnly) }
        guard CVPixelBufferGetWidth(scaled) == width, CVPixelBufferGetHeight(scaled) == height,
              let raw = CVPixelBufferGetBaseAddress(scaled) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(scaled)
        var mask = Data()
        mask.reserveCapacity(width * height)
        switch CVPixelBufferGetPixelFormatType(scaled) {
        case kCVPixelFormatType_OneComponent8:
            for y in 0..<height { mask.append(raw.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self), count: width) }
        case kCVPixelFormatType_OneComponent32Float:
            mask.count = width * height
            mask.withUnsafeMutableBytes { out in
                let values = out.bindMemory(to: UInt8.self)
                for y in 0..<height {
                    let source = raw.advanced(by: y * rowBytes).assumingMemoryBound(to: Float.self)
                    for x in 0..<width {
                        let value = source[x]
                        values[y * width + x] = value.isFinite ? UInt8(max(0, min(255, value * 255))) : 0
                    }
                }
            }
        default: return nil
        }
        let selection = PhotoMask.raster(width: width, height: height, pixels: mask)
        return selection.hasPixels ? selection : nil
    }
}
