import AppKit
import CoreImage
import ImageIO

private final class UpscalePreview: NSView {
    let source: CIImage
    let colorSpace: CGColorSpace
    private let context = CIContext()
    var settings: ImageUpscale { didSet { needsDisplay = true } }
    var mode: CorrectionComparisonMode { didSet { needsDisplay = true } }
    var centre = CGPoint(x: 0.5, y: 0.5)
    var zoom: CGFloat = 1
    var fit = false
    var split = ComparisonSplit()
    private var dragStart: CGPoint?
    private var draggingLine = false

    init(image: CGImage, tag: Int, settings: ImageUpscale) {
        source = CIImage(cgImage: image).oriented(forExifOrientation: Int32(tag))
        colorSpace = photoRGBProfile(image) ?? CGColorSpace(name: CGColorSpace.sRGB)!
        self.settings = settings
        mode = CorrectionComparisonMode.saved()
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var panelSize: CGSize {
        CGSize(width: mode == .split ? bounds.width : max(1, (bounds.width - 8) / 2), height: bounds.height)
    }

    private var scale: CGFloat {
        let fitScale = min(panelSize.width / settings.extent.width, panelSize.height / settings.extent.height)
        return fit ? fitScale : zoom / (window?.backingScaleFactor ?? 1)
    }

    private var frameForImage: CGRect {
        let size = CGSize(width: settings.extent.width * scale, height: settings.extent.height * scale)
        return CGRect(x: panelSize.width / 2 - centre.x * size.width,
                      y: panelSize.height / 2 - centre.y * size.height, width: size.width, height: size.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext, scale > 0 else { return }
        let frame = frameForImage
        let view = CGRect(origin: .zero, size: panelSize)
        let visible = frame.intersection(view)
        guard !visible.isEmpty else { return }
        let region = CGRect(x: (visible.minX-frame.minX)/scale, y: (visible.minY-frame.minY)/scale,
                            width: visible.width/scale, height: visible.height/scale).integral.intersection(settings.extent)
        guard let before = context.createCGImage(settings.render(source, before: true), from: region, format: .RGBA8, colorSpace: colorSpace),
              let after = context.createCGImage(settings.render(source), from: region, format: .RGBA8, colorSpace: colorSpace) else { return }
        let destination = CGRect(x: frame.minX + region.minX * scale, y: frame.minY + region.minY * scale,
                                 width: region.width * scale, height: region.height * scale)
        let labels = (fsText("Einfach vergrößert", "Basic enlargement"), fsText("Hochskaliert", "Upscaled"))
        if mode == .split {
            split.draw(before: before, after: after, frame: destination, bounds: view, in: ctx, labels: labels)
        } else {
            for (index, image, title) in [(0, before, labels.0), (1, after, labels.1)] {
                let offset = CGFloat(index) * (panelSize.width + 8)
                ctx.saveGState()
                ctx.clip(to: view.offsetBy(dx: offset, dy: 0))
                ctx.draw(image, in: destination.offsetBy(dx: offset, dy: 0))
                ctx.restoreGState()
                (title as NSString).draw(at: CGPoint(x: offset + 8, y: bounds.maxY - 22),
                                        withAttributes: [.foregroundColor: NSColor.white, .backgroundColor: NSColor.black])
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if mode == .split, !event.modifierFlags.contains(.option), split.hits(point, in: frameForImage.intersection(bounds)) {
            if event.clickCount == 2 { split.fraction = 0.5; needsDisplay = true }
            else { draggingLine = true }
        } else {
            dragStart = point
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if draggingLine { split.move(to: point.x, in: frameForImage.intersection(bounds)) }
        else if let last = dragStart {
            pan(CGPoint(x: point.x - last.x, y: point.y - last.y))
            dragStart = point
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) { dragStart = nil; draggingLine = false }

    private func pan(_ offset: CGPoint) {
        guard scale > 0 else { return }
        centre.x = min(1, max(0, centre.x - offset.x / (settings.extent.width * scale)))
        centre.y = min(1, max(0, centre.y - offset.y / (settings.extent.height * scale)))
    }

    func apply(_ command: ViewportCommand) {
        switch command {
        case .fit: fit = true; centre = .init(x: 0.5, y: 0.5)
        case .zoom(let multiplier): fit = false; zoom = min(8, max(0.125, zoom * multiplier))
        case .pan(let offset): pan(offset)
        }
        needsDisplay = true
    }
}

private final class UpscaleAction: NSObject, NSTextFieldDelegate {
    var change: (NSControl) -> Void = { _ in }
    @objc func changed(_ sender: NSControl) { change(sender) }
    func controlTextDidEndEditing(_ notification: Notification) {
        if let field = notification.object as? NSTextField { change(field) }
    }
}

func chooseImageUpscale(_ source: PhotoRegionSource, parent: NSWindow) -> ImageUpscale? {
    guard let input = CGImageSourceCreateWithURL(source.url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(input, 0, nil) else { return nil }
    let initial = ImageUpscale(width: Int(source.pixelSize.width), height: Int(source.pixelSize.height))
    let tag = PhotoOrientationState(source.url, source: input).displayedTag
    let preview = UpscalePreview(image: image, tag: tag, settings: initial)
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1100, height: 630),
                          styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.title = fsText("Bild hochskalieren", "Upscale image")
    window.contentMinSize = CGSize(width: 720, height: 570)
    let placement = EditorWindowFrame(window, kind: "upscale", parent: parent)
    defer { placement.save(window); window.orderOut(nil) }
    var settings = initial
    let action = UpscaleAction()
    let comparison = NSSegmentedControl(labels: [fsText("Nebeneinander","Side by side"), fsText("Trennlinie","Split view")],
                                       trackingMode: .selectOne, target: action, action: #selector(UpscaleAction.changed(_:)))
    comparison.selectedSegment = preview.mode.rawValue
    let factor = NSSlider(value: settings.factor * 100, minValue: 100, maxValue: settings.maximumFactor * 100,
                          target: action, action: #selector(UpscaleAction.changed(_:)))
    factor.isContinuous = true
    let method = NSPopUpButton()
    method.addItems(withTitles: [fsText("Details (Lanczos)","Detail (Lanczos)"), fsText("Weich (bikubisch)","Smooth (bicubic)")])
    method.target = action; method.action = #selector(UpscaleAction.changed(_:))
    let sharpening = NSSlider(value: 0, minValue: 0, maxValue: 100, target: action, action: #selector(UpscaleAction.changed(_:)))
    sharpening.isContinuous = true
    let names = [fsText("Faktor (%)","Scale (%)"), fsText("Breite (px)","Width (px)"),
                 fsText("Höhe (px)","Height (px)"), fsText("Druckbreite (cm)","Print width (cm)")]
    let fields = names.map { name -> NSTextField in
        let field = NSTextField(string: "")
        field.setAccessibilityLabel(name)
        field.delegate = action
        field.target = action; field.action = #selector(UpscaleAction.changed(_:))
        field.widthAnchor.constraint(equalToConstant: 92).isActive = true
        return field
    }
    let size = NSTextField(wrappingLabelWithString: "")
    let notice = NSTextField(wrappingLabelWithString: "")
    let presets = [150, 200, 300, 400].map { value -> NSButton in
        let button = NSButton(title: "\(value) %", target: action, action: #selector(UpscaleAction.changed(_:)))
        button.tag = value; button.isEnabled = Double(value) <= settings.maximumFactor * 100
        return button
    }
    let reset = NSButton(title: fsText("Zurücksetzen","Reset"), target: action, action: #selector(UpscaleAction.changed(_:)))
    let cancel = NSButton(title: fsText("Abbrechen","Cancel"), target: action, action: #selector(UpscaleAction.changed(_:)))
    let accept = NSButton(title: fsText("Übernehmen","Apply"), target: action, action: #selector(UpscaleAction.changed(_:)))
    cancel.keyEquivalent = "\u{1b}"
    accept.keyEquivalent = "\r"
    let sidebar = NSStackView()
    sidebar.orientation = .vertical; sidebar.alignment = .leading; sidebar.spacing = 10
    for view in [comparison, size, factor] as [NSView] { sidebar.addArrangedSubview(view) }
    for (name, field) in zip(names, fields) {
        sidebar.addArrangedSubview(NSStackView(views: [NSTextField(labelWithString: name), field]))
    }
    let buttons = NSStackView(views: presets)
    buttons.spacing = 4
    for view in [buttons, method, NSTextField(labelWithString: fsText("Nachschärfen","Sharpen")), sharpening, notice,
                 NSTextField(wrappingLabelWithString: fsText("Hochskalieren erzeugt mehr Pixel, aber keine neuen Bilddetails.",
                                                           "Upscaling creates more pixels but no new image detail.")),
                 NSStackView(views: [reset, cancel, accept])] as [NSView] { sidebar.addArrangedSubview(view) }
    let root = NSView()
    window.contentView = root
    for view in [preview, sidebar] { view.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(view) }
    NSLayoutConstraint.activate([
        preview.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
        preview.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
        preview.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
        preview.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: -12),
        sidebar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
        sidebar.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
        sidebar.widthAnchor.constraint(equalToConstant: 290)
    ])
    func update(clamped: Bool = false) {
        func description(_ w: Int, _ h: Int) -> String {
            String(format: "%d × %d px · %.1f MP\n%.1f × %.1f cm (300 ppi)", w,h,Double(w)*Double(h)/1e6,
                   Double(w)*2.54/300,Double(h)*2.54/300)
        }
        size.stringValue = fsText("Aktuell","Current") + "\n" + description(settings.sourceWidth,settings.sourceHeight) +
            "\n\n" + fsText("Neu","New") + "\n" + description(settings.width,settings.height)
        fields[0].stringValue = String(format: "%.2f",settings.factor*100)
        fields[1].stringValue = String(settings.width)
        fields[2].stringValue = String(settings.height)
        fields[3].stringValue = String(format: "%.2f",Double(settings.width)*2.54/300)
        factor.doubleValue = settings.factor * 100
        method.selectItem(at: settings.interpolation.rawValue)
        sharpening.doubleValue = settings.sharpening
        accept.isEnabled = settings.isLarger
        notice.stringValue = (clamped || settings.maximumFactor < 4)
            ? String(format:fsText("Maximal %.1f %% · Grenze 90 MP / 24.000 px","Maximum %.1f%% · limit 90 MP / 24,000 px"),
                     settings.maximumFactor * 100) : ""
        preview.settings = settings
    }
    action.change = { sender in
        var limited = false
        if sender === reset { settings = initial }
        else if sender === cancel { NSApp.stopModal(withCode: .cancel); return }
        else if sender === accept {
            if let index = fields.firstIndex(where: { $0.currentEditor() != nil }),
               let editor = fields[index].currentEditor(), let field = ImageUpscale.Field(rawValue: index) {
                _ = settings.set(editor.string, for: field)
            }
            if settings.isLarger { NSApp.stopModal(withCode: .OK) }
            else { update() }
            return
        } else if sender === comparison {
            preview.mode = CorrectionComparisonMode(rawValue: comparison.selectedSegment) ?? .sideBySide
            preview.mode.save()
            return
        } else if sender === factor { settings.factor = factor.doubleValue / 100 }
        else if sender === method { settings.interpolation = UpscaleInterpolation(rawValue: method.indexOfSelectedItem) ?? .lanczos }
        else if sender === sharpening { settings.sharpening = sharpening.doubleValue }
        else if let index = fields.firstIndex(where: { $0 === sender }), let field = ImageUpscale.Field(rawValue: index) {
            limited = settings.set(fields[index].stringValue, for: field)
        } else if presets.contains(where: { $0 === sender }) { settings.factor = Double(sender.tag) / 100 }
        update(clamped: limited)
    }
    defer { action.change = { _ in } }
    update()
    if fsSnapshotDirectory() != nil {
        window.orderFront(nil)
        preview.mode = .sideBySide
        comparison.selectedSegment = 0
        _ = fsSnapshot(window, "upscale-side")
        preview.mode = .split
        comparison.selectedSegment = 1
        _ = fsSnapshot(window, "upscale")
        return nil
    }
    let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        guard NSApp.modalWindow === window else { return event }
        if imageViewportKey(event, in: window, apply: preview.apply) { return nil }
        if event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           !(window.firstResponder is NSTextView), !event.isARepeat, event.charactersIgnoringModifiers?.lowercased() == "l",
           settings == initial { NSApp.stopModal(withCode: .cancel); return nil }
        return event
    }
    defer { if let monitor { NSEvent.removeMonitor(monitor) } }
    let response = withDialogKeyboard(window: window, actions: [cancel, accept]) { NSApp.runModal(for: window) }
    return response == .OK ? settings : nil
}
