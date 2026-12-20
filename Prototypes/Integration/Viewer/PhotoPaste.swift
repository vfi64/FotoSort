import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

enum PhotoClipboard {
    private static let types: [NSPasteboard.PasteboardType] = [
        .png, .tiff, .init(UTType.jpeg.identifier), .init(UTType.heic.identifier), .init("public.heif"),
    ]

    static func containsImage(_ board: NSPasteboard) -> Bool {
        board.availableType(from: types) != nil
    }

    static func image(from board: NSPasteboard) throws -> CGImage {
        let failure = editOutputError("Die Zwischenablage enthält kein lesbares Einzelbild oder das Bild ist zu groß.",
                                      "The clipboard does not contain a readable still image, or the image is too large.")
        let maxPixels = 64_000_000
        guard let type = board.availableType(from: types), let data = board.data(forType: type),
              data.count <= 64 * 1024 * 1024, let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0, width <= maxPixels / height,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == width, image.height == height else { throw failure }
        let orientation = info[kCGImagePropertyOrientation] as? Int ?? 1
        guard (2...8).contains(orientation) else { return image }
        let upright = CIImage(cgImage: image).oriented(forExifOrientation: Int32(orientation))
        guard let rendered = renderedPhoto(upright, from: upright.extent, profileOf: image) else { throw failure }
        return rendered
    }
}

func renderedPhoto(_ image: CIImage, from bounds: CGRect, profileOf original: CGImage) -> CGImage? {
    CIContext().createCGImage(image, from: bounds, format: original.bitsPerComponent > 8 ? .RGBA16 : .RGBA8,
                              colorSpace: photoRGBProfile(original))
}

/// All placement coordinates are in the upright destination's pixels, measured from its lower left.
struct PhotoPlacement {
    var center: CGPoint
    var size: CGSize
    var angle: CGFloat = 0

    func transform(from source: CGSize) -> CGAffineTransform {
        CGAffineTransform(translationX: -source.width / 2, y: -source.height / 2)
            .concatenating(CGAffineTransform(scaleX: size.width / source.width, y: size.height / source.height))
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
    }

    func point(x: CGFloat, y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
            .applying(CGAffineTransform(rotationAngle: angle))
            .applying(CGAffineTransform(translationX: center.x, y: center.y))
    }

    func local(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - center.x, y: point.y - center.y).applying(CGAffineTransform(rotationAngle: -angle))
    }

    enum Handle {
        case move, rotate, resize(x: CGFloat, y: CGFloat)
    }

    func changing(_ handle: Handle, from start: CGPoint, to end: CGPoint, proportional: Bool) -> Self {
        var result = self
        switch handle {
        case .move:
            result.center.x += end.x - start.x
            result.center.y += end.y - start.y
        case .rotate:
            let delta = atan2(end.y - center.y, end.x - center.x) - atan2(start.y - center.y, start.x - center.x)
            result.angle = (angle + delta).truncatingRemainder(dividingBy: 2 * .pi)
        case .resize(let x, let y):
            let a = local(start), b = local(end)
            let limit: CGFloat = 131_072
            var width = min(limit, max(1, size.width + (b.x - a.x) * x))
            var height = min(limit, max(1, size.height + (b.y - a.y) * y))
            if proportional {
                let w = width / size.width, h = height / size.height
                let scale = abs(w - 1) >= abs(h - 1) ? w : h
                let safeScale = min(limit / max(size.width, size.height),
                                    max(scale, 1 / min(size.width, size.height)))
                width = size.width * safeScale
                height = size.height * safeScale
            }
            result.size = CGSize(width: width, height: height)
            result.center = point(x: x * (width - size.width) / 2, y: y * (height - size.height) / 2)
        }
        return result
    }
}

struct PhotoPaste {
    let source: PhotoRegionSource
    let image: CGImage
    var placement: PhotoPlacement

    init(source: PhotoRegionSource, image: CGImage, anchor: CGPoint?) {
        self.source = source
        self.image = image
        let size = CGSize(width: image.width, height: image.height)
        let origin = anchor.map { CGPoint(x: $0.x.rounded(), y: $0.y.rounded() - size.height) }
            ?? CGPoint(x: floor((source.pixelSize.width - size.width) / 2),
                       y: floor((source.pixelSize.height - size.height) / 2))
        placement = PhotoPlacement(center: CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2),
                                   size: size)
    }

    var imageSize: CGSize { CGSize(width: image.width, height: image.height) }

    func render(over target: CIImage) -> CIImage? {
        let layer = CIImage(cgImage: image).transformed(by: placement.transform(from: imageSize))
        guard !target.extent.intersection(layer.extent).isEmpty else { return nil }
        return layer.composited(over: target).cropped(to: target.extent)
    }
}

extension PreviewView {
    func imageToView(_ pixels: CGSize) -> CGAffineTransform {
        let frame = imageFrame
        return CGAffineTransform(a: frame.width / pixels.width, b: 0, c: 0, d: frame.height / pixels.height,
                                 tx: frame.minX, ty: frame.minY)
    }

    private func pasteHandles(_ paste: PhotoPaste) -> [(CGPoint, PhotoPlacement.Handle)] {
        let placement = paste.placement
        let transform = imageToView(paste.source.pixelSize)
        func visiblePoint(_ point: CGPoint, inset: CGFloat) -> CGPoint {
            let frame = bounds.insetBy(dx: min(inset, bounds.width / 2), dy: min(inset, bounds.height / 2))
            let location = point.applying(transform)
            return CGPoint(x: min(frame.maxX, max(frame.minX, location.x)),
                           y: min(frame.maxY, max(frame.minY, location.y)))
        }

        let scale = hypot(transform.a * sin(placement.angle), transform.d * cos(placement.angle))
        let rotationOffset = 24 / max(scale, .leastNormalMagnitude)
        let rotation = visiblePoint(placement.point(x: 0, y: placement.size.height / 2 + rotationOffset), inset: 24)
        var points = [(rotation, PhotoPlacement.Handle.rotate)]
        for y in [CGFloat(-1), 0, 1] {
            for x in [CGFloat(-1), 0, 1] where x != 0 || y != 0 {
                let point = placement.point(x: x * placement.size.width / 2, y: y * placement.size.height / 2)
                points.append((visiblePoint(point, inset: 7), .resize(x: x, y: y)))
            }
        }
        return points
    }

    func pasteHandle(at point: CGPoint, in paste: PhotoPaste) -> PhotoPlacement.Handle? {
        if let (_, handle) = pasteHandles(paste).first(where: {
            hypot(point.x - $0.0.x, point.y - $0.0.y) <= 7
        }) { return handle }
        let location = point.applying(imageToView(paste.source.pixelSize).inverted())
        let local = paste.placement.local(location)
        guard abs(local.x) <= paste.placement.size.width / 2,
              abs(local.y) <= paste.placement.size.height / 2 else { return nil }
        return .move
    }

    func drawPhotoPaste(_ paste: PhotoPaste) {
        let transform = paste.placement.transform(from: paste.imageSize)
            .concatenating(imageToView(paste.source.pixelSize))
        NSGraphicsContext.saveGraphicsState()
        let drawing = NSAffineTransform()
        drawing.transformStruct = NSAffineTransformStruct(m11: transform.a, m12: transform.b,
                                                           m21: transform.c, m22: transform.d,
                                                           tX: transform.tx, tY: transform.ty)
        drawing.concat()
        pasteImagePreview?.draw(in: CGRect(origin: .zero, size: paste.imageSize))
        NSGraphicsContext.restoreGraphicsState()

        let outline = NSBezierPath()
        outline.move(to: CGPoint.zero.applying(transform))
        for point in [CGPoint(x: paste.imageSize.width, y: 0),
                      CGPoint(x: paste.imageSize.width, y: paste.imageSize.height),
                      CGPoint(x: 0, y: paste.imageSize.height)] {
            outline.line(to: point.applying(transform))
        }
        outline.close()
        drawSelectionOutline(outline)
        let handles = pasteHandles(paste)
        if let rotation = handles.first?.0 {
            let stem = NSBezierPath()
            stem.move(to: CGPoint(x: paste.imageSize.width / 2, y: paste.imageSize.height).applying(transform))
            stem.line(to: rotation)
            drawSelectionOutline(stem)
        }
        for (point, handle) in handles {
            let marker = CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7)
            let path: NSBezierPath
            if case .rotate = handle { path = NSBezierPath(ovalIn: marker) }
            else { path = NSBezierPath(rect: marker) }
            NSColor.white.setFill()
            path.fill()
            NSColor.black.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }
}

extension Viewer {
    var canPastePhoto: Bool {
        guard !conversionInProgress, valid, !picture.isHidden, picture.image != nil, video.isHidden,
              let source = picture.regionSource, source.url == paths[index] else { return false }
        return !folderLocks.skips(source.url) && checkedMedia(source.url)
    }

    func beginPhotoPaste(from board: NSPasteboard = .general) {
        guard canPastePhoto, let original = picture.regionSource else { return }
        let source = original.resized(to: photoSession?.size ?? original.pixelSize)
        guard picture.photoPaste == nil else {
            reportViewerStatus(fsText("Übernimm den eingefügten Ausschnitt mit ⏎ oder verwirf ihn mit Esc.",
                                      "Apply the pasted image with Return or discard it with Escape."))
            return
        }
        do {
            guard source.identity.matches(source.url) else {
                throw editOutputError("Das Zielbild wurde zwischenzeitlich geändert.", "The destination photo has changed.")
            }
            let image = try PhotoClipboard.image(from: board)
            let anchor: CGPoint?
            if let region = picture.region {
                let size = source.pixelSize
                anchor = CGPoint(x: region.fraction.minX * size.width, y: (1 - region.fraction.minY) * size.height)
            } else if let mask = picture.photoMask {
                anchor = CGPoint(x: mask.bounds.minX, y: source.pixelSize.height - mask.bounds.minY)
            } else {
                anchor = nil
            }
            closePhotoTool()
            photoVisionRequest = nil
            picture.clearPhotoRegion()
            picture.photoPaste = PhotoPaste(source: source, image: image, anchor: anchor)
            window.makeFirstResponder(picture)
            reportPhotoAction(fsText("Ziehen zum Platzieren · Griffe für Größe und Drehung · ⏎ oder daneben klicken zum Absetzen · Esc Verwerfen",
                                      "Drag to move · Handles resize and rotate · Return or click outside to place · Esc to discard"))
        } catch { operationError(error.localizedDescription) }
    }

    @objc func pastePhotoFromMenu(_ sender: NSMenuItem) {
        beginPhotoPaste()
    }

    @objc func applyPhotoPasteFromMenu(_ sender: NSMenuItem) { applyPhotoPaste() }
    @objc func discardPhotoPasteFromMenu(_ sender: NSMenuItem) { discardPhotoPaste() }

    func discardPhotoPaste() {
        picture.photoPaste = nil
        if photoSession?.hasChanges == true {
            reportPhotoAction(fsText("Einfügen verworfen", "Paste discarded"))
        } else {
            viewerStatusNotice = nil
            if valid { label(fsText("Einfügen verworfen", "Paste discarded")) }
        }
    }

    @discardableResult
    func applyPhotoPaste() -> Bool {
        guard let paste = picture.photoPaste, !conversionInProgress else { return false }
        do {
            let session = try photoSession ?? PhotoEditSession(paste.source)
            let changed = try session.paste(paste)
            let target = CGRect(origin: .zero, size: session.size)
            let placement = CGRect(origin: .zero, size: paste.imageSize).applying(paste.placement.transform(from: paste.imageSize))
            guard !target.intersection(placement).isEmpty else {
                reportPhotoAction(fsText("Verschiebe den eingefügten Ausschnitt ins Bild.", "Move the pasted image into the photo."))
                return false
            }
            picture.photoPaste = nil
            if changed { try showPhotoSession(session) }
            else { discardPhotoPaste() }
            return true
        } catch { operationError(error.localizedDescription); return false }
    }

    /// The caller resumes immediately after discard, or after a successful asynchronous save.
    func resolvePhotoPasteBeforeLeaving(_ proceed: @escaping () -> Void) -> Bool {
        guard hasPendingPhotoWork else {
            if photoSession != nil { discardPhotoSession(redraw: false) }
            return true
        }
        guard !conversionInProgress, NSApp.modalWindow == nil, window.attachedSheet == nil else { return false }
        let alert = NSAlert()
        alert.messageText = fsText("Ungesicherte Bildänderungen", "Unsaved photo changes")
        alert.informativeText = fsText("Sichere oder verwirf deine Änderungen vor dem Wechsel.",
                                     "Save or discard your changes before leaving this photo.")
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        alert.addButton(withTitle: fsText("Verwerfen", "Discard"))
        alert.addButton(withTitle: fsText("Sichern …", "Save…"))
        switch fsReadableAlert(alert) {
        case .alertSecondButtonReturn: discardPhotoSession(redraw: false); return true
        case .alertThirdButtonReturn: savePhotoSession(onSave: proceed); return false
        default: return false
        }
    }
}
