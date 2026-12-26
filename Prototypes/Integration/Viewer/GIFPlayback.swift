import AppKit
import ImageIO

final class GIFPlayback {
    private let source: CGImageSource
    let frameCount: Int
    private var nextIndex = 0

    init?(_ url: URL) {
        guard url.pathExtension.lowercased() == "gif",
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 1 else { return nil }
        self.source = source
        frameCount = CGImageSourceGetCount(source)
    }

    func next(maxSize: Int) -> (CGImage, TimeInterval)? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, nextIndex, options as CFDictionary) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, nextIndex, nil)
        let gif = (properties as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ??
            gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
        nextIndex = (nextIndex + 1) % frameCount
        return (image, delay.isFinite && delay >= 0.02 ? delay : 0.1)
    }
}

extension Viewer {
    func stopAnimatedGIF() {
        gifTimer?.invalidate()
        gifTimer = nil
    }

    func showAnimatedGIF(at url: URL) -> Bool {
        guard let playback = GIFPlayback(url), let first = playback.next(maxSize: quality) else { return false }
        showGIFFrame(first, playback: playback, url: url)
        return true
    }

    private func showGIFFrame(_ frame: (CGImage, TimeInterval), playback: GIFPlayback, url: URL) {
        guard valid, paths[index] == url, photoSession == nil,
              let image = orientedPhoto(frame.0, url) else { return }
        display(image, fsText("Animiertes GIF", "Animated GIF"))
        let timer = Timer(timeInterval: frame.1, repeats: false) { [weak self] _ in
            guard let self, self.valid, self.paths[self.index] == url,
                  self.photoSession == nil, let next = playback.next(maxSize: self.quality) else { return }
            self.showGIFFrame(next, playback: playback, url: url)
        }
        gifTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
