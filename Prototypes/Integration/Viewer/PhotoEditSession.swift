import AppKit
import CoreImage
import ImageIO

/// Owns the upright working pixels and regional undo patches. The original file is
/// identified here but all filesystem changes go through the Viewer save workflow.
final class PhotoEditSession {
    let source: PhotoRegionSource
    private var canvas: CGImage
    private(set) var frame: CGRect
    private var revision = 0
    private var nextRevision = 0
    private var undoStack = [Change]()
    private var redoStack = [Change]()
    private var historyBytes = 0
    private(set) var trimmedHistory = false
    private static let renderer = CIContext()

    private struct Change {
        let beforeRevision: Int
        let afterRevision: Int
        let beforeFrame: CGRect
        let afterFrame: CGRect
        let patch: (rect: CGRect, before: CGImage, after: CGImage)?

        var bytes: Int {
            guard let patch else { return 0 }
            return patch.before.bytesPerRow * patch.before.height + patch.after.bytesPerRow * patch.after.height
        }
    }

    var hasChanges: Bool { revision != 0 }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var size: CGSize { frame.size }

    static func upright(_ source: PhotoRegionSource) throws -> CGImage {
        guard source.identity.matches(source.url),
              let readable = CGImageSourceCreateWithURL(source.url as CFURL, nil),
              CGImageSourceGetCount(readable) == 1,
              let original = CGImageSourceCreateImageAtIndex(readable, 0, nil),
              original.height > 0, original.width <= 64_000_000 / original.height else {
            throw editOutputError("Das Bild wurde geändert oder ist zu groß für die Bearbeitung.",
                                  "The photo changed or is too large to edit.")
        }
        let tag = PhotoOrientationState(source.url, source: readable).displayedTag
        let oriented = CIImage(cgImage: original).oriented(forExifOrientation: Int32(tag))
        guard oriented.extent.size == source.pixelSize, source.identity.matches(source.url) else {
            throw editOutputError("Die Arbeitsdatei wurde geändert.", "The working file changed.")
        }
        return tag == 1 ? original : try render(oriented, at: oriented.extent, profile: original)
    }

    init(_ source: PhotoRegionSource) throws {
        self.source = source
        canvas = try Self.upright(source)
        frame = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
    }

    func image() throws -> CGImage {
        let current = CIImage(cgImage: canvas)
        let crop = CGRect(x: frame.minX, y: CGFloat(canvas.height) - frame.maxY, width: frame.width, height: frame.height)
        if frame == current.extent { return canvas }
        if let image = canvas.cropping(to: crop) { return image }
        return try Self.render(current, at: frame, profile: canvas)
    }

    func cropped(to mask: PhotoMask) -> Bool {
        guard mask.hasPixels else { return false }
        let target = mask.ciRect(mask.bounds).offsetBy(dx: frame.minX, dy: frame.minY)
        guard frame.contains(target), target != frame else { return false }
        let oldFrame = frame
        frame = target
        record(oldFrame: oldFrame, patch: nil)
        return true
    }

    @discardableResult
    func fill(_ mask: PhotoMask, color: CIColor?) throws -> Bool {
        guard mask.hasPixels, let coverage = mask.coreImage(at: frame.origin) else { return false }
        let area = mask.ciRect(mask.bounds).offsetBy(dx: frame.minX, dy: frame.minY)
        let base = CIImage(cgImage: canvas)
        let edited = Self.blend(CIImage(color: color ?? .clear), into: base, mask: coverage)
        return try changePixels(edited, in: area)
    }

    @discardableResult
    func paste(_ paste: PhotoPaste) throws -> Bool {
        let lifted = CIImage(cgImage: paste.image)
            .transformed(by: paste.placement.transform(from: paste.imageSize))
            .transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY))
        let area = frame.intersection(lifted.extent.integral)
        guard !area.isEmpty else { return false }
        return try changePixels(lifted.composited(over: CIImage(cgImage: canvas)), in: area)
    }

    static func copy(_ mask: PhotoMask, from image: CGImage, to board: NSPasteboard) throws {
        guard mask.hasPixels, let coverage = mask.coreImage() else { return }
        let masked = blend(CIImage(cgImage: image), into: CIImage(color: .clear), mask: coverage)
        let result = try render(masked, at: mask.ciRect(mask.bounds), profile: image)
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else {
            throw copyError
        }
        CGImageDestinationAddImage(output, result, nil)
        guard CGImageDestinationFinalize(output) else { throw copyError }
        board.clearContents()
        guard board.setData(bytes as Data, forType: .png) else { throw copyError }
    }

    func history(undo: Bool) throws -> Bool {
        guard let step = (undo ? undoStack : redoStack).last else { return false }
        if let patch = step.patch {
            canvas = try replacing(patch.rect, with: undo ? patch.before : patch.after)
        }
        frame = undo ? step.beforeFrame : step.afterFrame
        revision = undo ? step.beforeRevision : step.afterRevision
        if undo {
            undoStack.removeLast()
            redoStack.append(step)
        } else {
            redoStack.removeLast()
            undoStack.append(step)
        }
        return true
    }

    private func changePixels(_ updated: CIImage, in rect: CGRect) throws -> Bool {
        let old = try Self.render(CIImage(cgImage: canvas), at: rect, profile: canvas)
        let new = try Self.render(updated, at: rect, profile: canvas)
        canvas = try replacing(rect, with: new)
        record(oldFrame: frame, patch: (rect, old, new))
        return true
    }

    private func replacing(_ rect: CGRect, with patch: CGImage) throws -> CGImage {
        let old = CIImage(cgImage: canvas)
        let positioned = CIImage(cgImage: patch)
            .transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))
        let mask = CIImage(color: .white).cropped(to: rect).composited(over: CIImage(color: .black))
        return try Self.render(Self.blend(positioned, into: old, mask: mask), at: old.extent, profile: canvas)
    }

    private func record(oldFrame: CGRect, patch: (CGRect, CGImage, CGImage)?) {
        for step in redoStack { historyBytes -= step.bytes }
        redoStack.removeAll()
        nextRevision += 1
        let step = Change(beforeRevision: revision, afterRevision: nextRevision,
                          beforeFrame: oldFrame, afterFrame: frame, patch: patch)
        revision = nextRevision
        undoStack.append(step)
        historyBytes += step.bytes
        while undoStack.count > 30 || historyBytes > 1_000_000_000 {
            historyBytes -= undoStack.removeFirst().bytes
            trimmedHistory = true
        }
    }

    private static func blend(_ edited: CIImage, into base: CIImage, mask: CIImage) -> CIImage {
        edited.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: base, kCIInputMaskImageKey: mask])
    }

    static func render(_ input: CIImage, at area: CGRect, profile: CGImage) throws -> CGImage {
        guard !area.isEmpty, let image = renderer.createCGImage(input, from: area,
                format: profile.bitsPerComponent > 8 ? .RGBA16 : .RGBA8, colorSpace: photoRGBProfile(profile)) else {
            throw editOutputError("Die Pixel konnten nicht verarbeitet werden.", "Could not render the image pixels.")
        }
        return image
    }

    static func hasTransparency(_ image: CGImage) -> Bool {
        guard [.first, .last, .premultipliedFirst, .premultipliedLast].contains(image.alphaInfo) else { return false }
        let input = CIImage(cgImage: image)
        let minimum = input.applyingFilter("CIAreaMinimum", parameters: [kCIInputExtentKey: CIVector(cgRect: input.extent)])
        var pixel = [Float](repeating: 0, count: 4)
        renderer.render(minimum, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                        format: .RGBAf, colorSpace: nil)
        return pixel[3] < 0.99999
    }

    private static var copyError: Error {
        editOutputError("Die Auswahl konnte nicht kopiert werden.", "Could not copy the selection.")
    }
}
