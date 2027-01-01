import AppKit

// Linked into the controller; no yearMedia/canonicalExisting implementation copy.
func navigationSelfTest() throws {
    let fm = FileManager.default
    let raw = fm.temporaryDirectory.appendingPathComponent("FotoSort-controller-navigation-" + UUID().uuidString)
    try fm.createDirectory(at: raw, withIntermediateDirectories: true)
    let base = canonicalExisting(raw)!
    defer { try? fm.removeItem(at: base) }
    var count = 0
    func check(_ condition: Bool, _ id: String, _ description: String) throws {
        guard condition else { throw NSError(domain: "NavigationSelfTest", code: 1,
            userInfo: [NSLocalizedDescriptionKey: id + " " + description]) }
        count += 1
        print("PASS: \(id) \(description)")
    }
    let keys = ["x": "AAA-topic", "y": "ZZZ-topic"]
    themePrefs.setVolatileDomain(["keys": keys, "known": ["Retired-topic"]],
                                forName: UserDefaults.argumentDomain)
    themeKeys = keys
    let year = base.appendingPathComponent("2020")
    let day = year.appendingPathComponent("02-06")
    let day2 = year.appendingPathComponent("03-01")
    let topic = year.appendingPathComponent("AAA-topic")
    let empty = year.appendingPathComponent("ZZZ-topic")
    let other = year.appendingPathComponent("Andere-Jahre")
    let retired = year.appendingPathComponent("Retired-topic")
    for folder in [day, day2, topic, empty, other, retired] {
        try fm.createDirectory(at: folder.appendingPathComponent("aussortiert"), withIntermediateDirectories: true)
    }
    let a = day.appendingPathComponent("a.jpg")
    let b = day.appendingPathComponent("aussortiert/b.jpg")
    let c = day2.appendingPathComponent("c.jpg")
    let themed = topic.appendingPathComponent("family.jpg")
    let otherFile = other.appendingPathComponent("foreign-year.jpg")
    let otherRed = other.appendingPathComponent("aussortiert/rejected.jpg")
    let expected = [a, b, c, themed, otherFile, otherRed]
    for file in expected { try Data([1]).write(to: file) }
    let external = base.appendingPathComponent("outside.jpg")
    try Data([2]).write(to: external)
    try fm.createSymbolicLink(at: day.appendingPathComponent("foreign.jpg"), withDestinationURL: external)
    func identities(_ urls: [URL]) -> [String] { urls.map { $0.standardizedFileURL.path } }
    let all = try yearMedia(year)
    try check(all.filter { mediaDay($0).standardizedFileURL.path == day.path || mediaDay($0).standardizedFileURL.path == day2.path }.map { $0.standardizedFileURL.path } == identities([a, b, c]),
              "T12", "annual day list excludes foreign links")
    try check(identities(all).contains(themed.path), "T21", "configured topic loaded")
    try check(all.count == expected.count && Set(identities(all)) == Set(identities(expected)), "T22", "exact common annual list")
    try check(!all.contains { mediaDay($0).standardizedFileURL.path == empty.path }, "T24", "empty topic has no media")
    let restored = day.appendingPathComponent("family.jpg")
    try fm.moveItem(at: themed, to: restored)
    try fm.removeItem(at: topic)
    try fm.createDirectory(at: topic, withIntermediateDirectories: false)
    try fm.moveItem(at: restored, to: themed)
    try check(try identities(yearMedia(year)).contains(themed.path), "T29", "recreated topic loaded")
    let alias = base.appendingPathComponent("alias-year")
    try fm.createSymbolicLink(at: alias, withDestinationURL: year)
    try check(try yearMedia(alias).isEmpty, "T32", "symbolic year excluded")
    let rejectedTopic = topic.appendingPathComponent("aussortiert/topic.jpg")
    try fm.createDirectory(at: rejectedTopic.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([3]).write(to: rejectedTopic)
    try check(try identities(yearMedia(year)).contains(rejectedTopic.path), "C01", "rejected topic media loaded")
    let historical = retired.appendingPathComponent("old.jpg")
    try Data([4]).write(to: historical)
    try check(try identities(yearMedia(year)).contains(historical.path), "C02", "historical topic loaded")
    let unsupported = day.appendingPathComponent("notes.txt")
    try Data([5]).write(to: unsupported)
    let nested = year.appendingPathComponent("01-01/Unterordner/aussortiert/nested.jpg")
    try fm.createDirectory(at: nested.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("nested".utf8).write(to: nested)
    let newScan = try identities(yearMedia(year))
    try check(!newScan.contains(unsupported.path) && newScan.contains(nested.path), "C03", "unsupported extension excluded; nested work file included")
    try check(identities(all).contains(otherFile.path) && identities(all).contains(otherRed.path), "C04", "other years in both states")
    try check(mediaDay(rejectedTopic).path == topic.path, "C05", "rejected topic parent")
    try check(canonicalExisting(alias)?.path == year.path && canonicalExisting(base.appendingPathComponent("missing")) == nil,
              "C06", "canonical alias and missing path")
    let link = year.appendingPathComponent("04-01")
    try fm.createSymbolicLink(at: link, withDestinationURL: day)
    try check(try !yearMedia(year).contains { $0.standardizedFileURL.path.hasPrefix(link.path + "/") }, "C07", "symbolic day excluded")
    try check(themePrefs.dictionary(forKey: "keys") as? [String: String] == keys && locallyKnownThemes.contains("Retired-topic"),
              "C08", "isolated configuration")
    try check(try Data(contentsOf: external) == Data([2]) && Data(contentsOf: a) == Data([1]),
              "C09", "synthetic originals unchanged")
    let portable = year.appendingPathComponent("Portable")
    try fm.createDirectory(at: portable, withIntermediateDirectories: false)
    let portablePhoto = portable.appendingPathComponent("Foto.jpg")
    try Data([1]).write(to: portablePhoto)
    try check(try !yearMedia(year).contains(where: { $0.path == portablePhoto.path }), "C10", "foreign folder has no legacy shortcut")
    _ = try PhotoYearProject.update(in: year, initial: PhotoYearProject(themes: ["Portable"])) { _ in }
    let afterMigration = try identities(yearMedia(year))
    try check(afterMigration.contains(portablePhoto.standardizedFileURL.path), "C11", "controller reads portable theme names")
    let controller = Controller()
    let renamedYear = base.appendingPathComponent("Archiv")
    try fm.createDirectory(at: renamedYear.appendingPathComponent("Andere-Jahre"), withIntermediateDirectories: true)
    try check(controller.isAnnualDestination(year) && controller.isAnnualDestination(renamedYear)
              && !controller.isAnnualDestination(base), "A04", "warn for a year name or existing year structure, but not its parent")
    controller.importDone = true
    controller.analysisDone = true
    controller.resetImportProgress()
    try check(!controller.importDone && controller.analysisDone, "A05", "new import attempt clears prior completion")
    controller.year.stringValue = "2018 · 107"
    try check(controller.photoYear == 2018, "A06", "photo year is independent from the displayed count")
    let project = base.appendingPathComponent("direct-project")
    let dayFolder = project.appendingPathComponent("2026/10-31")
    try FileManager.default.createDirectory(at: dayFolder, withIntermediateDirectories: true)
    let directImage = dayFolder.appendingPathComponent("photo.png")
    try Data().write(to: directImage)
    let directLink = project.appendingPathComponent("linked")
    try FileManager.default.createSymbolicLink(at: directLink, withDestinationURL: dayFolder)
    let flat = try directFolderMedia(project, recursively: false)
    let recursive = try directFolderMedia(project, recursively: true)
    try check(flat.isEmpty && recursive.map(\.path) == [directImage.path], "A07",
              "direct folder optionally opens nested media and skips folder links")
    let saved = StartProject(root: year, range: false, year: 2020, sources: [base, year.deletingLastPathComponent()])
    let decoded = try JSONDecoder().decode(StartProject.self, from: JSONEncoder().encode(saved))
    try check(decoded.root == year && decoded.year == 2020 && decoded.sources == [base, year.deletingLastPathComponent()],
              "A08", "the project list preserves the year and all source locations")
    let start = ProjectStartView(controller: controller)
    start.frame = NSRect(x: 0, y: 0, width: 1040, height: 560)
    start.display([saved, StartProject(root: project, range: true, year: 2026, sources: [])],
                  controller: controller)
    start.layoutSubtreeIfNeeded()
    try check(start.list.arrangedSubviews.count == 2 &&
              start.list.arrangedSubviews.allSatisfy { $0.frame.width > 700 && $0.frame.height >= 104 },
              "A09", "calendar years and date ranges have visible, usable rows")
    func controls(_ view: NSView) -> [NSButton] {
        (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(controls)
    }
    let buttons = controls(start)
    try check(buttons.filter { $0.image != nil }.allSatisfy {
        !$0.title.isEmpty && $0.imagePosition == .imageLeading
    } && buttons.contains { $0.action == #selector(Controller.newPhotoYear) && $0.image != nil },
              "A10", "sidebar works with visible icon and text")
    let entries = (0..<11).map { value in
        StartProject(root: base.appendingPathComponent(String(value)), range: false, year: 2000 + value, sources: [])
    }
    start.display(entries, controller: controller)
    start.layoutSubtreeIfNeeded()
    try check(start.list.arrangedSubviews.count == entries.count && start.list.frame.height > start.frame.height,
              "A11", "eleven projects fit in the scrollable library at minimum window size")
    start.display([], controller: controller)
    try check(controls(start.list).contains { $0.action == #selector(Controller.newPhotoYear) },
              "A12", "empty project list offers a new photo year")
    var stopped: Bool?
    controller.launch(["20"], executable: URL(fileURLWithPath: "/bin/sleep")) { ok, _ in stopped = !ok }
    let started = controller.process != nil && !controller.cancelButton.isHidden
    controller.cancel()
    let deadline = Date().addingTimeInterval(2)
    while stopped == nil && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    try check(started && stopped == true && !controller.busy && controller.process == nil,
              "A13", "cancel a blocked child during analysis and unlock the interface within two seconds")
    var resumed: Bool?
    controller.launch(["0"], executable: URL(fileURLWithPath: "/bin/sleep")) { ok, _ in resumed = ok }
    let resumeDeadline = Date().addingTimeInterval(2)
    while resumed == nil && Date() < resumeDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    try check(resumed == true, "A14", "a fresh scan can run after cancellation")
    let wrong = base
    let archive = base.appendingPathComponent("source")
    try fm.createDirectory(at: archive, withIntermediateDirectories: false)
    let phantom = base.appendingPathComponent("2022")
    try fm.createDirectory(at: phantom, withIntermediateDirectories: false)
    controller.startProjects = [
        StartProject(root: year, range: false, year: 2020, sources: [wrong, archive]),
        StartProject(root: phantom, range: false, year: 2022, sources: [archive])
    ]
    controller.reconcileStartProjects()
    try check(controller.startProjects.count == 1 && controller.startProjects.first?.sources == [archive],
              "A15", "migration removes an overlapping source and a never-created photo year")
    controller.dst = base
    controller.year.stringValue = "2020"
    controller.src = wrong
    controller.rememberStartProject(persist: false)
    controller.src = archive
    try check(controller.approveImportRoot(year), "A16", "the corrected source permits the existing import project")
    controller.year.stringValue = "2022"
    controller.rememberStartProject(persist: false)
    try check(controller.startProjects.count == 1, "A17", "a selected but uncreated year is not added")
    let testDomain = "local.fotosort.project-migration-test." + UUID().uuidString
    let prefs = UserDefaults(suiteName: testDomain)!
    defer { prefs.removePersistentDomain(forName: testDomain) }
    prefs.set(archive.path, forKey: "source")
    prefs.set(base.path, forKey: "target")
    prefs.set("2020", forKey: "year")
    let upgraded = Controller()
    upgraded.restoreSettings(defaults: prefs)
    upgraded.loadStartProjects(defaults: prefs)
    let migratedSource = upgraded.startProjects.count == 1 && upgraded.startProjects.first?.root.path == year.path &&
                         upgraded.startProjects.first?.sources.map(\.path) == [archive.path]
    prefs.removeObject(forKey: "validatedStartProjects")
    prefs.removeObject(forKey: "startProjects")
    prefs.set(wrong.path, forKey: "source")
    let unsafeUpgrade = Controller()
    unsafeUpgrade.restoreSettings(defaults: prefs)
    unsafeUpgrade.loadStartProjects(defaults: prefs)
    try check(unsafeUpgrade.startProjects.count == 1 && unsafeUpgrade.startProjects.first?.sources.isEmpty == true,
              "A19", "upgrading excludes a legacy source that contains the destination")
    let startedYear = base.appendingPathComponent("2023")
    try fm.createDirectory(at: startedYear.appendingPathComponent(".fotosort-journal", isDirectory: true),
                           withIntermediateDirectories: true)
    upgraded.src = archive
    upgraded.year.stringValue = "2023"
    upgraded.finishNewProjectImport(succeeded: false, defaults: prefs)
    let restarted = Controller()
    restarted.loadStartProjects(defaults: prefs)
    let resumable = !upgraded.importDone &&
                    restarted.startProjects.first(where: { $0.root.path == startedYear.path })?.sources.map(\.path) == [archive.path]
    print("PROJECT MIGRATION legacySource=\(migratedSource) interruptedImport=\(resumable)")
    try check(migratedSource, "A18", "upgrading a legacy annual project preserves the independent saved source")
    try check(resumable, "A20", "a stopped first import persists its recognized year and source for restart")
    upgraded.year.stringValue = "2022"
    upgraded.finishNewProjectImport(succeeded: false, defaults: prefs)
    restarted.loadStartProjects(defaults: prefs)
    try check(!restarted.startProjects.contains { $0.root.path == phantom.path },
              "A21", "a stopped import before setup does not add a phantom year")
    let range = CapturePeriod(name: "Travel", start: "2023-12-30", end: "2024-01-03")!
    let rangeRoot = base.appendingPathComponent(range.name, isDirectory: true)
    try fm.createDirectory(at: rangeRoot, withIntermediateDirectories: false)
    try range.attach(to: rangeRoot)
    upgraded.dst = rangeRoot
    upgraded.period = range
    upgraded.projectYear = 2023
    upgraded.finishNewProjectImport(succeeded: false, defaults: prefs)
    restarted.loadStartProjects(defaults: prefs)
    let resumedRange = restarted.startProjects.first { $0.root.path == rangeRoot.path }
    try check(!upgraded.importDone && resumedRange?.range == true && resumedRange?.year == 2023 &&
              resumedRange?.sources.map(\.path) == [archive.path],
              "A22", "a stopped first date-range import persists its marked project and source")
    print("NAVIGATION CONTROLLER PASS \(count)")
}

func periodProjectSelfTest(_ root: URL, _ source: URL, _ target: URL, _ export: URL) throws {
    let period = try CapturePeriod.read(in: root)
    var files = [URL]()
    var days = Set<String>()
    for number in period.years {
        let year = root.appendingPathComponent(String(number), isDirectory: true)
        let media = try yearMedia(year, period: period)
        files.append(contentsOf: media)
        for file in media {
            if let day = captureDayFolder(file, in: year) {
                if let key = dateKey(day.lastPathComponent, year: String(number)) { days.insert(String(number) + "-" + key) }
            }
        }
    }
    guard days == Set([period.start, period.end]), files.count == 3 else {
        fputs("PERIOD CONTROLLER days=\(days.sorted()) files=\(files.map(\.path))\n", stderr)
        throw PhotoExport.problem("Falsche Tage im Zeitraumviewer", "Incorrect days in the date-range viewer")
    }
    let plan = try PhotoExport.plan(root: root, archive: source, work: target, parent: export, period: period)
    let exportedSources = Set(plan.entries.map { $0.source.resolvingSymlinksInPath().path })
    let viewerSources = Set(files.map { $0.resolvingSymlinksInPath().path })
    guard plan.entries.count == files.count, exportedSources == viewerSources else {
        throw PhotoExport.problem("Zeitraumexport und Viewer verwenden unterschiedliche Quellen",
                                  "Date-range export and viewer use different sources")
    }
    try PhotoExport.execute(plan, cancel: ExportCancellation()) { _ in }
    print("PERIOD CONTROLLER PASS: date folders, viewer and verified export")
}
