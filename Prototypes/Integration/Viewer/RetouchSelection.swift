import Foundation
import Vision
import CoreImage

// Uses only public macOS Vision APIs. Image pixels never leave the process.
actor RetouchObjectSelector {
    private let context = CIContext()
    private(set) var prepared = false

    func prepare() async throws {
        let request = GenerateIterativeSegmentationRequest(seedPoint: NormalizedPoint(x: 0.5, y: 0.5))
        try await request.downloadAssets()
        guard await request.assetStatus == .ready else { throw RetouchError.invalidMask }
        prepared = true
    }

    func select(_ image: CGImage, at point: CGPoint) async throws -> RetouchMask {
        guard point.x.isFinite, point.y.isFinite, (0...1).contains(point.x), (0...1).contains(point.y) else {
            throw RetouchError.invalidMask
        }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let input: CIImage
        if prepared {
            let request = GenerateIterativeSegmentationRequest(seedPoint: NormalizedPoint(x: point.x, y: point.y))
            request.qualityLevel = .accurate
            // Apple caches the system assets; each request still needs preparation.
            try await request.downloadAssets()
            guard let observation = try await request.perform(on: image) else { throw RetouchError.emptySelection }
            input = observation.pixelBuffer.withUnsafeBuffer { CIImage(cvPixelBuffer: $0) }
        } else {
            let request = GenerateForegroundInstanceMaskRequest()
            guard let observation = try await request.perform(on: image) else { throw RetouchError.emptySelection }
            let instances = observation.instanceAtPoint(NormalizedPoint(x: point.x, y: point.y))
            guard !instances.isEmpty else { throw RetouchError.emptySelection }
            let buffer = try observation.generateScaledMask(for: instances, scaledToImageFrom: ImageRequestHandler(image))
            input = CIImage(cvPixelBuffer: buffer)
        }
        let scaled = input.transformed(by: CGAffineTransform(scaleX: bounds.width / input.extent.width,
                                                            y: bounds.height / input.extent.height))
        let expanded = scaled.applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": 6])
        guard let cg = context.createCGImage(expanded, from: bounds) else { throw RetouchError.invalidMask }
        let mask = try RetouchMask(image: cg, width: image.width, height: image.height)
        guard mask.selectedCount > 0 else { throw RetouchError.emptySelection }
        return mask
    }
}
