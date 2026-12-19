import AppKit
import AVFoundation
import ImageIO

func photoThumbnail(_ url: URL, maxSize: Int) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
    return photoThumbnail(source, url: url, maxSize: maxSize)
}

func photoThumbnail(_ source: CGImageSource, url: URL, maxSize: Int) -> CGImage? {
    let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceShouldCacheImmediately: true,
                   kCGImageSourceThumbnailMaxPixelSize: maxSize] as CFDictionary
    return (CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        ?? tiffFallback(url, maxSize: maxSize)).flatMap { orientedPhoto($0, url) }
}

enum RecordedCaptureTime {
    static func photo(_ url: URL) -> Date? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let value = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String else { return nil }
        return exifDate(value, offset: exif[kCGImagePropertyExifOffsetTimeOriginal as String] as? String)
    }

    static func exifDate(_ value: String, offset: String?, localZone: TimeZone = .current) -> Date? {
        let bytes = Array(value.utf8)
        guard bytes.count == 19,
              [4,7,10,13,16].map({ bytes[$0] }) == [58,58,32,58,58] else { return nil }
        let date = String(value.prefix(10)).replacingOccurrences(of: ":", with: "-")
        guard CapturePeriod.validDate(date) else { return nil }
        let clock = value.suffix(8).split(separator: ":").compactMap { Int($0) }
        guard clock.count == 3, (0...23).contains(clock[0]), (0...59).contains(clock[1]), (0...59).contains(clock[2]) else { return nil }
        let dateParts = date.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = localZone
        if let offset {
            let b = Array(offset.utf8)
            if b.count == 6, b[0] == 43 || b[0] == 45, b[3] == 58,
               let hour = Int(offset.dropFirst().prefix(2)), let minute = Int(offset.suffix(2)),
               (0...14).contains(hour), (0...59).contains(minute),
               let zone = TimeZone(secondsFromGMT: (b[0] == 45 ? -1 : 1) * (hour * 3600 + minute * 60)) {
                calendar.timeZone = zone
            }
        }
        let result = calendar.date(from: DateComponents(year: dateParts[0], month: dateParts[1], day: dateParts[2],
                                                        hour: clock[0], minute: clock[1], second: clock[2]))
        // A daylight-saving gap must not silently change the original capture time.
        guard let result, calendar.component(.hour, from: result) == clock[0] else { return nil }
        return result
    }

    static func media(_ url: URL) async -> Date? {
        if videoExtensions.contains(url.pathExtension.lowercased()) {
            let asset = AVURLAsset(url: url)
            guard let item = try? await asset.load(.creationDate) else { return nil }
            return try? await item.load(.dateValue)
        }
        return autoreleasepool { photo(url) }
    }

    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "mpg", "mpeg", "avi", "mkv", "webm", "wmv", "3gp"]
}

extension Viewer {
    func prepareCaptureTimes() {
        let current = Set(paths)
        captureTimes = captureTimes.filter { current.contains($0.key) }
        inspectedCaptureTimes.formIntersection(current)
        let missing = paths.filter { !inspectedCaptureTimes.contains($0) }
        guard !missing.isEmpty else { return }
        captureTimeWork?.cancel()
        captureTimeGeneration += 1
        let generation = captureTimeGeneration
        captureTimeWork = Task.detached(priority: .utility) { [weak self] in
            var times: [URL: Date] = [:]
            for file in missing {
                guard !Task.isCancelled else { return }
                if let date = await RecordedCaptureTime.media(file) { times[file] = date }
            }
            guard !Task.isCancelled else { return }
            let results = times
            await MainActor.run { [weak self] in
                guard let self, self.captureTimeGeneration == generation else { return }
                self.inspectedCaptureTimes.formUnion(missing)
                self.captureTimes.merge(results, uniquingKeysWith: { _, latest in latest })
                self.refreshCaptureOrdering()
            }
        }
    }

    func refreshCaptureOrdering() {
        invalidateNavigation()
        // The current selection and zoom stay in place. Only the ordering changes.
        syncTree()
        if valid, !isVideo && pdfCount == 0 { label(fsText("Vorschau", "Preview")) }
    }
}
