import AppKit
import Darwin
import Foundation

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


func mediaDay(_ u:URL)->URL { let p=u.deletingLastPathComponent(); return p.lastPathComponent == "aussortiert" ? p.deletingLastPathComponent() : p }
func canonicalExisting(_ u:URL)->URL? {
 guard let p=realpath(u.path,nil) else{return nil};defer{free(p)}
 return URL(fileURLWithPath:String(cString:p)).standardizedFileURL
}

let defaultThemes = ["k":"Kathrin","v":"Volker","s":"Schule","h":"Haus-und-Garten","c":"Cartoon","w":"Wir","e":"Enkel","f":"Familie"]
let themePrefs = UserDefaults(suiteName:"local.fotosort.themes")!
var themeKeys = themePrefs.dictionary(forKey:"keys") as? [String:String] ?? defaultThemes
var knownThemes:Set<String> { Set(Set(defaultThemes.values).union((themePrefs.dictionary(forKey:"keys") as? [String:String] ?? defaultThemes).values).union(themePrefs.stringArray(forKey:"known") ?? []).filter { $0.lowercased() != "andere-jahre" }) }
func validThemeName(_ n:String)->Bool {
 !n.isEmpty && n.count<=100 && n==n.trimmingCharacters(in:.whitespacesAndNewlines) && !n.hasPrefix(".") && !n.contains("/") && !n.contains(":") && !n.unicodeScalars.contains(where:{$0.value<32}) && !["aussortiert","datum_unbekannt","andere-jahre"].contains(n.lowercased()) && n.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression)==nil
}
func validThemeKey(_ k:String)->Bool { k.count==1 && "abcdefghijklmnopqrstuvwxyz".contains(k) && !"rulpimd".contains(k) }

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
 let ext:Set<String>=["jpg","jpeg","heic","heif","nef","arw","dng","png","gif","webp","psd","mov","mp4","m4v","mpg"]
 var result=[URL]()
 for day in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles).sorted(by:{$0.lastPathComponent<$1.lastPathComponent}) where safe(day,true) && (day.lastPathComponent=="Andere-Jahre" || day.lastPathComponent=="Datum_unbekannt" || day.lastPathComponent.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression) != nil || knownThemes.contains(day.lastPathComponent)) {
  var files=try fm.contentsOfDirectory(at:day,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
  let red=day.appendingPathComponent("aussortiert");if !knownThemes.contains(day.lastPathComponent) && safe(red,true){files += try fm.contentsOfDirectory(at:red,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)}
  result += files.filter{safe($0,false) && ext.contains($0.pathExtension.lowercased())}.sorted{ $0.lastPathComponent == $1.lastPathComponent ? $0.path<$1.path : $0.lastPathComponent<$1.lastPathComponent }
 }
 return result
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
 var viewers=[NSRunningApplication]()
 var viewerStarts=0
 var closing=false
 var closeDeadline=Date()
 let window=NSWindow(contentRect:NSRect(x:0,y:0,width:760,height:650),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
 let source=NSTextField(labelWithString:"Keine Quelle"), target=NSTextField(labelWithString:"Kein Ziel"), year=NSComboBox(), status=NSTextField(wrappingLabelWithString:"Quelle und Ziel wählen."), days=NSPopUpButton(), progress=NSProgressIndicator()
 let analysisStatus=NSTextField(wrappingLabelWithString:"Noch keine Importanalyse.")
 let importStatus=NSTextField(wrappingLabelWithString:"Noch kein Import ausgeführt.")
 var src:URL?, dst:URL?, plan:URL?, process:Process?, busy=false
 var buttons=[NSButton](); var dayURLs=[URL]()
 let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/FotoSort-TestData").resolvingSymlinksInPath()
 let fm=FileManager.default
 func button(_ title:String,_ action:Selector)->NSButton {let b=NSButton(title:title,target:self,action:action);buttons.append(b);return b}
 func applicationDidFinishLaunching(_ n:Notification) {
  year.isEditable=false;year.addItems(withObjectValues:(1900...2100).map{String($0)});year.selectItem(withObjectValue:String(Calendar.current.component(.year,from:Date())));year.target=self;year.action=#selector(yearChanged);restoreSettings()
  diagnostic("Start Integration 0044",file:"FotoSort.log");window.title="FotoSort – Import und Fotojahr"
  let stack=NSStackView();stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=10;stack.translatesAutoresizingMaskIntoConstraints=false
  func row(_ views:[NSView]) {let r=NSStackView(views:views);r.orientation = .horizontal;r.spacing=10;stack.addArrangedSubview(r)}
  func heading(_ title:String){let t=NSTextField(labelWithString:title);t.font = .boldSystemFont(ofSize:15);t.textColor = .systemBlue;stack.addArrangedSubview(t)}
  func path(_ field:NSTextField){field.isSelectable=true;field.lineBreakMode = .byTruncatingMiddle;stack.addArrangedSubview(field);field.widthAnchor.constraint(lessThanOrEqualTo:stack.widthAnchor).isActive=true}
  heading("1. Quelle");row([button("Quellverzeichnis auswählen",#selector(pickSource)),button("Aufnahmejahre ermitteln",#selector(survey))]);path(source)
  heading("2. Ziel");row([button("Zielverzeichnis auswählen",#selector(pickTarget)),NSTextField(labelWithString:"Fotojahr:"),year]);year.widthAnchor.constraint(equalToConstant:90).isActive=true;path(target)
  heading("3. Analyse und Import");status.maximumNumberOfLines=0;stack.addArrangedSubview(status);status.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true
  analysisStatus.maximumNumberOfLines=0;analysisStatus.setContentCompressionResistancePriority(.required,for:.vertical);stack.addArrangedSubview(analysisStatus);analysisStatus.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true
  importStatus.setContentCompressionResistancePriority(.required,for:.vertical);importStatus.maximumNumberOfLines=0;stack.addArrangedSubview(importStatus);importStatus.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true
  progress.style = .bar;progress.isIndeterminate=true;progress.isDisplayedWhenStopped=false;stack.addArrangedSubview(progress)
  row([button("Import starten",#selector(execute)),NSButton(title:"Abbrechen",target:self,action:#selector(cancel))])
  heading("4. Fotos sichten");row([button("Viewer starten",#selector(openDay))])
  let menu=NSMenu();let appItem=NSMenuItem();menu.addItem(appItem);let appMenu=NSMenu();appItem.submenu=appMenu;appMenu.addItem(withTitle:"FotoSort beenden",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q");let logItem=NSMenuItem();menu.addItem(logItem);let logMenu=NSMenu(title:"Protokolle");logItem.submenu=logMenu;let item=logMenu.addItem(withTitle:"Logordner öffnen",action:#selector(openLogs),keyEquivalent:"");item.target=self;NSApp.mainMenu=menu
  if let v=window.contentView {v.addSubview(stack);NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:v.leadingAnchor,constant:24),stack.trailingAnchor.constraint(equalTo:v.trailingAnchor,constant:-24),stack.topAnchor.constraint(equalTo:v.topAnchor,constant:24),stack.bottomAnchor.constraint(lessThanOrEqualTo:v.bottomAnchor,constant:-20)])}
  window.delegate=self;window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);if src != nil {survey()}
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { false }
 func windowShouldClose(_ sender:NSWindow)->Bool { NSApp.terminate(nil);return false }
 func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
  if closing {return .terminateLater}
  if busy || viewerStarts>0 || NSApp.modalWindow != nil {status.stringValue="Bitte laufenden Vorgang zuerst abschließen.";return .terminateCancel}
  let a=NSAlert();a.messageText="FotoSort beenden?";a.informativeText="Auch die von diesem Steuerfenster gestarteten Viewer werden geschlossen. Laufende Konvertierungen dürfen nicht unterbrochen werden.";a.addButton(withTitle:"Beenden");a.addButton(withTitle:"Abbrechen")
  guard a.runModal() == .alertFirstButtonReturn else{return .terminateCancel}
  closing=true;buttons.forEach{$0.isEnabled=false};year.isEnabled=false;saveSettings()
  viewers.removeAll{$0.isTerminated}
  if viewers.isEmpty {return .terminateNow}
  closeDeadline=Date().addingTimeInterval(8)
  // Normaler AppKit-Beendigungswunsch; der Viewer darf ablehnen.
  for viewer in viewers { _ = viewer.terminate() }
  DispatchQueue.main.async {self.awaitViewerClose()}
  return .terminateLater
 }
 func awaitViewerClose(){
  viewers.removeAll{$0.isTerminated}
  if viewers.isEmpty {NSApp.reply(toApplicationShouldTerminate:true);return}
  if Date() >= closeDeadline {
   closing=false;buttons.forEach{$0.isEnabled=true};year.isEnabled=true
   status.stringValue="Nicht alle Viewer konnten beendet werden. Bitte laufende Konvertierungen oder Dialoge abschließen und erneut beenden."
   NSApp.reply(toApplicationShouldTerminate:false);return
  }
  DispatchQueue.main.asyncAfter(deadline:.now()+0.2){self.awaitViewerClose()}
 }
 func choose(_ isTarget:Bool)->URL? {let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=isTarget;p.directoryURL=(isTarget ? dst : src) ?? base;guard p.runModal() == .OK,let u=p.url?.resolvingSymlinksInPath() else{return nil};return u}
 func invalidate(){plan=nil;days.removeAllItems();dayURLs=[];status.stringValue="Analyse erfolgt automatisch vor dem Import.";analysisStatus.stringValue="Noch keine Importanalyse für diese Auswahl.";importStatus.stringValue="Noch kein Import für diese Auswahl."}
 func saveSettings(){let d=UserDefaults.standard;d.set(src?.path,forKey:"source");d.set(dst?.path,forKey:"target");d.set(year.stringValue,forKey:"year")}
 func restoreSettings(){let d=UserDefaults.standard;if let p=d.string(forKey:"source"){src=URL(fileURLWithPath:p);source.stringValue=p};if let p=d.string(forKey:"target"){dst=URL(fileURLWithPath:p);target.stringValue=p};if let y=d.string(forKey:"year"),let n=Int(y),(1900...2100).contains(n){year.stringValue=y}}
 @objc func openLogs(){NSWorkspace.shared.open(fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FotoSort"))}
 @objc func survey(){guard let u=src else{status.stringValue="Bitte Quelle wählen.";return};plan=nil;status.stringValue="Aufnahmejahre werden ermittelt …";launch(["survey",u.path]){ok,out in
  guard ok,let data=out.data(using:.utf8),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],let counts=obj["years"] as? [String:Int] else{self.status.stringValue=out;return}
  let ordered=counts.sorted{$0.value == $1.value ? $0.key < $1.key : $0.value > $1.value}
  self.year.removeAllItems();self.year.addItems(withObjectValues:ordered.map{$0.key});if let first=ordered.first {self.year.selectItem(at:0);self.year.stringValue=first.key;self.saveSettings()} else {self.year.stringValue=""};diagnostic("Jahreserkennung: \(ordered); Auswahl: \(self.year.stringValue)",file:"FotoSort.log")
  let bytes=(obj["bytes"] as? NSNumber)?.int64Value ?? 0
  self.status.stringValue="Gefundene Medien: \(counts.values.reduce(0,+)+(obj["unknown"] as? Int ?? 0))\nAufnahmejahre: "+ordered.map{"\($0.key): \($0.value)"}.joined(separator:", ")+"\nUnbekanntes Aufnahmedatum: \(obj["unknown"] ?? 0)\nErsatzdatum: \(obj["uncertain"] ?? 0)\nIgnorierte Dateien: \(obj["ignored"] ?? 0)\nDatenvolumen: \(ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file))"
 }}
 @objc func pickSource(){if let u=choose(false){src=u;source.stringValue=u.path;invalidate();saveSettings();survey()}}
 @objc func pickTarget(){if let u=choose(true){dst=u;target.stringValue=u.path;invalidate();saveSettings()}}
 @objc func yearChanged(){invalidate();if selectedYear() != nil {saveSettings()}}
 func selectedYear()->Int? {guard year.stringValue.count==4,year.stringValue.utf8.allSatisfy({(48...57).contains($0)}),let y=Int(year.stringValue), (1900...2100).contains(y) else {status.stringValue="Bitte ein vierstelliges Jahr (1900–2100) wählen.";return nil};return y}
 func launch(_ args:[String],_ completion:@escaping (Bool,String)->Void){guard !busy,!closing,let exe=Bundle.main.url(forResource:"importer",withExtension:nil) else{return};let p=Process();p.executableURL=exe;p.arguments=args;let pipe=Pipe();p.standardOutput=pipe;p.standardError=pipe;var env=ProcessInfo.processInfo.environment;env.removeValue(forKey:"FOTOSORT_TEST_CRASH");p.environment=env;do{try p.run()}catch{status.stringValue="Start fehlgeschlagen: \(error)";return};process=p;busy=true;buttons.forEach{$0.isEnabled=false};year.isEnabled=false;progress.startAnimation(nil);DispatchQueue.global().async {let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();let output=String(data:data,encoding:.utf8) ?? "";DispatchQueue.main.async {self.busy=false;self.process=nil;self.buttons.forEach{$0.isEnabled=true};self.year.isEnabled=true;self.progress.stopAnimation(nil);diagnostic("Vorgang \(args.first ?? "?") rc=\(p.terminationStatus) \(output)",file:"FotoSort.log");completion(p.terminationStatus==0,output)}}}
 @objc func execute(){guard let s=src,let d=dst else{status.stringValue="Bitte Quelle und Ziel wählen.";return};guard let y=selectedYear() else{return};saveSettings();diagnostic("Analyse Filterjahr=\(y) Quelle=\(s.path) Ziel=\(d.path)",file:"FotoSort.log");plan=nil;let u=fm.temporaryDirectory.appendingPathComponent("FotoSort-plan-\(UUID().uuidString).json");analysisStatus.stringValue="Analyse läuft …";importStatus.stringValue="Noch kein Import für diesen Durchlauf.";launch(["analyze",s.path,d.path,String(y),u.path]){ok,out in self.analysisStatus.stringValue=out;if ok,let data=try? Data(contentsOf:u),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],let entries=obj["entries"] as? [[String:Any]],!entries.isEmpty {let bytes=entries.reduce(Int64(0)){$0+Int64(($1["bytes"] as? NSNumber)?.int64Value ?? 0)};let unknown=entries.filter{($0["day"] as? String)=="Datum_unbekannt"}.count;let uncertain=entries.filter{($0["provenance"] as? String)?.hasPrefix("Ersatzdatum")==true}.count;self.analysisStatus.stringValue="Analyse – Fotojahr \(y)\nMedien: \(entries.count) (unbekanntes Datum: \(unknown), Ersatzdatum: \(uncertain))\nAndere Jahre: \(obj["outside"] ?? 0); ignoriert: \(obj["ignored"] ?? 0)\nDatenvolumen: \(ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file))";self.plan=u;self.confirmImport()} else if ok {self.analysisStatus.stringValue += "\nKeine importierbaren Medien; Import gesperrt.";try? self.fm.removeItem(at:u)}}}
 func confirmImport(){guard let p=plan,let y=selectedYear(),let data=try? Data(contentsOf:p),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],obj["year"] as? Int == y,let entries=obj["entries"] as? [[String:Any]],!entries.isEmpty else{status.stringValue="Bitte zuerst das gewählte Jahr analysieren.";return};let a=NSAlert();a.messageText="Import starten?";a.informativeText="Ausgewählt: \(entries.count). Davon andere Jahre: \(obj["outside"] ?? 0); ignoriert: \(obj["ignored"] ?? 0).\nQuelle: \(src?.path ?? "")\nZiel: \(dst?.path ?? "")\nJahr: \(y)\nOriginale bleiben unverändert. Noch keine Produktivfreigabe.";a.addButton(withTitle:"Importieren");a.addButton(withTitle:"Abbrechen");guard a.runModal() == .alertFirstButtonReturn else{plan=nil;try? fm.removeItem(at:p);return};importStatus.stringValue="Import läuft …";launch(["execute",p.path]){ok,out in self.importStatus.stringValue=ok ? "Importergebnis: "+out : "Import beendet. Erneut starten und fortsetzen.\n"+out;self.plan=nil;try? self.fm.removeItem(at:p)}}
 @objc func cancel(){process?.terminate()}
 @objc func refresh(){guard let d=dst,let y=selectedYear() else{return};let root=d.appendingPathComponent(String(y));days.removeAllItems();dayURLs=( (try? fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:.skipsHiddenFiles)) ?? []).filter{u in let v=try? u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]);return v?.isDirectory==true && v?.isSymbolicLink != true && (u.lastPathComponent=="Andere-Jahre" || u.lastPathComponent=="Datum_unbekannt" || u.lastPathComponent.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression) != nil)}.sorted{$0.lastPathComponent<$1.lastPathComponent};days.addItems(withTitles:dayURLs.map{$0.lastPathComponent});status.stringValue=dayURLs.isEmpty ? "Keine Tagesverzeichnisse gefunden." : "\(dayURLs.count) Tagesverzeichnisse gefunden."}
 @objc func openDay(){guard !closing else{return};guard let y=selectedYear(),let exe=Bundle.main.url(forResource:"viewer",withExtension:nil),let targetRoot=dst,let sourceRoot=src else{status.stringValue="Quelle, Ziel und Jahr wählen.";return};let rawDay=targetRoot.appendingPathComponent(String(y));do{let files=try yearMedia(rawDay);guard let day=canonicalExisting(rawDay),let targetRoot=canonicalExisting(targetRoot),let sourceRoot=canonicalExisting(sourceRoot) else{status.stringValue="Pfad nicht verfügbar";return};guard !files.isEmpty else{status.stringValue="Keine Medien im Fotojahr";return};let app=fm.temporaryDirectory.appendingPathComponent("FotoSort-\(UUID().uuidString).app");let c=app.appendingPathComponent("Contents"),m=c.appendingPathComponent("MacOS"),r=c.appendingPathComponent("Resources");try fm.createDirectory(at:m,withIntermediateDirectories:true);try fm.createDirectory(at:r,withIntermediateDirectories:true);try fm.copyItem(at:exe,to:m.appendingPathComponent("Viewer"));guard let ff=Bundle.main.url(forResource:"ffmpeg",withExtension:nil) else{throw NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:"Integriertes FFmpeg fehlt"])};try fm.copyItem(at:ff,to:m.appendingPathComponent("ffmpeg"));try JSONEncoder().encode(files.map{$0.path}).write(to:r.appendingPathComponent("paths.json"));try JSONEncoder().encode(day.path).write(to:r.appendingPathComponent("day.json"));try JSONEncoder().encode(targetRoot.path).write(to:r.appendingPathComponent("target.json"));try JSONEncoder().encode(sourceRoot.path).write(to:r.appendingPathComponent("source.json"));let info:[String:Any]=["CFBundleExecutable":"Viewer","CFBundleIdentifier":"local.fotosort.integration.viewer","CFBundleName":"FotoSort Viewer","CFBundlePackageType":"APPL","CFBundleVersion":"1"];try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0).write(to:c.appendingPathComponent("Info.plist"));let configuration=NSWorkspace.OpenConfiguration();configuration.createsNewApplicationInstance=true;viewerStarts+=1;NSWorkspace.shared.openApplication(at:app,configuration:configuration){ running,error in DispatchQueue.main.async {self.viewerStarts-=1;if let running=running {self.viewers.removeAll{$0.isTerminated};self.viewers.append(running)};if let error=error {self.status.stringValue="Viewerstart fehlgeschlagen: \(error.localizedDescription)";diagnostic("0069 Viewerstart fehlgeschlagen: \(error.localizedDescription)",file:"FotoSort.log")} else {diagnostic("0069 Viewerprozess gestartet: \(running?.processIdentifier ?? -1)",file:"FotoSort.log")}}}}catch{status.stringValue="Viewerstart fehlgeschlagen: \(error)"}}
}
let app=NSApplication.shared;let controller=Controller();app.setActivationPolicy(.regular);app.delegate=controller;app.run()
