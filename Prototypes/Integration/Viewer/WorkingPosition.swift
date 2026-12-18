import Foundation

/// Capture the navigation order before a command changes paths or filter membership.
struct WorkingPosition {
    enum Anchor: Equatable {
        case file(URL)
        case folder(URL)
    }

    let order: [URL]
    let anchor: Anchor?
    let folderOffset: Int?

    func successor(in available: Set<URL>, affected: Set<URL>, advances: Bool,
                   canSelect: (URL) -> Bool = { _ in true }) -> Anchor? {
        let start = anchor ?? order.first(where: affected.contains).map(Anchor.file)
        guard let start else { return nil }

        let split: Int
        let fallback: URL
        switch start {
        case .file(let file):
            if (!advances || !affected.contains(file)) && available.contains(file) { return start }
            split = order.firstIndex(of: file).map { $0 + 1 } ?? min(folderOffset ?? 0, order.count)
            fallback = mediaDay(file)
        case .folder(let folder):
            if !advances { return start }
            split = min(folderOffset ?? 0, order.count)
            fallback = folder
        }

        func eligible(_ url: URL) -> Bool { !affected.contains(url) && available.contains(url) && canSelect(url) }
        if let next = order.dropFirst(split).first(where: eligible) { return .file(next) }
        if let previous = order.prefix(split).reversed().first(where: eligible) { return .file(previous) }
        return .folder(fallback)
    }
}

extension Viewer {
    func captureWorkingPosition() -> WorkingPosition {
        let ordered = visible.map { paths[$0] }
        let selected = treeSelectedNodes()
        let folder = reviewCursorFolder ?? (selected.count == 1 && selected[0].index == nil
            ? treeTargetFolder(selected[0]) : nil)
        if let folder {
            // Ordered tree nodes include descendants of collapsed folders.
            var seen = 0
            let visibleIndices = Set(visible)
            func find(_ node: TreeNode) -> Bool {
                if node.folder.map(comparisonPath) == comparisonPath(folder) { return true }
                if let index = node.index, visibleIndices.contains(index) { seen += 1 }
                return node.children.contains(where: find)
            }
            let found = treeRoots.contains(where: find)
            return WorkingPosition(order: ordered, anchor: .folder(folder), folderOffset: found ? seen : 0)
        }
        let file = valid ? paths[index] : nil
        return WorkingPosition(order: ordered, anchor: file.map(WorkingPosition.Anchor.file), folderOffset: nil)
    }

    func applyWorkingPosition(_ before: WorkingPosition, affected: Set<URL>, advances: Bool,
                              rejecting: Bool = false) {
        let available = Set(visible.map { paths[$0] })
        let next = before.successor(in: available, affected: affected, advances: advances) {
            !rejecting || self.reviewStatus($0) != .rejected
        }
        switch next {
        case .file(let file):
            if let next = paths.firstIndex(of: file) { selectReviewCursor(.file(next)) }
        case .folder(let folder):
            if !advances, let first = visible.first(where: { paths[$0].path.hasPrefix(folder.path + "/") }) {
                selectIndex(first)
                selectFolders([folder])
            } else {
                selectReviewCursor(.folder(folder))
            }
        case nil:
            if !valid, let first = visible.first { selectReviewCursor(.file(first)) }
        }
    }
}
