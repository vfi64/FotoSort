import AppKit
import Darwin

extension Viewer {
    var canMergeHDRSelection: Bool {
        guard !conversionInProgress, (2...5).contains(tree.selectedRowIndexes.count) else { return false }
        let nodes = treeSelectedNodes()
        return nodes.count == tree.selectedRowIndexes.count && nodes.allSatisfy {
            guard let index = $0.index, paths.indices.contains(index) else { return false }
            return imageRotationExtensions.contains(paths[index].pathExtension.lowercased())
        }
    }

    @objc func mergeSelectedHDR(_ sender: Any?) {
        let files = selectedWorkingFiles()
        guard canMergeHDRSelection, files.count == tree.selectedRowIndexes.count else {
            operationError(HDRMergeError.selection.localizedDescription); return
        }
        guard let source = files.first, files.allSatisfy(checkedMedia) else { return }
        stopVideo()
        conversionInProgress = true
        let progress = NSAlert()
        progress.messageText = fsText("Belichtungen ausrichten und zusammenführen …", "Aligning and merging exposures …")
        progress.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        let spinner = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        spinner.style = .spinning
        spinner.startAnimation(nil)
        progress.accessoryView = spinner
        var cancelled = false
        progress.beginSheetModal(for: window) { response in
            if response != .OK { cancelled = true; self.conversionInProgress = false; self.refreshButtons() }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = Result {
                let worker = HDRMerge()
                let merged = try worker.merge(files)
                return (worker, merged, merged.reference, merged.printImage)
            }
            DispatchQueue.main.async {
                guard !cancelled else { return }
                self.window.endSheet(progress.window, returnCode: .OK)
                self.conversionInProgress = false
                self.refreshButtons()
                switch outcome {
                case .success(let (worker, result, original, preview)):
                    self.reviewHDR(worker, result, original: original, preview: preview, source: source)
                case .failure(let error): self.operationError(error.localizedDescription)
                }
            }
        }
    }

    private func reviewHDR(_ worker: HDRMerge, _ result: HDRMerge.Result, original: CGImage, preview: CGImage, source: URL) {
        let review = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 610),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        review.isReleasedWhenClosed = false
        review.minSize = NSSize(width: 640, height: 420)
        review.title = fsText("HDR-Vorschau", "HDR preview")
        let controls = HDRPreviewDecision()
        review.delegate = controls
        let heading = NSTextField(wrappingLabelWithString: fsText(
            "Vergleiche die mittlere Belichtung mit der Druckvorschau und wähle die gewünschten Kopien.",
            "Compare the middle exposure with the print preview and select the copies to save."))
        let middle = PreviewView(), printPreview = PreviewView()
        middle.image = NSImage(cgImage: original, size: .zero)
        printPreview.image = NSImage(cgImage: preview, size: .zero)
        middle.onViewportChange = { [weak middle, weak printPreview] in
            guard let middle else { return }
            printPreview?.applyViewport(zoom: middle.zoom, offset: middle.normalizedPan)
        }
        printPreview.onViewportChange = { [weak middle, weak printPreview] in
            guard let printPreview else { return }
            middle?.applyViewport(zoom: printPreview.zoom, offset: printPreview.normalizedPan)
        }
        func pane(_ title: String, _ image: PreviewView) -> NSStackView {
            image.setContentHuggingPriority(.init(1), for: .vertical)
            image.setContentCompressionResistancePriority(.init(1), for: .vertical)
            image.setContentCompressionResistancePriority(.init(1), for: .horizontal)
            let stack = NSStackView(views: [NSTextField(labelWithString: title), image])
            stack.orientation = .vertical
            stack.alignment = .leading
            image.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return stack
        }
        let row = NSStackView(views: [pane(fsText("Mittlere Belichtung", "Middle exposure"), middle),
                                      pane(fsText("Druckvorschau", "Print preview"), printPreview)])
        row.distribution = .fillEqually
        row.alignment = .top
        row.spacing = 12
        for pane in row.arrangedSubviews { pane.heightAnchor.constraint(equalTo: row.heightAnchor).isActive = true }
        let hdr = NSButton(checkboxWithTitle: fsText("HDR-Bild (10-Bit-HEIF)", "HDR image (10-bit HEIF)"), target: nil, action: nil)
        let jpeg = NSButton(checkboxWithTitle: fsText("Fotobuch-Kopie (sRGB-JPEG)", "Photo book copy (sRGB JPEG)"), target: nil, action: nil)
        hdr.state = .on
        jpeg.state = .on
        let accept = NSButton(title: fsText("Kopien speichern", "Save copies"), target: controls,
                              action: #selector(HDRPreviewDecision.accept))
        let cancel = NSButton(title: fsText("Abbrechen", "Cancel"), target: controls,
                              action: #selector(HDRPreviewDecision.cancel))
        accept.keyEquivalent = "\r"
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancel, accept])
        let layout = NSStackView(views: [heading, row, hdr, jpeg, buttons])
        layout.orientation = .vertical
        layout.alignment = .leading
        layout.spacing = 10
        layout.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        let host = NSView()
        review.contentView = host
        host.addSubview(layout)
        layout.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            layout.topAnchor.constraint(equalTo: host.topAnchor), layout.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            layout.leadingAnchor.constraint(equalTo: host.leadingAnchor), layout.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            row.widthAnchor.constraint(equalTo: layout.widthAnchor, constant: -32),
            heading.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor),
        ])
        let placement = EditorWindowFrame(review, kind: "hdr", parent: window)
        review.makeKeyAndOrderFront(nil)
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            imageViewportKey(event, in: review, apply: middle.apply) ? nil : event
        }
        let response = withDialogKeyboard(window: review, actions: [cancel, accept]) { NSApp.runModal(for: review) }
        if let monitor { NSEvent.removeMonitor(monitor) }
        placement.save(review)
        review.orderOut(nil)
        guard response == .OK, hdr.state == .on || jpeg.state == .on else { return }
        guard checkedMedia(source) else { return }
        let folder = mediaDay(source)
        let fd = mediaLock()
        guard fd >= 0 else { operationError(fsText("Arbeitsbereich beschäftigt", "Workspace busy")); return }
        defer { close(fd) }
        guard treeSafeFolder(folder) else { return }
        let fm = FileManager.default
        let staging = folder.appendingPathComponent(".fotosort-hdr-" + UUID().uuidString)
        var outputs: [URL] = []
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: staging) }
            let stem = String(source.deletingPathExtension().lastPathComponent.prefix(40)) + "-HDR"
            let kinds: [(String, HDRMerge.Output)] = [("heic", .hdr), ("jpg", .photoBook)].filter { $0.0 == "heic" ? hdr.state == .on : jpeg.state == .on }
            var counter = 0
            var names: [String] = []
            repeat {
                let base = counter == 0 ? stem : stem + "_\(counter)"
                names = kinds.map { base + "." + $0.0 }
                counter += 1
            } while names.contains { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
            let dates = try fm.attributesOfItem(atPath: source.path).filter { $0.key == .creationDate || $0.key == .modificationDate }
            for (name, kind) in zip(names, kinds) {
                let file = staging.appendingPathComponent(name)
                try worker.write(result, output: kind.1, to: file)
                try fm.setAttributes(dates, ofItemAtPath: file.path)
            }
            do {
                for name in names {
                    let file = folder.appendingPathComponent(name)
                    guard renamex_np(staging.appendingPathComponent(name).path, file.path, UInt32(RENAME_EXCL)) == 0 else {
                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                    }
                    outputs.append(file)
                }
            } catch {
                outputs = outputs.filter { file in
                    renamex_np(file.path, staging.appendingPathComponent(file.lastPathComponent).path, UInt32(RENAME_EXCL)) != 0
                }
                throw error
            }
        } catch { operationError(error.localizedDescription) }
        if let first = outputs.first { refreshAfterFolderMove(paths: paths + outputs, selected: first, reveal: folder) }
    }
}


private final class HDRPreviewDecision: NSObject, NSWindowDelegate {
    @objc func accept() { NSApp.stopModal(withCode: .OK) }
    @objc func cancel() { NSApp.stopModal(withCode: .cancel) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { cancel(); return false }
}
