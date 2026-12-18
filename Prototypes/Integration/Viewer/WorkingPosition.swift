import Foundation

/// Capture the navigation order before a command changes paths or filter membership.
struct WorkingPosition {
    enum Anchor: Hashable {
        case file(URL)
        case folder(URL)
        case group(String)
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
        case .group:
            return start
        }

        func eligible(_ url: URL) -> Bool { !affected.contains(url) && available.contains(url) && canSelect(url) }
        if let next = order.dropFirst(split).first(where: eligible) { return .file(next) }
        if let previous = order.prefix(split).reversed().first(where: eligible) { return .file(previous) }
        return .folder(fallback)
    }
}

extension Viewer {
    func captureWorkingPosition(complete: Bool = false) -> WorkingPosition {
        let anchor = workingAnchor
        let hiddenFile: Bool
        if case .file(let file) = anchor {
            hiddenFile = paths.indices.contains(index) && paths[index] == file ? !valid
                : !visible.contains(where: { paths[$0] == file })
        } else {
            hiddenFile = false
        }
        let ordering = complete || hiddenFile ? makeNavigation(mode: ReviewFilter.all.rawValue, allFormats: true) : navigation
        let indices = complete || hiddenFile ? ordering.treeFiles : ordering.visible
        let ordered = indices.map { paths[$0] }
        let offset: Int?
        if case .folder(let folder) = anchor {
            var seen = 0
            let included = Set(indices)
            func find(_ node: TreeNode) -> Bool {
                if node.folder.map(comparisonPath) == comparisonPath(folder) { return true }
                if let index = node.index, included.contains(index) { seen += 1 }
                return node.children.contains(where: find)
            }
            offset = ordering.root.children.contains(where: find) ? seen : nil
        } else {
            offset = nil
        }
        return WorkingPosition(order: ordered, anchor: anchor, folderOffset: offset)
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
        case .group(let group):
            let id = WorkingPosition.Anchor.group(group)
            selectTreeRows([id], anchor: id, preview: id, scroll: false)
        case nil:
            if !valid, let first = visible.first { selectReviewCursor(.file(first)) }
        }
    }
}
