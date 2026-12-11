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
func orderedIndices(_ paths:[URL],_ mode:Int)->[Int] {
 paths.indices.filter{mode==0 || sightState(paths[$0])==mode}.sorted { a,b in
 let x=paths[a],y=paths[b],dx=mediaDay(x).lastPathComponent,dy=mediaDay(y).lastPathComponent
 if dx != dy {let tx=knownThemes.contains(dx),ty=knownThemes.contains(dy);if tx != ty {return !tx};return dx<dy};if sightState(x) != sightState(y){return sightState(x)>sightState(y)};return x.lastPathComponent<y.lastPathComponent
 }
}

func directoryStep(_ paths:[URL],_ list:[Int],_ current:Int,_ delta:Int)->Int? {
 guard let pos=list.firstIndex(of:current) else{return nil}
 let days=list.map{mediaDay(paths[$0]).path};var unique=[String]()
 for d in days where unique.last != d {unique.append(d)}
 guard let p=unique.firstIndex(of:days[pos]),unique.indices.contains(p+delta),let i=days.firstIndex(of:unique[p+delta]) else{return nil}
 return list[i]
}

func nextBeforeMove(_ list:[Int],_ current:Int)->Int? {
 guard let pos=list.firstIndex(of:current),list.indices.contains(pos+1) else{return nil};return list[pos+1]
}

