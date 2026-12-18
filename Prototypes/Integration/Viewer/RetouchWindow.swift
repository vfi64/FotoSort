import AppKit
import ImageIO
import CoreImage

final class RetouchWindow: NSObject, NSWindowDelegate {
    private weak var zoomSlider: NSSlider?
    let window: NSWindow
    let original: RetouchCanvas
    let preview: RetouchCanvas
    let fullSource: CGImage
    let sourceURL: URL
    let digest: String
    let turns: Int
    let mirror: UInt8
    let engine: RetouchEngine
    let selector = RetouchObjectSelector()
    var accepted: RetouchRequest?
    private let status = NSTextField(wrappingLabelWithString: "")
    private var controls = [NSControl]()
    private var undoMasks = [RetouchMask](), redoMasks = [RetouchMask]()
    private var cancellation = RetouchCancellation()
    private var revision = 0
    private var closed = false
    private var renderedRevision: Int?
    private var renderedImage: CGImage?
    private(set) var cancelButton: NSButton!
    private(set) var applyButton: NSButton!
    private var undoButton: NSButton!
    private var redoButton: NSButton!

    init(url: URL, image: CGImage, fullImage: CGImage? = nil, sourceDigest: String, sourceTurns: Int, sourceMirror: UInt8, modelURL: URL) throws {
        sourceURL = url; digest = sourceDigest; turns = sourceTurns; mirror = sourceMirror
        fullSource = fullImage ?? image
        guard try retouchSourceDigest(url) == digest, imageTurns(url) == turns, imageMirror(url) == mirror else {
            throw RetouchError.sourceChanged
        }
        engine = RetouchEngine(modelURL: modelURL)
        original = try RetouchCanvas(image); preview = try RetouchCanvas(image)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
                          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        window.delegate = self; window.isReleasedWhenClosed = false
        window.title = fsText("Objekte entfernen", "Remove objects")
        window.minSize = NSSize(width: 900, height: 600)
        preview.editable = false
        original.onStrokeStart = { [weak self] in self?.remember() }
        original.onChange = { [weak self] in self?.changed() }
        original.onObject = { [weak self] point in self?.select(point) }
        original.onViewport = { [weak self] in self?.syncViewport(fromOriginal: true) }
        preview.onViewport = { [weak self] in self?.syncViewport(fromOriginal: false) }
        buildLayout(); changed()
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded; controls.append(button)
        return button
    }
    private func row(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views); stack.orientation = .horizontal
        stack.alignment = .centerY; stack.spacing = 10
        return stack
    }
    private func buildLayout() {
        let heading = NSTextField(wrappingLabelWithString: fsText(
            "1. Objekt anklicken oder übermalen · 2. Schatten mit auswählen · 3. Vorschau prüfen",
            "1. Click or paint over an object · 2. Include its shadow · 3. Review the preview"))
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        let tools = NSSegmentedControl(labels: [fsText("Objekt", "Object"), fsText("Pinsel", "Brush"), fsText("Radierer", "Eraser")],
                                      trackingMode: .selectOne, target: self, action: #selector(toolChanged(_:)))
        tools.selectedSegment = 0; controls.append(tools)
        let brush = NSSlider(value: 24, minValue: 4, maxValue: 120, target: self, action: #selector(brushChanged(_:)))
        brush.setAccessibilityLabel(fsText("Pinselgröße", "Brush size")); controls.append(brush)
        brush.widthAnchor.constraint(equalToConstant: 130).isActive = true
        undoButton = button(fsText("Rückgängig", "Undo"), #selector(undoSelection))
        redoButton = button(fsText("Wiederholen", "Redo"), #selector(redoSelection))
        let toolbar = row([tools, NSTextField(labelWithString: fsText("Größe", "Size")), brush,
                           undoButton, redoButton, button(fsText("Leeren", "Clear"), #selector(clearSelection))])
        let native = button(fsText("Präzise Objekterkennung bereitstellen", "Prepare precise object detection"), #selector(prepareSelection))
        native.toolTip = fsText("Lädt bei Bedarf Apple-Modelle. Fotos bleiben auf diesem Mac.",
                                "Downloads Apple models if needed. Photos stay on this Mac.")
        let info = NSTextField(wrappingLabelWithString: fsText(
            "Die Retusche arbeitet lokal. Schwierige Strukturen bitte genau prüfen. Mit ⌥ ziehen Sie den Ausschnitt.",
            "Retouching runs locally. Check difficult structures carefully. Option-drag to pan."))
        info.textColor = .secondaryLabelColor
        func pane(_ title: String, _ canvas: NSView) -> NSStackView {
            let label = NSTextField(labelWithString: title); label.font = .systemFont(ofSize: 13, weight: .semibold)
            let stack = NSStackView(views: [label, canvas]); stack.orientation = .vertical
            stack.alignment = .leading; stack.spacing = 6
            canvas.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return stack
        }
        let images = row([pane(fsText("Original und Auswahl", "Original and selection"), original),
                          pane(fsText("Ergebnisvorschau", "Result preview"), preview)])
        images.alignment = .top; images.distribution = .fillEqually
        original.heightAnchor.constraint(equalTo: preview.heightAnchor).isActive = true
        original.heightAnchor.constraint(greaterThanOrEqualToConstant: 280).isActive = true
        let zoom = NSSlider(value: 1, minValue: 1, maxValue: 8, target: self, action: #selector(zoomChanged(_:)))
        zoomSlider = zoom
        zoom.setAccessibilityLabel(fsText("Vergrößerung", "Zoom"))
        zoom.widthAnchor.constraint(equalToConstant: 170).isActive = true
        applyButton = button(fsText("Übernehmen …", "Apply …"), #selector(apply))
        applyButton.keyEquivalent = "\r"
        let cancel = NSButton(title: fsText("Abbrechen", "Cancel"), target: self, action: #selector(cancel))
        cancel.keyEquivalent = "\u{1b}"
        cancelButton = cancel
        let actions = row([button(fsText("Vorschau erstellen", "Create preview"), #selector(renderPreview)),
                           applyButton, cancel, NSTextField(labelWithString: fsText("Zoom", "Zoom")), zoom,
                           button(fsText("Einpassen", "Fit"), #selector(fit))])
        let layout = NSStackView(views: [heading, toolbar, row([native]), info, images, status, actions])
        layout.orientation = .vertical; layout.alignment = .leading; layout.spacing = 12
        layout.translatesAutoresizingMaskIntoConstraints = false
        window.contentView!.addSubview(layout)
        NSLayoutConstraint.activate([layout.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 18),
            layout.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor, constant: -18),
            layout.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 18),
            layout.bottomAnchor.constraint(equalTo: window.contentView!.bottomAnchor, constant: -18),
            images.widthAnchor.constraint(equalTo: layout.widthAnchor),
            status.widthAnchor.constraint(equalTo: layout.widthAnchor)])
        status.setAccessibilityLabel(fsText("Retuschestatus", "Retouch status"))
    }

    private func remember() {
        undoMasks.append(original.mask)
        if undoMasks.count > 20 { undoMasks.removeFirst() }
        redoMasks.removeAll()
    }
    private func changed() {
        revision += 1; renderedRevision = nil; renderedImage = nil; applyButton.isEnabled = false
        preview.displayed = nil; preview.needsDisplay = true
        status.stringValue = original.mask.selectedCount == 0 ? fsText("Markieren Sie das zu entfernende Objekt.", "Select the object to remove.") :
            fsText("Auswahl geändert. Erstellen Sie eine neue Vorschau.", "Selection changed. Create a new preview.")
        undoButton.isEnabled = !undoMasks.isEmpty; redoButton.isEnabled = !redoMasks.isEmpty
    }
    private func busy(_ value: Bool, _ message: String) {
        for control in controls { control.isEnabled = !value }
        original.editable = !value; status.stringValue = message
        applyButton.isEnabled = !value && renderedRevision == revision
        if !value { undoButton.isEnabled = !undoMasks.isEmpty; redoButton.isEnabled = !redoMasks.isEmpty }
    }
    private func syncViewport(fromOriginal: Bool) {
        let from = fromOriginal ? original : preview, to = fromOriginal ? preview : original
        to.zoom = from.zoom; to.pan = from.pan
        zoomSlider?.doubleValue = Double(from.zoom)
    }
    func handleViewportKey(_ event: NSEvent) -> Bool {
        imageViewportKey(event, in: window) { command in
            (window.firstResponder === preview ? preview : original).apply(command)
        }
    }
    @objc func toolChanged(_ sender: NSSegmentedControl) { original.tool = [.object, .brush, .erase][sender.selectedSegment] }
    @objc func brushChanged(_ sender: NSSlider) { original.brushRadius = CGFloat(sender.doubleValue) }
    @objc func zoomChanged(_ sender: NSSlider) { original.zoom = CGFloat(sender.doubleValue); syncViewport(fromOriginal: true) }
    @objc func fit() { original.zoom = 1; original.pan = .zero; syncViewport(fromOriginal: true) }
    @objc func undoSelection() {
        guard let previous = undoMasks.popLast() else { return }
        redoMasks.append(original.mask); original.mask = previous; changed()
    }
    @objc func redoSelection() {
        guard let next = redoMasks.popLast() else { return }
        undoMasks.append(original.mask); original.mask = next; changed()
    }
    @objc func clearSelection() { remember(); original.mask.clear(); changed() }
    @objc func prepareSelection() {
        busy(true, fsText("Apple-Objekterkennung wird bereitgestellt …", "Preparing Apple object detection …"))
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                try await self.selector.prepare()
                guard !self.closed else { return }
                self.busy(false, fsText("Präzise Erkennung bereit. Klicken Sie auf ein Objekt.", "Precise detection ready. Click an object."))
            } catch { if !self.closed { self.busy(false, error.localizedDescription) } }
        }
    }
    private func select(_ point: CGPoint) {
        busy(true, fsText("Objekt wird erkannt …", "Detecting object …"))
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                let selected = try await self.selector.select(self.original.source, at: point)
                guard !self.closed else { return }
                self.remember(); try self.original.mask.combine(selected); self.changed()
                self.busy(false, fsText("Auswahl prüfen. Fehlende Teile und Schatten mit dem Pinsel ergänzen.",
                                        "Check the selection. Add missing parts and shadows with the brush."))
            } catch {
                if !self.closed { self.busy(false, fsText("Hier kein Objekt erkannt. Bereiten Sie die präzise Erkennung vor oder verwenden Sie den Pinsel.",
                    "No object detected here. Prepare precise detection or use the brush.")) }
            }
        }
    }
    @objc func renderPreview() {
        let mask = original.mask, current = revision
        let source = fullSource, engine = self.engine
        cancellation = RetouchCancellation(); let token = cancellation
        busy(true, fsText("Hintergrund wird lokal ergänzt …", "Reconstructing background locally …"))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let result = Result { try engine.render(source, mask: mask, cancellation: token) }
            DispatchQueue.main.async {
                guard !self.closed, self.revision == current else { return }
                switch result {
                case .success(let image):
                    self.renderedImage = image; self.preview.displayed = image
                    self.preview.needsDisplay = true; self.renderedRevision = current
                    self.busy(false, fsText("Prüfen Sie Kanten, Muster und Schatten. Das Original bleibt unverändert.",
                        "Check edges, patterns and shadows. The original remains unchanged."))
                case .failure(let error): self.busy(false, error.localizedDescription)
                }
            }
        }
    }
    @objc func apply() {
        guard renderedRevision == revision, let rendered = renderedImage else { return }
        let request = RetouchRequest(mask: original.mask, sourceDigest: digest, turns: turns, mirror: mirror, renderedImage: rendered)
        do { try request.validate(sourceURL); accepted = request; closed = true; NSApp.stopModal(withCode: .OK) }
        catch { status.stringValue = error.localizedDescription }
    }
    @objc func cancel() { cancellation.cancel(); closed = true; NSApp.stopModal(withCode: .cancel) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { cancel(); return false }
}

func chooseRetouch(_ url: URL, parent: NSWindow? = nil) -> RetouchRequest? {
    do {
        guard let modelURL = retouchModelURL() else { throw RetouchError.missingModel }
        let digest = try retouchSourceDigest(url), turns = imageTurns(url), mirror = imageMirror(url)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0,
                [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                 kCGImageSourceThumbnailMaxPixelSize: max(width, height)] as CFDictionary),
              let full = orientedPhoto(decoded, url) else { throw RetouchError.invalidMask }
        let scale = min(1, 1600 / CGFloat(max(full.width, full.height)))
        let scaled = CIImage(cgImage: full).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let image = CIContext().createCGImage(scaled, from: scaled.extent) else { throw RetouchError.invalidMask }
        let editor = try RetouchWindow(url: url, image: image, fullImage: full, sourceDigest: digest,
                                      sourceTurns: turns, sourceMirror: mirror, modelURL: modelURL)
        let placement = EditorWindowFrame(editor.window, kind: "retouch", parent: parent)
        defer { placement.save(editor.window) }
        editor.window.makeKeyAndOrderFront(nil)
        let code = withDialogKeyboard(window: editor.window, actions: [editor.cancelButton, editor.applyButton]) {
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                editor.handleViewportKey(event) ? nil : event
            }
            defer { if let monitor { NSEvent.removeMonitor(monitor) } }
            return NSApp.runModal(for: editor.window)
        }
        editor.window.orderOut(nil); editor.window.close()
        return code == .OK ? editor.accepted : nil
    } catch {
        let alert = NSAlert(); alert.messageText = fsText("Retusche nicht verfügbar", "Retouch unavailable")
        alert.informativeText = error.localizedDescription; runDecisionAlert(alert); return nil
    }
}
