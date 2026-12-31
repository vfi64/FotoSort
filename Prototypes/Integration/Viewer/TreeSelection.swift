import AppKit

struct ViewerPosition: Equatable {
    let anchor: WorkingPosition.Anchor
    let preview: URL?
}

struct ViewerPositionHistory {
    private var earlier = [ViewerPosition]()
    private var later = [ViewerPosition]()
    private let capacity = 50

    func canStep(back: Bool, accepting: (ViewerPosition) -> Bool) -> Bool {
        (back ? earlier : later).contains(where: accepting)
    }

    mutating func record(_ previous: ViewerPosition) {
        later.removeAll()
        if earlier.last != previous { earlier.append(previous) }
        if earlier.count > capacity { earlier.removeFirst() }
    }

    mutating func step(back: Bool, current: ViewerPosition?, accepting: (ViewerPosition) -> Bool) -> ViewerPosition? {
        var source = back ? earlier : later
        defer {
            if back { earlier = source } else { later = source }
        }
        while let entry = source.popLast() {
            guard entry != current, accepting(entry) else { continue }
            if let current {
                if back { later.append(current) } else { earlier.append(current) }
            }
            return entry
        }
        return nil
    }
}

extension Viewer {
    var workingAnchor: WorkingPosition.Anchor? {
        if let pinnedSelectionAnchor { return pinnedSelectionAnchor }
        if let reviewCursorFolder { return .folder(reviewCursorFolder) }
        let selection = treeSelectedNodes()
        if selection.count == 1, selection[0].index == nil { return selectionID(selection[0]) }
        return paths.indices.contains(index) ? .file(paths[index]) : nil
    }

    func selectionID(_ node: TreeNode) -> WorkingPosition.Anchor? {
        if let file = node.file { return .file(file) }
        if let group = node.group { return .group(group) }
        return treeTargetFolder(node).map(WorkingPosition.Anchor.folder)
    }

    private enum SelectionKind {
        case file, day, period, theme, other
    }

    private func selectionKind(_ id: WorkingPosition.Anchor) -> SelectionKind {
        switch id {
        case .file: return .file
        case .folder(let folder):
            switch dayURL.flatMap({ folderKind(folder, year: $0) }) {
            case .day: return .day
            case .period: return .period
            case .theme: return .theme
            default: return .other
            }
        case .group: return .period
        }
    }

    private func selectionOrder(like id: WorkingPosition.Anchor) -> [WorkingPosition.Anchor] {
        let kind = selectionKind(id)
        switch kind {
        case .file: return visible.map { .file(paths[$0]) }
        case .other: return [id]
        case .day, .period, .theme:
            func matchingFolders(_ node: TreeNode) -> [WorkingPosition.Anchor] {
                let children = node.children.filter { $0.index == nil }
                if let candidate = selectionID(node), selectionKind(candidate) == kind {
                    return [candidate] + (kind == .day ? [] : children.flatMap(matchingFolders))
                }
                return children.flatMap(matchingFolders)
            }
            return treeRoots.flatMap(matchingFolders)
        }
    }

    func rowsForSelection(_ ids: [WorkingPosition.Anchor]) -> IndexSet {
        guard let root = treeRoots.first else { return [] }
        var files: [URL: TreeNode]?
        var revealed = Set<ObjectIdentifier>()
        func findGroup(_ name: String, below node: TreeNode) -> TreeNode? {
            if node.group == name { return node }
            for child in node.children where child.index == nil {
                if let group = findGroup(name, below: child) { return group }
            }
            return nil
        }
        func reveal(_ node: TreeNode) {
            guard let parent = node.parent, revealed.insert(ObjectIdentifier(parent)).inserted else { return }
            reveal(parent)
            if !tree.isItemExpanded(parent) { tree.expandItem(parent) }
        }
        let items: [TreeNode] = ids.compactMap { id in
            let node: TreeNode?
            switch id {
            case .file(let url):
                if ids.count == 1 {
                    node = (paths.indices.contains(index) && paths[index] == url ? index : paths.firstIndex(of: url))
                        .flatMap { nodes[$0] }
                } else {
                    if files == nil { files = Dictionary(nodes.values.compactMap { node in node.file.map { ($0, node) } },
                                                          uniquingKeysWith: { first, _ in first }) }
                    node = files?[url]
                }
            case .folder(let folder): node = isYearTarget(folder) ? root : treeNode(for: folder, below: root)
            case .group(let name): node = findGroup(name, below: root)
            }
            return node
        }
        for item in items { reveal(item) }
        return IndexSet(items.map { tree.row(forItem: $0) }.filter { $0 >= 0 })
    }

    func refreshWorkingMarker() {
        let anchor = workingAnchor
        tree.enumerateAvailableRowViews { row, index in
            guard let row = row as? BlueRow, let node = self.tree.item(atRow: index) as? TreeNode else { return }
            row.isWorkingPosition = anchor != nil && self.selectionID(node) == anchor
        }
    }

    func selectTreeRows(_ ids: [WorkingPosition.Anchor], anchor: WorkingPosition.Anchor,
                        preview: WorkingPosition.Anchor?, extent: WorkingPosition.Anchor? = nil,
                        scroll: Bool = true) {
        let next = preview.flatMap { target -> Int? in
            switch target {
            case .file(let file):
                return visible.first { paths[$0] == file }
            case .folder(let folder):
                let prefix = folder.path + "/"
                return visible.first { paths[$0].path.hasPrefix(prefix) }
            case .group(let name):
                let membership = dayGroups().membership
                return visible.first { membership[String(mediaDay(paths[$0]).lastPathComponent.prefix(5))] == name }
            }
        }
        if let source = photoWorkSource, preview != nil, next.map({ paths[$0] }) != source.url {
            guard resolvePhotoPasteBeforeLeaving({ [weak self] in
                self?.selectTreeRows(ids, anchor: anchor, preview: preview, extent: extent, scroll: scroll)
            }) else { syncTree(); return }
        }
        let wasSyncing = syncing
        syncing = true
        // Reveal both branches before computing row indices, which shift when a branch expands.
        if anchor != ids.first || ids.count > 1 { _ = rowsForSelection([anchor]) }
        let rows = rowsForSelection(ids)
        tree.selectRowIndexes(rows, byExtendingSelection: false)
        syncing = wasSyncing

        preserveTreeSelection = ids != [anchor] || selectionKind(anchor) != .file || extent != nil
        if preview != nil { index = next ?? -1 }
        if preserveTreeSelection { pinnedSelectionAnchor = anchor }
        else { pinnedSelectionAnchor = nil }
        selectionExtent = extent
        if preview != nil { show() }
        else { refreshWorkingMarker(); refreshButtons() }
        if scroll, let id = extent ?? preview ?? ids.last, let row = rowsForSelection([id]).first {
            tree.scrollRowToVisible(row)
        }
    }

    func restoreWorkingSelection() -> Bool {
        guard let anchor = workingAnchor, preserveTreeSelection || pinnedSelectionAnchor != nil else { return false }
        selectTreeRows([anchor], anchor: anchor, preview: anchor)
        return true
    }

    func modifyTreeSelection(_ row: Int, extending: Bool) -> Bool {
        guard let node = tree.item(atRow: row) as? TreeNode, let id = selectionID(node) else { return false }
        modifyTreeSelection(id, extending: extending)
        return true
    }

    private func modifyTreeSelection(_ target: WorkingPosition.Anchor, extending: Bool) {
        let anchor = workingAnchor ?? target
        let kind = selectionKind(anchor)
        guard anchor == target || kind != .other && selectionKind(target) == kind else {
            reportViewerStatus(fsText("Wähle Dateien oder Ordner derselben Art.", "Select files or folders of the same kind."))
            return
        }
        let selected = treeSelectedNodes().compactMap(selectionID)
        let selectedIDs = Set(selected)
        if extending {
            let order = selectionOrder(like: anchor)
            guard let start = order.firstIndex(of: anchor), let end = order.firstIndex(of: target) else { return }
            let range = Array(order[min(start, end)...max(start, end)])
            selectTreeRows(range, anchor: anchor, preview: target, extent: target)
        } else if selectedIDs.contains(target) {
            selectTreeRows(selected.filter { $0 != target }, anchor: anchor, preview: anchor)
        } else {
            let compatible = selected.filter { selectionKind($0) == kind && kind != .other }
            selectTreeRows(compatible + [target], anchor: anchor, preview: target)
        }
    }

    func stepCurrentTree(_ keyCode: UInt16, repeatKey: Bool, extending: Bool = false) -> Bool {
        guard keyCode == 125 || keyCode == 126, let anchor = workingAnchor else { return false }
        let delta = keyCode == 125 ? 1 : -1
        if extending {
            let order = selectionOrder(like: anchor)
            guard let current = order.firstIndex(of: selectionExtent ?? anchor),
                  order.indices.contains(current + delta) else { return true }
            modifyTreeSelection(order[current + delta], extending: true)
        } else if case .file = anchor {
            perform(delta > 0 ? "next" : "back", repeatKey: repeatKey)
        } else if tree.selectedRowIndexes.count > 1 {
            let order = selectionOrder(like: anchor)
            guard let start = order.firstIndex(of: anchor) else { return false }
            let target = order[max(0, min(order.count - 1, start + delta))]
            let before = repeatKey ? nil : viewerPosition
            selectTreeRows([target], anchor: target, preview: target)
            recordPositionChange(from: before)
        } else {
            guard let start = rowsForSelection([anchor]).first else { return false }
            if delta > 0, tree.numberOfRows == 1, let year = treeRoots.first, !tree.isItemExpanded(year) {
                tree.expandItem(year)
            }
            var row = start + delta
            while (0..<tree.numberOfRows).contains(row) {
                if let node = tree.item(atRow: row) as? TreeNode, let id = selectionID(node) {
                    let before = repeatKey ? nil : viewerPosition
                    selectTreeRows([id], anchor: id, preview: id)
                    recordPositionChange(from: before)
                    break
                }
                row += delta
            }
        }
        return true
    }

    func selectVisibleMedia(_ sender: Any?) {
        guard let anchor = workingAnchor else { return }
        selectTreeRows(visible.map { .file(paths[$0]) }, anchor: anchor, preview: nil)
    }
}


extension Viewer {
    var viewerPosition: ViewerPosition? {
        workingAnchor.map { ViewerPosition(anchor: $0, preview: valid ? paths[index] : nil) }
    }

    func recordPositionChange(from before: ViewerPosition?) {
        guard !restoringViewerPosition, let before, before != viewerPosition else { return }
        viewerPositionHistory.record(before)
    }

    func positionIsAvailable(_ entry: ViewerPosition) -> Bool {
        func visibleFile(_ file: URL) -> Bool {
            !folderLocks.skips(file) && visible.contains { paths[$0] == file } && checkedMedia(file)
        }
        if let preview = entry.preview, !visibleFile(preview) { return false }
        switch entry.anchor {
        case .file(let file): return file == entry.preview || visibleFile(file)
        case .folder(let folder):
            guard let year = dayURL else { return false }
            return (isYearTarget(folder) ? safeYear(year) : treeSafeFolder(folder))
                && !folderLocks.skips(folder.appendingPathComponent("probe"))
        case .group(let name): return dayGroups().membership.values.contains(name)
        }
    }

    func navigateViewerHistory(back: Bool) {
        guard !conversionInProgress,
              resolvePhotoPasteBeforeLeaving({ [weak self] in self?.navigateViewerHistory(back: back) }) else { return }
        let current = viewerPosition
        guard let entry = viewerPositionHistory.step(back: back, current: current, accepting: positionIsAvailable) else { return }
        restoreViewerPosition(entry)
    }

    func restoreViewerPosition(_ entry: ViewerPosition) {
        restoringViewerPosition = true
        defer { restoringViewerPosition = false }
        if let preview = entry.preview {
            selectTreeRows([entry.anchor], anchor: entry.anchor, preview: .file(preview))
        } else {
            index = -1
            selectTreeRows([entry.anchor], anchor: entry.anchor, preview: nil)
            show()
        }
    }
}
