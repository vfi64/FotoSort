import AVFoundation
import CoreVideo
import VideoToolbox

private func requireHDR(_ condition: Bool, _ message: String) throws {
    guard condition else { throw editOutputError(message, message) }
}

private func completeTestVideoExport(_ session: AVAssetExportSession) throws {
    let ended = DispatchSemaphore(value: 0)
    session.exportAsynchronously { ended.signal() }
    try requireHDR(ended.wait(timeout: .now() + 30) == .success, "HDR test export timed out")
    guard session.status == .completed else {
        throw session.error ?? editOutputError("HDR test export failed", "HDR test export failed")
    }
}

private func writeHDRFixture(_ url: URL, transfer: VideoHDRTransfer) throws {
    let width = 320, height = 240
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: width, AVVideoHeightKey: height,
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020,
            AVVideoTransferFunctionKey: transfer.colorTransfer
        ],
        AVVideoCompressionPropertiesKey: [
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel,
            kVTCompressionPropertyKey_MaxKeyFrameInterval as String: 48
        ]
    ])
    let adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
        kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
    ])
    writer.add(input)
    guard writer.startWriting() else {
        throw writer.error ?? editOutputError("Cannot write HDR fixture", "Cannot write HDR fixture")
    }
    writer.startSession(atSourceTime: .zero)
    let deadline = Date(timeIntervalSinceNow: 15)
    for frame in 0..<120 {
        while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.002)
        }
        var pixelBuffer: CVPixelBuffer?
        guard input.isReadyForMoreMediaData, let pool = adapter.pixelBufferPool,
              CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
              let buffer = pixelBuffer else {
            throw writer.error ?? editOutputError("HDR fixture encoder unavailable", "HDR fixture encoder unavailable")
        }
        CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_2020, .shouldPropagate)
        CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_2020, .shouldPropagate)
        CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, transfer.colorTransfer as CFString, .shouldPropagate)
        CVPixelBufferLockBaseAddress(buffer, [])
        // Video-range 10-bit luma and BT.2020 chroma for two saturated color fields.
        let y = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt16.self)
        let uv = CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!.assumingMemoryBound(to: UInt16.self)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) / 2
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) / 2
        for row in 0..<height {
            for x in 0..<width {
                y[row * yStride + x] = (x < width / 2 ? 294 : 117) << 6
            }
        }
        for row in 0..<(height / 2) {
            for x in stride(from: 0, to: width, by: 2) {
                uv[row * uvStride + x] = (x < width / 2 ? 387 : 949) << 6
                uv[row * uvStride + x + 1] = (x < width / 2 ? 949 : 476) << 6
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard adapter.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)) else {
            throw writer.error ?? editOutputError("Cannot append HDR frame", "Cannot append HDR frame")
        }
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(seconds: 4, preferredTimescale: 30))
    let complete = DispatchSemaphore(value: 0)
    writer.finishWriting { complete.signal() }
    try requireHDR(complete.wait(timeout: .now() + 30) == .success && writer.status == .completed, "HDR fixture failed")
}

private func testVideoPixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
    var pixel = [UInt8](repeating: 0, count: 4)
    if let crop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) {
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return pixel
}

private func compressedAudioPackets(_ asset: AVAsset) throws -> [Data] {
    guard let track = asset.tracks(withMediaType: .audio).first else {
        throw editOutputError("Missing test audio", "Missing test audio")
    }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    reader.add(output)
    try requireHDR(reader.startReading(), "could not read compressed audio samples")
    var packets = [Data]()
    while let sample = output.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
        var offset = 0
        for index in 0..<CMSampleBufferGetNumSamples(sample) {
            let count = CMSampleBufferGetSampleSize(sample, at: index)
            guard count > 0 else { continue }
            var bytes = Data(count: count)
            let status = bytes.withUnsafeMutableBytes { pointer in
                CMBlockBufferCopyDataBytes(block, atOffset: offset, dataLength: count, destination: pointer.baseAddress!)
            }
            try requireHDR(status == noErr, "could not read one compressed audio packet")
            packets.append(bytes)
            offset += count
        }
    }
    guard reader.status == .completed else {
        throw reader.error ?? editOutputError("Compressed audio packet reading failed", "Compressed audio packet reading failed")
    }
    return packets
}

func videoHDRSelfTest(sound: URL, directory: URL) throws {
    let audio = AVURLAsset(url: sound)
    let full = CGRect(x: 0, y: 0, width: 1, height: 1)
    let right = CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
    let bottom = CGRect(x: 0, y: 0, width: 1, height: 0.5)
    for transfer in [VideoHDRTransfer.hlg, .pq] {
        let video = directory.appendingPathComponent("\(transfer.rawValue)-fixture.mov")
        let source = directory.appendingPathComponent("\(transfer.rawValue)-with-audio.\(transfer == .hlg ? "mp4" : "mov")")
        try writeHDRFixture(video, transfer: transfer)
        try completeTestVideoExport(hdrAudioRemux(source: audio, encoded: video, output: source, edit: VideoEdit(start: 0, end: 4)))
        let asset = AVURLAsset(url: source)
        try requireHDR(hdrTransfer(asset) == transfer, "fixture must have the intended HDR transfer")
        let digest = try retouchSourceDigest(source)
        let inputPackets = Set(try compressedAudioPackets(asset))
        for (name, crop, turns, expected, blueOnly) in [
            ("trim", full, 0, CGSize(width: 320, height: 240), false),
            ("crop", right, 0, CGSize(width: 160, height: 240), true),
            ("rotate", full, 1, CGSize(width: 240, height: 320), false),
            ("crop-rotate", bottom, 1, CGSize(width: 240, height: 160), true)
        ] {
            try setImageTurns(source, turns)
            let edit = VideoEdit(start: 1.1, end: 3.3, crop: crop)
            let encoded = directory.appendingPathComponent("\(transfer.rawValue)-\(name)-encode.mov")
            let output = directory.appendingPathComponent("\(transfer.rawValue)-\(name).\(source.pathExtension)")
            try completeTestVideoExport(videoExportSession(source: source, output: encoded, edit: edit))
            try completeTestVideoExport(hdrAudioRemux(source: asset, encoded: encoded, output: output, edit: edit))
            let result = AVURLAsset(url: output)
            try verifyVideoEdit(result, source: asset, edit: edit)
            let packets = try compressedAudioPackets(result)
            try requireHDR(!packets.isEmpty && packets.allSatisfy(inputPackets.contains),
                           "HDR \(name) audio packets match the input bytes")
            try requireHDR(result.tracks(withMediaType: .video).first?.naturalSize == expected, "HDR \(name) dimensions")
            let frame = try AVAssetImageGenerator(asset: result).copyCGImage(at: CMTime(value: 1, timescale: 2), actualTime: nil)
            let a = testVideoPixel(frame, x: frame.width / 4, y: frame.height / 4)
            let b = testVideoPixel(frame, x: 3 * frame.width / 4, y: 3 * frame.height / 4)
            try requireHDR(Int(b[2]) > Int(b[0]) + 25
                && (blueOnly ? Int(a[2]) > Int(a[0]) + 25 : Int(a[0]) > Int(a[2]) + 25),
                "HDR \(name) color fields: \(a) \(b)")
            try requireHDR(try retouchSourceDigest(source) == digest, "HDR \(name) preserves source bytes")
            print("HDR VIDEO PASS \(transfer.rawValue) \(name)")
        }
    }
    print("HDR VIDEO SELFTEST PASS")
}
