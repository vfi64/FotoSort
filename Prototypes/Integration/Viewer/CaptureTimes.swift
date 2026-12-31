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

    static func media(_ url: URL, checkLiveVideo: Bool) async -> LiveVideo {
        guard videoExtensions.contains(url.pathExtension.lowercased()) else {
            return LiveVideo(captureTime: autoreleasepool { photo(url) }, isLive: false)
        }
        let asset = AVURLAsset(url: url)
        var date: Date?
        if let item = try? await asset.load(.creationDate) {
            date = try? await item.load(.dateValue)
        }
        let isLive = checkLiveVideo ? await LiveVideo.recognizes(asset) : false
        return LiveVideo(captureTime: date, isLive: isLive)
    }

    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "mpg", "mpeg", "avi", "mkv", "webm", "wmv", "3gp"]
}

extension Viewer {
    /// Transfer scan results before paths change so only missing files are reread.
    func relocateCaptureTimes(_ moves: [(URL, URL)]) {
        let changed = moves.filter { $0.0 != $0.1 }
        guard !changed.isEmpty else { return }
        let dates = captureTimes
        let inspected = inspectedCaptureTimes
        for (source, destination) in changed {
            captureTimes.removeValue(forKey: source)
            captureTimes.removeValue(forKey: destination)
            inspectedCaptureTimes.remove(source)
            inspectedCaptureTimes.remove(destination)
        }
        for (source, destination) in changed {
            captureTimes[destination] = dates[source]
            if inspected.contains(source) { inspectedCaptureTimes.insert(destination) }
        }
    }

    func prepareCaptureTimes() {
        let current = Set(paths)
        captureTimes = captureTimes.filter { current.contains($0.key) }
        inspectedCaptureTimes.formIntersection(current)
        var missing: [(file: URL, identity: String?)] = []
        for file in paths {
            if let identity = LiveVideo.identity(of: file) {
                if let record = liveVideos[identity] {
                    captureTimes[file] = record.captureTime
                } else {
                    captureTimes.removeValue(forKey: file)
                    missing.append((file, identity))
                }
            } else if !inspectedCaptureTimes.contains(file) {
                missing.append((file, nil))
            }
        }

        captureTimeWork?.cancel()
        captureTimeGeneration += 1
        captureTimeWork = nil
        searchingLiveVideos = missing.contains { $0.identity != nil }
        guard !missing.isEmpty else { return }
        let inputs = missing
        let readMedia = readCaptureMedia
        let generation = captureTimeGeneration
        captureTimeWork = Task.detached(priority: .utility) { [weak self] in
            var results: [(URL, String?, LiveVideo)] = []
            for (file, identity) in inputs {
                guard !Task.isCancelled else { return }
                let record = await readMedia(file, identity != nil)
                results.append((file, identity, record))
            }
            guard !Task.isCancelled else { return }
            let inspected = results
            await MainActor.run { [weak self] in
                guard let self, self.captureTimeGeneration == generation else { return }
                let foundLiveVideos = self.searchingLiveVideos
                self.captureTimeWork = nil
                self.searchingLiveVideos = false
                for (file, identity, record) in inspected {
                    if let identity {
                        guard LiveVideo.identity(of: file) == identity else { continue }
                        self.liveVideos[identity] = record
                    } else {
                        self.inspectedCaptureTimes.insert(file)
                    }
                    self.captureTimes[file] = record.captureTime
                }
                self.refreshCaptureOrdering(completedLiveSearch: foundLiveVideos)
            }
        }
    }

    func isLiveVideo(_ url: URL) -> Bool {
        guard let identity = LiveVideo.identity(of: url) else { return false }
        return liveVideos[identity]?.isLive == true
    }

    var liveVideoFilterNotice: String? {
        guard formatFilter == LiveVideo.filterTag else { return nil }
        if searchingLiveVideos {
            return fsText("Live-Videos werden gesucht …", "Looking for Live Photo videos …")
        }
        if treeFiles.isEmpty {
            return fsText("Keine passenden Live-Videos gefunden", "No matching Live Photo videos found")
        }
        return nil
    }

    func refreshCaptureOrdering(completedLiveSearch: Bool) {
        invalidateNavigation()
        if completedLiveSearch, formatFilter == LiveVideo.filterTag, !valid {
            if let first = visible.first { selectReviewCursor(.file(first)) }
            show(rememberPosition: false)
            return
        }
        // Keep the current selection and zoom while the ordering changes.
        syncTree(rememberPosition: false)
        if valid, isVideo {
            if completedLiveSearch, isLiveVideo(paths[index]) { updateMetadata() }
            if formatFilter == LiveVideo.filterTag { label(fsText("Video", "Video")) }
        } else if valid, pdfCount == 0 {
            label(fsText("Vorschau", "Preview"))
        }
    }
}
