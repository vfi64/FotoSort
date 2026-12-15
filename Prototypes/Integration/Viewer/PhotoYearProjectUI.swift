import AppKit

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
