import AppKit
import Darwin

extension Viewer {
    var knownThemes: Set<String> { yearProject?.themes ?? locallyKnownThemes }

    func openYearProject() {
        guard let year = dayURL, safeYear(year) else { return }
        let defaults = UserDefaults.standard
        do {
            if let existing = try PhotoYearProject.read(in: year) {
                yearProject = existing
                return
            }
            let saved = defaults.dictionary(forKey: "folderLocks:" + year.standardizedFileURL.path)
            var initial = PhotoYearProject()
            initial.themes = Set(workDirectories(year).map(\.lastPathComponent).filter { name in
                locallyKnownThemes.contains(where: { workNameKey($0) == workNameKey(name) })
            })
            initial.locked = Set(saved?["locked"] as? [String] ?? []).filter(PhotoYearProject.relativePathIsSafe)
            initial.previousLocks = Set(saved?["previous"] as? [String] ?? []).filter(PhotoYearProject.relativePathIsSafe)
            initial.dayGroups = (defaults.dictionary(forKey: "treeDayGroups:" + year.path) as? [String: String] ?? [:])
                .filter { validDayName($0.key) && validThemeName($0.value) }
            if let last = defaults.string(forKey: "lastFile:" + year.path) {
                initial.lastMedia = PhotoYearProject.relativePath(URL(fileURLWithPath: last), in: year)
            }
            yearProject = try PhotoYearProject.update(in: year, initial: initial) { _ in }
        } catch {
            yearProjectError = error.localizedDescription
            logSight("PROJECT READ \(error.localizedDescription)")
        }
    }

    @discardableResult
    func updateYearProject(_ change: (inout PhotoYearProject) -> Void) throws -> PhotoYearProject {
        guard yearProject != nil, let year = dayURL, safeYear(year) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let state = try PhotoYearProject.update(in: year, change)
        yearProject = state
        return state
    }

    func reviewBackup(for url: URL) -> MediaReviewBackup? {
        dayURL.flatMap { yearProject?.reviewBackup(for: url, in: $0) }
    }

    /// The caller holds the working-file lock while the attribute and project record change.
    func persistReview(_ flags: MediaReview, replacing old: MediaReview, fd: Int32, url: URL) throws {
        guard let year = dayURL, let path = PhotoYearProject.relativePath(url, in: year) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let backup = flags.isEmpty ? nil : try MediaReviewBackup(flags, fd: fd)
        try flags.write(fd)
        do {
            try updateYearProject { project in
                var reviews = project.reviews ?? [:]
                reviews[path] = backup
                project.reviews = reviews
            }
        } catch {
            do { try old.write(fd) }
            catch { logSight("PROJECT REVIEW ROLLBACK " + error.localizedDescription) }
            throw error
        }
    }

    /// Reconcile legacy attributes once on opening and update records for changed paths.
    func syncReviewBackups(adding files: Set<URL>, removing removed: Set<URL> = [], restore: Bool = false) {
        guard let year = dayURL, let project = yearProject else { return }
        let removedKeys = Set(removed.compactMap { PhotoYearProject.relativePath($0, in: year) })
        var assignments: [String: MediaReviewBackup] = [:]
        var deletions = removedKeys
        for file in files {
            guard let path = PhotoYearProject.relativePath(file, in: year),
                  !MediaReview.read(file, backup: project.reviews?[path]).isEmpty || project.reviews?[path] != nil,
                  checkedMedia(file), let fd = try? MediaReview.openWorkingFile(file) else { continue }
            defer { close(fd) }
            do {
                let onDisk = try MediaReview.attributeValue(fd)
                let flags = onDisk ?? project.reviews?[path]?.flags(in: fd) ?? []
                if flags.isEmpty {
                    if project.reviews?[path] != nil { deletions.insert(path) }
                    continue
                }
                if onDisk == nil, restore, !folderLocks.skips(file) { try flags.write(fd) }
                let record = try MediaReviewBackup(flags, fd: fd)
                if record != project.reviews?[path] || removedKeys.contains(path) { assignments[path] = record }
            } catch {
                logSight("PROJECT REVIEW " + error.localizedDescription)
            }
        }
        guard !deletions.isDisjoint(with: (project.reviews ?? [:]).keys) || !assignments.isEmpty else { return }
        do {
            try updateYearProject { state in
                var records = state.reviews ?? [:]
                for path in deletions { records.removeValue(forKey: path) }
                records.merge(assignments) { _, latest in latest }
                state.reviews = records
            }
        } catch {
            logSight("PROJECT REVIEW " + error.localizedDescription)
            yearProjectError = fsText("Sichtungsstand konnte nicht gesichert werden. ", "Could not back up review decisions. ") + error.localizedDescription
        }
    }

    func scheduleLastMedia(_ url: URL) {
        guard let year = dayURL, yearProject != nil,
              let path = PhotoYearProject.relativePath(url, in: year) else { return }
        if pendingLastMedia == path || (pendingLastMedia == nil && yearProject?.lastMedia == path) { return }
        pendingLastMedia = path
        lastMediaTimer?.invalidate()
        lastMediaTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.flushLastMedia()
        }
    }

    func flushLastMedia() {
        lastMediaTimer?.invalidate()
        lastMediaTimer = nil
        guard let path = pendingLastMedia else { return }
        do {
            try updateYearProject { $0.lastMedia = path }
            pendingLastMedia = nil
        } catch {
            logSight("PROJECT POSITION \(error.localizedDescription)")
        }
    }

    func isThemeMedia(_ url: URL, in year: URL) -> Bool {
        themeFile(url, year, themes: knownThemes)
    }
}
