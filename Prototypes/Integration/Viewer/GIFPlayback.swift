import AppKit
import ImageIO
import UniformTypeIdentifiers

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
        guard let frame = frame(at: nextIndex, maxSize: maxSize) else { return nil }
        nextIndex = (nextIndex + 1) % frameCount
        return frame
    }

    func frame(at index: Int, maxSize: Int) -> (CGImage, TimeInterval)? {
        guard (0..<frameCount).contains(index) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil)
        let gif = (properties as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ??
            gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
        return (image, delay.isFinite && delay >= 0.02 ? delay : 0.1)
    }
    func exportFrame(at index: Int, to url: URL) throws {
        guard (0..<frameCount).contains(index),
              var image = CGImageSourceCreateImageAtIndex(source, index, nil) else {
            throw editOutputError("GIF-Bild nicht lesbar.", "Cannot read GIF frame.")
        }
        let format: UTType = url.pathExtension.lowercased() == "png" ? .png : .jpeg
        if format == .jpeg {
            guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(rect)
            context.draw(image, in: rect)
            guard let flattened = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
            image = flattened
        }
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, format.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: url, options: .withoutOverwriting)
    }
}

extension Viewer {
    func stopAnimatedGIF() {
        gifTimer?.invalidate()
        gifTimer = nil
    }

    func showAnimatedGIF(at url: URL) -> Bool {
        if gifURL != url {
            gifPlayback = GIFPlayback(url)
            guard gifPlayback != nil else { return false }
            gifURL = url
            gifIndex = 0
            gifPlaying = true
        }
        guard drawGIFFrame() else {
            gifPlayback = nil
            gifURL = nil
            return false
        }
        return true
    }

    func updateSequenceBar(index: Int, count: Int, gif: Bool) {
        pdfBar.isHidden = false
        pdfHeight?.constant = 30
        pdfLabel.stringValue = (gif ? fsText("Bild", "Frame") : fsText("Seite", "Page")) + " \(index + 1) / \(count)"
        for case let button as NSButton in pdfBar.arrangedSubviews {
            if button === gifPlayButton || button === gifExportButton {
                button.isHidden = !gif
            } else if abs(button.tag) > 2 {
                button.isHidden = gif
            } else {
                button.isEnabled = button.tag < 0 ? index > 0 : index + 1 < count
                let text: String
                switch button.tag {
                case -2: text = gif ? fsText("Erstes Bild", "First frame") : fsText("Erste Seite", "First page")
                case -1: text = gif ? fsText("Vorheriges Bild", "Previous frame") : fsText("Vorherige Seite", "Previous page")
                case 1: text = gif ? fsText("Nächstes Bild", "Next frame") : fsText("Nächste Seite", "Next page")
                default: text = gif ? fsText("Letztes Bild", "Last frame") : fsText("Letzte Seite", "Last page")
                }
                button.toolTip = text
                button.setAccessibilityLabel(text)
            }
        }
        gifPlayButton.title = gifPlaying ? fsText("Pause", "Pause") : fsText("Abspielen", "Play")
        gifExportButton.title = fsText("Bild exportieren …", "Export frame …")
    }

    @discardableResult
    private func drawGIFFrame() -> Bool {
        stopAnimatedGIF()
        guard valid, let url = gifURL, paths[index] == url, photoSession == nil,
              let playback = gifPlayback, let frame = playback.frame(at: gifIndex, maxSize: quality),
              let image = orientedPhoto(frame.0, url) else { return false }
        updateSequenceBar(index: gifIndex, count: playback.frameCount, gif: true)
        display(image, pdfLabel.stringValue, gifFrame: true)
        if gifPlaying {
            let timer = Timer(timeInterval: frame.1, repeats: false) { [weak self] _ in
                guard let self, self.gifPlaying, self.gifURL == url,
                      self.gifPlayback === playback else { return }
                self.gifIndex = (self.gifIndex + 1) % playback.frameCount
                self.drawGIFFrame()
            }
            gifTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        return true
    }

    func navigateGIF(_ direction: Int) {
        guard let playback = gifPlayback else { return }
        gifPlaying = false
        switch direction {
        case -2: gifIndex = 0
        case 2: gifIndex = playback.frameCount - 1
        default: gifIndex = max(0, min(playback.frameCount - 1, gifIndex + direction))
        }
        drawGIFFrame()
    }

    @objc func toggleGIFPlayback() {
        guard gifPlayback != nil else { return }
        gifPlaying.toggle()
        drawGIFFrame()
    }

    @objc func exportGIFFrame() {
        guard let playback = gifPlayback, let source = gifURL else { return }
        gifPlaying = false
        drawGIFFrame()
        let frame = gifIndex
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.jpeg, .png]
        panel.message = fsText("Wähle die Dateiendung .jpg oder .png. PNG erhält transparente Bereiche.",
                               "Use the .jpg or .png extension. PNG keeps transparent areas.")
        panel.directoryURL = source.deletingLastPathComponent()
        panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent + "-\(frame + 1).jpg"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do { try playback.exportFrame(at: frame, to: destination) }
        catch { operationError(error.localizedDescription) }
    }
}
