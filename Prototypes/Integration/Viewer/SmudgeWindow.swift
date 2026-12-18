import AppKit
import CoreImage
import ImageIO

final class SmudgeWindow: NSObject, NSWindowDelegate {
    private weak var zoomSlider: NSSlider?
    let window: NSWindow
    let original: RetouchCanvas
    let preview: RetouchCanvas
    let fullSource: CGImage
    let sourceURL: URL
    let digest: String
    let turns: Int
    let mirror: UInt8
    private let engine = SmudgeEngine()
    private(set) var strokes = [SmudgeStroke]()
    private var redone = [SmudgeStroke]()
    private var points = [CGPoint]()
    private var strokeRadius: CGFloat = 0.04, strokeStrength: CGFloat = 0.5
    private var radius: CGFloat = 0.04, strength: CGFloat = 0.5
    private var working: CGImage
    private let status = NSTextField(wrappingLabelWithString: "")
    private var controls = [NSControl]()
    private(set) var cancelButton: NSButton!
    private(set) var applyButton: NSButton!, undoButton: NSButton!, redoButton: NSButton!
    private var cancellation = RetouchCancellation()
    var hasReviewedPreview: Bool { rendered != nil }
    private var rendered: CGImage?
    private var revision = 0
    private var closed = false
    var accepted: RetouchRequest?

    init(url: URL, image: CGImage, fullImage: CGImage, sourceDigest: String, sourceTurns: Int, sourceMirror: UInt8) throws {
        sourceURL = url; digest = sourceDigest; turns = sourceTurns; mirror = sourceMirror
        fullSource = fullImage; working = image
        original = try RetouchCanvas(image); preview = try RetouchCanvas(image)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
                          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        try validate()
        window.title = fsText("Manuelle Retusche – Wischfinger", "Manual retouching – Smudge")
        window.minSize = NSSize(width: 900, height: 600); window.isReleasedWhenClosed = false; window.delegate = self
        for canvas in [original, preview] {
            canvas.tool = .smudge; canvas.editable = true
            canvas.onStrokeStart = { [weak self] in self?.beginStroke() }
            canvas.onSmudge = { [weak self] a, b in self?.drag(from: a, to: b) }
            canvas.onStrokeEnd = { [weak self] in self?.endStroke() }
        }
        original.onViewport = { [weak self] in self?.sync(fromOriginal: true) }
        preview.onViewport = { [weak self] in self?.sync(fromOriginal: false) }
        buildLayout(); changed()
    }
    private func validate() throws {
        guard try retouchSourceDigest(sourceURL) == digest, imageTurns(sourceURL) == turns,
              imageMirror(sourceURL) == mirror else { throw RetouchError.sourceChanged }
    }
    private func row(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views); stack.orientation = .horizontal; stack.alignment = .centerY; stack.spacing = 10; return stack
    }
    private func button(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action); b.bezelStyle = .rounded; controls.append(b); return b
    }
    private func buildLayout() {
        let heading = NSTextField(wrappingLabelWithString: fsText(
            "1. Mit linker Maustaste über kleine Rückstände streichen · 2. Vorschau erstellen · 3. Ergebnis prüfen",
            "1. Left-drag over small remnants · 2. Create preview · 3. Review the result"))
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        let size = NSSlider(value: 4, minValue: 0.5, maxValue: 15, target: self, action: #selector(sizeChanged(_:)))
        size.widthAnchor.constraint(equalToConstant: 130).isActive = true; controls.append(size)
        size.setAccessibilityLabel(fsText("Pinselgröße", "Brush size"))
        let power = NSSlider(value: 50, minValue: 1, maxValue: 100, target: self, action: #selector(strengthChanged(_:)))
        power.widthAnchor.constraint(equalToConstant: 130).isActive = true; controls.append(power)
        power.setAccessibilityLabel(fsText("Stärke", "Strength"))
        undoButton = button(fsText("Rückgängig", "Undo"), #selector(undoStroke))
        redoButton = button(fsText("Wiederholen", "Redo"), #selector(redoStroke))
        let tools = row([NSTextField(labelWithString: fsText("Größe", "Size")), size,
                         NSTextField(labelWithString: fsText("Stärke", "Strength")), power, undoButton, redoButton,
                         button(fsText("Zurücksetzen", "Reset"), #selector(reset))])
        let info = NSTextField(wrappingLabelWithString: fsText(
            "In beiden Bildern mit linker Maustaste retuschieren; das Ergebnis erscheint rechts. Kleine Striche verwenden. ⌥ ziehen: Ausschnitt verschieben.",
            "Left-drag in either image; the result appears on the right. Use short strokes. Option-drag to pan."))
        func pane(_ title: String, _ view: NSView) -> NSStackView {
            let s = NSStackView(views: [NSTextField(labelWithString: title), view]); s.orientation = .vertical; s.alignment = .leading; s.spacing = 6
            view.widthAnchor.constraint(equalTo: s.widthAnchor).isActive = true; return s
        }
        let images = row([pane(fsText("Original", "Original"), original), pane(fsText("Retusche und Vorschau", "Retouching and preview"), preview)])
        images.distribution = .fillEqually; images.alignment = .top
        original.heightAnchor.constraint(equalTo: preview.heightAnchor).isActive = true
        original.heightAnchor.constraint(greaterThanOrEqualToConstant: 280).isActive = true
        let zoom = NSSlider(value: 1, minValue: 1, maxValue: 8, target: self, action: #selector(zoomChanged(_:)))
        zoomSlider = zoom
        zoom.widthAnchor.constraint(equalToConstant: 160).isActive = true; zoom.setAccessibilityLabel(fsText("Vergrößerung", "Zoom"))
        applyButton = button(fsText("Übernehmen …", "Apply …"), #selector(apply)); applyButton.keyEquivalent = "\r"
        let cancel = NSButton(title: fsText("Abbrechen", "Cancel"), target: self, action: #selector(cancel)); cancel.keyEquivalent = "\u{1b}"
        cancelButton = cancel
        let actions = row([button(fsText("Vorschau erstellen", "Create preview"), #selector(renderPreview)), applyButton, cancel,
                           NSTextField(labelWithString: fsText("Zoom", "Zoom")), zoom, button(fsText("Einpassen", "Fit"), #selector(fit))])
        let layout = NSStackView(views: [heading, tools, info, images, status, actions]); layout.orientation = .vertical; layout.alignment = .leading; layout.spacing = 12
        layout.translatesAutoresizingMaskIntoConstraints = false; window.contentView!.addSubview(layout)
        NSLayoutConstraint.activate([layout.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 18),
            layout.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor, constant: -18),
            layout.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 18),
            layout.bottomAnchor.constraint(equalTo: window.contentView!.bottomAnchor, constant: -18),
            images.widthAnchor.constraint(equalTo: layout.widthAnchor), status.widthAnchor.constraint(equalTo: layout.widthAnchor)])
    }
    @objc func sizeChanged(_ sender: NSSlider) { radius = CGFloat(sender.doubleValue) / 100 }
    @objc func strengthChanged(_ sender: NSSlider) { strength = CGFloat(sender.doubleValue) / 100 }
    @objc func zoomChanged(_ sender: NSSlider) { preview.zoom = CGFloat(sender.doubleValue); sync(fromOriginal: false) }
    @objc func fit() { preview.zoom = 1; preview.pan = .zero; sync(fromOriginal: false) }
    private func sync(fromOriginal: Bool) {
        let a = fromOriginal ? original : preview, b = fromOriginal ? preview : original; b.zoom = a.zoom; b.pan = a.pan
        zoomSlider?.doubleValue = Double(a.zoom)
    }
    func handleViewportKey(_ event: NSEvent) -> Bool {
        imageViewportKey(event, in: window) { command in
            (window.firstResponder === original ? original : preview).apply(command)
        }
    }
    private func changed() {
        revision += 1; rendered = nil; applyButton.isEnabled = false
        undoButton.isEnabled = !strokes.isEmpty; redoButton.isEnabled = !redone.isEmpty
        status.stringValue = fsText("Arbeitsvorschau. Vor dem Speichern die Vorschau in voller Auflösung erstellen.",
                                  "Working preview. Create the full-resolution preview before saving.")
    }
    func beginStroke() { points.removeAll(); strokeRadius = radius; strokeStrength = strength; changed() }
    func drag(from a: CGPoint, to b: CGPoint) {
        if points.isEmpty { points.append(a) }
        points.append(b)
        do {
            working = try engine.render(working, strokes: [SmudgeStroke(points: [a, b], radius: strokeRadius, strength: strokeStrength)])
            preview.displayed = working; preview.needsDisplay = true
        } catch { status.stringValue = error.localizedDescription }
    }
    func endStroke() {
        if points.count > 1 { strokes.append(SmudgeStroke(points: points, radius: strokeRadius, strength: strokeStrength)); redone.removeAll() }
        points.removeAll(); changed()
    }
    private func replay() {
        do { working = try engine.render(original.source, strokes: strokes); preview.displayed = working; preview.needsDisplay = true; changed() }
        catch { status.stringValue = error.localizedDescription }
    }
    @objc func undoStroke() { guard let last = strokes.popLast() else { return }; redone.append(last); replay() }
    @objc func redoStroke() { guard let next = redone.popLast() else { return }; strokes.append(next); replay() }
    @objc func reset() { strokes.removeAll(); redone.removeAll(); replay() }
    private func busy(_ value: Bool) {
        for control in controls { control.isEnabled = !value }; original.editable = !value; preview.editable = !value
        applyButton.isEnabled = !value && rendered != nil
        if !value { undoButton.isEnabled = !strokes.isEmpty; redoButton.isEnabled = !redone.isEmpty }
    }
    @objc func renderPreview() {
        guard !strokes.isEmpty else { return }
        let strokes = self.strokes, current = revision, engine = self.engine, source = fullSource
        cancellation = RetouchCancellation(); let token = cancellation
        busy(true); status.stringValue = fsText("Vorschau in voller Auflösung wird berechnet …", "Rendering full-resolution preview …")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try engine.render(source, strokes: strokes, cancellation: token) }
            DispatchQueue.main.async {
                guard let self = self, !self.closed, self.revision == current else { return }
                switch result {
                case .success(let image):
                    self.rendered = image; self.preview.displayed = image; self.preview.needsDisplay = true
                    self.status.stringValue = fsText("Volle Auflösung. Ergebnis prüfen und als separate PNG-Kopie übernehmen.", "Full resolution. Review and apply as a separate PNG copy.")
                case .failure(let error): self.status.stringValue = error.localizedDescription
                }
                self.busy(false)
            }
        }
    }
    @objc func apply() {
        guard let image = rendered else { return }
        do {
            try validate()
            accepted = RetouchRequest(mask: preview.mask, sourceDigest: digest, turns: turns, mirror: mirror, renderedImage: image)
            closed = true; NSApp.stopModal(withCode: .OK)
        } catch { status.stringValue = error.localizedDescription }
    }
    @objc func cancel() { cancellation.cancel(); closed = true; NSApp.stopModal(withCode: .cancel) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { cancel(); return false }
}

func chooseSmudge(_ url: URL, parent: NSWindow? = nil) -> RetouchRequest? {
    do {
        let digest = try retouchSourceDigest(url), turns = imageTurns(url), mirror = imageMirror(url)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(width, height)] as CFDictionary),
              let full = orientedPhoto(decoded, url) else { throw RetouchError.invalidMask }
        let scale = min(1, 1200 / CGFloat(max(full.width, full.height)))
        let scaled = CIImage(cgImage: full).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let image = CIContext().createCGImage(scaled, from: scaled.extent) else { throw RetouchError.invalidMask }
        let editor = try SmudgeWindow(url: url, image: image, fullImage: full, sourceDigest: digest, sourceTurns: turns, sourceMirror: mirror)
        let placement = EditorWindowFrame(editor.window, kind: "smudge", parent: parent)
        defer { placement.save(editor.window) }
        editor.window.makeKeyAndOrderFront(nil)
        let code = withDialogKeyboard(window: editor.window, actions: [editor.cancelButton, editor.applyButton]) {
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                editor.handleViewportKey(event) ? nil : event
            }
            defer { if let monitor { NSEvent.removeMonitor(monitor) } }
            return NSApp.runModal(for: editor.window)
        }; editor.window.orderOut(nil); editor.window.close()
        return code == .OK ? editor.accepted : nil
    } catch {
        let alert = NSAlert(); alert.messageText = fsText("Manuelle Retusche nicht verfügbar", "Manual retouching unavailable")
        alert.informativeText = error.localizedDescription; runDecisionAlert(alert); return nil
    }
}
