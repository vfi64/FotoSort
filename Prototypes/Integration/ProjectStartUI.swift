import AppKit
import ImageIO

struct StartProject: Codable {
    let root: URL
    let range: Bool
    var year: Int
    var sources: [URL]

    var title: String { range ? root.lastPathComponent : String(year) }
}

enum FotoSortWindowStyle {
    static func card() -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.borderType = .lineBorder
        box.borderColor = .separatorColor
        box.fillColor = NSColor(name: nil, dynamicProvider: { appearance in
            NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.16 : 0.96, alpha: 1)
        })
        box.cornerRadius = 12
        box.contentViewMargins = NSSize(width: 16, height: 14)
        return box
    }

    static func brand() -> NSStackView {
        let image = NSImageView()
        if let url = Bundle.main.url(forResource: "Logo", withExtension: "png"),
           let logo = NSImage(contentsOf: url) {
            image.image = logo
            NSApp.applicationIconImage = logo
        }
        image.imageScaling = .scaleProportionallyUpOrDown
        image.widthAnchor.constraint(equalToConstant: 40).isActive = true
        image.heightAnchor.constraint(equalToConstant: 40).isActive = true
        let name = NSTextField(labelWithString: "FotoSort")
        let title = NSMutableAttributedString(string: "FotoSort", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 19), .foregroundColor: NSColor.labelColor
        ])
        title.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: NSRange(location: 4, length: 4))
        name.attributedStringValue = title
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let subtitle = NSTextField(labelWithString: "Version " + version)
        subtitle.textColor = .secondaryLabelColor
        let labels = NSStackView(views: [name, subtitle])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 3
        let row = NSStackView(views: [image, labels])
        row.spacing = 10
        row.alignment = .centerY
        return row
    }
}

final class ProjectStartView: NSView {
    let list = NSStackView()
    let message = NSTextField(wrappingLabelWithString: "")
    private let scroll = NSScrollView()
    private let cancel: NSButton
    private var actionButtons = [NSButton]()
    private var summaries = [URL: ProjectSummary]()
    private var loading = Set<URL>()
    private var visible = [URL: ProjectCard]()
    private weak var controller: Controller?

    init(controller: Controller) {
        self.controller = controller
        cancel = NSButton(title: fsText("Abbrechen", "Cancel"), target: controller, action: #selector(Controller.cancel))
        super.init(frame: .zero)

        let section = NSTextField(labelWithString: fsText("Fotojahre", "Photo years"))
        section.font = .systemFont(ofSize: 15, weight: .semibold)
        section.textColor = .controlAccentColor
        let add = sidebarAction(fsText("Neues Fotojahr …", "New photo year …"), "plus",
                               #selector(Controller.newPhotoYear), controller)
        let range = sidebarAction(fsText("Neuer Zeitraum …", "New date range …"), "calendar",
                                 #selector(Controller.newPhotoRange), controller)
        let open = sidebarAction(fsText("Vorhandenes öffnen …", "Open existing …"), "folder",
                                #selector(Controller.addExistingPhotoProject), controller)
        let sidebar = column([FotoSortWindowStyle.brand(), section, add, range, open], spacing: 9)
        sidebar.setCustomSpacing(24, after: sidebar.arrangedSubviews[0])
        sidebar.setCustomSpacing(15, after: section)
        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(sidebar)
        addSubview(divider)

        let title = NSTextField(labelWithString: fsText("Deine Fotojahre", "Your photo years"))
        title.font = .systemFont(ofSize: 26, weight: .bold)
        let instructions = NSTextField(labelWithString: fsText(
            "Wähle ein Fotojahr zum Sichten oder hole neue Fotos dazu.",
            "Choose a photo year to review or add new photos."))
        instructions.textColor = .secondaryLabelColor
        let heading = column([title, instructions], spacing: 6)

        message.textColor = .secondaryLabelColor
        cancel.isHidden = true
        let footer = NSStackView(views: [message, NSView(), cancel])
        footer.alignment = .centerY
        footer.spacing = 10

        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 12
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        let document = FotoSortFlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        scroll.documentView = document
        NSLayoutConstraint.activate([
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -5),
            list.topAnchor.constraint(equalTo: document.topAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor)
        ])

        let content = column([heading, scroll, footer], spacing: 18)
        addSubview(content)
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            sidebar.topAnchor.constraint(equalTo: topAnchor, constant: 25),
            sidebar.trailingAnchor.constraint(equalTo: divider.leadingAnchor, constant: -12),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 212),
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.topAnchor.constraint(equalTo: topAnchor),
            divider.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: divider.trailingAnchor, constant: 25),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 25),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            scroll.widthAnchor.constraint(equalTo: content.widthAnchor),
            footer.widthAnchor.constraint(equalTo: content.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    private func column(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func sidebarAction(_ title: String, _ symbol: String, _ selector: Selector, _ target: Controller) -> NSButton {
        let button = NSButton(title: title, target: target, action: selector)
        button.bezelStyle = .accessoryBarAction
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.alignment = .left
        actionButtons.append(button)
        return button
    }

    func setImportActive(_ active: Bool, message text: String? = nil) {
        if let text { message.stringValue = text }
        cancel.isHidden = !active
        cancel.isEnabled = active && controller?.importStopRequested == false
        actionButtons.forEach { $0.isEnabled = !active }
        visible.values.forEach { $0.setEnabled(!active) }
    }

    func invalidateSummary(for root: URL) { summaries.removeValue(forKey: root) }

    func display(_ projects: [StartProject], controller: Controller) {
        for view in list.arrangedSubviews { list.removeArrangedSubview(view); view.removeFromSuperview() }
        visible.removeAll()
        if projects.isEmpty {
            let text = NSTextField(wrappingLabelWithString: fsText(
                "Hier erscheinen deine Fotojahre, sobald du eines angelegt oder geöffnet hast.",
                "Your photo years appear here after you create or open one."))
            text.textColor = .secondaryLabelColor
            let add = NSButton(title: fsText("Neues Fotojahr …", "New photo year …"),
                               target: controller, action: #selector(Controller.newPhotoYear))
            add.controlSize = .large
            add.bezelColor = .controlAccentColor
            let empty = column([text, add], spacing: 14)
            list.addArrangedSubview(empty)
            return
        }
        for (index, project) in projects.enumerated() {
            let card = ProjectCard(project, index: index, controller: controller)
            visible[project.root] = card
            list.addArrangedSubview(card.box)
            card.box.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
            if let summary = summaries[project.root], summary.source == project.sources.first { card.display(summary) }
            guard !loading.contains(project.root) else { continue }
            loading.insert(project.root)
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let summary = ProjectSummary.load(project)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.loading.remove(project.root)
                    self.summaries[project.root] = summary
                    guard self.controller?.startProjects.first(where: { $0.root == project.root })?.sources.first
                            == project.sources.first else { return }
                    self.visible[project.root]?.display(summary)
                }
            }
        }
        setImportActive(controller.busy)
    }
}

private struct ProjectSummary {
    let source: URL?
    let sourceOnline: Bool
    let count: Int?
    let unreviewed: Int?
    let thumbnail: CGImage?
    let range: String?

    static func load(_ project: StartProject) -> Self {
        let period = project.range ? try? CapturePeriod.read(in: project.root) : nil
        let folders = period?.years.map { project.root.appendingPathComponent(String($0), isDirectory: true) } ?? [project.root]
        let available = workingArchiveLocation(project.root)?.available == true
        let files = available ? folders.flatMap { (try? yearMedia($0, period: period, includeSystem: true)) ?? [] } : []
        let pending = files.filter { ReviewStatus.forFile($0, flags: MediaReview.read($0)) == .unreviewed }.count
        let thumbnail = files.prefix(24).lazy.compactMap { url -> CGImage? in
            guard let image = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 224]
            return CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary)
        }.first
        let online = project.sources.first.map { workingArchiveLocation($0)?.available == true } ?? false
        return Self(source: project.sources.first, sourceOnline: online, count: available ? files.count : nil,
                    unreviewed: available ? pending : nil, thumbnail: thumbnail, range: period?.descriptionForDisplay)
    }
}

private final class ProjectCard {
    let box = FotoSortWindowStyle.card()
    let cover = NSImageView()
    let counts = NSTextField(labelWithString: "")
    let source = NSTextField(labelWithString: "")
    private let review: NSButton
    private let more: NSButton
    private let export: NSButton
    private let hasSource: Bool

    init(_ project: StartProject, index: Int, controller: Controller) {
        hasSource = !project.sources.isEmpty
        review = NSButton(title: fsText("Sichten", "Review"), target: controller,
                          action: #selector(Controller.reviewStartProject(_:)))
        more = NSButton(title: fsText("Neue Fotos holen …", "Get new photos …"), target: controller,
                        action: #selector(Controller.importStartProject(_:)))
        export = NSButton(title: fsText("Exportieren …", "Export …"), target: controller,
                          action: #selector(Controller.exportStartProject(_:)))
        [review, more, export].forEach { $0.tag = index; $0.setContentHuggingPriority(.required, for: .horizontal) }
        review.bezelColor = .controlAccentColor
        export.toolTip = hasSource ? nil : fsText("Wähle zuerst eine Quelle über „Neue Fotos holen“.",
                                                            "Choose a source first under “Get new photos”.")
        cover.image = NSImage(systemSymbolName: "photo.on.rectangle.angled", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 30, weight: .regular))
        cover.contentTintColor = .secondaryLabelColor
        cover.imageScaling = .scaleProportionallyUpOrDown
        cover.widthAnchor.constraint(equalToConstant: 94).isActive = true
        cover.heightAnchor.constraint(equalToConstant: 68).isActive = true
        let title = NSTextField(labelWithString: project.title)
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        let path = NSTextField(labelWithString: (project.root.path as NSString).abbreviatingWithTildeInPath)
        path.toolTip = project.root.path
        path.lineBreakMode = .byTruncatingMiddle
        source.stringValue = project.sources.first?.lastPathComponent ?? fsText("Keine Quelle", "No source")
        counts.stringValue = fsText("Bestand wird geladen …", "Loading media counts …")
        [source, path, counts, title].forEach {
            $0.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            $0.cell?.truncatesLastVisibleLine = true
        }
        [path, source].forEach { $0.textColor = .secondaryLabelColor; $0.font = .systemFont(ofSize: 11) }
        let labels = NSStackView(views: [title, counts, path, source])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 4
        let identity = NSStackView(views: [cover, labels])
        identity.spacing = 14
        identity.alignment = .centerY
        let actions = NSStackView(views: [review, more, export])
        actions.spacing = 8
        actions.alignment = .centerY
        let body = NSView()
        for stack in [identity, actions] {
            stack.translatesAutoresizingMaskIntoConstraints = false
            body.addSubview(stack)
        }
        NSLayoutConstraint.activate([
            identity.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 4),
            identity.centerYAnchor.constraint(equalTo: body.centerYAnchor),
            identity.trailingAnchor.constraint(lessThanOrEqualTo: actions.leadingAnchor, constant: -16),
            actions.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -4),
            actions.centerYAnchor.constraint(equalTo: body.centerYAnchor)
        ])
        box.contentView = body
        box.heightAnchor.constraint(greaterThanOrEqualToConstant: 104).isActive = true
        setEnabled(true)
    }

    func setEnabled(_ enabled: Bool) {
        review.isEnabled = enabled
        more.isEnabled = enabled
        export.isEnabled = enabled && hasSource
    }

    func display(_ summary: ProjectSummary) {
        if let count = summary.count, let unreviewed = summary.unreviewed {
            counts.stringValue = (count == 1 ? fsText("1 Medium", "1 file") : fsText("\(count.formatted()) Medien", "\(count.formatted()) files")) + " · "
                + fsText("\(unreviewed.formatted()) ungesichtet", "\(unreviewed.formatted()) unreviewed")
        } else { counts.stringValue = fsText("Projektordner nicht erreichbar", "Project folder unavailable") }
        if let range = summary.range { counts.stringValue = range + " · " + counts.stringValue }
        if let archive = summary.source {
            source.stringValue = archive.lastPathComponent + " · " + (summary.sourceOnline
                ? fsText("verbunden", "connected") : fsText("zurzeit getrennt", "currently disconnected"))
        }
        if let image = summary.thumbnail { cover.image = NSImage(cgImage: image, size: .zero) }
    }
}

extension Controller {
    func loadStartProjects(defaults: UserDefaults = .standard) {
        if let data = defaults.data(forKey: "startProjects"),
           let known = try? JSONDecoder().decode([StartProject].self, from: data) {
            startProjects = known
        }
        if !defaults.bool(forKey: "validatedStartProjects") {
            reconcileStartProjects()
            // Upgrade the last real project from releases without a project list.
            rememberStartProject(persist: false)
            persistStartProjects(defaults: defaults)
            defaults.set(true, forKey: "validatedStartProjects")
        }
    }

    private func configuredStartProject() -> StartProject? {
        guard let destination = dst, let selected = period == nil ? photoYear : projectYear else { return nil }
        let root = period == nil ? destination.appendingPathComponent(String(selected), isDirectory: true) : destination
        return StartProject(root: root, range: period != nil, year: selected, sources: [])
    }

    private func isRegisteredProject(_ root: URL) -> Bool {
        CapturePeriod.hasMarker(in: root) || (try? PhotoYearProject.read(in: root)) != nil
            || fm.fileExists(atPath: root.appendingPathComponent(".fotosort-journal", isDirectory: true).path)
    }

    private func sourceIsSeparate(_ source: URL, from root: URL) -> Bool {
        guard let archive = workingArchiveLocation(source), let project = workingArchiveLocation(root) else { return false }
        return !workingRootsOverlap(archive.url, project.url)
    }

    func reconcileStartProjects() {
        startProjects = startProjects.compactMap { project in
            guard let location = workingArchiveLocation(project.root) else { return project }
            if location.available && !isRegisteredProject(project.root) { return nil }
            if !location.available, !project.root.pathComponents.starts(with: ["/", "Volumes"]) { return nil }
            var corrected = project
            // Only remove sources whose overlap with their own destination is known.
            corrected.sources.removeAll { source in
                guard let archive = workingArchiveLocation(source) else { return false }
                return workingRootsOverlap(archive.url, location.url)
            }
            return corrected
        }
    }

    func rememberStartProject(persist: Bool = true, defaults: UserDefaults = .standard) {
        guard !persist || fsSnapshotDirectory() == nil,
              var entry = configuredStartProject(), isRegisteredProject(entry.root) else { return }
        entry.sources = startProjects.first(where: { $0.root.path == entry.root.path })?.sources ?? []
        if let src, sourceIsSeparate(src, from: entry.root) {
            entry.sources.removeAll { $0.path == src.path }
            entry.sources.insert(src, at: 0)
        }
        startProjects.removeAll { $0.root.path == entry.root.path }
        startProjects.insert(entry, at: 0)
        if persist { persistStartProjects(defaults: defaults) }
    }

    func finishNewProjectImport(succeeded: Bool, defaults: UserDefaults = .standard) {
        importDone = succeeded
        // Creating the journal or period marker makes a stopped import resumable.
        rememberStartProject(defaults: defaults)
    }

    private func persistStartProjects(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(startProjects) {
            defaults.set(data, forKey: "startProjects")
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
        guard startProjects.indices.contains(sender.tag) else { return }
        let project = startProjects[sender.tag]
        guard activateStartProject(sender.tag) else { return }
        guard let destination = dst else { return }
        let chosen: URL?
        if let src {
            let alert = NSAlert()
            alert.messageText = fsText("Neue Fotos holen", "Get new photos")
            alert.informativeText = src.path
            alert.addButton(withTitle: fsText("Diese Quelle prüfen", "Check this source"))
            alert.addButton(withTitle: fsText("Andere Quelle …", "Other source …"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel")).keyEquivalent = "\u{1b}"
            switch fsReadableAlert(alert) {
            case .alertFirstButtonReturn: chosen = src
            case .alertSecondButtonReturn: chosen = choose(false)
            default: return
            }
        } else { chosen = choose(false) }
        guard let chosen else { return }
        guard sourceIsSeparate(chosen, from: project.root) else {
            projectMessage(fsText("Wähle einen Quellordner außerhalb des Projekts.", "Choose a source folder outside the project."))
            return
        }
        src = chosen
        source.stringValue = chosen.path
        startProjectTransfer(source: chosen, destination: destination, root: project.root,
                             year: period == nil ? photoYear : nil, period: period)
    }

    @objc func exportStartProject(_ sender: NSButton) {
        guard activateStartProject(sender.tag) else { return }
        guard let src, workingArchiveLocation(src)?.available == true else {
            projectMessage(offlineSourceNotice)
            return
        }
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
