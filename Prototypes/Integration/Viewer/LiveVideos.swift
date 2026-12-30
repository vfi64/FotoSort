import AVFoundation

struct LiveVideo {
    static let filterTag = 3

    let captureTime: Date?
    let isLive: Bool

    static func identity(of url: URL) -> String? {
        guard url.pathExtension.lowercased() == "mov" else { return nil }
        return Viewer.HistoryFile.identity(of: url)
    }

    static func recognizes(_ asset: AVURLAsset) async -> Bool {
        guard let metadata = try? await asset.loadMetadata(for: .quickTimeMetadata) else { return false }
        let identifiers = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .quickTimeMetadataContentIdentifier)
        for item in identifiers {
            if let value = try? await item.load(.stringValue),
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        }
        return false
    }
}
