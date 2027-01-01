import AppKit

struct StartProject: Codable {
    let root: URL
    let range: Bool
    var year: Int
    var sources: [URL]

    var title: String {
        if range { return root.lastPathComponent }
        return fsText("Fotojahr \(year)", "Photo year \(year)")
    }
}

final class ProjectStartView: NSView {
    let list = NSStackView()
    let message = NSTextField(wrappingLabelWithString: "")
    private let scroll = NSScrollView()

    init(controller: Controller) {
        super.init(frame: .zero)
        let title = NSTextField(labelWithString: fsText("Deine Fotojahre", "Your photo years"))
        title.font = .systemFont(ofSize: 32, weight: .semibold)
        let add = NSButton(title: fsText("Neues Fotojahr …", "New photo year …"),
                           target: controller, action: #selector(Controller.newPhotoYear))
        add.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        add.bezelColor = .controlAccentColor
        let open = NSButton(title: fsText("Vorhandenes Projekt öffnen …", "Open existing project …"),
                            target: controller, action: #selector(Controller.addExistingPhotoProject))
        let range = NSButton(title: fsText("Neuer Zeitraum …", "New date range …"),
                             target: controller, action: #selector(Controller.newPhotoRange))
        let heading = NSStackView(views: [title, NSView(), add])
        heading.spacing = 12
        heading.alignment = .centerY
        title.setContentHuggingPriority(.required, for: .horizontal)
        let actions = NSStackView(views: [open, range])
        actions.spacing = 12
        message.textColor = .secondaryLabelColor
        message.maximumNumberOfLines = 0

        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 10
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let document = FotoSortFlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        scroll.documentView = document
        NSLayoutConstraint.activate([
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -8),
            list.topAnchor.constraint(equalTo: document.topAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor)
        ])

        let column = NSStackView(views: [heading, actions, message, scroll])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 15
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            column.topAnchor.constraint(equalTo: topAnchor, constant: 30),
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -26),
            heading.widthAnchor.constraint(equalTo: column.widthAnchor),
            message.widthAnchor.constraint(equalTo: column.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: column.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func display(_ projects: [StartProject], controller: Controller) {
        for view in list.arrangedSubviews {
            list.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        if projects.isEmpty {
            let text = NSTextField(wrappingLabelWithString: fsText(
                "Wähle „Neues Fotojahr“, um deine ersten Fotos zu importieren.",
                "Choose “New photo year” to import your first photos."))
            text.textColor = .secondaryLabelColor
            list.addArrangedSubview(text)
            return
        }
        for (index, project) in projects.enumerated() {
            let box = NSBox()
            box.boxType = .custom
            box.titlePosition = .noTitle
            box.heightAnchor.constraint(greaterThanOrEqualToConstant: 68).isActive = true
            box.cornerRadius = 11
            box.borderColor = .separatorColor
            box.fillColor = .controlBackgroundColor
            box.contentViewMargins = NSSize(width: 14, height: 11)
            let title = NSTextField(labelWithString: project.title)
            title.font = .systemFont(ofSize: 16, weight: .semibold)
            let path = NSTextField(labelWithString: project.root.path)
            path.font = .systemFont(ofSize: 12)
            path.textColor = .secondaryLabelColor
            path.lineBreakMode = .byTruncatingMiddle
            path.toolTip = project.root.path
            path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let labels = NSStackView(views: [title, path])
            labels.orientation = .vertical
            labels.alignment = .leading
            labels.spacing = 5
            let review = action(project.sources.isEmpty ? fsText("Ansehen", "View") : fsText("Sichten", "Review"),
                                #selector(Controller.reviewStartProject(_:)), index, controller)
            let more = action(fsText("Neue Fotos holen …", "Get new photos …"),
                              #selector(Controller.importStartProject(_:)), index, controller)
            let export = action(fsText("Exportieren …", "Export …"),
                                #selector(Controller.exportStartProject(_:)), index, controller)
            export.isEnabled = !project.sources.isEmpty
            export.toolTip = export.isEnabled ? nil : fsText("Wähle zuerst eine Quelle über „Neue Fotos holen“.",
                                                            "Choose a source first under “Get new photos”.")
            let row = NSStackView(views: [labels, NSView(), review, more, export])
            row.alignment = .centerY
            row.spacing = 10
            box.contentView = row
            list.addArrangedSubview(box)
            box.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
        }
    }

    private func action(_ title: String, _ selector: Selector, _ index: Int, _ target: Controller) -> NSButton {
        let button = NSButton(title: title, target: target, action: selector)
        button.tag = index
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }
}

extension Controller {
    func loadStartProjects() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "startProjects"),
           let known = try? JSONDecoder().decode([StartProject].self, from: data) {
            startProjects = known
        }
        rememberStartProject()
    }

    func rememberStartProject() {
        guard let destination = dst, let selected = period == nil ? photoYear : projectYear else { return }
        let root = period == nil ? destination.appendingPathComponent(String(selected), isDirectory: true) : destination
        var sources = startProjects.first(where: { $0.root.path == root.path })?.sources ?? []
        if let src {
            sources.removeAll { $0.path == src.path }
            sources.insert(src, at: 0)
        }
        let entry = StartProject(root: root, range: period != nil, year: selected, sources: sources)
        startProjects.removeAll { $0.root.path == root.path }
        startProjects.insert(entry, at: 0)
        if let data = try? JSONEncoder().encode(startProjects) {
            UserDefaults.standard.set(data, forKey: "startProjects")
        }
    }

    var protectedSourcePaths: [URL] {
        Array(Set(startProjects.flatMap(\.sources) + (src.map { [$0] } ?? [])))
    }

    func approveImportRoot(_ root: URL) -> Bool {
        guard let target = workingArchiveLocation(root),
              protectedSourcePaths.allSatisfy({ source in
                  workingArchiveLocation(source).map { !workingRootsOverlap($0.url, target.url) } ?? false
              }) else {
            projectMessage(fsText("Das Ziel überschneidet sich mit einer bekannten Quelle oder ist nicht erreichbar.",
                                  "The destination overlaps a known source or is unavailable."))
            return false
        }
        guard target.available else { return true }
        guard let contents = try? fm.contentsOfDirectory(atPath: root.path) else {
            projectMessage(fsText("Der Zielordner kann nicht gelesen werden.", "The destination folder cannot be read."))
            return false
        }
        if contents.isEmpty || CapturePeriod.hasMarker(in: root)
            || (try? PhotoYearProject.read(in: root)) != nil || contents.contains(".fotosort-journal") { return true }
        let alert = NSAlert()
        alert.messageText = fsText("Vorhandenen Ordner verwenden?", "Use the existing folder?")
        alert.informativeText = fsText("Der Ordner enthält bereits Dateien und ist kein erkennbares FotoSort-Projekt. Wähle einen anderen Ablageort, wenn du diese Inhalte getrennt halten willst.\n\n", "This folder already contains files and is not a recognized FotoSort project. Choose another storage location to keep those contents separate.\n\n") + root.path
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        alert.addButton(withTitle: fsText("Ordner verwenden", "Use folder"))
        return fsReadableAlert(alert) == .alertSecondButtonReturn
    }

    @objc func showProjectStart() {
        guard !busy, !closing, let start = projectStartView else { return }
        start.display(startProjects, controller: self)
        start.message.stringValue = ""
        window.contentView = start
        window.title = fsText("FotoSort – Fotojahre", "FotoSort – Photo years")
    }

    func showImportWorkspace() {
        guard let importWorkspace else { return }
        window.contentView = importWorkspace
        window.title = fsText("FotoSort – Import", "FotoSort – Import")
        refreshDesign()
    }

    private func projectMessage(_ message: String) {
        status.stringValue = message
        projectStartView?.message.stringValue = message
    }

    private func activateStartProject(_ index: Int) -> Bool {
        guard !busy, !closing, startProjects.indices.contains(index) else { return false }
        let project = startProjects[index]
        guard let root = canonicalExisting(project.root) else {
            projectMessage(fsText("Der Projektordner ist nicht erreichbar.", "The project folder is unavailable."))
            return false
        }
        if project.range {
            guard let saved = try? CapturePeriod.read(in: root) else {
                projectMessage(fsText("Der gespeicherte Zeitraum fehlt im Projektordner.", "The saved date range is missing."))
                return false
            }
            period = saved
            projectYear = saved.years.contains(project.year) ? project.year : saved.years.lowerBound
            dst = root
        } else {
            period = nil
            projectYear = nil
            dst = root.deletingLastPathComponent()
            calendarDestination = dst
            year.stringValue = String(project.year)
        }
        src = project.sources.first
        source.stringValue = src?.path ?? fsText("Keine Quelle", "No source")
        surveyCounts = [:]
        surveyUnknown = 0
        surveyTotal = 0
        invalidate()
        saveSettings()
        return true
    }

    @objc func reviewStartProject(_ sender: NSButton) {
        guard activateStartProject(sender.tag) else { return }
        if let scope = period, scope.years.count > 1 {
            let alert = NSAlert()
            alert.messageText = fsText("Welches Jahr möchtest du sichten?", "Which year would you like to review?")
            let years = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 140, height: 26), pullsDown: false)
            years.addItems(withTitles: scope.years.map(String.init))
            if let projectYear { years.selectItem(withTitle: String(projectYear)) }
            alert.accessoryView = years
            alert.addButton(withTitle: fsText("Öffnen", "Open"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            guard fsReadableAlert(alert) == .alertFirstButtonReturn,
                  let choice = years.titleOfSelectedItem.flatMap(Int.init) else { return }
            projectYear = choice
            saveSettings()
        }
        openDay()
        projectStartView?.message.stringValue = status.stringValue
    }

    @objc func importStartProject(_ sender: NSButton) {
        guard activateStartProject(sender.tag) else { return }
        if let src, workingArchiveLocation(src)?.available == true {
            let alert = NSAlert()
            alert.messageText = fsText("Neue Fotos holen", "Get new photos")
            alert.informativeText = fsText("Letzte Quelle: \(src.path)", "Last source: \(src.path)")
            alert.addButton(withTitle: fsText("Diese Quelle prüfen", "Review this source"))
            alert.addButton(withTitle: fsText("Andere Quelle …", "Other source …"))
            let cancel = alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            cancel.keyEquivalent = "\u{1b}"
            let response = fsReadableAlert(alert)
            if response == .alertFirstButtonReturn { showImportWorkspace(); execute(); return }
            if response != .alertSecondButtonReturn { return }
        }
        guard let sourceFolder = choose(false) else { return }
        src = sourceFolder
        source.stringValue = sourceFolder.path
        showImportWorkspace()
        execute()
    }

    @objc func exportStartProject(_ sender: NSButton) {
        guard activateStartProject(sender.tag) else { return }
        showImportWorkspace()
        exportYear()
    }

    @objc func newPhotoYear() {
        guard !busy, !closing, let folder = choose(false) else { return }
        launch(["survey", folder.path]) { ok, output in
            guard ok, let data = output.data(using: .utf8),
                  let result = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let counts = result["years"] as? [String: Int] else {
                self.projectMessage(output)
                return
            }
            let candidates = counts.compactMap { key, count -> (Int, Int)? in
                guard let year = Int(key), (1900...2100).contains(year) else { return nil }
                return (year, count)
            }.sorted { $0.1 == $1.1 ? $0.0 > $1.0 : $0.1 > $1.1 }
            let guess = candidates.first?.0 ?? Calendar.current.component(.year, from: Date())
            let clear = candidates.first.map { first in candidates.dropFirst().first.map { $0.1 < first.1 } ?? true } ?? false
            guard let chosen = clear ? guess : self.askPhotoYear(suggesting: guess) else { return }
            let pictures = self.fm.urls(for: .picturesDirectory, in: .userDomainMask).first
            guard let parent = self.calendarDestination.flatMap(canonicalExisting)
                ?? pictures.flatMap(canonicalExisting) ?? self.chooseYearDestination(chosen) else { return }
            self.period = nil
            self.projectYear = nil
            self.src = folder
            self.dst = parent
            self.calendarDestination = parent
            self.year.stringValue = String(chosen)
            self.source.stringValue = folder.path
            self.surveyCounts = counts
            self.surveyUnknown = result["unknown"] as? Int ?? 0
            self.surveyTotal = counts.values.reduce(0, +) + self.surveyUnknown
            self.invalidate()
            self.showImportWorkspace()
        }
    }

    private func askPhotoYear(suggesting year: Int) -> Int? {
        let alert = NSAlert()
        alert.messageText = fsText("Welches Fotojahr möchtest du anlegen?", "Which photo year would you like to create?")
        let field = NSTextField(string: String(year))
        field.frame.size = NSSize(width: 130, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: fsText("Weiter", "Continue"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(alert) == .alertFirstButtonReturn,
              let selected = Int(field.stringValue), (1900...2100).contains(selected) else { return nil }
        return selected
    }

    func chooseYearDestination(_ year: Int) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = calendarDestination
        panel.message = fsText("Wähle den Ablageordner oder direkt den Ordner \(year).",
                              "Choose the parent folder or the \(year) folder itself.")
        guard panel.runModal() == .OK, let chosen = panel.url?.resolvingSymlinksInPath() else { return nil }
        if chosen.lastPathComponent == String(year) { return chosen.deletingLastPathComponent() }
        if isAnnualDestination(chosen) {
            projectMessage(fsText("Wähle den übergeordneten Ordner oder genau den Ordner \(year).",
                                  "Choose the parent folder or the \(year) folder itself."))
            return nil
        }
        return chosen
    }

    @objc func addExistingPhotoProject() {
        guard !busy, !closing else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = fsText("Wähle direkt den Jahres- oder Zeitraumordner.", "Choose the year or date-range folder itself.")
        guard panel.runModal() == .OK, let folder = panel.url?.resolvingSymlinksInPath() else { return }
        if startProjects.contains(where: { $0.root.path == folder.path }) { showProjectStart(); return }
        if let saved = try? CapturePeriod.read(in: folder) {
            startProjects.insert(StartProject(root: folder, range: true, year: saved.years.lowerBound, sources: []), at: 0)
        } else if let value = Int(folder.lastPathComponent), (1900...2100).contains(value),
                  (try? PhotoYearProject.read(in: folder)) != nil || FileManager.default.fileExists(
                    atPath: folder.appendingPathComponent(".fotosort-journal", isDirectory: true).path) {
            startProjects.insert(StartProject(root: folder, range: false, year: value, sources: []), at: 0)
        } else {
            projectMessage(fsText("Dieser Ordner ist kein erkennbares FotoSort-Projekt.",
                                  "This folder is not a recognized FotoSort project."))
            return
        }
        if let data = try? JSONEncoder().encode(startProjects) {
            UserDefaults.standard.set(data, forKey: "startProjects")
        }
        showProjectStart()
    }

    @objc func newPhotoRange() {
        guard !busy, !closing else { return }
        showImportWorkspace()
        choosePeriodProject()
    }
}
