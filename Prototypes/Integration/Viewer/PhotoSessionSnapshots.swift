import AppKit

extension Viewer {
    func capturePhotoSessionDocumentation() throws {
        func wait(_ ready: () -> Bool) -> Bool {
            let end = Date(timeIntervalSinceNow: 9)
            while !ready() && Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            return ready()
        }
        func shot(_ name: String) throws {
            if valid, let year = dayURL, let project = manifestURL("target") {
                let root = project.path + "/"
                let path = paths[index].path
                pathField.stringValue = path.hasPrefix(root) ? String(path.dropFirst(root.count))
                    : year.lastPathComponent + "/" + paths[index].lastPathComponent
            }
            guard fsSnapshot(window, name) else {
                throw editOutputError("Aufnahme fehlgeschlagen: " + name, "Could not capture: " + name)
            }
        }
        guard wait({ self.canPastePhoto }) else {
            throw editOutputError("Testbild fehlt.", "The synthetic image is missing.")
        }
        setHelpDisplay(0)
        setMetadataDisplay(0)
        setTreeDisplay(0)
        window.setContentSize(NSSize(width: 940, height: 670))
        window.contentView?.layoutSubtreeIfNeeded()
        window.makeFirstResponder(picture)
        let frame = picture.imageFrame
        let first = CGPoint(x: frame.minX + 0.42 * frame.width, y: frame.minY + 0.36 * frame.height)
        let last = CGPoint(x: frame.minX + 0.57 * frame.width, y: frame.minY + 0.09 * frame.height)
        func mouse(_ type: NSEvent.EventType, _ at: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: picture.convert(at, to: nil), modifierFlags: [],
                               timestamp: 0, windowNumber: window.windowNumber, context: nil,
                               eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        picture.mouseDown(with: mouse(.leftMouseDown, first))
        picture.mouseDragged(with: mouse(.leftMouseDragged, last))
        picture.mouseUp(with: mouse(.leftMouseUp, last))
        guard picture.region != nil else {
            throw editOutputError("Rechteckauswahl fehlt.", "The rectangular selection is missing.")
        }
        try shot("photo-selection")

        let buffer = NSPasteboard.withUniqueName()
        defer { buffer.releaseGlobally() }
        copyPhotoRegion(to: buffer)
        beginPhotoPaste(from: buffer)
        guard var layer = picture.photoPaste else {
            throw editOutputError("Eingefügtes Teilbild fehlt.", "The pasted image is missing.")
        }
        layer.placement.center.x += layer.placement.size.width * 1.15
        layer.placement.angle = -.pi / 15
        picture.photoPaste = layer
        try shot("photo-paste")
        discardPhotoPaste()

        selectPhotoTool(.fill)
        guard photoFillControls != nil else {
            throw editOutputError("Farbeimer fehlt.", "The bucket tool is missing.")
        }
        try shot("photo-fill")
        selectPhotoTool(.foreground)
        let deadline = Date(timeIntervalSinceNow: 16)
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [self] timer in
            guard picture.photoMask?.hasPixels == true || photoVisionRequest == nil || Date() >= deadline else { return }
            timer.invalidate()
            do {
                guard picture.photoMask?.hasPixels == true else {
                    throw editOutputError("Motivauswahl fehlt: " + status.stringValue, "Subject selection is unavailable: " + status.stringValue)
                }
                photoSelectionCommand("invert")
                photoSelectionCommand("delete")
                guard photoSession?.hasChanges == true else {
                    throw editOutputError("Freigestelltes Motiv fehlt.", "The isolated subject is missing.")
                }
                try shot("photo-subject")
                print("PHOTO SESSION CAPTURE PASS")
                exit(0)
            } catch {
                fputs(error.localizedDescription + "\n", stderr)
                exit(1)
            }
        }
    }
}
