import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

func navCommand(_ code:UInt16,_ sh:Bool,_ cmd:Bool,_ ctrl:Bool)->String? {
 switch code {
 case 126:return ctrl ? "back10":cmd ? "first":sh ? "up":"back"
 case 125:return ctrl ? "forward10":cmd ? "last":sh ? "down":"next"
 case 123:return sh ? "left":nil
 case 124:return sh ? "right":nil
 case 49:return !cmd && !ctrl ? "switchState":nil
 default:return nil
 }
}
func navigationArea(_ path: URL, _ year: URL?, themes: Set<String>) -> URL {
    year.flatMap { captureDayFolder(path, in: $0, themes: themes) ?? workingArea(path, in: $0) } ?? mediaDay(path)
}

struct ViewerNavigation {
    let treeFiles: [Int]
    let visible: [Int]
    let position: [Int: Int]
    let root: TreeNode
    let nodes: [Int: TreeNode]

    init(paths: [URL], year: URL?, mode: Int, includes: (URL) -> Bool, isLocked: (URL) -> Bool,
         review: (URL) -> MediaReview = MediaReview.read, themes: Set<String> = locallyKnownThemes,
         captureTimes: [URL: Date] = [:], presentation: FileTreePresentation = FileTreePresentation(),
         groups: DayGroups = DayGroups(), lockedFolder: (URL) -> Bool = { _ in false },
         classify: ((URL, URL) -> FolderRowKind?)? = nil,
         omitEmptyFolders: Bool = false,
         populate: ((_ folderNode: (URL) -> TreeNode) -> Void) = { _ in }) {
        let root = TreeNode(year?.lastPathComponent ?? "Fotojahr", kind: .year)
        let rootPath = year.map(comparisonPath)
        var folders = [String: TreeNode]()
        func node(for folder: URL) -> TreeNode {
            let inputPath = folder.path
            if let cached = folders[inputPath] { return cached }
            let path = comparisonPath(folder)
            if let cached = folders[path] {
                folders[inputPath] = cached
                return cached
            }
            if path == rootPath { return root }
            let parent = folder.deletingLastPathComponent()
            let parentPath = comparisonPath(parent)
            let top = rootPath.map { root in
                parentPath == root || parentPath == path || !path.hasPrefix(root + "/")
            } ?? true
            let kind: FolderRowKind?
            if let year, let classify {
                kind = classify(folder, year)
            } else if let year, top {
                switch yearFolderKind(folder, in: year, themes: themes) {
                case .theme: kind = .theme
                case .system: kind = .system
                case .day: kind = .day
                case .period: kind = .period
                }
            } else { kind = nil }
            let branch = TreeNode(folder.lastPathComponent, folder: folder, kind: kind)
            if kind == .theme { branch.displayTitle = themeDisplayName(folder.lastPathComponent) }
            if let year, kind == .day { branch.sortDate = dateKey(branch.title, year: year.lastPathComponent) }
            folders[path] = branch
            folders[inputPath] = branch
            let owner = top ? root : node(for: parent)
            if branch.title == "aussortiert" { owner.children.insert(branch, at: 0) }
            else { owner.children.append(branch) }
            return branch
        }

        let filter = ReviewFilter(rawValue: mode) ?? .all
        var locked = Set<Int>()
        for i in paths.indices where includes(paths[i]) {
            let path = paths[i]
            let flags = review(path)
            guard filter.contains(path, flags: flags) else { continue }
            if isLocked(path) { locked.insert(i) }
            let file = TreeNode(ReviewStatus.forFile(path, flags: flags).symbol + " " + path.lastPathComponent, i, file: path)
            node(for: path.deletingLastPathComponent()).children.append(file)
        }
        populate(node)
        // Keep locked media in the traversal until we know their nearest unlocked neighbour.
        var style = presentation
        style.onlyOpen = false
        func lockedRow(_ node: TreeNode) -> Bool { node.folder.map(lockedFolder) ?? false }
        func arrange(_ entries: [TreeNode]) -> [TreeNode] {
            style.arranged(entries, name: { node in
                node.index.map { paths[$0].lastPathComponent } ?? (node.kind == .theme ? node.displayTitle : node.title)
            }, isLocked: lockedRow)
        }
        func siblingOrder(_ left: TreeNode, _ right: TreeNode) -> Bool {
            guard let l = left.index, let r = right.index else {
                if left.index != nil || right.index != nil { return left.index == nil }
                if (left.title == "aussortiert") != (right.title == "aussortiert") { return left.title == "aussortiert" }
                return left.title < right.title
            }
            switch (captureTimes[paths[l]], captureTimes[paths[r]]) {
            case let (a?, b?) where a != b: return a < b
            case (_?, nil): return true
            case (nil, _?): return false
            default: return paths[l].lastPathComponent < paths[r].lastPathComponent
            }
        }
        root.children.sort { $0.title < $1.title }
        root.children = groups.arranged(orderedYearRows(root.children, arrange: arrange))
        var ordered = [Int]()
        var nodes = [Int: TreeNode]()
        func visit(_ parent: TreeNode) {
            if parent !== root && parent.group == nil {
                parent.children = arrange(parent.children.sorted(by: siblingOrder))
            }
            parent.children = parent.children.filter { child in
                child.parent = parent
                if let i = child.index {
                    ordered.append(i)
                    if locked.contains(i) { return false }
                    nodes[i] = child
                } else {
                    let countBefore = ordered.count
                    visit(child)
                    if omitEmptyFolders && ordered.count == countBefore { return false }
                    if presentation.onlyOpen && lockedRow(child) { return false }
                }
                return true
            }
        }
        visit(root)
        if !root.children.contains(where: { $0.kind == .theme }) {
            root.children.removeAll { $0.kind == .separator }
        }
        let visible = ordered.filter { !locked.contains($0) }
        self.root = root
        self.nodes = nodes
        self.treeFiles = ordered
        self.visible = visible
        self.position = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($0.element, $0.offset) })
    }
}

func orderedIndices(_ paths: [URL], _ mode: Int, year: URL? = nil) -> [Int] {
    ViewerNavigation(paths: paths, year: year ?? paths.first.map { mediaDay($0).deletingLastPathComponent() }, mode: mode, includes: { _ in true }, isLocked: { _ in false }).treeFiles
}

func directoryStep(_ paths:[URL],_ list:[Int],_ current:Int,_ delta:Int,year:URL?=nil, themes: Set<String> = locallyKnownThemes)->Int? {
 guard let pos=list.firstIndex(of:current) else{return nil}
 let days=list.map{navigationArea(paths[$0],year,themes:themes).path};var unique=[String]()
 for d in days where unique.last != d {unique.append(d)}
 guard let p=unique.firstIndex(of:days[pos]),unique.indices.contains(p+delta),let i=days.firstIndex(of:unique[p+delta]) else{return nil}
 return list[i]
}

func nextBeforeMove(_ list:[Int],_ current:Int)->Int? {
 guard let pos=list.firstIndex(of:current),list.indices.contains(pos+1) else{return nil};return list[pos+1]
}

