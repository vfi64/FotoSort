import AppKit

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

    private enum SelectionKind { case file, day, other }

    private func selectionKind(_ id: WorkingPosition.Anchor) -> SelectionKind {
        switch id {
        case .file: return .file
        case .folder(let folder):
            return dayURL.flatMap { folderKind(folder, year: $0) } == .day ? .day : .other
        case .group: return .other
        }
    }

    private func selectionOrder(like id: WorkingPosition.Anchor) -> [WorkingPosition.Anchor] {
        switch selectionKind(id) {
        case .file: return visible.map { .file(paths[$0]) }
        case .day:
            func days(_ node: TreeNode) -> [WorkingPosition.Anchor] {
                if node.kind == .day, let id = selectionID(node) { return [id] }
                return node.children.filter { $0.index == nil }.flatMap(days)
            }
            return treeRoots.flatMap(days)
        default: return [id]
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
        let wasSyncing = syncing
        syncing = true
        // Reveal both branches before computing row indices, which shift when a branch expands.
        if anchor != ids.first || ids.count > 1 { _ = rowsForSelection([anchor]) }
        let rows = rowsForSelection(ids)
        tree.selectRowIndexes(rows, byExtendingSelection: false)
        syncing = wasSyncing

        preserveTreeSelection = ids != [anchor] || selectionKind(anchor) != .file || extent != nil
        if let preview {
            let next: Int?
            switch preview {
            case .file(let file):
                next = visible.first { paths[$0] == file }
            case .folder(let folder):
                let prefix = folder.path + "/"
                next = visible.first { paths[$0].path.hasPrefix(prefix) }
            case .group(let name):
                let membership = dayGroups().membership
                next = visible.first { membership[String(mediaDay(paths[$0]).lastPathComponent.prefix(5))] == name }
            }
            index = next ?? -1
        }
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
        guard anchor == target || (kind == .file || kind == .day) && selectionKind(target) == kind else {
            reportViewerStatus(fsText("Wähle Dateien oder Tagesordner derselben Art.", "Select files or day folders of the same kind."))
            return
        }
        let selected = treeSelectedNodes().compactMap(selectionID)
        let selectedIDs = Set(selected)
        if extending {
            let order = selectionOrder(like: anchor)
            guard let start = order.firstIndex(of: anchor), let end = order.firstIndex(of: target) else { return }
            let range = Array(order[min(start, end)...max(start, end)])
            let preview = range.contains(where: { !selectedIDs.contains($0) }) ? target : anchor
            selectTreeRows(range, anchor: anchor, preview: preview, extent: target)
        } else if selectedIDs.contains(target) {
            selectTreeRows(selected.filter { $0 != target }, anchor: anchor, preview: anchor)
        } else {
            let compatible = selected.filter { selectionKind($0) == kind && (kind == .file || kind == .day) }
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
        } else {
            guard let start = rowsForSelection([anchor]).first else { return false }
            if delta > 0, tree.numberOfRows == 1, let year = treeRoots.first, !tree.isItemExpanded(year) {
                tree.expandItem(year)
            }
            var row = start + delta
            while (0..<tree.numberOfRows).contains(row) {
                if let node = tree.item(atRow: row) as? TreeNode, let id = selectionID(node) {
                    selectTreeRows([id], anchor: id, preview: id)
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
