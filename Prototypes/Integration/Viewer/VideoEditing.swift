import AppKit
import AVFoundation

struct VideoEdit {
    var start: Double
    var end: Double
    // Normalized coordinates, origin at the lower left of the oriented image.
    var crop = CGRect(x:0,y:0,width:1,height:1)
    func validate(duration: Double) throws {
        guard duration.isFinite, start.isFinite, end.isFinite, start >= 0, end <= duration + 0.0001, end > start,
              [crop.minX,crop.minY,crop.width,crop.height].allSatisfy({ $0.isFinite }), crop.minX >= 0, crop.minY >= 0,
              crop.width > 0, crop.height > 0, crop.maxX <= 1.00001, crop.maxY <= 1.00001 else { throw editOutputError("Ungültiger Zeitbereich oder Bildausschnitt", "Invalid time range or crop") }
    }
    func composition(asset: AVAsset, turns: Int) throws -> AVMutableVideoComposition {
        try validate(duration: asset.duration.seconds)
        guard let track = asset.tracks(withMediaType:.video).first else { throw editOutputError("Keine Videospur", "No video track") }
        let (orientation,size) = videoTransform(track.naturalSize,track.preferredTransform,turns)
        let width = floor(size.width * crop.width / 2) * 2, height = floor(size.height * crop.height / 2) * 2
        guard width >= 2, height >= 2 else { throw editOutputError("Bildausschnitt zu klein", "Crop is too small") }
        // AVFoundation's video composition uses a top-left output coordinate system.
        let transform = orientation.concatenating(CGAffineTransform(translationX: -crop.minX * size.width, y: -(1-crop.maxY) * size.height))
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack:track); layer.setTransform(transform,at:.zero)
        let instruction = AVMutableVideoCompositionInstruction(); instruction.timeRange = CMTimeRange(start:.zero,duration:asset.duration); instruction.layerInstructions = [layer]
        let composition = AVMutableVideoComposition(); composition.instructions = [instruction]; composition.renderSize = CGSize(width:width,height:height)
        hdrTransfer(asset)?.apply(to: composition)
        let frame = track.minFrameDuration
        composition.frameDuration = frame.isValid && frame.seconds.isFinite && frame.seconds > 0 ? frame : CMTime(value:1,timescale:30)
        return composition
    }
}

enum VideoHDRTransfer: String {
    case hlg, pq

    var colorTransfer: String {
        switch self {
        case .hlg: return kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String
        case .pq: return kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String
        }
    }

    func apply(to composition: AVMutableVideoComposition) {
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_2020
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_2020
        composition.colorTransferFunction = colorTransfer
    }

    func matches(_ format: CMFormatDescription) -> Bool {
        let properties = (CMFormatDescriptionGetExtensions(format) as NSDictionary?) ?? NSDictionary()
        guard CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_HEVC,
              properties[kCMFormatDescriptionExtension_TransferFunction] as? String == colorTransfer,
              properties[kCMFormatDescriptionExtension_ColorPrimaries] as? String == AVVideoColorPrimaries_ITU_R_2020,
              properties[kCMFormatDescriptionExtension_YCbCrMatrix] as? String == AVVideoYCbCrMatrix_ITU_R_2020,
              let atoms = properties[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? NSDictionary,
              let configuration = atoms["hvcC"] as? Data, configuration.count >= 19 else { return false }
        // HEVCDecoderConfigurationRecord stores bitDepthMinus8 for luma and chroma.
        return configuration[17] & 7 == 2 && configuration[18] & 7 == 2
    }
}

func hdrTransfer(_ asset: AVAsset) -> VideoHDRTransfer? {
    guard let track = asset.tracks(withMediaType: .video).first else { return nil }
    for value in track.formatDescriptions {
        let format = value as! CMFormatDescription
        let properties = (CMFormatDescriptionGetExtensions(format) as NSDictionary?) ?? NSDictionary()
        let transfer = properties[kCMFormatDescriptionExtension_TransferFunction] as? String
        if transfer == VideoHDRTransfer.hlg.colorTransfer { return .hlg }
        if transfer == VideoHDRTransfer.pq.colorTransfer { return .pq }
    }
    return nil
}

private extension VideoEdit {
    var timeRange: CMTimeRange {
        CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 60_000),
                    end: CMTime(seconds: end, preferredTimescale: 60_000))
    }
}

private func configuredVideoExport(_ asset: AVAsset, preset: String, to output: URL) throws -> AVAssetExportSession {
    let type: AVFileType = output.pathExtension.lowercased() == "mov" ? .mov : .mp4
    guard let session = AVAssetExportSession(asset: asset, presetName: preset),
          session.supportedFileTypes.contains(type) else {
        throw editOutputError("Ausgabeformat nicht unterstützt", "Output format is not supported")
    }
    session.outputURL = output
    session.outputFileType = type
    session.shouldOptimizeForNetworkUse = true
    return session
}

func videoExportSession(source: URL, output: URL, edit: VideoEdit) throws -> AVAssetExportSession {
    let asset = AVURLAsset(url: source)
    try edit.validate(duration: asset.duration.seconds)
    let hdr = hdrTransfer(asset)
    let session = try configuredVideoExport(asset,
        preset: hdr == nil ? AVAssetExportPresetHighestQuality : AVAssetExportPresetHEVCHighestQuality, to: output)
    session.timeRange = edit.timeRange
    session.videoComposition = try edit.composition(asset: asset, turns: imageTurns(source))
    session.metadata = asset.metadata
    return session
}

// HEVC presets may re-encode sound. Replace that temporary audio with samples
// from the source. A passthrough export preserves the encoded audio tracks.
func hdrAudioRemux(source: AVAsset, encoded: URL, output: URL, edit: VideoEdit) throws -> AVAssetExportSession {
    let video = AVURLAsset(url: encoded)
    let composition = AVMutableComposition()
    guard let track = video.tracks(withMediaType: .video).first,
          let copy = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw editOutputError("Keine Videospur", "No video track") }
    try copy.insertTimeRange(track.timeRange, of: track, at: .zero)
    copy.preferredTransform = track.preferredTransform
    for audio in source.tracks(withMediaType: .audio) {
        guard let destination = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw editOutputError("Tonspur nicht verfügbar", "Audio track unavailable") }
        let range = edit.timeRange.intersection(audio.timeRange)
        if range.duration > .zero {
            try destination.insertTimeRange(range, of: audio, at: range.start - edit.timeRange.start)
            destination.languageCode = audio.languageCode
            destination.extendedLanguageTag = audio.extendedLanguageTag
        }
    }
    let session = try configuredVideoExport(composition, preset: AVAssetExportPresetPassthrough, to: output)
    session.metadata = source.metadata
    return session
}

func verifyVideoEdit(_ result: AVAsset, source: AVAsset, edit: VideoEdit) throws {
    let originalAudio = source.tracks(withMediaType: .audio)
    let savedAudio = result.tracks(withMediaType: .audio)
    guard let track = result.tracks(withMediaType: .video).first,
          abs(result.duration.seconds - (edit.end - edit.start)) < 0.15,
          track.naturalSize.width >= 2, track.naturalSize.height >= 2,
          savedAudio.count == originalAudio.count else {
        throw editOutputError("Videoausgabe konnte nicht verifiziert werden", "Video output could not be verified")
    }
    if let hdr = hdrTransfer(source) {
        guard !track.formatDescriptions.isEmpty,
              track.formatDescriptions.allSatisfy({ hdr.matches($0 as! CMFormatDescription) }),
              zip(originalAudio, savedAudio).allSatisfy({ original, saved in
                  let a = original.formatDescriptions as NSArray
                  let b = saved.formatDescriptions as NSArray
                  return a.isEqual(to: b as? [Any] ?? [])
              }) else {
            throw editOutputError("Das System konnte HDR mit 10 Bit und unverändertem Ton nicht speichern. Keine Datei wurde geändert.",
                                  "The system could not save 10-bit HDR with unchanged audio. No file was changed.")
        }
    }
}
