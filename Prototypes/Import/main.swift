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
 while let d=try h.read(upToCount:1024*1024), !d.isEmpty {
  ImportProgress.bytesRead += d.count
  try ImportProgress.pulse()
  sha.update(data:d); try output?.write(contentsOf:d)
 }
 return sha.finalize().map{String(format:"%02x",$0)}.joined()
}
func stamp(_ u:URL)throws -> String {
 let v=try u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]); try require(v.isRegularFile==true && v.isSymbolicLink != true,"Keine reguläre Datei")
 return try identity(u)+":\(v.fileSize ?? -1):\(v.contentModificationDate?.timeIntervalSince1970 ?? -1)"
}
struct Entry:Codable {let path:String; let stamp:String; let hash:String; let bytes:Int; let day:String; let provenance:String}
struct Plan: Codable {
 let source: String; let target: String; let sourceID: String; let targetID: String
 let year: Int?; let period: CapturePeriod?
 let entries: [Entry]; let outside: Int; let ignored: Int; let undated: Int?
}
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
 try ImportProgress.pulse(); try safeDirectory(root); var result=[URL]()
 for u in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey],options:[.skipsHiddenFiles]).sorted(by:{$0.path<$1.path}) {
 try ImportProgress.pulse(); let v=try u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey]); if v.isSymbolicLink==true {continue}; if v.isDirectory==true {result += try walk(u)} else if v.isRegularFile==true {result.append(u)}
 }; return result
}
func roots(_ source: URL, _ target: URL, year: Int? = nil) throws {
 try safeDirectory(source)
 try safeDirectory(target)
 let root = year.map { target.appendingPathComponent(String($0), isDirectory: true) } ?? target
 if fm.fileExists(atPath: root.path) { try safeDirectory(root) }
 let canonicalSource = source.resolvingSymlinksInPath()
 let canonicalRoot = root.resolvingSymlinksInPath()
 try require(target.resolvingSymlinksInPath().path != "/" &&
             !workingRootsOverlap(canonicalSource, canonicalRoot), "Quelle und Ziel überschneiden sich")
 if let protected = ProcessInfo.processInfo.environment["FOTOSORT_PROTECTED_SOURCES"] {
  let sources = try JSONDecoder().decode([String].self, from: Data(protected.utf8))
  for path in sources {
   try require(path.hasPrefix("/"), "Ungültiger Quellpfad")
   let location = workingArchiveLocation(URL(fileURLWithPath: path, isDirectory: true))
   try require(location.map { !workingRootsOverlap($0.url, canonicalRoot) } ?? false,
               "Quelle und Ziel überschneiden sich")
  }
 }
}
func analyze(_ source:URL,_ target:URL,_ year:Int)throws -> Plan {
 try require((1900...2200).contains(year),"Ungültiges Jahr")
 try roots(source,target,year:year)
 let entries = try scanSource(source)
 let outside = entries.filter { $0.day != "Datum_unbekannt" && !$0.day.hasPrefix("\(year)-") }.count
 let ignored = ImportProgress.ignored
 return Plan(source:source.path,target:target.path,sourceID:try identity(source),targetID:try identity(target),year:year,period:nil,entries:entries,outside:outside,ignored:ignored,undated:nil)
}
func analyzePeriod(_ source: URL, _ target: URL, _ period: CapturePeriod) throws -> Plan {
 try roots(source, target)
 let sourceID = try identity(source), targetID = try identity(target)
 let scanned = try scanSource(source, period: period)
 let entries = scanned.filter { CapturePeriod.validDate($0.day) && period.contains($0.day) }
 let undated = scanned.filter { !CapturePeriod.validDate($0.day) }.count
 let outside = scanned.count - entries.count - undated
 let ignored = ImportProgress.ignored
 try require((try? identity(source)) == sourceID && (try? identity(target)) == targetID, "Quelle/Ziel gewechselt")
 return Plan(source: source.path, target: target.path, sourceID: sourceID, targetID: targetID, year: nil, period: period,
             entries: entries, outside: outside, ignored: ignored, undated: undated)
}

func scanSource(_ source: URL, period: CapturePeriod? = nil) throws -> [Entry] {
 let files = try walk(source)
 let media = files.filter { extensions.contains($0.pathExtension.lowercased()) }
 ImportProgress.ignored = files.count - media.count
 try ImportProgress.stage("checking", total: media.count)
 var cache = ImportFingerprintCache(root: source, scope: "source")
 defer { cache.save() }
 let entries = try media.map { url in
  let original = try stamp(url)
  let entry = try cache.entry(url, stamp: original, period: period)
  if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"] == "after-first-cache-record" { _exit(77) }
  try ImportProgress.advance()
  return entry
 }
 return entries
}

func tryStamp(_ u:URL)->String? {try? stamp(u)}
func mkdir(_ u:URL)throws {if !fm.fileExists(atPath:u.path){try fm.createDirectory(at:u,withIntermediateDirectories:false)}; try safeDirectory(u)}
func save<T:Encodable>(_ x:T,_ u:URL)throws {let e=JSONEncoder(); e.outputFormatting=[.prettyPrinted,.sortedKeys]; try e.encode(x).write(to:u,options:.atomic)}
struct Event:Codable {let hash:String;let destination:String;let status:String;let temporary:String}
func recover(_ year:URL,_ journal:URL,themes: Set<String>, readOnly: Bool = false)throws -> Set<String> {
 var completed = Set<String>()
 for r in try fm.contentsOfDirectory(at:journal,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles]) where r.pathExtension=="json" {
  _ = try stamp(r)
  let e=try JSONDecoder().decode(Event.self,from:Data(contentsOf:r))
  let t=URL(fileURLWithPath:e.temporary), d=URL(fileURLWithPath:e.destination)
  let id = r.deletingPathExtension().lastPathComponent
  let folder = t.deletingLastPathComponent()
  let parent = folder.deletingLastPathComponent()
  let dayName = dateKey(folder.lastPathComponent, year: year.lastPathComponent)
  let dated = dayName != nil
  let direct = parent.path == year.path
  let grouped = dated && parent.deletingLastPathComponent().path == year.path &&
      !isSystemYearFolder(parent.lastPathComponent) && parent.lastPathComponent != "aussortiert" &&
      !parent.lastPathComponent.hasPrefix(".")
  // Historical records are only read for their digest. Their old paths never drive file operations.
  let historicalRootMatches = parent.lastPathComponent == year.lastPathComponent ||
      (dated && parent.deletingLastPathComponent().lastPathComponent == year.lastPathComponent &&
       !isSystemYearFolder(parent.lastPathComponent) && parent.lastPathComponent != "aussortiert" &&
       !parent.lastPathComponent.hasPrefix("."))
  let historical = e.status == "complete" && historicalRootMatches &&
      e.temporary.hasPrefix("/") && e.destination.hasPrefix("/") &&
      e.hash.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil
  try require(UUID(uuidString:id) != nil && t.lastPathComponent==".fotosort-\(id).part" &&
              (direct || grouped || historical), "Ungültiger Journalpfad: " + r.lastPathComponent)
  try require(d.deletingLastPathComponent().path == folder.path, "Ungültiges Journalziel")
  // Completed imports are historical records. The viewer can move their days.
  if e.status == "complete" {
   completed.insert(e.hash)
   continue
  }
  if readOnly || e.status == "recovered" { continue }
  var candidates = [folder]
  if let dayName {
   candidates += (directDayLocations(in: year, themes: themes)[dayName] ?? []) +
       (groupedDayLocations(in: year, themes: themes)[dayName] ?? [])
  }
  var seen = Set<String>()
  let partials = candidates.filter { seen.insert($0.path).inserted }.map { $0.appendingPathComponent(t.lastPathComponent) }.filter { candidate in
   var info = stat()
   return lstat(candidate.path, &info) == 0
  }
  try require(partials.count <= 1, "Importjournal verweist auf mehrere Teildateien")
  if let partial = partials.first {
   try safeDirectory(partial.deletingLastPathComponent())
   _ = try stamp(partial)
   try fm.removeItem(at: partial)
  }
  try save(Event(hash:e.hash,destination:e.destination,status:"recovered",temporary:e.temporary),r)
 }
 return completed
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
 try roots(source,target,year:plan.year); try require((try? identity(source))==plan.sourceID && (try? identity(target))==plan.targetID,"Datenträger/Verzeichnis gewechselt")
 if let period = plan.period {
  try require(plan.year == nil && !plan.entries.isEmpty && plan.entries.allSatisfy { period.contains($0.day) }, "Ungültiger Plantag für Zeitraumprojekt")
 }
 let lock=target.appendingPathComponent(".fotosort-import.lock"); let fd=open(lock.path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600); try require(fd>=0,"Sperre nicht verfügbar"); defer{close(fd)}; try require(flock(fd,LOCK_EX|LOCK_NB)==0,"Import bereits aktiv")
 let years: [Int: URL]
 if let period = plan.period, plan.year == nil {
  try period.attach(to: target)
  let requested = Set(plan.entries.compactMap { Int($0.day.prefix(4)) })
  var directories: [Int: URL] = [:]
  for number in period.years {
   let folder = target.appendingPathComponent(String(number))
   if requested.contains(number) { try mkdir(folder); directories[number] = folder }
   else if fm.fileExists(atPath: folder.path) { try safeDirectory(folder); directories[number] = folder }
  }
  years = directories
 } else if let selectedYear = plan.year, plan.period == nil {
  try require((1900...2200).contains(selectedYear), "Ungültiges Jahr")
  let folder = target.appendingPathComponent(String(selectedYear)); try mkdir(folder)
  try mkdir(folder.appendingPathComponent(".fotosort-journal"))
  years = [selectedYear: folder]
 } else { throw Failure("Ungültiger Importmodus") }
 let legacyThemes = importerThemeNames()
 let themesByYear = try years.mapValues { try PhotoYearProject.read(in: $0)?.themes ?? legacyThemes }
 var ledger = try targetLedger(years, themes: themesByYear, period: plan.period, readOnly: false)
 let total = Set(plan.entries.filter { ledger.status(of: $0.hash) == .new }.map(\.hash)).count
 try ImportProgress.stage("copying", total: total)
 let groupedDays = Dictionary(uniqueKeysWithValues: years.map { (number, folder) in
  (number, groupedDayLocations(in: folder, themes: themesByYear[number] ?? legacyThemes))
 })
 let directDays = Dictionary(uniqueKeysWithValues: years.map { (number, folder) in
  (number, directDayLocations(in: folder, themes: themesByYear[number] ?? legacyThemes))
 })
 func destination(for entry: Entry) throws -> (year: URL, day: URL) {
  guard let number = plan.year ?? Int(entry.day.prefix(4)), let year = years[number] else {
   throw Failure("Ungültiges Zieljahr")
  }
  if plan.period == nil {
   if entry.day == "Datum_unbekannt" { return (year, year.appendingPathComponent(entry.day)) }
   if !entry.day.hasPrefix("\(number)-") { return (year, year.appendingPathComponent("Andere-Jahre")) }
  }
  let name = String(entry.day.suffix(5))
  let direct = year.appendingPathComponent(name, isDirectory: true)
  var info = stat()
  if lstat(direct.path, &info) == 0 { try safeDirectory(direct); return (year, direct) }
  let top = directDays[number]?[name] ?? []
  let matching = top.isEmpty ? groupedDays[number]?[name] ?? [] : top
  try require(matching.count <= 1, fsReport("Aufnahmetag ist mehreren Ordnern zugeordnet: ", "Capture day belongs to multiple folders: ") + entry.day)
  return (year, matching.first ?? direct)
 }
 var destinations: [String: (year: URL, day: URL)] = [:]
 for entry in plan.entries where ledger.status(of: entry.hash) == .new && destinations[entry.day] == nil {
  try require(entry.day=="Datum_unbekannt" || validDay(entry.day) != nil,"Ungültiger Plantag")
  destinations[entry.day] = try destination(for: entry)
 }
 var done = 0, alreadyPresent = 0, previouslyImported = 0
 for e in plan.entries {
  try ImportProgress.pulse()
  try require((try? identity(source))==plan.sourceID && (try? identity(target))==plan.targetID,"Quelle/Ziel gewechselt")
  let u=URL(fileURLWithPath:e.path); try require(u.resolvingSymlinksInPath().path.hasPrefix(source.resolvingSymlinksInPath().path+"/") && tryStamp(u)==e.stamp,"Quelle verändert")
  if plan.period != nil { try require(dateInfo(u).0 == e.day, "Aufnahmedatum stimmt nicht mit dem Importplan überein") }
  switch ledger.status(of: e.hash) {
  case .present:
   alreadyPresent += 1
   diagnostic("Duplikat \(e.path)",file:"Import.log")
   continue
  case .previouslyImported:
   previouslyImported += 1
   diagnostic("Früher importiert; Originalinhalt fehlt im Ziel \(e.path)",file:"Import.log")
   continue
  case .new:
   break
  }
  guard let (year, day) = destinations[e.day] else { throw Failure("Ungültiges Zielverzeichnis") }
  let journal = year.appendingPathComponent(".fotosort-journal"); try mkdir(journal)
  try mkdir(day)
  if !isSystemYearFolder(day.lastPathComponent) { try mkdir(day.appendingPathComponent("aussortiert")) }
  let available=try target.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0; try require(available>=e.bytes,"Nicht genügend Speicherplatz")
  let id=UUID().uuidString; let temp=day.appendingPathComponent(".fotosort-\(id).part"); let record=journal.appendingPathComponent(id+".json")
  try save(Event(hash:e.hash,destination:temp.path,status:"intent",temporary:temp.path),record)
  let outfd=open(temp.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600); try require(outfd>=0,"Temporärdatei nicht erstellt")
  let h=FileHandle(fileDescriptor:outfd,closeOnDealloc:true); defer{try? h.close();try? fm.removeItem(at:temp)}
  if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"] == "wait-for-cancel" {
   try h.write(contentsOf: Data([1, 2, 3]))
   try ImportProgress.stage("test-partial", total: 1)
   for _ in 0..<200 {
    try ImportProgress.checkCancellation()
    Thread.sleep(forTimeInterval: 0.02)
   }
   throw Failure("Testabbruch fehlte")
  }
  if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"]=="partial" {try h.write(contentsOf:Data([1,2,3])); _exit(77)}
  let copied=try digest(u,output:h); try h.synchronize(); try h.close()
  let verified=try digest(temp); try require(copied==e.hash && verified==e.hash && tryStamp(u)==e.stamp,"Kopie oder Quelle verändert")
  try ImportProgress.checkCancellation()
  try preserveDates(u,temp)
  let stem=u.deletingPathExtension().lastPathComponent, ext=u.pathExtension; var n=0
  while true {let name=n==0 ? u.lastPathComponent : "\(stem)_\(n).\(ext)"; let dest=day.appendingPathComponent(name)
   try save(Event(hash:e.hash,destination:dest.path,status:"verified",temporary:temp.path),record)
   try ImportProgress.checkCancellation()
   if renamex_np(temp.path,dest.path,UInt32(RENAME_EXCL))==0 {if ProcessInfo.processInfo.environment["FOTOSORT_TEST_CRASH"]=="published" {_exit(77)}; try save(Event(hash:e.hash,destination:dest.path,status:"complete",temporary:temp.path),record);break}
   try require(errno==EEXIST,"Exklusive Veröffentlichung fehlgeschlagen; Dateisystem nicht freigegeben");n+=1
  }
  diagnostic("Kopie verifiziert \(e.path)",file:"Import.log")
  ledger.recordPresent(e.hash)
  done += 1
  try ImportProgress.advance()
  if let limit = stopAfter, done >= limit { throw Failure("Testabbruch") }
 }
 print(fsReport("Import: \(done) neu; \(alreadyPresent) bereits vorhanden; \(previouslyImported) früher importiert (z. B. gelöscht, verschoben oder bearbeitet)",
                "Import: \(done) new; \(alreadyPresent) already present; \(previouslyImported) previously imported (e.g. deleted, moved or edited)"))
}
func targetLedger(_ years: [Int: URL], themes: [Int: Set<String>], period: CapturePeriod?,
                  readOnly: Bool) throws -> ImportLedger {
 var ledger = ImportLedger()
 try ImportProgress.stage("destination", total: 0)
 for (number, folder) in years.sorted(by: { $0.key < $1.key }) {
  let names = themes[number] ?? []
  let journal = folder.appendingPathComponent(".fotosort-journal")
  if fm.fileExists(atPath: journal.path) {
   try safeDirectory(journal)
   ledger.addCompleted(try recover(folder, journal, themes: names, readOnly: readOnly))
  }
  var cache = ImportFingerprintCache(root: folder, scope: "destination")
  defer { cache.save() }
  for file in try walk(folder) where extensions.contains(file.pathExtension.lowercased()) {
   if let period, let day = captureDayFolder(file, in: folder, themes: names),
      let key = dateKey(day.lastPathComponent, year: String(number)),
      !period.contains(folder: key, inYear: String(number)) { continue }
   ledger.recordPresent(try cache.hash(file))
   try ImportProgress.pulse()
  }
 }
 return ledger
}

func additions(_ plan: Plan, output: URL?) throws -> [String: Int] {
 let target = URL(fileURLWithPath: plan.target)
 let years = Dictionary(uniqueKeysWithValues: (plan.year.map { [$0] } ?? Array(plan.period?.years ?? 0...0))
  .map { ($0, target.appendingPathComponent(String($0), isDirectory: true)) }
  .filter { fm.fileExists(atPath: $0.1.path) })
 let legacyThemes = importerThemeNames()
 let themes = try years.mapValues { try PhotoYearProject.read(in: $0)?.themes ?? legacyThemes }
 var ledger = try targetLedger(years, themes: themes, period: plan.period, readOnly: true)
 var added = [Entry]()
 for entry in plan.entries where ledger.status(of: entry.hash) == .new {
  ledger.recordPresent(entry.hash)
  added.append(entry)
 }
 if let output {
  let confirmed = Plan(source: plan.source, target: plan.target, sourceID: plan.sourceID, targetID: plan.targetID,
                       year: plan.year, period: plan.period, entries: added, outside: plan.outside,
                       ignored: plan.ignored, undated: plan.undated)
  try save(confirmed, output)
 }
 return ["new": added.count, "known": plan.entries.count - added.count]
}

func main()throws {
 if CommandLine.arguments.dropFirst().elementsEqual(["--cache-volume-selftest"]) {
  var before = stat(), after = stat()
  before.st_ino = 25; after.st_ino = 25
  before.st_dev = 4; after.st_dev = 5
  let smb = ImportCacheVolume(share: "//example/share")
  let local = ImportCacheVolume(share: nil)
  try require(smb.key(for: before) == smb.key(for: after), "SMB cache changes after remount")
  try require(smb.key(for: before) != ImportCacheVolume(share: "//example/other").key(for: after), "Different shares use the same key")
  try require(local.key(for: before) != local.key(for: after), "Different local devices use the same key")
  print("CACHE VOLUME PASS")
  return
 }
 let a=CommandLine.arguments
 try ImportProgress.stage("listing", total: 0)
 defer { try? ImportProgress.report(force: true) }
 if a.count==3 && a[1]=="survey" {
  var counts=[String:Int](), bytes=0, unknown=0, uncertain=0, ignored=0
  let files = try walk(URL(fileURLWithPath:a[2]))
  try ImportProgress.stage("checking", total: files.count)
  for u in files {
   try ImportProgress.advance()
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
 else if a.count == 6 && a[1] == "analyze-period" {
  let period = try JSONDecoder().decode(CapturePeriod.self, from: Data(a[4].utf8))
  let plan = try analyzePeriod(URL(fileURLWithPath: a[2]), URL(fileURLWithPath: a[3]), period)
  try save(plan, URL(fileURLWithPath: a[5]))
  print(fsReport("Im Zeitraum: \(plan.entries.count); außerhalb: \(plan.outside); ohne Datum: \(plan.undated ?? 0)",
                 "In range: \(plan.entries.count); outside range: \(plan.outside); undated: \(plan.undated ?? 0)"))
 }
 else if (a.count == 3 || a.count == 4) && a[1] == "additions" {
  let plan = try JSONDecoder().decode(Plan.self, from: Data(contentsOf: URL(fileURLWithPath: a[2])))
  let result = try additions(plan, output: a.count == 4 ? URL(fileURLWithPath: a[3]) : nil)
  print(String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self))
 }
 else if a.count==3 && a[1]=="execute" {let p=try JSONDecoder().decode(Plan.self,from:Data(contentsOf:URL(fileURLWithPath:a[2])));try execute(p)}
 else {throw Failure("analyze QUELLE ZIEL JAHR PLAN | execute PLAN")}
}
do {try main()} catch {fputs("Importfehler: \(error)\n",stderr);exit(1)}
