import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draw a magnifier over the original FotoSort tile at each macOS icon resolution.
guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("Usage: swift generate_viewer_icon.swift Logo.png ViewerIcon.iconset\n".utf8))
    exit(64)
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let fm = FileManager.default
guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let logo = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else {
    fatalError("Cannot load the FotoSort logo")
}
try fm.createDirectory(at: output, withIntermediateDirectories: false)

func icon(size: Int) -> CGImage {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(logo, in: CGRect(x: 0, y: 0, width: size, height: size))
    context.scaleBy(x: CGFloat(size), y: CGFloat(size))
    let ink = CGColor(red: 0.02, green: 0.025, blue: 0.06, alpha: 1)
    let lens = CGRect(x: 0.405, y: 0.167, width: 0.435, height: 0.435)
    context.setStrokeColor(ink)
    context.setLineCap(.round)
    context.setLineWidth(0.083)
    context.move(to: CGPoint(x: 0.769, y: 0.228))
    context.addLine(to: CGPoint(x: 0.913, y: 0.074))
    context.strokePath()
    context.setLineWidth(0.055)
    context.strokeEllipse(in: lens)
    return context.makeImage()!
}

for logicalSize in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let file = output.appendingPathComponent("icon_\(logicalSize)x\(logicalSize)\(suffix).png")
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            fatalError("Cannot create icon representation")
        }
        CGImageDestinationAddImage(destination, icon(size: logicalSize * scale), nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("Cannot write icon representation") }
    }
}
