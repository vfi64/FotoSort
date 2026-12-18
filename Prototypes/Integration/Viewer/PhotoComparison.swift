import AppKit

final class PhotoComparisonWindow: NSObject, NSWindowDelegate {
    private let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 680),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    private let left = PreviewView()
    private let right = PreviewView()
    private let status = NSTextField(labelWithString: "")
    private var scale: NSSlider!
    private let names = [NSTextField(labelWithString: ""), NSTextField(labelWithString: "")]
    let stopAtFolder = NSButton(checkboxWithTitle: fsText("Am Ordnerende stoppen", "Stop at folder boundary"), target: nil, action: nil)
    private(set) var urls: [URL] = []
    private var request = 0
    private var placement: EditorWindowFrame?
    var onClose: (() -> Void)?
    var onStep: ((Int) -> Void)?
    var onFolderBoundaryChange: (() -> Void)?
    let previousButton = NSButton(title: fsText("← Zurück", "← Previous"), target: nil, action: nil)
    let nextButton = NSButton(title: fsText("Weiter →", "Next →"), target: nil, action: nil)

    var isVisible: Bool { window.isVisible }
    var isKeyWindow: Bool { window.isKeyWindow }
    var acceptsNavigationKeys: Bool { isKeyWindow && window.firstResponder !== scale }

    override init() {
        super.init()
        window.title = fsText("Zwei Fotos vergleichen", "Compare two photos")
        window.minSize = NSSize(width: 650, height: 430)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.isFloatingPanel = true
        stopAtFolder.state = .on
        stopAtFolder.target = self
        stopAtFolder.action = #selector(folderBoundaryChanged)
        for (button, tag) in [(previousButton, -1), (nextButton, 1)] {
            button.target = self
            button.tag = tag
            button.action = #selector(browse)
            button.isEnabled = false
        }
        scale = NSSlider(value: 1, minValue: 1, maxValue: 4, target: self, action: #selector(zoomChanged))
        scale.setAccessibilityLabel(fsText("Gemeinsame Vergrößerung", "Shared zoom"))
        scale.widthAnchor.constraint(equalToConstant: 170).isActive = true
        let fit = NSButton(title: fsText("Einpassen", "Fit"), target: self, action: #selector(reset))
        let close = NSButton(title: fsText("Schließen", "Close"), target: self, action: #selector(closeComparison))
        close.keyEquivalent = "\u{1b}"
        let toolbar = NSStackView(views: [NSTextField(labelWithString: fsText("Zoom", "Zoom")), scale, fit, status, close])
        toolbar.alignment = .centerY
        toolbar.spacing = 12

        func pane(_ display: PreviewView, label: NSTextField) -> NSStackView {
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            display.setContentHuggingPriority(.defaultLow, for: .vertical)
            let stack = NSStackView(views: [label, display])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 5
            label.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            display.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return stack
        }
        let panes = NSStackView(views: [pane(left, label: names[0]), pane(right, label: names[1])])
        panes.alignment = .top
        left.heightAnchor.constraint(equalTo: right.heightAnchor).isActive = true
        panes.distribution = .fillEqually
        panes.spacing = 10
        let keyboardHint = NSTextField(labelWithString: fsText("Auch mit ← und → blättern", "Browse with ← and →"))
        keyboardHint.textColor = .secondaryLabelColor
        let browseControls = NSStackView(views: [previousButton, keyboardHint, nextButton])
        browseControls.alignment = .centerY
        browseControls.spacing = 12
        let footer = NSView()
        browseControls.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(browseControls)
        let contents = NSStackView(views: [toolbar, stopAtFolder, panes, footer])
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
            footer.widthAnchor.constraint(equalTo: panes.widthAnchor),
            browseControls.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            browseControls.topAnchor.constraint(equalTo: footer.topAnchor),
            browseControls.bottomAnchor.constraint(equalTo: footer.bottomAnchor),
        ])
        left.onViewportChange = { [weak self] in self?.synchronize(fromLeft: true) }
        right.onViewportChange = { [weak self] in self?.synchronize(fromLeft: false) }

    }

    func display(_ urls: [URL]) {
        self.urls = urls
        request += 1
        let request = self.request
        let offset = left.normalizedPan
        for (i, display) in [left, right].enumerated() {
            let title = urls[i].lastPathComponent
            names[i].stringValue = title
            names[i].toolTip = title
            display.setAccessibilityLabel(title)
            display.image = nil
        }
        status.stringValue = fsText("Vorschauen werden geladen …", "Loading previews …")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let images = urls.map { url in autoreleasepool { photoThumbnail(url, maxSize: 3600) } }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.request == request else { return }
                self.left.image = images[0].map { NSImage(cgImage: $0, size: .zero) }
                self.right.image = images[1].map { NSImage(cgImage: $0, size: .zero) }
                self.status.stringValue = images.contains { $0 == nil }
                    ? fsText("Eine Vorschau konnte nicht geladen werden.", "A preview could not be loaded.")
                    : fsText("Ziehen zum Verschieben", "Drag to pan")
                self.left.applyViewport(zoom: self.left.zoom, offset: offset)
                self.synchronize(fromLeft: true)
            }
        }
    }

    func open(parent: NSWindow? = nil) {
        if !window.isVisible { placement = EditorWindowFrame(window, kind: "comparison", parent: parent) }
        window.orderFront(nil)
    }

    func close() { window.close() }

    func windowWillClose(_ notification: Notification) {
        placement?.save(window)
        request += 1
        onClose?()
    }

    func handleViewportKey(_ event: NSEvent) -> Bool {
        imageViewportKey(event, in: window) { command in
            (window.firstResponder === right ? right : left).apply(command)
        }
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

    @objc private func browse(_ sender: NSButton) { onStep?(sender.tag) }
    @objc private func folderBoundaryChanged() { onFolderBoundaryChange?() }
    @objc private func closeComparison() { window.close() }
}

extension Viewer {
    private func isComparablePhoto(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return workMediaExtensions.contains(ext) && ext != "pdf" &&
            !RecordedCaptureTime.videoExtensions.contains(ext)
    }

    var photoComparisonSelection: [URL]? {
        let selection = treeSelectedNodes().compactMap(\.index)
        guard selection.count == 2, !conversionInProgress,
              selection.allSatisfy({ paths.indices.contains($0) }) else { return nil }
        let photos = selection.map { paths[$0] }
        return photos.allSatisfy { isComparablePhoto($0) && checkedMedia($0) } ? photos : nil
    }

    @objc func compareSelectedPhotos() {
        guard let photos = photoComparisonSelection else { return }
        stopVideo()
        let comparison = photoComparison ?? PhotoComparisonWindow()
        comparison.onClose = { [weak self] in self?.photoComparison = nil }
        comparison.onStep = { [weak self] in self?.stepComparison($0) }
        comparison.onFolderBoundaryChange = { [weak self] in self?.updateComparisonButtons() }
        photoComparison = comparison
        comparison.display(photos)
        focusComparisonPhoto(photos[0])
        comparison.open(parent: window)
        if let treeWindow = tree.window {
            treeWindow.makeFirstResponder(tree)
        }
    }

    private func focusComparisonPhoto(_ photo: URL) {
        guard let selected = paths.firstIndex(of: photo), navigation.position[selected] != nil else { return }
        preserveTreeSelection = false
        syncing = true
        tree.deselectAll(nil)
        syncing = false
        selectIndex(selected)
        show()
    }

    func comparisonPair(startingAt anchor: URL, step: Int) -> [URL]? {
        guard let comparison = photoComparison, !conversionInProgress else { return nil }
        let folder = anchor.deletingLastPathComponent().path
        let stayInFolder = comparison.stopAtFolder.state == .on
        let allowed = Set(visible)
        func candidates(_ node: TreeNode) -> [URL] {
            guard let index = node.index else { return node.children.flatMap(candidates) }
            guard allowed.contains(index), paths.indices.contains(index) else { return [] }
            let photo = paths[index]
            return isComparablePhoto(photo) && photo.deletingLastPathComponent().lastPathComponent != "aussortiert"
                && (!stayInFolder || photo.deletingLastPathComponent().path == folder) ? [photo] : []
        }
        let photos = treeRoots.flatMap(candidates)
        guard let offset = photos.firstIndex(of: anchor) else { return nil }
        let next = offset + step
        guard photos.indices.contains(next), photos.indices.contains(next + 1) else { return nil }
        let pair = [photos[next], photos[next + 1]]
        return pair.allSatisfy(checkedMedia) ? pair : nil
    }

    func updateComparisonButtons() {
        guard let comparison = photoComparison, let anchor = comparison.urls.first else { return }
        comparison.previousButton.isEnabled = comparisonPair(startingAt: anchor, step: -1) != nil
        comparison.nextButton.isEnabled = comparisonPair(startingAt: anchor, step: 1) != nil
    }

    func stepComparison(_ delta: Int) {
        guard let comparison = photoComparison, let anchor = comparison.urls.first,
              let pair = comparisonPair(startingAt: anchor, step: delta) else {
            updateComparisonButtons()
            return
        }
        comparison.display(pair)
        focusComparisonPhoto(pair[0])
    }
}
