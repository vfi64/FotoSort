import AppKit
import Darwin

struct ProjectWriteSchedule {
    private var deadline: TimeInterval?
    private var retryPending = false
    private var nextRetryDelay: TimeInterval = 2

    mutating func editingDelay(at now: TimeInterval) -> TimeInterval? {
        guard !retryPending else { return nil }
        let limit = deadline ?? now + 5
        guard limit > now else { return nil }
        deadline = limit
        return min(0.5, limit - now)
    }

    mutating func failedAttemptDelay() -> TimeInterval? {
        guard !retryPending else { return nil }
        retryPending = true
        let delay = nextRetryDelay
        nextRetryDelay = min(delay * 2, 60)
        return delay
    }

    mutating func beginAttempt() {
        retryPending = false
    }
}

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
            initial.themes = Set(workDirectories(year).filter { folder in
                let name = folder.lastPathComponent
                if hasThemeFolderPrefix(name) { return yearFolderKind(folder, in: year, themes: []) == .theme }
                return !hasDayChildren(folder, in: year)
                    && locallyKnownThemes.contains { workNameKey($0) == workNameKey(name) }
            }.map(\.lastPathComponent))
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
        let state = try PhotoYearProject.update(in: year) { project in
            if !pendingReviewBackups.isEmpty {
                var reviews = project.reviews ?? [:]
                for (path, backup) in pendingReviewBackups { reviews[path] = backup }
                project.reviews = reviews
            }
            if let pendingLastMedia { project.lastMedia = pendingLastMedia }
            change(&project)
        }
        yearProject = state
        clearPendingProjectChanges()
        return state
    }

    private func clearPendingProjectChanges() {
        pendingReviewBackups.removeAll()
        pendingLastMedia = nil
        projectWriteTimer?.invalidate()
        projectWriteTimer = nil
        projectWriteSchedule = ProjectWriteSchedule()
    }

    private func reviewBackup(at path: String) -> MediaReviewBackup? {
        if let pending = pendingReviewBackups[path] { return pending }
        return yearProject?.reviews?[path]
    }

    func reviewBackup(for url: URL) -> MediaReviewBackup? {
        guard let year = dayURL, let path = PhotoYearProject.relativePath(url, in: year) else { return nil }
        return reviewBackup(at: path)
    }

    /// The caller holds the working-file lock while writing the authoritative attribute.
    func persistReview(_ flags: MediaReview, fd: Int32, url: URL) throws {
        guard yearProject != nil, let year = dayURL,
              let path = PhotoYearProject.relativePath(url, in: year) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let backup = flags.isEmpty ? nil : try MediaReviewBackup(flags, fd: fd)
        try flags.write(fd)
        pendingReviewBackups.updateValue(backup, forKey: path)
        scheduleProjectWrite()
    }

    /// Reconcile legacy attributes once on opening and update records for changed paths.
    func syncReviewBackups(adding files: Set<URL>, removing removed: Set<URL> = [], restore: Bool = false) {
        guard let year = dayURL, yearProject != nil else { return }
        let removedKeys = Set(removed.compactMap { PhotoYearProject.relativePath($0, in: year) })
        var assignments: [String: MediaReviewBackup] = [:]
        var deletions = removedKeys
        for file in files {
            guard let path = PhotoYearProject.relativePath(file, in: year),
                  reviewBackup(at: path) != nil || !MediaReview.read(file).isEmpty,
                  checkedMedia(file), let fd = try? MediaReview.openWorkingFile(file) else { continue }
            defer { close(fd) }
            do {
                let onDisk = try MediaReview.attributeValue(fd)
                let backup = reviewBackup(at: path)
                let flags = onDisk ?? backup?.flags(in: fd) ?? []
                if flags.isEmpty {
                    if backup != nil { deletions.insert(path) }
                    continue
                }
                if onDisk == nil, restore, !folderLocks.skips(file) {
                    do { try flags.write(fd) }
                    catch { logSight("PROJECT REVIEW ATTRIBUTE " + error.localizedDescription) }
                }
                let record = try MediaReviewBackup(flags, fd: fd)
                if record != backup || removedKeys.contains(path) { assignments[path] = record }
            } catch {
                logSight("PROJECT REVIEW " + error.localizedDescription)
            }
        }
        let obsolete = deletions.filter { reviewBackup(at: $0) != nil }
        guard !obsolete.isEmpty || !assignments.isEmpty else { return }
        for path in obsolete { pendingReviewBackups.updateValue(nil, forKey: path) }
        for (path, backup) in assignments { pendingReviewBackups.updateValue(backup, forKey: path) }
        scheduleProjectWrite()
    }

    func scheduleLastMedia(_ url: URL) {
        guard let year = dayURL, yearProject != nil,
              let path = PhotoYearProject.relativePath(url, in: year) else { return }
        if pendingLastMedia == path || (pendingLastMedia == nil && yearProject?.lastMedia == path) { return }
        pendingLastMedia = path
        scheduleProjectWrite()
    }

    private func scheduleProjectWrite() {
        if let delay = projectWriteSchedule.editingDelay(at: ProcessInfo.processInfo.systemUptime) {
            armProjectWrite(after: delay)
        }
    }

    private func retryProjectWrite(after error: Error) {
        guard let delay = projectWriteSchedule.failedAttemptDelay() else { return }
        if delay == 2 { logSight("PROJECT WRITE " + error.localizedDescription) }
        armProjectWrite(after: delay)
    }

    private func armProjectWrite(after delay: TimeInterval) {
        projectWriteTimer?.invalidate()
        projectWriteTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.projectWriteTimer = nil
            self.projectWriteSchedule.beginAttempt()
            do {
                try self.flushProjectChanges()
            } catch {
                self.retryProjectWrite(after: error)
            }
        }
    }

    func flushProjectChanges() throws {
        guard pendingLastMedia != nil || !pendingReviewBackups.isEmpty else { return }
        try updateYearProject { _ in }
    }

    func finishProjectChanges(terminating: Bool = false) -> Bool {
        do {
            try flushProjectChanges()
            return true
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = fsText("Der Projektstand konnte nicht gesichert werden.",
                                       "The project state could not be saved.")
            alert.informativeText = fsText(
                "Bereits am Medium gespeicherte Entscheidungen bleiben erhalten. Beim Schließen ohne Projektsicherung werden ausstehende Änderungen der portablen Sicherung und der letzten Position verworfen.",
                "Decisions already stored on the media files are kept. Closing without a project backup discards pending updates to the portable backup and the last position."
            ) + "\n" + error.localizedDescription
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            alert.addButton(withTitle: terminating
                ? fsText("Ohne Projektsicherung beenden", "Quit Without Project Backup")
                : fsText("Ohne Projektsicherung schließen", "Close Without Project Backup"))
            guard fsReadableAlert(alert) == .alertSecondButtonReturn else {
                retryProjectWrite(after: error)
                return false
            }
            logSight("PROJECT BACKUP DISCARDED " + error.localizedDescription)
            clearPendingProjectChanges()
            return true
        }
    }

    func isThemeMedia(_ url: URL, in year: URL) -> Bool {
        themeFile(url, year, themes: knownThemes)
    }
}
