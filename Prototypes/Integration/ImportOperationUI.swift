import AppKit
import Darwin

struct ImportProgressUpdate: Codable {
    let stage: String
    let count: Int
    let total: Int

    var title: String {
        switch stage {
        case "checking": return fsText("Quelldateien prüfen …", "Checking source files …")
        case "destination": return fsText("Vorhandene Dateien abgleichen …", "Checking existing files …")
        case "copying": return fsText("Fotos werden kopiert", "Copying photos")
        default: return fsText("Quelldateien suchen …", "Finding source files …")
        }
    }

    var detail: String {
        guard total > 0 else { return title }
        let done = count.formatted(), all = total.formatted()
        return stage == "copying"
            ? fsText("\(done) von \(all) kopiert und geprüft", "\(done) of \(all) copied and verified")
            : fsText("\(done) von \(all) geprüft", "\(done) of \(all) checked")
    }
}

private struct ImportEstimate {
    private var stage = ""
    private var start = ProcessInfo.processInfo.systemUptime
    private var rate: Double?

    mutating func timeRemaining(for update: ImportProgressUpdate) -> String? {
        let now = ProcessInfo.processInfo.systemUptime
        if stage != update.stage {
            stage = update.stage
            start = now
            rate = nil
        }
        let elapsed = now - start
        guard elapsed >= 12, update.count >= 10, update.count < update.total else { return nil }
        let current = Double(update.count) / elapsed
        let previous = rate
        rate = current
        guard let previous, abs(previous - current) / current < 0.1 else { return nil }
        let seconds = Double(update.total - update.count) / current
        if seconds < 60 { return fsText("weniger als 1 Minute", "less than 1 minute") }
        let minutes = Int((seconds / 60).rounded()).formatted()
        return fsText("etwa \(minutes) Min.", "about \(minutes) min")
    }
}

final class ImportOperationView: NSView {
    let heading = NSTextField(labelWithString: "")
    let context = NSTextField(wrappingLabelWithString: "")
    let detail = NSTextField(wrappingLabelWithString: "")
    let bar = NSProgressIndicator()
    let stop: NSButton
    let primary: NSButton

    init(controller: Controller) {
        stop = NSButton(title: fsText("Abbrechen", "Cancel"), target: controller,
                        action: #selector(Controller.cancelProjectTransfer))
        primary = NSButton(title: "", target: controller, action: #selector(Controller.continueProjectTransfer))
        super.init(frame: .zero)
        heading.font = .systemFont(ofSize: 24, weight: .semibold)
        context.isSelectable = true
        detail.textColor = .secondaryLabelColor
        bar.style = .bar
        stop.keyEquivalent = "\u{1b}"
        primary.keyEquivalent = "\r"
        let actions = NSStackView(views: [NSView(), stop, primary])
        actions.spacing = 8
        let box = FotoSortWindowStyle.card()
        let stack = NSStackView(views: [heading, context, bar, detail, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let body = NSView()
        body.addSubview(stack)
        box.contentView = body
        box.translatesAutoresizingMaskIntoConstraints = false
        addSubview(box)
        NSLayoutConstraint.activate([
            box.centerXAnchor.constraint(equalTo: centerXAnchor),
            box.centerYAnchor.constraint(equalTo: centerYAnchor),
            box.widthAnchor.constraint(equalToConstant: 540),
            stack.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: body.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -12),
            context.widthAnchor.constraint(equalTo: stack.widthAnchor),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor),
            actions.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func display(_ update: ImportProgressUpdate, estimate: String? = nil) {
        bar.isHidden = false
        bar.isIndeterminate = update.total <= 0
        if bar.isIndeterminate { bar.startAnimation(nil) }
        else { bar.maxValue = Double(update.total); bar.doubleValue = Double(update.count) }
        detail.stringValue = estimate.map { update.detail + "  ·  " + $0 } ?? update.detail
    }

    func action(_ title: String?) {
        primary.title = title ?? ""
        primary.isHidden = title == nil
    }
}

extension Controller {
    func launch(_ args: [String], executable override: URL? = nil, _ completion: @escaping (Bool, String) -> Void) {
        guard !busy, !closing else { return }
        guard let executable = override ?? Bundle.main.url(forResource: "importer", withExtension: nil) else {
            completion(false, fsText("Importprogramm fehlt.", "Importer is missing."))
            return
        }
        let worker = Process()
        worker.executableURL = executable
        worker.arguments = args
        let output = Pipe()
        worker.standardOutput = output
        worker.standardError = output
        let updates = fm.temporaryDirectory.appendingPathComponent("FotoSort-progress-\(UUID().uuidString)")
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "FOTOSORT_TEST_CRASH")
        env["FOTOSORT_UI_LANGUAGE"] = fsEnglish ? "en" : "de"
        env["FOTOSORT_IMPORT_PROGRESS"] = updates.path
        env["FOTOSORT_IMPORT_CACHE"] = fm.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("FotoSort/Import-v1", isDirectory: true).path
        env["FOTOSORT_PROTECTED_SOURCES"] = (try? JSONEncoder().encode(protectedSourcePaths.map(\.path)))
            .map { String(decoding: $0, as: UTF8.self) }
        worker.environment = env
        do { try worker.run() }
        catch { completion(false, error.localizedDescription); return }
        process = worker
        importProgressURL = updates
        importStopRequested = false
        busy = true
        activeOperation = args.first ?? ""
        projectTransferView?.stop.isEnabled = true
        projectTransferView?.action(nil)
        buttons.forEach { $0.isEnabled = false }
        year.isEnabled = false
        refreshDesign()
        let initial = ImportProgressUpdate(stage: activeOperation == "execute" ? "destination" : "listing",
                                           count: 0, total: 0)
        showImportProgress(initial)
        var lastUpdate = Date()
        var lastFileDate: Date?
        var estimate = ImportEstimate()
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self, self.process === worker, !self.importStopRequested else { return }
            if let date = (try? self.fm.attributesOfItem(atPath: updates.path)[.modificationDate]) as? Date,
               date != lastFileDate,
               let data = try? Data(contentsOf: updates),
               let update = try? JSONDecoder().decode(ImportProgressUpdate.self, from: data) {
                lastUpdate = Date()
                lastFileDate = date
                self.dismissStalledImport()
                self.showImportProgress(update, estimate: estimate.timeRemaining(for: update))
            } else if Date().timeIntervalSince(lastUpdate) >= 30, self.stalledImport == nil {
                self.promptStalledImport(worker) {
                    self.launch(args, executable: executable, completion)
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        func finish(status code: Int32?, output message: String) {
            guard self.process === worker else { return }
            timer.invalidate()
            let cancelled = self.importStopRequested
            let retry = self.retryImport
            self.abandonImport = nil
            self.retryImport = nil
            self.process = nil
            self.importProgressURL = nil
            self.busy = false
            self.activeOperation = ""
            self.dismissStalledImport()
            try? self.fm.removeItem(at: updates)
            try? self.fm.removeItem(at: updates.appendingPathExtension("cancel"))
            self.buttons.forEach { $0.isEnabled = true }
            self.year.isEnabled = true
            self.progress.stopAnimation(nil)
            self.progress.isIndeterminate = true
            self.projectStartView?.setImportActive(false)
            self.refreshDesign()
            let cancellation = fsText("Abgebrochen.", "Cancelled.")
            if self.quitAfterImport {
                self.quitAfterImport = false
                completion(false, cancellation)
                self.finishQuitAfterImport()
            } else if let retry {
                retry()
            } else {
                if let code { diagnostic("Import \(args.first ?? "?") rc=\(code)", file: "FotoSort.log") }
                completion(!cancelled && code == 0, cancelled ? cancellation : message)
            }
        }
        abandonImport = { finish(status: nil, output: "") }
        DispatchQueue.global(qos: .userInitiated).async {
            let data = output.fileHandleForReading.readDataToEndOfFile()
            worker.waitUntilExit()
            let code = worker.terminationStatus
            let message = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { finish(status: code, output: message) }
        }
    }

    private func showImportProgress(_ update: ImportProgressUpdate, estimate: String? = nil) {
        projectStartView?.setImportActive(window.contentView === projectStartView, message: update.detail)
        projectTransferView?.display(update, estimate: estimate)
        if activeOperation == "execute" { importStatus.stringValue = update.detail }
        else if activeOperation == "survey" { status.stringValue = update.detail }
        else { analysisStatus.stringValue = update.detail }
        progress.isIndeterminate = update.total <= 0
        if progress.isIndeterminate { progress.startAnimation(nil) }
        else { progress.maxValue = Double(update.total); progress.doubleValue = Double(update.count) }
    }

    private func promptStalledImport(_ worker: Process, retry: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = fsText("Seit 30 Sekunden kein Fortschritt", "No progress for 30 seconds")
        alert.informativeText = fsText("Prüfe die Verbindung zur Quelle und zum Ziel. Du kannst abbrechen oder erneut versuchen.",
                                       "Check your connection to the source and destination. You can cancel or retry.")
        alert.addButton(withTitle: fsText("Erneut versuchen", "Retry"))
        let stop = alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        stop.keyEquivalent = "\u{1b}"
        stalledImport = alert
        alert.beginSheetModal(for: window) { response in
            guard self.stalledImport === alert, self.process === worker else { return }
            self.stalledImport = nil
            if response == .alertFirstButtonReturn { self.retryImport = retry }
            self.cancel()
        }
    }

    private func dismissStalledImport() {
        guard let alert = stalledImport else { return }
        stalledImport = nil
        window.endSheet(alert.window, returnCode: .abort)
    }

    @objc func cancel() {
        if let exportCancellation {
            exportCancellation.cancel()
            cancelButton.isEnabled = false
            return
        }
        guard let worker = process, !importStopRequested else { return }
        importStopRequested = true
        cancelButton.isEnabled = false
        projectTransferView?.stop.isEnabled = false
        projectStartView?.setImportActive(true, message: fsText("Wird abgebrochen …", "Cancelling …"))
        if let importProgressURL { try? Data().write(to: importProgressURL.appendingPathExtension("cancel")) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            guard self.process === worker, worker.isRunning else { return }
            guard kill(worker.processIdentifier, SIGKILL) == 0 else { return }
            // A disconnected volume can delay the exit notification. The killed worker
            // cannot deliver a usable result and its journal still protects the target.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard self.process === worker else { return }
                self.abandonImport?()
            }
        }
    }

    @objc func cancelProjectTransfer() {
        if busy { cancel(); return }
        endProjectTransfer()
    }

    @objc func continueProjectTransfer() { projectTransferAction?() }

    private func endProjectTransfer() {
        if let url = projectTransferPlan { try? fm.removeItem(at: url) }
        projectTransferPlan = nil
        projectTransferAction = nil
        projectTransferView = nil
        showProjectStart()
    }

    func startProjectTransfer(source: URL, destination: URL, root: URL, year: Int?, period: CapturePeriod?) {
        let url = fm.temporaryDirectory.appendingPathComponent("FotoSort-plan-\(UUID().uuidString).json")
        let operation: [String]
        if let period, let encoded = try? JSONEncoder().encode(period) {
            operation = ["analyze-period", source.path, destination.path, String(decoding: encoded, as: UTF8.self), url.path]
        } else if let year {
            operation = ["analyze", source.path, destination.path, String(year), url.path]
        } else { return }
        let view = ImportOperationView(controller: self)
        projectTransferView = view
        view.heading.stringValue = fsText("Neue Fotos für \(selectionTitle) suchen", "Find new photos for \(selectionTitle)")
        view.context.stringValue = fsText("Quelle  \(source.lastPathComponent)", "Source  \(source.lastPathComponent)")
        window.contentView = view
        window.title = fsText("FotoSort – Neue Fotos holen", "FotoSort – Get new photos")
        func failure(_ text: String) {
            try? self.fm.removeItem(at: url)
            view.bar.isHidden = true
            view.heading.stringValue = fsText("Importprüfung beendet", "Import check ended")
            view.detail.stringValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
            view.stop.isHidden = true
            view.action(fsText("Fertig", "Done"))
            self.projectTransferAction = self.endProjectTransfer
        }
        launch(operation) { ok, output in
            guard ok else { failure(output); return }
            self.launch(["additions", url.path, url.path]) { ok, output in
                guard ok, let numbers = try? JSONDecoder().decode([String: Int].self, from: Data(output.utf8)),
                      let added = numbers["new"], let known = numbers["known"] else { failure(output); return }
                self.saveSettings()
                self.rememberStartProject()
                view.bar.isHidden = true
                view.heading.stringValue = added == 0 ? fsText("Keine neuen Fotos", "No new photos")
                    : fsText("\(added.formatted()) neue Fotos gefunden", "\(added.formatted()) new photos found")
                view.context.stringValue = added == 0 ? "" : root.path
                view.detail.stringValue = added == 0 ? "" : fsText(
                    "\(known.formatted()) bekannte Medien werden übersprungen. Die Originale bleiben unverändert.",
                    "\(known.formatted()) known media will be skipped. Originals stay unchanged.")
                view.stop.isHidden = added == 0
                view.action(added == 0 ? fsText("Fertig", "Done")
                    : fsText("\(added.formatted()) Fotos importieren", "Import \(added.formatted()) photos"))
                if added == 0 {
                    try? self.fm.removeItem(at: url)
                    self.projectTransferAction = self.endProjectTransfer
                    return
                }
                self.projectTransferAction = {
                    self.projectTransferAction = nil
                    view.heading.stringValue = fsText("Fotos werden kopiert", "Copying photos")
                    self.launch(["execute", url.path]) { ok, message in
                        try? self.fm.removeItem(at: url)
                        self.projectStartView?.invalidateSummary(for: root)
                        view.heading.stringValue = ok ? fsText("Import abgeschlossen", "Import complete")
                            : fsText("Import beendet", "Import ended")
                        view.detail.stringValue = message.trimmingCharacters(in: .whitespacesAndNewlines)
                        view.bar.isHidden = true
                        view.stop.isHidden = true
                        view.action(fsText("Fertig", "Done"))
                        self.projectTransferAction = self.endProjectTransfer
                    }
                }
            }
        }
        projectTransferPlan = url
    }
}
