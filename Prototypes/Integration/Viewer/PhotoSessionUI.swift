import AppKit
import CoreImage

enum PhotoTool {
    case fill
    case foreground
}

final class PhotoFillControls: NSVisualEffectView {
    let tolerance = NSSlider(value: 20, minValue: 0, maxValue: 100, target: nil, action: nil)
    let contiguous = NSButton(checkboxWithTitle: fsText("Benachbart", "Contiguous"), target: nil, action: nil)
    let smooth = NSButton(checkboxWithTitle: fsText("Kanten glätten", "Smooth edges"), target: nil, action: nil)
    let mode = NSPopUpButton()
    let color = NSColorWell()
    private let value = NSTextField(labelWithString: "20")
    var onClose: (() -> Void)?

    var options: PhotoFillOptions {
        PhotoFillOptions(tolerance: tolerance.integerValue, contiguous: contiguous.state == .on, smooth: smooth.state == .on)
    }

    var fill: CIColor? {
        guard mode.indexOfSelectedItem == 0 else { return nil }
        return CIColor(color: color.color.usingColorSpace(.extendedSRGB) ?? .black)
    }

    init() {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.masksToBounds = true
        contiguous.state = .on
        smooth.state = .on
        mode.addItems(withTitles: [fsText("Farbe", "Color"), fsText("Transparent", "Transparent")])
        mode.target = self
        mode.action = #selector(updateControls)
        color.color = .white
        color.supportsAlpha = false
        tolerance.isContinuous = true
        tolerance.target = self
        tolerance.action = #selector(updateControls)
        let close = NSButton(title: fsText("Fertig", "Done"), target: self, action: #selector(closeControls))
        let title = NSTextField(labelWithString: fsText("Farbeimer", "Paint Bucket"))
        title.font = .boldSystemFont(ofSize: 13)
        let heading = NSStackView(views: [title, close])
        heading.distribution = .equalSpacing
        let slider = NSStackView(views: [NSTextField(labelWithString: fsText("Toleranz", "Tolerance")), tolerance, value])
        slider.spacing = 6
        let options = NSStackView(views: [contiguous, smooth])
        let fill = NSStackView(views: [mode, color])
        let help = NSTextField(wrappingLabelWithString: fsText(
            "⌥-Klick wählt nur aus. Bei Rauschen und Verläufen kann die Füllung fleckig wirken. K wählt ein Motiv aus.",
            "Option-click selects only. Noise and gradients can give uneven fills. Press K to select a subject."))
        help.font = .systemFont(ofSize: 11)
        let stack = NSStackView(views: [heading, slider, options, fill, help])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            tolerance.widthAnchor.constraint(equalToConstant: 119),
            heading.widthAnchor.constraint(equalTo: stack.widthAnchor),
            help.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    @objc private func updateControls() {
        value.stringValue = String(tolerance.integerValue)
        color.isEnabled = mode.indexOfSelectedItem == 0
    }

    @objc private func closeControls() { onClose?() }
}

extension Viewer {
    var photoWorkSource: PhotoRegionSource? { photoSession?.source ?? picture.photoPaste?.source }
    var hasPendingPhotoWork: Bool { photoSession?.hasChanges == true || picture.photoPaste != nil }
    var photoFocus: Bool { NSApp.keyWindow?.firstResponder === picture }
    var canUsePhotoSelection: Bool { picture.region != nil || picture.photoMask?.hasPixels == true }

    private func selection(in image: CGImage) -> PhotoMask? {
        if let mask = picture.photoMask { return mask }
        guard let region = picture.region else { return nil }
        return PhotoMask(width: image.width, height: image.height, rect: region.pixels(width: image.width, height: image.height))
    }

    func photoWorkingImage() throws -> CGImage {
        if let photoSession { return try photoSession.image() }
        guard let source = picture.regionSource else {
            throw editOutputError("Kein bearbeitbares Bild ausgewählt.", "No editable photo is selected.")
        }
        return try PhotoEditSession.upright(source)
    }

    private func sessionForPhoto() throws -> PhotoEditSession {
        if let photoSession { return photoSession }
        guard canPastePhoto, let source = picture.regionSource else {
            throw editOutputError("Die Arbeitsdatei ist nicht verfügbar oder verriegelt.",
                                  "The working file is unavailable or locked.")
        }
        return try PhotoEditSession(source)
    }

    func photoSessionText() -> String? {
        guard photoSession?.hasChanges == true else { return nil }
        return fsText("Ungesicherte Änderungen · ⌘S Sichern · esc Verwerfen",
                      "Unsaved changes · ⌘S Save · esc Discard")
    }

    func showPhotoSession(_ session: PhotoEditSession) throws {
        photoSession = session
        let preview = try session.image()
        picture.image = NSImage(cgImage: preview, size: session.size)
        picture.drawPhotoTransparency = true
        if let status = photoSessionText() {
            let history = session.trimmedHistory
                ? fsText(" · Ältere Schritte entfallen", " · Older undo steps removed") : ""
            reportViewerStatus(status + history)
        } else {
            viewerStatusNotice = nil
            if valid { label(fsText("Bildbearbeitung", "Photo editing")) }
        }
        refreshButtons()
    }

    func closePhotoTool() {
        photoTool = nil
        photoForeground = nil
        photoFillControls?.removeFromSuperview()
        photoFillControls = nil
    }

    func discardPhotoSession(redraw: Bool = true) {
        closePhotoTool()
        photoVisionRequest = nil
        photoSession = nil
        picture.photoPaste = nil
        picture.clearPhotoRegion()
        viewerStatusNotice = nil
        if redraw { show() }
    }

    func photoSelectionCommand(_ name: String, to board: NSPasteboard = .general) {
        guard canPastePhoto, picture.photoPaste == nil else { return }
        do {
            switch name {
            case "all", "invert":
                let image = try photoWorkingImage()
                let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
                let all = PhotoMask(width: image.width, height: image.height, rect: frame)
                let mask = name == "invert" ? (selection(in: image)?.inverted() ?? all) : all
                picture.setPhotoMask(mask.hasPixels ? mask : nil)
                closePhotoTool()
            case "copy":
                let image = try photoWorkingImage()
                if let mask = selection(in: image) {
                    try PhotoEditSession.copy(mask, from: image, to: board)
                    reportPhotoAction(fsText("Bildauswahl kopiert.", "Copied photo selection."))
                }
            default:
                guard canUsePhotoSelection else { return }
                let session = try sessionForPhoto()
                let image = try session.image()
                guard let mask = selection(in: image) else { return }
                if name == "cut" { try PhotoEditSession.copy(mask, from: image, to: board) }
                let changed = name == "crop" ? session.cropped(to: mask) : try session.fill(mask, color: nil)
                if changed {
                    picture.clearPhotoRegion()
                    closePhotoTool()
                    try showPhotoSession(session)
                }
            }
        } catch { operationError(error.localizedDescription) }
    }

    func reportPhotoAction(_ text: String) {
        reportViewerStatus(photoSessionText().map { $0 + " · " + text } ?? text)
    }

    func photoSessionHistory(undo: Bool) -> Bool {
        guard let session = photoSession else { return false }
        do {
            let previousSize = session.size
            if try session.history(undo: undo) {
                if previousSize != session.size { picture.clearPhotoRegion() }
                closePhotoTool()
                try showPhotoSession(session)
            }
        } catch { operationError(error.localizedDescription) }
        return true
    }

    func savePhotoSession(onSave: (() -> Void)? = nil) {
        guard !conversionInProgress else { return }
        if picture.photoPaste != nil, !applyPhotoPaste() { return }
        guard let session = photoSession, session.hasChanges else {
            onSave?()
            return
        }
        do { editMedia("edit", photoEdit: .session(session.source, try session.image()), onSave: onSave) }
        catch { operationError(error.localizedDescription) }
    }

    func selectPhotoTool(_ tool: PhotoTool) {
        guard canPastePhoto, picture.photoPaste == nil else { return }
        let wasFilling = photoTool == .fill
        closePhotoTool()
        photoVisionRequest = nil
        window.makeFirstResponder(picture)
        lastWorkingAreaWasTree = false
        if tool == .fill {
            guard !wasFilling else { return }
            photoTool = .fill
            let controls = PhotoFillControls()
            controls.onClose = { [weak self] in self?.closePhotoTool(); if let self { self.window.makeFirstResponder(self.picture) } }
            controls.translatesAutoresizingMaskIntoConstraints = false
            picture.addSubview(controls)
            NSLayoutConstraint.activate([
                controls.topAnchor.constraint(equalTo: picture.topAnchor, constant: 9),
                controls.trailingAnchor.constraint(equalTo: picture.trailingAnchor, constant: -9),
                controls.widthAnchor.constraint(equalToConstant: 260)
            ])
            photoFillControls = controls
            return
        }

        guard let source = picture.regionSource else { return }
        do {
            let image = try photoWorkingImage()
            let request = UUID()
            photoVisionRequest = request
            reportPhotoAction(fsText("Motiv wird gesucht …", "Finding a subject…"))
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let result = Result {
                    let foreground = try PhotoForeground(image)
                    return (foreground, try foreground?.mask())
                }
                DispatchQueue.main.async {
                    guard let self, self.photoVisionRequest == request, self.picture.regionSource?.url == source.url,
                          source.identity.matches(source.url) else { return }
                    self.photoVisionRequest = nil
                    if case .success((let foreground?, let mask?)) = result {
                        self.photoForeground = foreground
                        self.photoTool = .foreground
                        self.picture.setPhotoMask(mask)
                        self.reportPhotoAction(fsText("Motiv ausgewählt. Klick wählt ein anderes Motiv.",
                                                      "Subject selected. Click to choose another subject."))
                    } else {
                        self.reportPhotoAction(fsText("FotoSort hat kein Motiv gefunden.", "FotoSort found no subject."))
                    }
                }
            }
        } catch { operationError(error.localizedDescription) }
    }

    func usePhotoTool(at point: CGPoint, selectOnly: Bool) -> Bool {
        guard let tool = photoTool, picture.photoPaste == nil, canPastePhoto,
              let source = picture.regionSource, picture.imageFrame.contains(point) else { return false }
        let size = photoSession?.size ?? source.pixelSize
        let frame = picture.imageFrame
        let pixel = CGPoint(x: floor((point.x - frame.minX) * size.width / frame.width),
                            y: min(size.height - 1, floor((frame.maxY - point.y) * size.height / frame.height)))
        do {
            switch tool {
            case .fill:
                guard let options = photoFillControls else { return false }
                let image = try photoWorkingImage()
                guard let mask = photoFillMask(image, x: Int(pixel.x), y: Int(pixel.y), options: options.options),
                      mask.hasPixels else { return true }
                if selectOnly {
                    picture.setPhotoMask(mask)
                    closePhotoTool()
                } else {
                    let session = try sessionForPhoto()
                    if try session.fill(mask, color: options.fill) { try showPhotoSession(session) }
                    picture.setPhotoMask(mask)
                }
            case .foreground:
                if let mask = try photoForeground?.mask(at: pixel) {
                    picture.setPhotoMask(mask)
                } else {
                    reportPhotoAction(fsText("An dieser Stelle liegt kein erkanntes Motiv.",
                                             "There is no recognized subject at this point."))
                }
            }
        } catch { operationError(error.localizedDescription) }
        return true
    }

    func handlePhotoSessionKey(_ event: NSEvent, flags: NSEvent.ModifierFlags, key: String) -> Bool {
        let clearingSelection = flags.isEmpty && event.keyCode == 53 && (canUsePhotoSelection || photoTool != nil)
        let copyingSelection = flags == .command && key == "c" && photoRegionAvailable
        guard canPastePhoto || hasPendingPhotoWork || clearingSelection || copyingSelection else { return false }
        switch (flags, key, event.keyCode) {
        case (.command, "a", _): photoSelectionCommand("all")
        case (.command, "s", _): if !event.isARepeat { savePhotoSession() }
        case ([.command, .shift], "i", _): photoSelectionCommand("invert")
        case (.command, "x", _): if !event.isARepeat { photoSelectionCommand("cut") }
        case (.command, "c", _) where canUsePhotoSelection:
            if !event.isARepeat { copyPhotoRegion() }
        case (.command, "v", _):
            if !event.isARepeat { beginPhotoPaste() }
        case (.command, "z", _) where photoSession != nil: _ = photoSessionHistory(undo: true)
        case ([.command, .shift], "z", _) where photoSession != nil: _ = photoSessionHistory(undo: false)
        case ([], _, 51) where canUsePhotoSelection && picture.photoPaste == nil:
            if !event.isARepeat { photoSelectionCommand("delete") }
        case ([], "g", _): if !event.isARepeat { selectPhotoTool(.fill) }
        case ([], "k", _): if !event.isARepeat { selectPhotoTool(.foreground) }
        case ([], _, 36), ([], _, 76):
            guard picture.photoPaste != nil else { return false }
            if !event.isARepeat { _ = applyPhotoPaste() }
        case ([], _, 53):
            if picture.photoPaste != nil { discardPhotoPaste() }
            else if canUsePhotoSelection || photoTool != nil {
                picture.clearPhotoRegion()
                closePhotoTool()
            } else if photoSession?.hasChanges == true {
                let confirm = NSAlert()
                confirm.messageText = fsText("Ungesicherte Bildänderungen verwerfen?", "Discard unsaved photo changes?")
                confirm.addButton(withTitle: fsText("Abbrechen", "Cancel"))
                confirm.addButton(withTitle: fsText("Verwerfen", "Discard"))
                if fsReadableAlert(confirm) == .alertSecondButtonReturn { discardPhotoSession() }
            } else { return false }
        case (_, _, 123...126) where flags.isEmpty || flags == .shift:
            guard var paste = picture.photoPaste else { return false }
            let offsets: [UInt16: CGPoint] = [123: CGPoint(x: -1, y: 0), 124: CGPoint(x: 1, y: 0),
                                              125: CGPoint(x: 0, y: -1), 126: CGPoint(x: 0, y: 1)]
            if let move = offsets[event.keyCode] {
                let step: CGFloat = flags == .shift ? 10 : 1
                paste.placement.center.x += step * move.x
                paste.placement.center.y += step * move.y
                picture.photoPaste = paste
            }
        default: return false
        }
        return true
    }

    @objc func selectPhotoOrText(_ sender: Any?) {
        if photoFocus { photoSelectionCommand("all") }
        else if NSApp.keyWindow?.firstResponder === tree { selectVisibleMedia(sender) }
        else { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: sender) }
    }

    @objc func photoSessionMenu(_ item: NSMenuItem) {
        guard let name = item.representedObject as? String else { return }
        switch name {
        case "save": savePhotoSession()
        case "fill": selectPhotoTool(.fill)
        case "foreground": selectPhotoTool(.foreground)
        case "undo": _ = photoSessionHistory(undo: true)
        case "redo": _ = photoSessionHistory(undo: false)
        case "discard": discardPhotoSession()
        default: photoSelectionCommand(name)
        }
    }

    func addPhotoSessionItem(_ menu: NSMenu, name: String, title: String, key: String = "",
                             modifiers: NSEvent.ModifierFlags = .command) {
        let item = menu.addItem(withTitle: title, action: #selector(photoSessionMenu(_:)), keyEquivalent: key)
        item.target = self
        item.representedObject = name
        item.keyEquivalentModifierMask = modifiers
        if !menu.autoenablesItems { item.isEnabled = canRunPhotoSessionItem(name) }
    }

    func canRunPhotoSessionItem(_ name: String) -> Bool {
        guard canPastePhoto else { return false }
        switch name {
        case "save", "discard": return hasPendingPhotoWork
        case "all", "invert", "fill", "foreground": return picture.photoPaste == nil
        case "undo": return photoSession?.canUndo == true
        case "redo": return photoSession?.canRedo == true
        default: return canUsePhotoSelection && picture.photoPaste == nil
        }
    }
}
