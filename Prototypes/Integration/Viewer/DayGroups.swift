import AppKit

struct DayGroups {
    var membership: [String: String] = [:]

    mutating func place(_ days: [String], in group: String?) {
        for day in days { membership[day] = group }
    }

    func arranged(_ entries: [TreeNode]) -> [TreeNode] {
        var result: [TreeNode] = []
        var groups: [String: TreeNode] = [:]
        for day in entries {
            guard (day.kind == .day || day.kind == nil), let name = membership[day.sortDate ?? day.title] else { result.append(day); continue }
            if let group = groups[name] { group.children.append(day) }
            else {
                let group = TreeNode(name, group: name)
                group.children = [day]
                groups[name] = group
                result.append(group)
            }
        }
        return result
    }
}

extension Viewer {
    private var dayGroupsKey: String? { dayURL.map { "treeDayGroups:" + $0.path } }

    func dayGroups() -> DayGroups {
        if let yearProject { return DayGroups(membership: yearProject.dayGroups) }
        let saved = dayGroupsKey.flatMap { UserDefaults.standard.dictionary(forKey: $0) as? [String: String] } ?? [:]
        return DayGroups(membership: saved.filter { validDayName($0.key) && validThemeName($0.value) })
    }

    @discardableResult
    func writeDayGroups(_ groups: DayGroups) -> Bool {
        do {
            try updateYearProject { $0.dayGroups = groups.membership }
        } catch {
            operationError(error.localizedDescription)
            return false
        }
        treeNeedsReload = true
        syncTree()
        refreshButtons()
        return true
    }

    @objc func groupDays(_ item: NSMenuItem) {
        guard !conversionInProgress, let days = item.representedObject as? [String], !days.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = fsText("Tage gruppieren", "Group days")
        alert.addButton(withTitle: fsText("Gruppieren", "Group"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        let field = NSTextField(string: "")
        field.frame.size = NSSize(width: 300, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard validThemeName(name) else { operationError(fsText("Ungültiger Gruppenname", "Invalid group name")); return }
        let existing = dayGroups().membership.values.first { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }
        changeDayGroups(days, to: existing ?? name)
    }

    @objc func ungroupDays(_ item: NSMenuItem) {
        guard let days = item.representedObject as? [String] else { return }
        changeDayGroups(days, to: nil)
    }

    func isGroupableDay(_ url: URL) -> Bool {
        guard let year = dayURL else { return false }
        return comparisonPath(url.deletingLastPathComponent()) == comparisonPath(year) &&
            isTransferableDay(url, in: year) && treeSafeFolder(url)
    }

    @discardableResult
    func changeDayGroups(_ days: [String], to group: String?) -> Bool {
        guard !conversionInProgress, let year = dayURL, !days.isEmpty else { return false }
        let locations = directDayLocations(in: year, themes: knownThemes)
        guard days.allSatisfy({ key in locations[key]?.contains(where: isGroupableDay) == true }) else { return false }
        let old = dayGroups()
        var next = old
        next.place(days, in: group)
        guard old.membership != next.membership else { return false }
        guard writeDayGroups(next) else { return false }
        undo.append(.dayGroups(old, next)); redo.removeAll()
        refreshButtons()
        return true
    }
}
