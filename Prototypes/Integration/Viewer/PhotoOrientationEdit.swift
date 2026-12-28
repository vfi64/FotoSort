import AppKit
import Darwin
import ImageIO

enum PhotoOrientationAction: String {
    case rotateLeft, rotateRight, horizontal, vertical
}

struct PhotoOrientationState: Equatable {
    let tag: Int
    let turns: Int
    let mirror: UInt8

    init(tag: Int, turns: Int = 0, mirror: UInt8 = 0) {
        self.tag = tag
        self.turns = turns
        self.mirror = mirror
    }

    init(_ url: URL, source: CGImageSource) {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
        let orientation = (properties as? [CFString: Any])?[kCGImagePropertyOrientation] as? Int ?? 1
        self.init(tag: (1...8).contains(orientation) ? orientation : 1,
                  turns: imageTurns(url), mirror: imageMirror(url))
    }

    var displayedTag: Int { transformedTag(adding: nil) }

    func applying(_ action: PhotoOrientationAction) -> Self {
        Self(tag: transformedTag(adding: action))
    }

    private func transformedTag(adding action: PhotoOrientationAction?) -> Int {
        // Rows map the displayed EXIF orientation to its next value.
        let rotate = [6, 7, 8, 5, 2, 3, 4, 1]
        let horizontal = [2, 1, 4, 3, 6, 5, 8, 7]
        let vertical = [4, 3, 2, 1, 8, 7, 6, 5]
        var result = tag
        if mirror & 1 != 0 { result = horizontal[result - 1] }
        if mirror & 2 != 0 { result = vertical[result - 1] }
        for _ in 0..<turns { result = rotate[result - 1] }
        switch action {
        case .rotateLeft:
            for _ in 0..<3 { result = rotate[result - 1] }
        case .rotateRight: result = rotate[result - 1]
        case .horizontal: result = horizontal[result - 1]
        case .vertical: result = vertical[result - 1]
        case nil: break
        }
        return result
    }
}

private func orientationSource(_ url: URL) -> CGImageSource? {
    guard let type = editableImageTypes[url.pathExtension.lowercased()],
          let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let actualType = CGImageSourceGetType(source) as String?,
          actualType == type.identifier || (type.identifier == "public.heic" && actualType == "public.heif"),
          CGImageSourceGetCount(source) == 1 else { return nil }
    return source
}

private let orientationAuxiliaryTypes = [
    kCGImageAuxiliaryDataTypeHDRGainMap, kCGImageAuxiliaryDataTypeISOGainMap,
    kCGImageAuxiliaryDataTypeDepth, kCGImageAuxiliaryDataTypeDisparity,
    kCGImageAuxiliaryDataTypePortraitEffectsMatte, kCGImageAuxiliaryDataTypeSemanticSegmentationSkinMatte,
    kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte, kCGImageAuxiliaryDataTypeSemanticSegmentationTeethMatte,
    kCGImageAuxiliaryDataTypeSemanticSegmentationGlassesMatte, kCGImageAuxiliaryDataTypeSemanticSegmentationSkyMatte,
]

private func preservesOrientationAuxiliaryData(_ source: CGImageSource, _ output: CGImageSource) -> Bool {
    orientationAuxiliaryTypes.allSatisfy { type in
        guard let original = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, type) else { return true }
        guard let retained = CGImageSourceCopyAuxiliaryDataInfoAtIndex(output, 0, type) else { return false }
        let data = kCGImageAuxiliaryDataInfoData as String
        return (original as NSDictionary)[data] as? Data == (retained as NSDictionary)[data] as? Data
    }
}

private enum PhotoOrientationWrite {
    case embedded(PhotoOrientationState, PhotoOrientationState)
    case viewer
}

typealias OrientationImageCopy = (CGImageDestination, CGImageSource, CFDictionary?,
                                  UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool

extension Viewer {
    func orientPhoto(_ action: PhotoOrientationAction, copyImage: OrientationImageCopy = CGImageDestinationCopyImageSource) {
        let file = historyFile(index)
        do {
            var notice: String?
            let write = try writePhotoOrientation(at: index, action: action, copyImage: copyImage)
            if case let .embedded(before, after) = write {
                undo.append(.photoOrientation(file, before, after))
            } else {
                let url = paths[index]
                let source = CGImageSourceCreateWithURL(url as CFURL, nil)
                let canConvert = source.map { CGImageSourceGetCount($0) == 1 } == true || url.pathExtension.lowercased() == "gif"
                switch action {
                case .rotateLeft, .rotateRight:
                    let clockwise = action == .rotateRight
                    guard write != nil || rotateMedia(index, clockwise) else { return }
                    undo.append(.rotation(file, clockwise))
                case .horizontal, .vertical:
                    let horizontal = action == .horizontal
                    guard write != nil || mirrorMedia(index, horizontal) else { return }
                    undo.append(.mirror(file, horizontal))
                }
                let turns = imageTurns(url), mirror = imageMirror(url)
                if turns != 0 || mirror != 0 {
                    let previewOnly = turns == 0 ? fsText("Nur in FotoSort gespiegelt.", "Flipped only in FotoSort.") :
                        fsText("Nur in FotoSort gedreht oder gespiegelt.", "Rotated or flipped only in FotoSort.")
                    notice = previewOnly + (canConvert ? fsText(" Für das Fotobuch mit U umwandeln.", " Press U to convert for your photo book.") : "")
                }
            }
            redo.removeAll()
            viewerStatusNotice = nil
            show()
            if let notice { reportViewerStatus(notice) }
        } catch {
            operationError(error.localizedDescription)
        }
    }

    func replayPhotoOrientation(_ index: Int, from: PhotoOrientationState, to: PhotoOrientationState) -> Bool {
        do {
            guard case .embedded = try writePhotoOrientation(at: index, replay: (from, to)) else {
                throw editOutputError("Die Ausrichtung lässt sich nicht verlustfrei wiederherstellen.",
                                      "The orientation cannot be restored losslessly.")
            }
            return true
        } catch { operationError(error.localizedDescription); return false }
    }

    private func writePhotoOrientation(at index: Int, action: PhotoOrientationAction? = nil,
                                       replay: (PhotoOrientationState, PhotoOrientationState)? = nil,
                                       copyImage: OrientationImageCopy = CGImageDestinationCopyImageSource)
        throws -> PhotoOrientationWrite? {
        let url = paths[index]
        // Other formats and multi-image containers retain the existing preview metadata.
        guard editableImageTypes[url.pathExtension.lowercased()] != nil else { return nil }
        guard checkedMedia(url) else { throw editOutputError("Unsichere Arbeitsdatei", "Unsafe working file") }
        let lock = mediaLock()
        guard lock >= 0 else { throw editOutputError("Ziel gesperrt", "Destination locked") }
        defer { close(lock) }
        guard checkedMedia(url), let oldID = HistoryFile.identity(of: url) else {
            throw editOutputError("Unsichere Arbeitsdatei", "Unsafe working file")
        }
        let identity = try EditFileIdentity(url)
        let priorEntry = try FolderEntry(url)
        guard let source = orientationSource(url), let type = CGImageSourceGetType(source) else { return nil }
        let before = PhotoOrientationState(url, source: source)
        let after: PhotoOrientationState
        if let action {
            after = before.applying(action)
        } else if let (expected, desired) = replay {
            guard before == expected else {
                throw editOutputError("Die Ausrichtung wurde zwischenzeitlich geändert.",
                                      "The orientation has changed since this edit.")
            }
            after = desired
        } else {
            return nil
        }

        let staging = url.deletingLastPathComponent().appendingPathComponent(".fotosort-orient-" + UUID().uuidString)
        let fm = FileManager.default
        try fm.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: staging) }
        let output = staging.appendingPathComponent(url.lastPathComponent)
        let failed = editOutputError("Ausrichtung konnte nicht verlustfrei gespeichert werden", "Could not save orientation losslessly")
        guard let writer = CGImageDestinationCreateWithURL(output as CFURL, type, 1, nil) else { throw failed }
        let options: [CFString: Any] = [kCGImageDestinationOrientation: after.tag, kCGImageDestinationMergeMetadata: true]
        var failure: Unmanaged<CFError>?
        let copied = copyImage(writer, source, options as CFDictionary, &failure)
        let imageError = failure?.takeRetainedValue()
        guard copied, let check = orientationSource(output) else {
            if let imageError { logSight("ORIENTATION ImageIO " + String(describing: imageError)) }
            // ImageIO declines some valid HEIC containers. Store only FotoSort's
            // orientation attributes while the verified working file is locked.
            if !copied, let action, let imageError,
               (type as String == "public.heic" || type as String == "public.heif"),
               CFErrorGetDomain(imageError) as String == NSOSStatusErrorDomain, CFErrorGetCode(imageError) == 1,
               checkedMedia(url), identity.matches(url) {
                switch action {
                case .rotateLeft: try setImageTurns(url, before.turns - 1)
                case .rotateRight: try setImageTurns(url, before.turns + 1)
                case .horizontal: try toggleImageMirror(url, true)
                case .vertical: try toggleImageMirror(url, false)
                }
                invalidateOrientationPreview()
                return .viewer
            }
            throw failed
        }
        guard preservesOrientationAuxiliaryData(source, check) else { return nil }
        let incomingReview = MediaReview.read(url, backup: reviewBackup(for: url))
        try preserveEditedAttributes(from: url, to: output)
        let dateKeys: Set<FileAttributeKey> = [.creationDate, .modificationDate]
        let dates = try fm.attributesOfItem(atPath: url.path).filter { dateKeys.contains($0.key) }
        let outputDates = try fm.attributesOfItem(atPath: output.path)
        let changedDates = dates.filter { outputDates[$0.key] as? Date != $0.value as? Date }
        if !changedDates.isEmpty { try fm.setAttributes(changedDates, ofItemAtPath: output.path) }
        if !incomingReview.isEmpty && MediaReview.read(output).isEmpty {
            let fd = try MediaReview.openWorkingFile(output)
            defer { close(fd) }
            try incomingReview.write(fd)
        }
        if after.turns != 0 { try setImageTurns(output, after.turns) }
        if after.mirror != 0 {
            var bits = after.mirror
            guard setxattr(output.path, "local.fotosort.mirror", &bits, 1, 0, XATTR_NOFOLLOW) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        }
        guard PhotoOrientationState(output, source: check) == after,
              let newID = HistoryFile.identity(of: output), checkedMedia(url) else { throw failed }
        let stagedEntry = try FolderEntry(output)
        try commitEditOutput(output, source: url, identity: identity,
                             destination: EditDestination(url: url, existing: identity, replacesSource: true))

        rebindHistoryIdentity(oldID, to: newID)
        rebindFolderHistory(priorEntry, to: stagedEntry)
        syncReviewBackups(adding: [url])
        invalidateOrientationPreview()
        return .embedded(before, after)
    }

    private func invalidateOrientationPreview() {
        generation += 1
        cache.removeAll()
        pending.removeAll()
    }
}
