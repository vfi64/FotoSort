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
        let frame = track.minFrameDuration
        composition.frameDuration = frame.isValid && frame.seconds.isFinite && frame.seconds > 0 ? frame : CMTime(value:1,timescale:30)
        return composition
    }
}

func videoExportSession(source: URL, output: URL, edit: VideoEdit) throws -> AVAssetExportSession {
    let asset = AVURLAsset(url:source)
    try edit.validate(duration:asset.duration.seconds)
    // Reject HDR here rather than silently changing its transfer function in a cropped SDR output.
    for track in asset.tracks(withMediaType:.video) {
        for description in track.formatDescriptions {
            let extensions = (CMFormatDescriptionGetExtensions(description as! CMFormatDescription) as NSDictionary?) ?? NSDictionary()
            if let transfer = extensions[kCMFormatDescriptionExtension_TransferFunction] as? String,
               transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) || transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) {
                throw editOutputError("HDR-Videos können hier noch nicht farbtreu exportiert werden. Keine Datei wurde geändert.", "HDR video export is not yet supported without changing its colors. No file was changed.")
            }
        }
    }
    guard let session = AVAssetExportSession(asset:asset,presetName:AVAssetExportPresetHighestQuality) else { throw editOutputError("Videoformat nicht exportierbar", "Video format cannot be exported") }
    let type: AVFileType = output.pathExtension.lowercased() == "mov" ? .mov : .mp4
    guard session.supportedFileTypes.contains(type) else { throw editOutputError("Ausgabeformat nicht unterstützt", "Output format is not supported") }
    session.outputURL = output; session.outputFileType = type
    session.timeRange = CMTimeRange(start:CMTime(seconds:edit.start,preferredTimescale:60000),end:CMTime(seconds:edit.end,preferredTimescale:60000))
    session.videoComposition = try edit.composition(asset:asset,turns:imageTurns(source))
    session.metadata = asset.metadata; session.shouldOptimizeForNetworkUse = true
    return session
}
