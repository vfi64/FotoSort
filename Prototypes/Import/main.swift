import Foundation

func fsReport(_ de:String,_ en:String)->String { ProcessInfo.processInfo.environment["FOTOSORT_UI_LANGUAGE"] == "en" ? en : de }
import CryptoKit
import ImageIO
import AVFoundation
import Darwin


func diagnostic(_ message:String, file:String) {
 let fm=FileManager.default
 let dir=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FotoSort")
 do {
  try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
  let u=dir.appendingPathComponent(file)
  if !fm.fileExists(atPath:u.path) { _ = fm.createFile(atPath:u.path,contents:nil,attributes:[.posixPermissions:0o600]) }
  let h=try FileHandle(forWritingTo:u); defer {try? h.close()}; try h.seekToEnd()
  let line=ISO8601DateFormatter().string(from:Date())+" "+message.replacingOccurrences(of:"\n",with:" | ")+"\n"
  try h.write(contentsOf:Data(line.utf8))
 } catch {fputs("Diagnoseprotokoll nicht verfügbar\n",stderr)}
}

struct Failure: Error, CustomStringConvertible { let description: String; init(_ s:String){description=s} }
func require(_ b:Bool,_ s:String)throws { if !b {throw Failure(s)} }
let fm=FileManager.default
let extensions:Set<String>=["jpg","jpeg","heic","heif","nef","arw","dng","cr2","cr3","raf","orf","rw2","crw","nrw","sr2","srf","png","gif","webp","psd","mov","mp4","m4v","mpg","pdf","tif","tiff","bmp","mpeg","avi","mkv","webm","wmv","3gp"]
func identity(_ u:URL)throws -> String {
 var s=stat(); try require(lstat(u.path,&s)==0,"Pfad nicht verfügbar")
 return "\(s.st_dev):\(s.st_ino)"
}
func safeDirectory(_ u:URL)throws {
 let v=try u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]); try require(v.isDirectory==true && v.isSymbolicLink != true,"Unsicheres Verzeichnis")
}
func digest(_ u:URL, output:FileHandle?=nil)throws -> String {
 let h=try FileHandle(forReadingFrom:u); defer {try? h.close()}; var sha=SHA256()
 while let d=try h.read(upToCount:1024*1024), !d.isEmpty {sha.update(data:d); try output?.write(contentsOf:d)}
 return sha.finalize().map{String(format:"%02x",$0)}.joined()
}
func stamp(_ u:URL)throws -> String {
 let v=try u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]); try require(v.isRegularFile==true && v.isSymbolicLink != true,"Keine reguläre Datei")
 return try identity(u)+":\(v.fileSize ?? -1):\(v.contentModificationDate?.timeIntervalSince1970 ?? -1)"
}
struct Entry:Codable {let path:String; let stamp:String; let hash:String; let bytes:Int; let day:String; let provenance:String}
struct Plan:Codable {let source:String; let target:String; let sourceID:String; let targetID:String; let year:Int; let entries:[Entry]; let outside:Int; let ignored:Int}
func validDay(_ s:String)->String? {
 let f=DateFormatter(); f.locale=Locale(identifier:"en_US_POSIX"); f.calendar=Calendar(identifier:.gregorian); f.timeZone=TimeZone(secondsFromGMT:0); f.dateFormat="yyyy-MM-dd"; f.isLenient=false
 guard let d=f.date(from:s),f.string(from:d)==s else{return nil}; return s
}
func dateInfo(_ u:URL)->(String,String) {
 if let src=CGImageSourceCreateWithURL(u as CFURL,nil), let p=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any], let ex=p[kCGImagePropertyExifDictionary as String] as? [String:Any], let raw=ex[kCGImagePropertyExifDateTimeOriginal as String] as? String,raw.count>=10,let d=validDay(String(raw.prefix(10)).replacingOccurrences(of:":",with:"-")){return(d,"EXIF: lokale Aufnahmezeit; Offset nicht umgerechnet")}
 // Nur explizite lokale Kalenderdaten mit Offset übernehmen; UTC allein ist kein lokaler Tag.
 if ["mov","mp4","m4v","mpg"].contains(u.pathExtension.lowercased()) {
  let asset=AVURLAsset(url:u)
  for item in asset.metadata(forFormat:.quickTimeMetadata) where item.identifier == .quickTimeMetadataCreationDate {
   if let raw=item.stringValue, raw.count>=19, raw.range(of:"[+-][0-9]{2}:?[0-9]{2}$",options:.regularExpression) != nil, let d=validDay(String(raw.prefix(10))) {return(d,"QuickTime: expliziter lokaler Offset")}
  }
  if let raw=asset.creationDate?.stringValue, raw.count>=10, let d=validDay(String(raw.prefix(10))) {return(d,"Ersatzdatum: Video-Erstellungsdatum, Zeitzone ungeprüft")}
 }
 let name=u.lastPathComponent
 if let r=name.range(of:"(?<![0-9])[0-9]{2}-[0-9]{2}-20[0-9]{2}(?![0-9])",options:.regularExpression) {
  let a=name[r].split(separator:"-"); if a.count==3,let d=validDay("\(a[2])-\(a[1])-\(a[0])"), Int(a[0]) ?? 0 > 12 {return(d,"Ersatzdatum: Dateiname TT-MM-JJJJ, ungeprüft")}
 }
 if let r=name.range(of:"(?<![0-9])20[0-9]{2}[-_]?[0-9]{2}[-_]?[0-9]{2}(?![0-9])",options:.regularExpression){let n=name[r].filter{$0.isNumber}; if n.count==8 {let d=String(n.prefix(4))+"-"+String(n.dropFirst(4).prefix(2))+"-"+String(n.suffix(2)); if validDay(d) != nil{return(d,"Ersatzdatum: Dateiname, ungeprüft")}}}
 if let v=try? u.resourceValues(forKeys:[.contentModificationDateKey]),let date=v.contentModificationDate {
  let f=DateFormatter(); f.locale=Locale(identifier:"en_US_POSIX");f.calendar=Calendar(identifier:.gregorian);f.timeZone=TimeZone.current;f.dateFormat="yyyy-MM-dd"
  return(f.string(from:date),"Ersatzdatum: Änderungszeit, lokale Systemzeitzone, ungeprüft")
 }
 return("Datum_unbekannt","Keine verifizierte Aufnahmezeit")
}
func walk(_ root:URL)throws -> [URL] {
 try safeDirectory(root); var result=[URL]()
 for u in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey],options:[.skipsHiddenFiles]).sorted(by:{$0.path<$1.path}) {
 let v=try u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey]); if v.isSymbolicLink==true {continue}; if v.isDirectory==true {result += try walk(u)} else if v.isRegularFile==true {result.append(u)}
 }; return result
}
func roots(_ source:URL,_ target:URL)throws {
 try safeDirectory(source); try safeDirectory(target)
 let a=source.resolvingSymlinksInPath().path,b=target.resolvingSymlinksInPath().path
 try require(a != b && !a.hasPrefix(b+"/") && !b.hasPrefix(a+"/"),"Quelle und Ziel überschneiden sich")
}
func analyze(_ source:URL,_ target:URL,_ year:Int)throws -> Plan {
 try roots(source,target); try require((1900...2200).contains(year),"Ungültiges Jahr")
 var entries=[Entry](),outside=0,ignored=0
 for u in try walk(source) {if !extensions.contains(u.pathExtension.lowercased()){ignored+=1;continue}; let s=try stamp(u); let (d,p)=dateInfo(u); diagnostic("Analyse \(u.path) | \(d) | \(p)",file:"Import.log"); if d != "Datum_unbekannt" && !d.hasPrefix("\(year)-"){outside+=1}; let hash=try digest(u); try require(tryStamp(u)==s,"Quelle verändert"); let size=try u.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0; entries.append(Entry(path:u.path,stamp:s,hash:hash,bytes:size,day:d,provenance:p))}
 return Plan(source:source.path,target:target.path,sourceID:try identity(source),targetID:try identity(target),year:year,entries:entries,outside:outside,ignored:ignored)
}
func tryStamp(_ u:URL)->String? {try? stamp(u)}
func mkdir(_ u:URL)throws {if !fm.fileExists(atPath:u.path){try fm.createDirectory(at:u,withIntermediateDirectories:false)}; try safeDirectory(u)}
func save<T:Encodable>(_ x:T,_ u:URL)throws {let e=JSONEncoder(); e.outputFormatting=[.prettyPrinted,.sortedKeys]; try e.encode(x).write(to:u,options:.atomic)}
struct Event:Codable {let hash:String;let destination:String;let status:String;let temporary:String}
func recover(_ year:URL,_ journal:URL)throws {
 for r in try fm.contentsOfDirectory(at:journal,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles]) where r.pathExtension=="json" {
  _ = try stamp(r)
  let e=try JSONDecoder().decode(Event.self,from:Data(contentsOf:r))
  let t=URL(fileURLWithPath:e.temporary), d=URL(fileURLWithPath:e.destination)
  let id=r.deletingPathExtension().lastPathComponent
  try require(UUID(uuidString:id) != nil && t.lastPathComponent==".fotosort-\(id).part" && t.deletingLastPathComponent().deletingLastPathComponent().path==year.path,"Ungültiger Journalpfad")
  try safeDirectory(t.deletingLastPathComponent())
  try require(d.deletingLastPathComponent().path==t.deletingLastPathComponent().path,"Ungültiges Journalziel")
  if fm.fileExists(atPath:t.path) { _ = try stamp(t); try fm.removeItem(at:t) }
  if e.status != "complete" {try save(Event(hash:e.hash,destination:e.destination,status:"recovered",temporary:e.temporary),r)}
 }
}
func preserveDates(_ source:URL,_ target:URL)throws {
 let a=try fm.attributesOfItem(atPath:source.path)
 var dates:[FileAttributeKey:Any]=[:]
 for k in [FileAttributeKey.creationDate,.modificationDate] {if let d=a[k] as? Date {dates[k]=d}}
 do {try fm.setAttributes(dates,ofItemAtPath:target.path)
 let b=try fm.attributesOfItem(atPath:target.path)
 for (k,x) in dates {if let d=x as? Date,let actual=b[k] as? Date,abs(d.timeIntervalSince(actual))<0.001 {continue}; diagnostic("WARN Datumsattribut nicht exakt erhalten: \(k.rawValue) \(target.path)",file:"Import.log")}
 } catch {diagnostic("WARN Datumsattribute: \(error)",file:"Import.log")}
}

func execute(_ plan:Plan, stopAfter:Int?=nil)throws {
 let source=URL(fileURLWithPath:plan.source),target=URL(fileURLWithPath:plan.target)
 try roots(source,target); try require((try? identity(source))==plan.sourceID && (try? identity(target))==plan.targetID,"Datenträger/Verzeichnis gewechselt")
 let lock=target.appendingPathComponent(".fotosort-import.lock"); let fd=open(lock.path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600); try require(fd>=0,"Sperre nicht verfügbar"); defer{close(fd)}; try require(flock(fd,LOCK_EX|LOCK_NB)==0,"Import bereits aktiv")
 let year=target.appendingPathComponent(String(plan.year)); try mkdir(year)
 let journal=year.appendingPathComponent(".fotosort-journal"); try mkdir(journal)
 try recover(year,journal)
 var known=Set<String>(); for u in try walk(year) {if extensions.contains(u.pathExtension.lowercased()){known.insert(try digest(u))}}
 var done=0
 for e in plan.entries {
  try require((try? identity(source))==plan.sourceID && (try? identity(target))==plan.targetID,"Quelle/Ziel gewechselt")
  let u=URL(fileURLWithPath:e.path); try require(u.resolvingSymlinksInPath().path.hasPrefix(source.resolvingSymlinksInPath().path+"/") && tryStamp(u)==e.stamp,"Quelle verändert")
  if known.contains(e.hash){diagnostic("Duplikat \(e.path)",file:"Import.log");continue}
  try require(e.day=="Datum_unbekannt" || validDay(e.day) != nil,"Ungültiger Plantag")
  let day=year.appendingPathComponent(e.day=="Datum_unbekannt" ? e.day : (e.day.hasPrefix("\(plan.year)-") ? String(e.day.suffix(5)) : "Andere-Jahre")); try mkdir(day); try mkdir(day.appendingPathComponent("aussortiert"))
  let available=try target.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0; try require(available>=e.bytes,"Nicht genügend Speicherplatz")
  let id=UUID().uuidString; let temp=day.appendingPathComponent(".fotosort-\(id).part"); let record=journal.appendingPathComponent(id+".json")
  try save(Event(hash:e.hash,destination:temp.path,status:"intent",temporary:temp.path),record)
  let outfd=open(temp.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600); try require(outfd>=0,"Temporärdatei nicht erstellt")
  let h=FileHandle(fileDescriptor:outfd,closeOnDealloc:true); defer{try? h.close();try? fm.removeItem(at:temp)}
  if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"]=="partial" {try h.write(contentsOf:Data([1,2,3])); _exit(77)}
  let copied=try digest(u,output:h); try h.synchronize(); try h.close()
  let verified=try digest(temp); try require(copied==e.hash && verified==e.hash && tryStamp(u)==e.stamp,"Kopie oder Quelle verändert")
  try preserveDates(u,temp)
  let stem=u.deletingPathExtension().lastPathComponent, ext=u.pathExtension; var n=0
  while true {let name=n==0 ? u.lastPathComponent : "\(stem)_\(n).\(ext)"; let dest=day.appendingPathComponent(name)
   try save(Event(hash:e.hash,destination:dest.path,status:"verified",temporary:temp.path),record)
   if renamex_np(temp.path,dest.path,UInt32(RENAME_EXCL))==0 {if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"]=="published" {_exit(77)}; try save(Event(hash:e.hash,destination:dest.path,status:"complete",temporary:temp.path),record);break}
   try require(errno==EEXIST,"Exklusive Veröffentlichung fehlgeschlagen; Dateisystem nicht freigegeben");n+=1
  }
  diagnostic("Kopie verifiziert \(e.path)",file:"Import.log");known.insert(e.hash);done+=1; if let limit=stopAfter,done>=limit {throw Failure("Testabbruch")}
 }
 print(fsReport("Import: \(done) neue Dateien; übrige bereits vorhanden", "Import: \(done) new files; remaining files already present"))
}
func main()throws {
 let a=CommandLine.arguments
 if a.count==3 && a[1]=="survey" {
  var counts=[String:Int](), bytes=0, unknown=0, uncertain=0, ignored=0
  for u in try walk(URL(fileURLWithPath:a[2])) {
   if !extensions.contains(u.pathExtension.lowercased()){ignored+=1;continue}
   let (d,p)=dateInfo(u); bytes += (try u.resourceValues(forKeys:[.fileSizeKey])).fileSize ?? 0
   if d=="Datum_unbekannt" {unknown+=1} else {counts[String(d.prefix(4)),default:0]+=1}
   if p.hasPrefix("Ersatzdatum") {uncertain+=1}
   diagnostic("Inventar \(u.path) | \(d) | \(p)",file:"Import.log")
  }
  let obj:[String:Any]=["years":counts,"bytes":bytes,"unknown":unknown,"uncertain":uncertain,"ignored":ignored]
  print(String(decoding:try JSONSerialization.data(withJSONObject:obj),as:UTF8.self));return
 }
 if a.count==6 && a[1]=="analyze" {guard let year=Int(a[4]) else{throw Failure("Jahr")}; let p=try analyze(URL(fileURLWithPath:a[2]),URL(fileURLWithPath:a[3]),year); try save(p,URL(fileURLWithPath:a[5]));print(fsReport("Analyse: \(p.entries.count), davon andere Jahre: \(p.outside), ignoriert: \(p.ignored)", "Analysis: \(p.entries.count), other years: \(p.outside), ignored: \(p.ignored)"))}
 else if a.count==3 && a[1]=="execute" {let p=try JSONDecoder().decode(Plan.self,from:Data(contentsOf:URL(fileURLWithPath:a[2])));try execute(p)}
 else {throw Failure("analyze QUELLE ZIEL JAHR PLAN | execute PLAN")}
}
do {try main()} catch {fputs("Importfehler: \(error)\n",stderr);exit(1)}
