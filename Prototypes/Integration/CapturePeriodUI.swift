import AppKit
import Darwin

extension CapturePeriod {
    var descriptionForDisplay: String {
        let dates = "\(Self.display(start)) – \(Self.display(end))"
        return name.isEmpty ? dates : "\(name) · \(dates)"
    }

    private static func display(_ value: String) -> String {
        guard let date = fieldFormatter().date(from: value) else { return value }
        let display = DateFormatter()
        display.timeZone = TimeZone(secondsFromGMT: 0)
        display.dateStyle = .medium
        return display.string(from: date)
    }

    fileprivate static func fieldFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
}

extension Controller {
    var importDeduplicationHint: String {
        fsText("Bereits importierte Inhalte werden übersprungen.", "Already imported content is skipped.")
    }

    var selectionTitle: String {
        period?.descriptionForDisplay ?? fsText("Fotojahr \(photoYear.map(String.init) ?? "–")", "Photo year \(photoYear.map(String.init) ?? "–")")
    }

    func selectedOutputRoot() -> URL? {
        guard let destination = dst else { return nil }
        if period != nil { return projectYear.map { destination.appendingPathComponent(String($0), isDirectory: true) } }
        return selectedYear().map { destination.appendingPathComponent(String($0), isDirectory: true) }
    }

    func syncCaptureScopeControls() {
        captureScope.selectItem(at: period == nil ? 0 : 1)
        captureScope.isEnabled = !busy && !closing
        yearControls.isHidden = period != nil
        periodControls.isHidden = period == nil
        periodSummary.stringValue = period?.descriptionForDisplay ?? ""
        periodSummary.toolTip = period?.descriptionForDisplay
        if let scope = period {
            let years = scope.years.map(String.init)
            if projectYears.itemTitles != years {
                projectYears.removeAllItems()
                projectYears.addItems(withTitles: years)
            }
            if let projectYear, scope.years.contains(projectYear) {
                projectYears.selectItem(withTitle: String(projectYear))
            }
            projectYears.isEnabled = !busy && !closing
        }
    }

    @objc func captureScopeChanged(_ sender: NSPopUpButton) {
        guard !busy, !closing else { syncCaptureScopeControls(); return }
        if sender.indexOfSelectedItem == 0 {
            if period != nil {
                period = nil; projectYear = nil; dst = calendarDestination
                target.stringValue = dst?.path ?? fsText("Kein Ziel", "No destination")
                invalidate(); saveSettings()
            }
        } else if period == nil { choosePeriodProject() }
        refreshDesign()
    }

    @objc func projectYearChanged() {
        guard let raw = projectYears.titleOfSelectedItem, let y = Int(raw), period?.years.contains(y) == true else { return }
        projectYear = y
        viewerOpened = false
        saveSettings(); refreshDesign()
    }

    func setPeriodProject(_ selected: CapturePeriod, at folder: URL) {
        if period == nil { calendarDestination = dst }
        period = selected; dst = folder
        target.stringValue = folder.path
        projectYear = selected.years.first {
            let year = folder.appendingPathComponent(String($0), isDirectory: true)
            return (try? yearMedia(year, period: selected, includeSystem: true).isEmpty) == false
        } ?? selected.years.lowerBound
        invalidate(); saveSettings(); refreshDesign()
    }

    func choosePeriodProject() {
        let prompt = NSAlert()
        prompt.messageText = fsText("Projektordner wählen", "Choose a project folder")
        prompt.informativeText = fsText("Lege ein Projekt mit Namen an oder wähle einen bestehenden Projektordner.", "Create a named project or select an existing project folder.")
        prompt.addButton(withTitle: fsText("Neuen Ordner anlegen …", "Create a folder …"))
        let cancel = prompt.addButton(withTitle: fsText("Abbrechen", "Cancel")); cancel.keyEquivalent = "\u{1b}"
        prompt.addButton(withTitle: fsText("Bestehenden Ordner wählen …", "Select an existing folder …"))
        let response = fsReadableAlert(prompt)
        guard response == .alertFirstButtonReturn || response == .alertThirdButtonReturn else { return }
        let create = response == .alertFirstButtonReturn
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = create
        panel.directoryURL = period == nil ? dst : dst?.deletingLastPathComponent()
        panel.message = create ? fsText("Wähle den übergeordneten Ordner für das neue Projekt.", "Choose the parent folder for the new project.") : fsText("Wähle direkt den bestehenden Projektordner.", "Select the existing project folder itself.")
        guard panel.runModal() == .OK, let chosen = panel.url?.resolvingSymlinksInPath() else { return }
        guard create || CapturePeriod.hasMarker(in: chosen) || confirmTargetFolder(chosen) else { return }
        openPeriodProject(chosen, create: create)
    }

    func openPeriodProject(_ chosen: URL, create: Bool = false) {
        do {
            if !create, CapturePeriod.hasMarker(in: chosen) {
                try validateProjectTarget(chosen)
                setPeriodProject(try CapturePeriod.read(in: chosen), at: chosen)
                return
            }
            guard let selection = configurePeriod(existingName: create ? nil : chosen.lastPathComponent) else { return }
            let folder = create ? chosen.appendingPathComponent(selection.name, isDirectory: true) : chosen
            try validateProjectTarget(folder)
            if create {
                guard !fm.fileExists(atPath: folder.path) else {
                    status.stringValue = fsText("Der Ordner existiert bereits. Wähle ihn als bestehenden Projektordner.", "The folder already exists. Select it as an existing project folder.")
                    return
                }
                try fm.createDirectory(at: folder, withIntermediateDirectories: false)
            }
            do { try selection.attach(to: folder) }
            catch {
                if create { _ = rmdir(folder.path) }
                throw error
            }
            setPeriodProject(selection, at: folder)
        } catch { status.stringValue = fsText("Projektordner nicht verfügbar: ", "Project folder unavailable: ") + error.localizedDescription }
    }

    private func validateProjectTarget(_ folder: URL) throws {
        if let source = src, PhotoExport.overlaps(source.resolvingSymlinksInPath(), folder.resolvingSymlinksInPath()) {
            throw PhotoExport.problem("Quelle und Projektordner überschneiden sich.", "The source and project folder overlap.")
        }
    }

    private func configurePeriod(existingName: String?) -> CapturePeriod? {
        let formatter = CapturePeriod.fieldFormatter()
        let defaultYear = photoYear.map(String.init) ?? String(Calendar.current.component(.year, from: Date()))
        let name = NSTextField(string: existingName ?? "")
        name.isEditable = existingName == nil
        name.placeholderString = fsText("z. B. Sommerreise oder Studium", "e.g. Summer trip or university")
        name.setAccessibilityLabel(fsText("Projektname", "Project name"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func picker(_ initial: String, _ accessibilityName: String) -> NSDatePicker {
            let value = NSDatePicker()
            value.datePickerStyle = .textFieldAndStepper
            value.datePickerElements = [.yearMonthDay]
            value.calendar = calendar
            value.timeZone = calendar.timeZone
            value.minDate = formatter.date(from: "1900-01-01")
            value.maxDate = formatter.date(from: "2200-12-31")
            value.dateValue = formatter.date(from: initial) ?? Date()
            value.setAccessibilityLabel(accessibilityName)
            return value
        }
        let start = picker(period?.start ?? defaultYear + "-01-01", fsText("Erster Aufnahmetag", "First capture day"))
        let end = picker(period?.end ?? defaultYear + "-12-31", fsText("Letzter Aufnahmetag", "Last capture day"))
        let form = NSGridView(views: [[NSTextField(labelWithString: fsText("Projektname", "Project name")), name],
                                     [NSTextField(labelWithString: fsText("Von", "From")), start],
                                     [NSTextField(labelWithString: fsText("Bis einschließlich", "Through")), end]])
        form.columnSpacing = 12
        form.rowSpacing = 9
        name.widthAnchor.constraint(greaterThanOrEqualToConstant: 235).isActive = true
        form.frame.size = form.fittingSize
        let alert = NSAlert()
        alert.messageText = fsText("Zeitraum für den Import", "Import date range")
        alert.informativeText = fsText("Wähle die beiden Aufnahmetage. FotoSort legt für die Aufnahmen Jahres- und Tagesordner an.", "Choose the first and last capture days. FotoSort organizes the photos in year and day folders.")
        alert.addButton(withTitle: fsText("Zeitraum übernehmen", "Use date range"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        alert.accessoryView = form
        alert.window.initialFirstResponder = existingName == nil ? name : start
        while runDecisionAlert(alert) == .alertFirstButtonReturn {
            alert.window.endEditing(for: nil)
            if let result = CapturePeriod(name: name.stringValue, start: formatter.string(from: start.dateValue), end: formatter.string(from: end.dateValue)) {
                return result
            }
            alert.informativeText = fsText("Gib einen Projektnamen ohne Schrägstriche oder Doppelpunkte ein. Der erste Tag muss vor oder auf dem letzten liegen.", "Enter a project name without slashes or colons. The first day must be on or before the last.")
        }
        return nil
    }

    func runPeriodImport(_ selection: CapturePeriod, source: URL, destination: URL) {
        guard let data = try? JSONEncoder().encode(selection), let argument = String(data: data, encoding: .utf8) else { return }
        let url = fm.temporaryDirectory.appendingPathComponent("FotoSort-plan-\(UUID().uuidString).json")
        analysisStatus.stringValue = fsText("Zeitraumanalyse läuft …", "Analyzing date range …")
        resetImportProgress()
        launch(["analyze-period", source.path, destination.path, argument, url.path]) { ok, output in
            let clean = { try? self.fm.removeItem(at: url) }
            guard ok, let data = try? Data(contentsOf: url),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let encoded = obj["period"], let periodData = try? JSONSerialization.data(withJSONObject: encoded),
                  (try? JSONDecoder().decode(CapturePeriod.self, from: periodData)) == selection,
                  self.period == selection, self.src == source, self.dst == destination,
                  let entries = obj["entries"] as? [[String: Any]] else {
                self.analysisStatus.stringValue = ok ? fsText("Die Projektanalyse konnte nicht bestätigt werden.", "The project analysis could not be verified.") : output
                clean(); return
            }
            let bytes = entries.reduce(Int64(0)) { $0 + (($1["bytes"] as? NSNumber)?.int64Value ?? 0) }
            let uncertain = entries.filter { ($0["provenance"] as? String)?.hasPrefix("Ersatzdatum") == true }.count
            let summary = """
                \(fsText("Im Zeitraum", "In range")): \(entries.count) · \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                \(fsText("Darunter Ersatzdatum", "With fallback dates")): \(uncertain)
                \(fsText("Außerhalb des Zeitraums", "Outside the range")): \(obj["outside"] ?? 0)
                \(fsText("Ohne verwertbares Datum", "Without a usable date")): \(obj["undated"] ?? 0)
                \(fsText("Nicht unterstütztes Format", "Unsupported format")): \(obj["ignored"] ?? 0)
                """
            self.analysisStatus.stringValue = selection.descriptionForDisplay + "\n" + summary
            self.analysisDone = true
            guard !entries.isEmpty else {
                self.importStatus.stringValue = fsText("Keine passenden Medien gefunden.", "No matching media found.")
                clean(); return
            }
            let alert = NSAlert()
            alert.messageText = fsText("Zeitraumprojekt importieren?", "Import date-range project?")
            alert.informativeText = selection.descriptionForDisplay + "\n\n" + summary + "\n\n" +
                fsText("Projektordner", "Project folder") + "\n" + destination.path + "\n\n" + self.importDeduplicationHint
            alert.addButton(withTitle: fsText("Importieren", "Import"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            guard fsReadableAlert(alert) == .alertFirstButtonReturn else { clean(); return }
            self.importStatus.stringValue = fsText("Import läuft …", "Importing …")
            self.launch(["execute", url.path]) { success, message in
                self.importDone = success
                if success { self.rememberStartProject() }
                self.importStatus.textColor = success ? .systemGreen : .systemOrange
                self.importStatus.stringValue = message
                clean()
            }
        }
    }
}
