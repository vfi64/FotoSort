import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

let originAttribute="local.fotosort.origin-day"
func savedOrigin(_ u:URL)->String? {
 var b=[UInt8](repeating:0,count:128)
 let n=b.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in getxattr(u.path,originAttribute,buffer.baseAddress!,128,0,XATTR_NOFOLLOW)}
 guard n>0,n<=128 else{return nil};return String(bytes:b.prefix(n),encoding:.utf8)
}
func storeOrigin(_ u:URL,_ day:String)throws {
 let b=Array(day.utf8);let rc=b.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in setxattr(u.path,originAttribute,buffer.baseAddress!,b.count,0,XATTR_NOFOLLOW)}
 guard rc==0,savedOrigin(u)==day else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
}

func comparisonPath(_ u:URL)->String {
 guard let p=realpath(u.path,nil) else{return u.standardizedFileURL.path};defer{free(p)}
 return String(cString:p)
}
func themeFile(_ u:URL,_ year:URL,themes: Set<String> = locallyKnownThemes)->Bool {
 let direct=u.deletingLastPathComponent()
 let parent=direct.lastPathComponent=="aussortiert" ? direct.deletingLastPathComponent() : direct
 return comparisonPath(parent.deletingLastPathComponent()) == comparisonPath(year) && yearFolderKind(parent, in: year, themes: themes) == .theme
}

func themeCandidate(_ u:URL,_ folder:URL,_ n:Int)->URL {
 if n==0 {return folder.appendingPathComponent(u.lastPathComponent)}
 let stem=u.deletingPathExtension().lastPathComponent
 return folder.appendingPathComponent(stem+"_"+String(n)+(u.pathExtension.isEmpty ? "":"."+u.pathExtension))
}

func safeSightRoot(_ day:URL,_ target:URL,_ source:URL)->Bool {
    safeWorkRoot(day, target, source, containingYear: false)
}

func safeWorkYear(_ year: URL, _ target: URL, _ source: URL) -> Bool {
    safeWorkRoot(year, target, source, containingYear: true)
}

private func safeWorkRoot(_ root: URL, _ target: URL, _ source: URL, containingYear: Bool) -> Bool {
    let d = root.standardizedFileURL, t = target.standardizedFileURL, s = source.standardizedFileURL
    guard let archive = workingArchiveLocation(s) else { return false }
    let b = t.path
    let parent = d.deletingLastPathComponent()
    let destination = containingYear ? parent : parent.deletingLastPathComponent()
    guard b != "/", destination.path == b else { return false }
    let year = containingYear ? d : parent
    let protectedWorkRoot = CapturePeriod.hasMarker(in: t) ? t : year
    guard !workingRootsOverlap(s, protectedWorkRoot),
          !workingRootsOverlap(archive.url, protectedWorkRoot) else { return false }
    for u in [d,t] {guard u.resolvingSymlinksInPath().path == u.path, let r=try? u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),r.isDirectory==true,r.isSymbolicLink != true else{return false}}
    return true
}
