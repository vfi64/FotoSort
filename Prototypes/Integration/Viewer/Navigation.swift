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
    let areas: [Int: URL]

    init(paths: [URL], year: URL?, mode: Int, includes: (URL) -> Bool, isLocked: (URL) -> Bool,
         review: (URL) -> MediaReview = MediaReview.read, themes: Set<String> = locallyKnownThemes, captureTimes: [URL: Date] = [:]) {
        var byParent: [URL: URL] = [:]
        var areas: [Int: URL] = [:]
        let filter = ReviewFilter(rawValue: mode) ?? .all
        let records = paths.indices.compactMap { index -> (index: Int, area: URL, parent: URL, theme: Bool, state: Int, name: String, capture: Date?)? in
            let path = paths[index]
            guard includes(path) else { return nil }
            let flags = review(path)
            guard filter.contains(path, flags: flags) else { return nil }
            let state = ReviewStatus.forFile(path, flags: flags) == .rejected ? 1 : 0
            let parent = mediaDay(path)
            let area: URL
            if let cached = byParent[parent] {
                area = cached
            } else {
                area = navigationArea(path, year, themes: themes)
                byParent[parent] = area
            }
            areas[index] = area
            return (index, area, parent, themes.contains { workNameKey($0) == workNameKey(area.lastPathComponent) },
                    state, path.lastPathComponent, captureTimes[path])
        }
        let ordered = records.sorted { left, right in
            if left.theme != right.theme { return !left.theme }
            if left.area.lastPathComponent != right.area.lastPathComponent {
                return left.area.lastPathComponent < right.area.lastPathComponent
            }
            if left.area != right.area { return left.area.path < right.area.path }
            if left.state != right.state { return left.state > right.state }
            if left.parent != right.parent { return left.parent.path < right.parent.path }
            switch (left.capture, right.capture) {
            case let (a?, b?) where a != b: return a < b
            case (_?, nil): return true
            case (nil, _?): return false
            default: return left.name < right.name
            }
        }.map(\.index)
        let visible = ordered.filter { !isLocked(paths[$0]) }
        self.treeFiles = ordered
        self.visible = visible
        self.position = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($0.element, $0.offset) })
        self.areas = areas
    }
}

func orderedIndices(_ paths: [URL], _ mode: Int, year: URL? = nil) -> [Int] {
    ViewerNavigation(paths: paths, year: year, mode: mode, includes: { _ in true }, isLocked: { _ in false }).treeFiles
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

