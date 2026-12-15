import AppKit

final class PhotoComparisonWindow: NSObject, NSWindowDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 680),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    private let left = PreviewView()
    private let right = PreviewView()
    private let status = NSTextField(labelWithString: "")
    private var scale: NSSlider!
    private var closed = false

    init(_ urls: [URL]) {
        super.init()
        window.title = fsText("Zwei Fotos vergleichen", "Compare two photos")
        window.minSize = NSSize(width: 650, height: 430)
        window.isReleasedWhenClosed = false
        window.delegate = self
        scale = NSSlider(value: 1, minValue: 1, maxValue: 4, target: self, action: #selector(zoomChanged))
        scale.setAccessibilityLabel(fsText("Gemeinsame Vergrößerung", "Shared zoom"))
        scale.widthAnchor.constraint(equalToConstant: 170).isActive = true
        let fit = NSButton(title: fsText("Einpassen", "Fit"), target: self, action: #selector(reset))
        let close = NSButton(title: fsText("Schließen", "Close"), target: self, action: #selector(closeComparison))
        close.keyEquivalent = "\u{1b}"
        let toolbar = NSStackView(views: [NSTextField(labelWithString: fsText("Zoom", "Zoom")), scale, fit, status, close])
        toolbar.alignment = .centerY
        toolbar.spacing = 12

        func pane(_ display: PreviewView, title: String) -> NSStackView {
            let label = NSTextField(labelWithString: title)
            label.lineBreakMode = .byTruncatingMiddle
            label.toolTip = title
            display.setAccessibilityLabel(title)
            display.setContentHuggingPriority(.defaultLow, for: .vertical)
            let stack = NSStackView(views: [label, display])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 5
            label.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            display.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return stack
        }
        let panes = NSStackView(views: [pane(left, title: urls[0].lastPathComponent),
                                        pane(right, title: urls[1].lastPathComponent)])
        panes.alignment = .top
        left.heightAnchor.constraint(equalTo: right.heightAnchor).isActive = true
        panes.distribution = .fillEqually
        panes.spacing = 10
        let contents = NSStackView(views: [toolbar, panes])
        contents.orientation = .vertical
        contents.alignment = .leading
        contents.spacing = 10
        contents.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        let content = window.contentView!
        contents.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(contents)
        NSLayoutConstraint.activate([
            contents.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            contents.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            contents.topAnchor.constraint(equalTo: content.topAnchor),
            contents.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            panes.widthAnchor.constraint(equalTo: contents.widthAnchor, constant: -24),
        ])
        left.onViewportChange = { [weak self] in self?.synchronize(fromLeft: true) }
        right.onViewportChange = { [weak self] in self?.synchronize(fromLeft: false) }

        status.stringValue = fsText("Vorschauen werden geladen …", "Loading previews …")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let images = urls.map { url in autoreleasepool { photoThumbnail(url, maxSize: 3600) } }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.closed else { return }
                self.left.image = images[0].map { NSImage(cgImage: $0, size: .zero) }
                self.right.image = images[1].map { NSImage(cgImage: $0, size: .zero) }
                self.status.stringValue = images.contains { $0 == nil }
                    ? fsText("Eine Vorschau konnte nicht geladen werden.", "A preview could not be loaded.")
                    : fsText("Ziehen zum Verschieben", "Drag to pan")
                self.synchronize(fromLeft: true)
            }
        }
    }

    func run() {
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.runModal(for: window)
    }

    func windowWillClose(_ notification: Notification) {
        closed = true
        NSApp.stopModal()
    }

    private func synchronize(fromLeft: Bool) {
        let source = fromLeft ? left : right
        let target = fromLeft ? right : left
        target.applyViewport(zoom: source.zoom, offset: source.normalizedPan)
        scale.doubleValue = Double(source.zoom)
    }

    @objc private func zoomChanged() {
        left.applyViewport(zoom: CGFloat(scale.doubleValue), offset: left.normalizedPan)
        synchronize(fromLeft: true)
    }

    @objc private func reset() {
        left.applyViewport(zoom: 1, offset: .zero)
        synchronize(fromLeft: true)
    }

    @objc private func closeComparison() { window.close() }
}

extension Viewer {
    var photoComparisonSelection: [URL]? {
        let selection = treeSelectedNodes().compactMap(\.index)
        guard selection.count == 2, !conversionInProgress,
              selection.allSatisfy({ paths.indices.contains($0) }) else { return nil }
        let photos = selection.map { paths[$0] }
        guard photos.allSatisfy({ url in
            let ext = url.pathExtension.lowercased()
            return workMediaExtensions.contains(ext) && ext != "pdf" &&
                !RecordedCaptureTime.videoExtensions.contains(ext) && checkedMedia(url)
        }) else { return nil }
        return photos
    }

    @objc func compareSelectedPhotos() {
        guard let photos = photoComparisonSelection else { return }
        stopVideo()
        PhotoComparisonWindow(photos).run()
    }
}
