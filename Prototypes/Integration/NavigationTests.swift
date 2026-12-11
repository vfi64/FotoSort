import Foundation
let themeKeys = ["k":"Kathrin","v":"Volker","s":"Schule","h":"Haus-und-Garten","c":"Cartoon","w":"Wir","e":"Enkel","f":"Familie"]

func safeSightRoot(_ day:URL,_ target:URL,_ source:URL)->Bool {
    let d=day.standardizedFileURL, t=target.standardizedFileURL, s=source.standardizedFileURL
    let a=s.path,b=t.path
    guard a != b, !a.hasPrefix(b+"/"), !b.hasPrefix(a+"/"), b != "/", d.deletingLastPathComponent().deletingLastPathComponent().path == b else{return false}
    for u in [d,t,s] {guard u.resolvingSymlinksInPath().path == u.path, let r=try? u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),r.isDirectory==true,r.isSymbolicLink != true else{return false}}
    return true
}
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
 if dx != dy {let tx=themeKeys.values.contains(dx),ty=themeKeys.values.contains(dy);if tx != ty {return !tx};return dx<dy};if sightState(x) != sightState(y){return sightState(x)>sightState(y)};return x.lastPathComponent<y.lastPathComponent
 }
}

let fm=FileManager.default
let rawBase=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at:rawBase,withIntermediateDirectories:true)
let base=canonicalExisting(rawBase)!
func check(_ condition:Bool,_ name:String) {
 print("\(condition ? "PASS" : "FAIL"): \(name)")
 if !condition { exit(1) }
}
print("Testbasis: \(base.path)")
let s=base.appendingPathComponent("source"),t=base.appendingPathComponent("arbitrary target"),d=t.appendingPathComponent("2018/02-06")
try fm.createDirectory(at:s,withIntermediateDirectories:true);try fm.createDirectory(at:d,withIntermediateDirectories:true)
defer {try? fm.removeItem(at:base)}
check(safeSightRoot(d,t,s), "T01: safeSightRoot(d,t,s)");check(!safeSightRoot(d,t,t), "T02: !safeSightRoot(d,t,t)");check(!safeSightRoot(d,base,s), "T03: !safeSightRoot(d,base,s)");check(!safeSightRoot(d,s,t), "T04: !safeSightRoot(d,s,t)")
let link=t.appendingPathComponent("2018/02-07");try fm.createSymbolicLink(at:link,withDestinationURL:s);check(!safeSightRoot(link,t,s), "T05: !safeSightRoot(link,t,s)")
for (code,expected) in [(126,"back"),(125,"next"),(49,"switchState")] {check(navCommand(UInt16(code),false,false,false)==expected, "T06: navCommand(UInt16(code),false,false,false)==expected")}
check(navCommand(49,true,false,false)=="switchState", "T07: navCommand(49,true,false,false)==\"back\"");check(navCommand(125,false,true,false)=="last", "T08: navCommand(125,false,true,false)==\"last\"");check(navCommand(126,false,false,true)=="back10", "T09: navCommand(126,false,false,true)==\"back10\"")
print("PASS: Navigation und Zielpfadschutz")

func sightState(_ url:URL)->Int { url.deletingLastPathComponent().lastPathComponent == "aussortiert" ? 2 : 1 }

check(sightState(URL(fileURLWithPath:"/tmp/2018/02-06/a.jpg")) == 1, "T10: sightState(URL(fileURLWithPath:\"/tmp/2018/02-06/a.jpg\")) == 1")
check(sightState(URL(fileURLWithPath:"/tmp/2018/02-06/aussortiert/a.jpg")) == 2, "T11: sightState(URL(fileURLWithPath:\"/tmp/2018/02-06/aussortiert/a.jpg\")) == 2")
print("PASS: Zweifarbiger Status aus Dateipfad")

func mediaDay(_ u:URL)->URL { let p=u.deletingLastPathComponent(); return p.lastPathComponent == "aussortiert" ? p.deletingLastPathComponent() : p }
func canonicalExisting(_ u:URL)->URL? {
 guard let p=realpath(u.path,nil) else{return nil};defer{free(p)}
 return URL(fileURLWithPath:String(cString:p)).standardizedFileURL
}
func yearMedia(_ input:URL)throws->[URL] {
 guard let root=canonicalExisting(input) else{return []}
 guard let original=try? input.resourceValues(forKeys:[.isSymbolicLinkKey]), original.isSymbolicLink != true else{return []}
 let fm=FileManager.default
 let keys:Set<URLResourceKey>=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey]
 func safe(_ u:URL,_ directory:Bool)->Bool {
  let fresh=URL(fileURLWithPath:u.path).standardizedFileURL
  guard let attrs=try? fm.attributesOfItem(atPath:fresh.path), let kind=attrs[.type] as? FileAttributeType, kind == (directory ? .typeDirectory : .typeRegular), canonicalExisting(fresh)?.path == fresh.path else{return false}
  return true
 }
 guard safe(root,true) else{return []}
 let ext:Set<String>=["jpg","jpeg","heic","heif","nef","arw","dng","cr2","cr3","raf","orf","rw2","crw","nrw","sr2","srf","png","gif","webp","psd","mov","mp4","m4v","mpg","pdf","tif","tiff","bmp","mpeg","avi","mkv","webm","wmv","3gp"]
 var result=[URL]()
 for day in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles).sorted(by:{$0.lastPathComponent<$1.lastPathComponent}) where safe(day,true) && (day.lastPathComponent=="Andere-Jahre" || day.lastPathComponent=="Datum_unbekannt" || day.lastPathComponent.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression) != nil || ["Kathrin","Volker","Schule","Haus-und-Garten","Cartoon","Wir","Enkel","Familie"].contains(day.lastPathComponent)) {
  var files=try fm.contentsOfDirectory(at:day,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
  let red=day.appendingPathComponent("aussortiert");if !["Kathrin","Volker","Schule","Haus-und-Garten","Cartoon","Wir","Enkel","Familie"].contains(day.lastPathComponent) && safe(red,true){files += try fm.contentsOfDirectory(at:red,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)}
  result += files.filter{safe($0,false) && ext.contains($0.pathExtension.lowercased())}.sorted{ $0.lastPathComponent == $1.lastPathComponent ? $0.path<$1.path : $0.lastPathComponent<$1.lastPathComponent }
 }
 return result
}

let d2=t.appendingPathComponent("2018/02-08");try fm.createDirectory(at:d2,withIntermediateDirectories:true);let red=d.appendingPathComponent("aussortiert");try fm.createDirectory(at:red,withIntermediateDirectories:true);for f in [d.appendingPathComponent("a.jpg"),red.appendingPathComponent("b.jpg"),d2.appendingPathComponent("c.jpg"),s.appendingPathComponent("outside.jpg")] {try Data([1]).write(to:f)}
try fm.createSymbolicLink(at:d.appendingPathComponent("foreign.jpg"),withDestinationURL:s.appendingPathComponent("outside.jpg"))
let list=try yearMedia(t.appendingPathComponent("2018"));print("Soll: a.jpg, b.jpg, c.jpg");print("Ist: \(list.map{$0.path})");for u in [t.appendingPathComponent("2018"),d,red,d2] {print("Pfad: \(u.path) kanonisch: \(u.resolvingSymlinksInPath().path) Inhalt: \((try? fm.contentsOfDirectory(atPath:u.path)) ?? [])")};check(list.map{$0.lastPathComponent}==["a.jpg","b.jpg","c.jpg"], "T12: list.map{$0.lastPathComponent}==[\"a.jpg\",\"b.jpg\",\"c.jpg\"]");check(mediaDay(list[1]).resolvingSymlinksInPath().path==d.resolvingSymlinksInPath().path, "T13: mediaDay(list[1]).resolvingSymlinksInPath().path==d.resolvingSymlinksInPath().path");print("PASS: Jahresliste, Tagesgrenzen und Ausschluss fremder Pfade")
let other=d.deletingLastPathComponent().appendingPathComponent("Andere-Jahre")
try fm.createDirectory(at:other.appendingPathComponent("aussortiert"),withIntermediateDirectories:true)
let otherFile=other.appendingPathComponent("foreign-year.jpg")
let otherRed=other.appendingPathComponent("aussortiert/rejected.jpg")
try Data([1]).write(to:otherFile);try Data([2]).write(to:otherRed)
let otherList=try yearMedia(d.deletingLastPathComponent())
check(otherList.contains(where:{$0.lastPathComponent=="foreign-year.jpg"}) && otherList.contains(where:{$0.lastPathComponent=="rejected.jpg"}),"Andere-Jahre: beide Sichtungszustände")


check(orderedIndices([red.appendingPathComponent("a.jpg"),d.appendingPathComponent("z.jpg"),d2.appendingPathComponent("c.jpg")],0)==[0,1,2],"T14: Baumreihenfolge rot vor grün")
check(navCommand(123,false,false,false)==nil && navCommand(124,false,false,false)==nil,"T15: keine alten Sichtungstasten")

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
check(nextBeforeMove([2,0,1],0)==1,"T16: bisheriger Nachfolger")
check(nextBeforeMove([2,0,1],1)==nil,"T17: Jahresende")
check(nextBeforeMove([2,0,1],2)==0,"T18: erster Nachfolger")
let before=[d.appendingPathComponent("a.jpg"),d.appendingPathComponent("z.jpg"),d2.appendingPathComponent("c.jpg")]
let successor=nextBeforeMove(orderedIndices(before,0),0)
var after=before;after[0]=red.appendingPathComponent("a.jpg")
check(successor==1 && orderedIndices(after,0).contains(successor!),"T19: Nachfolger bleibt nach Verschieben erhalten")
check(nextBeforeMove(orderedIndices(before,0),1)==2,"T20: Tagesgrenze")


func comparisonPath(_ u:URL)->String {
 guard let p=realpath(u.path,nil) else{return u.standardizedFileURL.path};defer{free(p)}
 return String(cString:p)
}
func themeFile(_ u:URL,_ year:URL)->Bool {
 let parent=u.deletingLastPathComponent()
 return comparisonPath(parent.deletingLastPathComponent()) == comparisonPath(year) && themeKeys.values.contains(parent.lastPathComponent)
}

func themeCandidate(_ u:URL,_ folder:URL,_ n:Int)->URL {
 if n==0 {return folder.appendingPathComponent(u.lastPathComponent)}
 let stem=u.deletingPathExtension().lastPathComponent
 return folder.appendingPathComponent(stem+"_"+String(n)+(u.pathExtension.isEmpty ? "":"."+u.pathExtension))
}

let themeTarget=URL(fileURLWithPath:"/tmp/FotoSort-target")
let themeYear=themeTarget.appendingPathComponent("2018")
let themeFolder=themeYear.appendingPathComponent("Kathrin")
let themeOriginal=themeTarget.appendingPathComponent("2018/02-06/a.jpg")
precondition(themeKeys.count==8 && themeKeys["k"]=="Kathrin")
precondition(themeFile(themeFolder.appendingPathComponent("a.jpg"),themeYear))
precondition(!themeFile(themeOriginal,themeYear))
precondition(!themeFile(URL(fileURLWithPath:"/tmp/other/Kathrin/a.jpg"),themeYear))
precondition(themeCandidate(themeOriginal,themeFolder,1).lastPathComponent=="a_1.jpg")
precondition(!themeFile(themeTarget.appendingPathComponent("Kathrin/a.jpg"),themeYear))
precondition(!themeFile(themeTarget.appendingPathComponent("2019/Kathrin/a.jpg"),themeYear))
for name in themeKeys.values { precondition(themeFile(themeYear.appendingPathComponent(name).appendingPathComponent("a.jpg"),themeYear)) }
print("PASS: Themenpfade, Jahresgrenzen und Kollisionsnamen")

let yr=t.appendingPathComponent("2018"), cat=yr.appendingPathComponent("Familie"), empty=yr.appendingPathComponent("Wir")
try fm.createDirectory(at:cat,withIntermediateDirectories:false);try fm.createDirectory(at:empty,withIntermediateDirectories:false)
let themed=cat.appendingPathComponent("family.jpg");try Data([2]).write(to:themed)
let all=try yearMedia(yr)
print("Themen Soll: \(themed.path); Ist: \(all.map{$0.path})")
check(all.contains(where:{comparisonPath($0)==comparisonPath(themed)}),"T21: Themenmedium beim Start")
let commonOrder=orderedIndices(all,0)
let expectedCommon=[d.appendingPathComponent("a.jpg"),red.appendingPathComponent("b.jpg"),d2.appendingPathComponent("c.jpg"),otherFile,otherRed,themed]
check(commonOrder.count==expectedCommon.count && Set(commonOrder.map{comparisonPath(all[$0])})==Set(expectedCommon.map{comparisonPath($0)}),"T22: Gemeinsame Navigation")
check(orderedIndices(all,0).last.map{comparisonPath(all[$0])}==comparisonPath(themed),"T23: Themenmedium erreichbar")
check(!all.contains{mediaDay($0).lastPathComponent=="Wir"},"T24: Leeres Thema")
check(orderedIndices(all,0).last.map{comparisonPath(all[$0])}==comparisonPath(themed),"T25: Themen nach Tagen")

check(rmdir(cat.path) != 0,"T26: Nichtleeres Thema bleibt")
check(rmdir(empty.path) == 0,"T27: Leeres Thema entfernen")
let restored=d.appendingPathComponent("family.jpg")
try fm.moveItem(at:themed,to:restored)
check(rmdir(cat.path)==0,"T28: Thema nach Rückverschieben leer")
try fm.createDirectory(at:cat,withIntermediateDirectories:false)
try fm.moveItem(at:restored,to:themed)
check(try yearMedia(yr).contains(where:{comparisonPath($0)==comparisonPath(themed)}),"T29: Thema erneut anlegen und erfassen")

let alias=base.appendingPathComponent("alias-year")
try fm.createSymbolicLink(at:alias,withDestinationURL:yr)
check(comparisonPath(alias)==comparisonPath(yr),"T30: kanonischer Vergleich bei Pfadalias")
check(themeFile(themed,alias),"T31: Themenklassifikation bei Pfadalias")
check(try yearMedia(alias).isEmpty,"T32: symbolischer Jahresordner bleibt ausgeschlossen")

let mixed=[yr.appendingPathComponent("Schule/b.jpg"),themed,yr.appendingPathComponent("02-06/a.jpg"),yr.appendingPathComponent("Familie/z.jpg"),yr.appendingPathComponent("03-01/a.jpg")]
let order=orderedIndices(mixed,0)
check(order == [2,4,1,3,0],"T33: Gemeinsame Baumreihenfolge")
check(nextBeforeMove(order,4)==1 && nextBeforeMove(order,3)==0,"T34: Übergänge per Weiter")
check(directoryStep(mixed,order,4,1)==1 && directoryStep(mixed,order,1,-1)==4,"T35: Tages-Themen-Grenze")
check(directoryStep(mixed,order,3,1)==0 && directoryStep(mixed,order,0,-1)==1,"T36: Themenwechsel")
check(directoryStep(mixed,order,0,1)==nil && directoryStep(mixed,order,2,-1)==nil,"T37: Grenzen")
