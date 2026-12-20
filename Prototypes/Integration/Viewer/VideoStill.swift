import AppKit
import AVFoundation
import ImageIO

struct VideoStill {
    let image: CGImage
    let seconds: Double
    let capturedAt: Date?

    func suggestedName(for source: URL) throws -> String {
        let marker = fsText("Standbild", "Frame")
        let time = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), seconds)
        let stem = "\(source.deletingPathExtension().lastPathComponent)-\(marker)-\(time)s"
        let parent = source.deletingLastPathComponent()
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: parent.path).map(workNameKey))
        var ordinal = 1
        while true {
            let name = try workingName(ordinal == 1 ? stem : "\(stem)-\(ordinal)", suffix: ".heic")
            if [".jpg", ".jpeg", ".heic", ".heif"].allSatisfy({ !names.contains(workNameKey(name + $0)) }) {
                return name + ".jpg"
            }
            ordinal += 1
        }
    }

    func write(to url: URL, format: PhotoCopyFormat) throws {
        let failure = editOutputError("Das Standbild konnte nicht gespeichert werden.", "Could not save the video frame.")
        guard format == .jpeg || format == .heic,
              let writer = CGImageDestinationCreateWithURL(url as CFURL, format.type.identifier as CFString, 1, nil) else {
            throw failure
        }
        var metadata: [CFString: Any] = [kCGImagePropertyOrientation: 1, kCGImageDestinationLossyCompressionQuality: 0.95]
        var exif: [CFString: Any] = [:]
        if let capturedAt {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
            let time = formatter.string(from: capturedAt)
            formatter.dateFormat = "xxx"
            exif = [kCGImagePropertyExifDateTimeOriginal: time,
                    kCGImagePropertyExifOffsetTimeOriginal: formatter.string(from: capturedAt)]
            formatter.dateFormat = "SSS"
            exif[kCGImagePropertyExifSubsecTimeOrginal] = formatter.string(from: capturedAt)
            metadata[kCGImagePropertyExifDictionary] = exif
        }
        CGImageDestinationAddImage(writer, image, metadata as CFDictionary)
        guard CGImageDestinationFinalize(writer),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetType(source) as String? == format.type.identifier,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              info[kCGImagePropertyPixelWidth] as? Int == image.width,
              info[kCGImagePropertyPixelHeight] as? Int == image.height else { throw failure }
        if !exif.isEmpty {
            let saved = info[kCGImagePropertyExifDictionary] as? [CFString: Any]
            guard exif.allSatisfy({ saved?[$0.key] as? String == $0.value as? String }) else { throw failure }
        }
    }
}

func captureVideoStill(_ source: URL, at requested: Double, staging: URL,
                       playbackDuration: Double? = nil, decoder: URL? = nil) throws -> VideoStill {
    let asset = AVURLAsset(url: source)
    let track = asset.tracks(withMediaType: .video).first
    let rate = track.map { Double($0.nominalFrameRate) } ?? 0
    let interval = rate.isFinite && rate > 0 ? 1 / rate : 1 / 30
    let trackEnd = track.map { CMTimeRangeGetEnd($0.timeRange).seconds } ?? .nan
    let duration = [trackEnd, asset.duration.seconds, playbackDuration ?? .nan]
        .first { $0.isFinite && $0 > 0 }
    let position = requested.isFinite ? max(0, requested) : 0
    let time = min(position, duration.map { max(0, $0 - interval) } ?? position)
    let start = asset.creationDate?.dateValue
        ?? (try? FileManager.default.attributesOfItem(atPath: source.path)[.creationDate]) as? Date

    func frame(_ image: CGImage, at seconds: Double) throws -> VideoStill {
        guard let image = turnedImage(image, imageTurns(source)) else {
            throw editOutputError("Das Standbild konnte nicht ausgerichtet werden.", "Could not orient the video frame.")
        }
        return VideoStill(image: image, seconds: seconds, capturedAt: start?.addingTimeInterval(seconds))
    }

    if track != nil {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.dynamicRangePolicy = .forceSDR
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let requestedTime = CMTime(seconds: time, preferredTimescale: 60_000)
        var actual = CMTime.invalid
        if let image = try? generator.copyCGImage(at: requestedTime, actualTime: &actual) {
            return try frame(image, at: actual.seconds.isFinite ? actual.seconds : time)
        }
        // Variable-rate clips and a final frame shorter than the nominal interval.
        generator.requestedTimeToleranceBefore = CMTime(seconds: max(0.25, 2 * interval), preferredTimescale: 60_000)
        generator.requestedTimeToleranceAfter = CMTime(seconds: interval, preferredTimescale: 60_000)
        if let image = try? generator.copyCGImage(at: requestedTime, actualTime: &actual) {
            return try frame(image, at: actual.seconds.isFinite ? actual.seconds : time)
        }
    }

    let failure = fsText("An dieser Stelle konnte kein Videobild gelesen werden.",
                         "No video frame could be decoded at this position.")
    guard let ffmpeg = decoder ?? Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"),
          FileManager.default.isExecutableFile(atPath: ffmpeg.path) else { throw editOutputError(failure, failure) }
    let bitmap = staging.appendingPathComponent("frame.bmp")
    let log = staging.appendingPathComponent("frame.stderr")
    guard FileManager.default.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
        throw editOutputError(failure, failure)
    }
    let errorFile = try FileHandle(forWritingTo: log)
    defer { try? errorFile.close() }
    let process = Process()
    process.executableURL = ffmpeg
    process.arguments = ["-v", "error", "-nostdin", "-n", "-ss", String(time), "-i", source.path,
                         "-map", "0:v:0", "-frames:v", "1", bitmap.path]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = errorFile
    try process.run()
    process.waitUntilExit()
    if process.terminationStatus == 0,
       let source = CGImageSourceCreateWithURL(bitmap as CFURL, nil),
       let image = CGImageSourceCreateImageAtIndex(source, 0, nil) { return try frame(image, at: time) }
    let reader = try FileHandle(forReadingFrom: log)
    defer { try? reader.close() }
    let detail = String(decoding: try reader.read(upToCount: 768) ?? Data(), as: UTF8.self)
        .replacingOccurrences(of: source.path, with: source.lastPathComponent)
        .replacingOccurrences(of: staging.path + "/", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let message = detail.isEmpty ? failure : failure + "\n" + detail
    throw editOutputError(message, message)
}
