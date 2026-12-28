import AppKit
import CoreImage
import Darwin
import ImageIO
import UniformTypeIdentifiers

/// A viewport rectangle expressed in the oriented image, with the origin at its top left.
struct PhotoRegion {
    let fraction: CGRect

    init?(from start: CGPoint, to end: CGPoint, in image: CGRect) {
        let drag = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(end.x - start.x), height: abs(end.y - start.y))
        let area = drag.intersection(image)
        guard !area.isEmpty, !image.isEmpty else { return nil }
        fraction = CGRect(x: (area.minX - image.minX) / image.width, y: (image.maxY - area.maxY) / image.height,
                          width: area.width / image.width, height: area.height / image.height)
    }

    func bounds(in image: CGRect) -> CGRect {
        CGRect(x: image.minX + fraction.minX * image.width, y: image.maxY - fraction.maxY * image.height,
               width: fraction.width * image.width, height: fraction.height * image.height)
    }

    func pixels(width: Int, height: Int) -> CGRect {
        func snap(_ value: CGFloat, limit: Int) -> CGFloat {
            let pixel = min(CGFloat(limit), max(0, value * CGFloat(limit)))
            return abs(pixel - pixel.rounded()) < 0.0000001 ? pixel.rounded() : pixel
        }
        let left = floor(snap(fraction.minX, limit: width))
        let top = floor(snap(fraction.minY, limit: height))
        let right = ceil(snap(fraction.maxX, limit: width))
        let bottom = ceil(snap(fraction.maxY, limit: height))
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}

struct PhotoRegionSource {
    let url: URL
    let identity: EditFileIdentity
    let pixelSize: CGSize

    func resized(to size: CGSize) -> Self {
        Self(url: url, identity: identity, pixelSize: size)
    }

    private init(url: URL, identity: EditFileIdentity, pixelSize: CGSize) {
        self.url = url
        self.identity = identity
        self.pixelSize = pixelSize
    }

    init?(_ url: URL, image: CGImageSource, identity: EditFileIdentity?) {
        guard imageRotationExtensions.contains(url.pathExtension.lowercased()),
              CGImageSourceGetCount(image) == 1, let identity, identity.matches(url),
              let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0 else { return nil }
        let swapsAxes = PhotoOrientationState(url, source: image).displayedTag >= 5
        self.pixelSize = CGSize(width: swapsAxes ? height : width, height: swapsAxes ? width : height)
        self.url = url
        self.identity = identity
    }
}

enum PhotoImageEdit {
    case crop(PhotoRegionSource, PhotoRegion)
    case paste(PhotoPaste)
    case session(PhotoRegionSource, CGImage)
    case upscale(PhotoRegionSource, ImageUpscale)

    var source: PhotoRegionSource {
        switch self {
        case .crop(let source, _): return source
        case .paste(let paste): return paste.source
        case .session(let source, _), .upscale(let source, _): return source
        }
    }

    var name: String {
        switch self {
        case .crop: return "crop"
        case .paste: return "paste"
        case .session: return "edit"
        case .upscale: return "upscale"
        }
    }
}

enum PhotoCopyFormat: String {
    case png, jpeg, heic

    var title: String { rawValue.uppercased() }
    var type: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        }
    }

    init(extension suffix: String) {
        switch suffix.lowercased() {
        case "jpg", "jpeg": self = .jpeg
        case "heic", "heif": self = .heic
        default: self = .png
        }
    }

    static func choices(for source: URL) -> [Self] {
        switch Self(extension: source.pathExtension) {
        case .jpeg: return [.jpeg, .heic]
        case .heic: return [.heic, .jpeg]
        case .png: return [.png]
        }
    }

    func fileExtension(for source: URL) -> String {
        if self == .jpeg { return source.pathExtension.lowercased() == "jpeg" ? "jpeg" : "jpg" }
        return rawValue
    }
}

struct EditedPhoto {
    let image: CGImage
    private let properties: [CFString: Any]
    private let originalProfile: Data?
    private let originalDepth: Int
    private let source: PhotoRegionSource
    private let isSession: Bool
    private let isUpscale: Bool
    let hasTransparency: Bool

    init(_ source: PhotoRegionSource, region: PhotoRegion) throws {
        try self.init(.crop(source, region))
    }

    init(_ edit: PhotoImageEdit) throws {
        let source = edit.source
        let url = source.url
        guard source.identity.matches(url), let input = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(input) == 1,
              var properties = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let original = CGImageSourceCreateImageAtIndex(input, 0, nil) else {
            throw editOutputError("Das ausgewählte Bild wurde geändert oder konnte nicht gelesen werden.",
                                  "The selected photo changed or could not be read.")
        }
        let tag = PhotoOrientationState(url, source: input).displayedTag
        let width = tag >= 5 ? original.height : original.width
        let height = tag >= 5 ? original.width : original.height
        guard source.pixelSize == CGSize(width: width, height: height) else {
            throw editOutputError("Das Bild konnte nicht in Originalauflösung dekodiert werden.",
                                  "The photo could not be decoded at its original resolution.")
        }
        let oriented = CIImage(cgImage: original).oriented(forExifOrientation: Int32(tag))
        let result: CGImage?
        switch edit {
        case .crop(_, let region):
            let area = region.pixels(width: width, height: height)
            if tag == 1 {
                result = original.cropping(to: area)
            } else {
                let bounds = CGRect(x: oriented.extent.minX + area.minX, y: oriented.extent.maxY - area.maxY,
                                    width: area.width, height: area.height)
                result = renderedPhoto(oriented, from: bounds, profileOf: original)
            }
        case .paste(let paste):
            guard let composite = paste.render(over: oriented) else {
                throw editOutputError("Verschiebe den eingefügten Ausschnitt ins Bild.",
                                      "Move the pasted image into the photo.")
            }
            result = renderedPhoto(composite, from: oriented.extent, profileOf: original)
        case .session(_, let pixels):
            result = pixels
        case .upscale(_, let settings):
            guard settings.sourceWidth == width, settings.sourceHeight == height, settings.isLarger,
                  CompositeImageLimit.permits(width: settings.width, height: settings.height) else {
                throw editOutputError("Ungültige Bildgröße.", "Invalid image size.")
            }
            result = renderedPhoto(settings.render(oriented), from: settings.extent, profileOf: original)
        }
        guard let result, source.identity.matches(url) else {
            throw editOutputError("Der Bildausschnitt konnte nicht verarbeitet werden.",
                                  "Could not render the image selection.")
        }
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyPixelWidth] = result.width
        properties[kCGImagePropertyPixelHeight] = result.height
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = result.width
            exif[kCGImagePropertyExifPixelYDimension] = result.height
            properties[kCGImagePropertyExifDictionary] = exif
        }
        self.image = result
        self.properties = properties
        self.originalProfile = original.colorSpace?.copyICCData() as Data?
        self.originalDepth = original.bitsPerComponent
        self.source = source
        if case .session = edit { self.isSession = true }
        else { self.isSession = false }
        self.isUpscale = edit.name == "upscale"
        self.hasTransparency = (isSession || isUpscale) && PhotoEditSession.hasTransparency(result)
    }

    var copyFormats: [PhotoCopyFormat] {
        if isUpscale {
            if hasTransparency { return [.png, .heic] }
            let choices = PhotoCopyFormat.choices(for: source.url)
            return choices == [.png] ? [.png, .jpeg] : choices
        }
        return hasTransparency ? [.png, .heic, .jpeg] : PhotoCopyFormat.choices(for: source.url)
    }

    func writeCopy(to url: URL, format: PhotoCopyFormat) throws {
        let destination = CGImageDestinationCreateWithURL(url as CFURL, format.type.identifier as CFString, 1, nil)
        var metadata = properties
        if format != .png { metadata[kCGImageDestinationLossyCompressionQuality] = 0.95 }
        let flatten = hasTransparency && format == .jpeg
        let pixels: CGImage
        if flatten {
            let input = CIImage(cgImage: image)
            pixels = try PhotoEditSession.render(input.composited(over: CIImage(color: .white)), at: input.extent, profile: image)
        } else { pixels = image }
        try encode(destination, metadata: metadata, pixels: pixels)
        guard let readback = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetType(readback) as String? == format.type.identifier,
              let written = CGImageSourceCopyPropertiesAtIndex(readback, 0, nil) as? [CFString: Any],
              written[kCGImagePropertyPixelWidth] as? Int == image.width,
              written[kCGImagePropertyPixelHeight] as? Int == image.height,
              (written[kCGImagePropertyOrientation] as? Int ?? 1) == 1,
              let decoded = CGImageSourceCreateImageAtIndex(readback, 0, nil),
              samePhotoColorSpace(decoded.colorSpace, image.colorSpace),
              captureTime(in: written) == captureTime(in: properties),
              !hasTransparency || PhotoEditSession.hasTransparency(decoded) == !flatten else {
            throw editOutputError("Format, Farbprofil oder Aufnahmezeit der Kopie konnten nicht geprüft werden.",
                                  "Could not verify the copy's format, colour profile or capture time.")
        }
    }

    private func captureTime(in properties: [CFString: Any]) -> [String?] {
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        return [kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifDateTimeDigitized,
                kCGImagePropertyExifOffsetTimeOriginal, kCGImagePropertyExifSubsecTimeOrginal].map { exif[$0] as? String }
    }

    private func samePhotoColorSpace(_ a: CGColorSpace?, _ b: CGColorSpace?) -> Bool {
        guard let a, let b, a.model == b.model else { return a == nil && b == nil }
        if a == b { return true }
        return a.copyICCData() as Data? == b.copyICCData() as Data? && a.copyICCData() != nil
    }

    func copy(to pasteboard: NSPasteboard) throws {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        try encode(destination, metadata: properties)
        pasteboard.clearContents()
        guard pasteboard.setData(data as Data, forType: .png) else {
            throw editOutputError("Die Auswahl konnte nicht kopiert werden.", "Could not copy the selection.")
        }
    }

    private func encode(_ destination: CGImageDestination?, metadata: [CFString: Any]?, pixels: CGImage? = nil) throws {
        let failure = editOutputError("Die Bildkopie konnte nicht geschrieben werden.", "Could not write the image copy.")
        guard let destination else { throw failure }
        CGImageDestinationAddImage(destination, pixels ?? image, metadata.map { $0 as CFDictionary })
        guard CGImageDestinationFinalize(destination) else { throw failure }
    }

    func prepareReplacement(at output: URL) -> Bool {
        if source.url.pathExtension.lowercased() == "png" { return prepareReplacementPNG(at: output) }
        guard isSession, !hasTransparency, PhotoCopyFormat(extension: source.url.pathExtension) == .jpeg,
              source.identity.matches(source.url), let metadata = jpegMetadata(at: source.url),
              (try? writeCopy(to: output, format: .jpeg)) != nil,
              jpegMetadata(at: output) == metadata,
              let source = CGImageSourceCreateWithURL(output as CFURL, nil),
              let written = CGImageSourceCreateImageAtIndex(source, 0, nil),
              written.bitsPerComponent == originalDepth else { return false }
        return true
    }

    func prepareReplacementPNG(at url: URL) -> Bool {
        guard source.url.pathExtension.lowercased() == "png" else { return false }
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        // The minimal writer retains the image profile without synthesizing EXIF
        // or XMP. Any additional original chunks must still pass the check below.
        guard (try? encode(destination, metadata: nil)) != nil else { return false }
        return canReplace(with: url)
    }

    /// Check the exact file that will be installed. For PNG, every non-pixel
    /// chunk must round-trip, including private chunks unknown to ImageIO.
    private func canReplace(with output: URL) -> Bool {
        guard source.url.pathExtension.lowercased() == "png", source.identity.matches(source.url),
              let before = pngMetadata(at: source.url), let after = pngMetadata(at: output), before == after,
              let readback = CGImageSourceCreateWithURL(output as CFURL, nil),
              PhotoOrientationState(output, source: readback).tag == 1,
              let decoded = CGImageSourceCreateImageAtIndex(readback, 0, nil),
              decoded.width == image.width, decoded.height == image.height,
              decoded.bitsPerComponent == originalDepth,
              decoded.colorSpace?.copyICCData() as Data? == originalProfile else { return false }
        return true
    }
}

/// Preserve APP and COM segments exactly, including embedded profiles and metadata
/// that ImageIO might not understand. Stop at the first scan.
private func jpegMetadata(at url: URL) -> [Data]? {
    guard let bytes = try? Data(contentsOf: url, options: .mappedIfSafe), bytes.starts(with: [0xff, 0xd8]) else { return nil }
    var cursor = 2
    var segments = [Data]()
    while bytes.count - cursor >= 4, bytes[cursor] == 0xff {
        let marker = bytes[cursor + 1]
        if marker == 0xff { cursor += 1; continue }
        if marker == 0xda { return segments }
        let length = Int(bytes[cursor + 2]) * 256 + Int(bytes[cursor + 3])
        guard length >= 2, length <= bytes.count - cursor - 2 else { return nil }
        let end = cursor + 2 + length
        if (0xe0...0xef).contains(marker) || marker == 0xfe { segments.append(bytes[cursor..<end]) }
        cursor = end
    }
    return nil
}

// ImageIO adds a TIFF block containing only the generated pixel dimensions.
// Match the entire block so unknown tags or private metadata are still compared byte for byte.
private func pngDimensionsEXIF(_ widthAndHeight: Data) -> Data {
    var exif = Data([
        0x4d, 0x4d, 0, 42, 0, 0, 0, 8,          // Big-endian TIFF header
        0, 1, 0x87, 0x69, 0, 4, 0, 0, 0, 1,      // IFD0: ExifIFDPointer
        0, 0, 0, 26, 0, 0, 0, 0, 0, 2,           // EXIF IFD offset and entry count
        0xa0, 0x02, 0, 4, 0, 0, 0, 1,            // PixelXDimension
    ])
    exif.append(contentsOf: widthAndHeight.prefix(4))
    exif.append(contentsOf: [0xa0, 0x03, 0, 4, 0, 0, 0, 1]) // PixelYDimension
    exif.append(contentsOf: widthAndHeight.suffix(4))
    exif.append(contentsOf: [0, 0, 0, 0])
    return exif
}

private func pngMetadata(at url: URL) -> [Data]? {
    guard let data = try? Data(contentsOf: url),
          data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) else { return nil }
    var chunks = [Data]()
    var generatedEXIF = Data()
    var offset = 8
    while data.count - offset >= 12 {
        let length = data[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
        guard length <= data.count - offset - 12 else { return nil }
        let end = offset + 12 + length
        let kind = String(decoding: data[(offset + 4)..<(offset + 8)], as: UTF8.self)
        switch kind {
        case "IHDR":
            guard offset == 8, length == 13 else { return nil }
            generatedEXIF = pngDimensionsEXIF(data[(offset + 8)..<(offset + 16)])
            chunks.append(data[(offset + 16)..<(end - 4)]) // Compare the remaining header fields.
        case "IDAT":
            break
        case "eXIf" where data[(offset + 8)..<(end - 4)] == generatedEXIF:
            break
        case "IEND":
            return end == data.count ? chunks : nil
        default:
            chunks.append(data[(offset + 4)..<(end - 4)])
        }
        offset = end
    }
    return nil
}

extension Viewer {
    var photoRegionHasFocus: Bool {
        NSApp.keyWindow?.firstResponder === picture && photoRegionAvailable
    }

    var clipboardTextEditor: NSTextView? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable else { return nil }
        return editor
    }

    func preserveCropAttributes(from source: URL, to output: URL) throws {
        let review = MediaReview.read(source, backup: reviewBackup(for: source))
        let origin = savedOrigin(source)
        let fm = FileManager.default
        let dateKeys: Set<FileAttributeKey> = [.creationDate, .modificationDate]
        let dates = try fm.attributesOfItem(atPath: source.path).filter { dateKeys.contains($0.key) }
        try preserveEditedAttributes(from: source, to: output)
        let finishedDates = try fm.attributesOfItem(atPath: output.path)
        let changedDates = dates.filter { finishedDates[$0.key] as? Date != $0.value as? Date }
        if !changedDates.isEmpty { try fm.setAttributes(changedDates, ofItemAtPath: output.path) }
        if MediaReview.read(output) != review {
            let fd = try MediaReview.openWorkingFile(output)
            defer { close(fd) }
            try review.write(fd)
        }
        let verifiedDates = try fm.attributesOfItem(atPath: output.path)
        guard savedOrigin(output) == origin, MediaReview.read(output) == review,
              imageTurns(output) == 0, imageMirror(output) == 0,
              dates.allSatisfy({ verifiedDates[$0.key] as? Date == $0.value as? Date }) else {
            throw editOutputError("Herkunft oder Sichtungsstatus konnte nicht übernommen werden.",
                                  "Could not preserve origin or review status.")
        }
    }

    var photoRegionAvailable: Bool {
        guard !conversionInProgress, valid, !picture.isHidden, picture.image != nil, video.isHidden,
              let source = picture.regionSource, canUsePhotoSelection else { return false }
        return source.url == paths[index]
    }

    private func currentPhotoRegion() -> (PhotoRegionSource, PhotoRegion)? {
        guard photoRegionAvailable, let source = picture.regionSource, let region = picture.region else { return nil }
        guard source.identity.matches(source.url) else {
            picture.clearPhotoRegion()
            cache[index] = nil
            show()
            reportViewerStatus(fsText("Die Arbeitsdatei wurde geändert. Wähle den Ausschnitt erneut.",
                                      "The working file changed. Select the region again."))
            return nil
        }
        return (source, region)
    }

    func copyPhotoRegion(to pasteboard: NSPasteboard = .general) {
        if picture.photoMask != nil || photoSession != nil {
            photoSelectionCommand("copy", to: pasteboard)
            return
        }
        guard let (source, region) = currentPhotoRegion() else { return }
        do {
            try EditedPhoto(source, region: region).copy(to: pasteboard)
            reportViewerStatus(fsText("Bildauswahl kopiert.", "Copied photo selection."))
        } catch { operationError(error.localizedDescription) }
    }

    @objc func copyPhotoRegionFromMenu(_ sender: NSMenuItem) { copyPhotoRegion() }

    @objc func cropPhotoRegionFromMenu(_ sender: NSMenuItem) {
        photoSelectionCommand("crop")
    }
}
