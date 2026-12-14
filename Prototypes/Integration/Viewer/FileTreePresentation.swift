import AppKit

struct FileTreePresentation {
    enum NameOrder: Int, CaseIterable { case standard, ascending, descending }
    enum FolderGrouping: Int, CaseIterable { case standard, openFirst, lockedFirst }

    var order: NameOrder = .standard
    var grouping: FolderGrouping = .standard
    var onlyOpen = false

    func arranged(_ entries: [TreeNode], name: (TreeNode) -> String,
                  isLocked: (TreeNode) -> Bool) -> [TreeNode] {
        let named = entries.compactMap { node -> (node: TreeNode, name: String, locked: Bool)? in
            let locked = node.index == nil && isLocked(node)
            if onlyOpen && locked { return nil }
            return (node, name(node), locked)
        }
        guard order != .standard || grouping != .standard else { return named.map(\.node) }
        return named.enumerated().sorted { lhs, rhs in
            let left = lhs.element, right = rhs.element
            let leftFolder = left.node.index == nil, rightFolder = right.node.index == nil
            if leftFolder != rightFolder { return leftFolder }
            if leftFolder && left.locked != right.locked && grouping != .standard {
                return grouping == .lockedFirst ? left.locked : !left.locked
            }
            if order != .standard {
                let comparison = left.name.localizedStandardCompare(right.name)
                if comparison != .orderedSame { return order == .ascending ? comparison == .orderedAscending : comparison == .orderedDescending }
            }
            return lhs.offset < rhs.offset
        }.map { $0.element.node }
    }
}

extension Viewer {
    func fileTreeSortMenu() -> NSMenu {
        let menu = NSMenu(title: fsText("Dateibaum sortieren", "Sort file tree"))
        let orders = [fsText("Standardreihenfolge", "Default order"), fsText("Name A–Z", "Name A–Z"), fsText("Name Z–A", "Name Z–A")]
        for (index, label) in orders.enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(setTreeNameOrder(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
        }
        menu.addItem(.separator())
        let groupings = [fsText("Ohne Gruppierung", "No grouping"), fsText("Offene Ordner zuerst", "Unlocked folders first"),
                         fsText("Verriegelte Ordner zuerst", "Locked folders first")]
        for (index, label) in groupings.enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(setTreeFolderGrouping(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
        }
        return menu
    }

    @objc func setTreeNameOrder(_ item: NSMenuItem) {
        guard let order = FileTreePresentation.NameOrder(rawValue: item.tag) else { return }
        treePresentation.order = order
        applyTreePresentation()
    }

    @objc func setTreeFolderGrouping(_ item: NSMenuItem) {
        guard let grouping = FileTreePresentation.FolderGrouping(rawValue: item.tag) else { return }
        treePresentation.grouping = grouping
        applyTreePresentation()
    }

    @objc func toggleOnlyOpenFolders() {
        treePresentation.onlyOpen.toggle()
        applyTreePresentation()
    }

    private func applyTreePresentation() {
        let preferences = UserDefaults.standard
        preferences.set(treePresentation.order.rawValue, forKey: "treeNameOrder")
        preferences.set(treePresentation.grouping.rawValue, forKey: "treeFolderGrouping")
        preferences.set(treePresentation.onlyOpen, forKey: "treeOnlyOpen")
        treeNeedsReload = true
        syncTree()
        refreshButtons()
    }

    func arrangeTreeEntries(_ entries: [TreeNode]) -> [TreeNode] {
        treePresentation.arranged(entries, name: { node in
            if let index = node.index, paths.indices.contains(index) { return paths[index].lastPathComponent }
            return node.title
        }, isLocked: { node in treeFolder(node).map(folderLocks.isLocked) ?? false })
    }

    func validateTreePresentationMenuItem(_ item: NSMenuItem) {
        switch item.action {
        case #selector(setTreeNameOrder(_:)): item.state = item.tag == treePresentation.order.rawValue ? .on : .off
        case #selector(setTreeFolderGrouping(_:)): item.state = item.tag == treePresentation.grouping.rawValue ? .on : .off
        case #selector(toggleOnlyOpenFolders): item.state = treePresentation.onlyOpen ? .on : .off
        default: break
        }
    }
}

func fileTreePresentationSelfTest() throws {
    enum Failure: Error { case expected(String) }
    func check(_ condition: Bool, _ label: String) throws { if !condition { throw Failure.expected(label) } }
    let folder2 = TreeNode("Tag 2")
    let folder10 = TreeNode("Tag 10")
    let file2 = TreeNode("Foto 2.jpg", 0)
    let file10 = TreeNode("Foto 10.jpg", 1)
    let initial = [folder10, folder2, file10, file2]
    let isLocked: (TreeNode) -> Bool = { $0 === folder2 }
    var style = FileTreePresentation()
    func shown() -> [String] { style.arranged(initial, name: \.title, isLocked: isLocked).map(\.title) }
    try check(shown() == initial.map(\.title), "initial order is intact")
    style.order = .ascending
    try check(shown() == [folder2, folder10, file2, file10].map(\.title), "natural ascending within siblings")
    style.order = .descending
    try check(shown() == initial.map(\.title), "natural descending within siblings")
    style.grouping = .lockedFirst
    try check(shown() == [folder2, folder10, file10, file2].map(\.title), "locked grouping does not reorder files")
    style.grouping = .openFirst
    try check(shown() == initial.map(\.title), "unlocked grouping")
    style.onlyOpen = true
    try check(shown() == [folder10, file10, file2].map(\.title), "independent lock filter")
    try check(initial[1] === folder2, "view leaves inputs unchanged")
    print("FILE TREE PRESENTATION PASS")
}
