import AppKit
import Darwin
import Foundation

let fsLanguagePrefs = UserDefaults(suiteName:"local.fotosort.language")!
let fsLanguageMode = (CommandLine.arguments.contains("--documentation-snapshots") ? ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_LANGUAGE"] : nil) ?? fsLanguagePrefs.string(forKey:"mode") ?? "en"
let fsEnglish = fsLanguageMode == "en" || (fsLanguageMode == "system" && !(Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("de"))
func fsText(_ de:String,_ en:String)->String { fsEnglish ? en : de }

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
var locallyKnownThemes:Set<String> { Set(Set(defaultThemes.values).union((themePrefs.dictionary(forKey:"keys") as? [String:String] ?? defaultThemes).values).union(themePrefs.stringArray(forKey:"known") ?? []).filter { $0.lowercased() != "andere-jahre" }) }
func validThemeName(_ n:String)->Bool {
 !n.isEmpty && n.count<=100 && n==n.trimmingCharacters(in:.whitespacesAndNewlines) && !n.hasPrefix(".") && !n.contains("/") && !n.contains(":") && !n.unicodeScalars.contains(where:{$0.value<32}) && !["aussortiert","datum_unbekannt","andere-jahre"].contains(n.lowercased()) && n.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression)==nil
}
func validThemeKey(_ k:String)->Bool { k.count==1 && "abcdefghijklmnopqrstuvwxyz".contains(k) && !"rulpimd".contains(k) }

func directFolderMedia(_ folder: URL, recursively: Bool) throws -> [URL] {
 let fm = FileManager.default
 let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
 var result: [URL] = []
 var pending = [folder]
 while let directory = pending.popLast() {
  let children = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
  for url in children {
   let values = try url.resourceValues(forKeys: keys)
   guard values.isSymbolicLink != true, values.isPackage != true,
         canonicalExisting(url)?.path == url.standardizedFileURL.path else { continue }
   if values.isRegularFile == true, workMediaExtensions.contains(url.pathExtension.lowercased()) {
    result.append(url.standardizedFileURL)
   } else if recursively, values.isDirectory == true {
    pending.append(url)
   }
  }
 }
 return result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
}

func yearMedia(_ input: URL, period: CapturePeriod? = nil, includeSystem: Bool = false) throws -> [URL] {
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
 func contents(_ folder: URL) throws -> [URL] {
  let children = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
  var files = [URL]()
  for child in children {
   if safe(child, false), workMediaExtensions.contains(child.pathExtension.lowercased()) { files.append(child) }
   else if folder.lastPathComponent != "aussortiert", safe(child, true) { files += try contents(child) }
  }
  return files
 }
 var result=[URL]()
 let year = URL(fileURLWithPath: root.path, isDirectory: true)
 let themes = try PhotoYearProject.read(in: year)?.themes ?? locallyKnownThemes
 for folder in workDirectories(year).sorted(by:{$0.lastPathComponent<$1.lastPathComponent}) {
  let days: [URL]
  func includesDay(_ day: URL) -> Bool {
   guard let key = dateKey(day.lastPathComponent, year: year.lastPathComponent) else { return false }
   return period?.contains(folder: key, inYear: year.lastPathComponent) ?? true
  }
  switch yearFolderKind(folder, in: year, themes: themes) {
  case .day: days = includesDay(folder) ? [folder] : []
  case .theme: days = [folder]
  case .system: days = period == nil || includeSystem ? [folder] : []
  case .period:
   days = groupedDayFolders(folder, in: year, themes: themes).filter(includesDay)
       .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }
  for day in days {
   result += try contents(day).sorted { $0.lastPathComponent == $1.lastPathComponent ? $0.path < $1.path : $0.lastPathComponent < $1.lastPathComponent }
  }
 }
 return result
}

final class ExportOptionsView: NSView {
 let root:URL, archive:URL, work:URL
 let period: CapturePeriod?
 var parent:URL
 let targetPath=NSTextField(labelWithString: "")
 let formats=NSPopUpButton(frame:.zero), selection=NSPopUpButton(frame:.zero)
 let preview=NSTextField(wrappingLabelWithString: "")
 weak var startButton:NSButton?
 var plan:ExportPlan?
 init(root:URL,archive:URL,work:URL,parent:URL,period:CapturePeriod?=nil) {
  self.root=root;self.archive=archive;self.work=work;self.parent=parent;self.period=period
  super.init(frame:NSRect(x:0,y:0,width:440,height:286))
  func label(_ text:String,_ y:CGFloat,_ bold:Bool=false) {
   let l=NSTextField(labelWithString:text);l.font=bold ? .boldSystemFont(ofSize:13) : .systemFont(ofSize:12);l.frame=NSRect(x:0,y:y,width:440,height:20);addSubview(l)
  }
  label(fsText("I. Dateiformate","I. File formats"),261,true)
  formats.frame=NSRect(x:0,y:227,width:440,height:30);formats.addItems(withTitles:[fsText("Alle Dateiformate","All file formats"),fsText("Kompatible Dateiformate","Compatible file formats"),fsText("Nicht kompatible Dateiformate","Incompatible file formats")]);formats.selectItem(at:1)
  label(fsText("II. Selektionsstatus","II. Selection status"),199,true)
  selection.frame=NSRect(x:0,y:165,width:440,height:30);selection.addItems(withTitles:[fsText("Alle Dateien","All files"),fsText("Gesichtete Dateien","Reviewed files"),fsText("Aussortierte Dateien","Rejected files"),fsText("Ungesichtete Dateien","Unreviewed files"),fsText("Fotobuch-Auswahl","Photo book selection")]);selection.selectItem(at:4)
  for p in [formats,selection] {p.target=self;p.action=#selector(updatePreview);addSubview(p)}
  label(fsText("III. Zielordner","III. Destination folder"),139,true)
  let choose=NSButton(title:fsText("Ändern …","Change …"),target:self,action:#selector(chooseDestination))
  choose.frame=NSRect(x:330,y:108,width:110,height:28);addSubview(choose)
  targetPath.frame=NSRect(x:0,y:112,width:320,height:22);targetPath.lineBreakMode = .byTruncatingMiddle;targetPath.font = .systemFont(ofSize:12);addSubview(targetPath)
  let line=NSBox(frame:NSRect(x:0,y:100,width:440,height:1));line.boxType = .separator;addSubview(line)
  label(fsText("Exportvorschau","Export preview"),75,true)
  preview.frame=NSRect(x:0,y:4,width:440,height:68);preview.maximumNumberOfLines=0;preview.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular);addSubview(preview)
 }
 required init?(coder:NSCoder){fatalError("init(coder:) not supported")}
 @objc func chooseDestination(){
  let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;panel.directoryURL=parent
  guard panel.runModal() == .OK,let url=panel.url,let canonical=canonicalExisting(url) else{return}
  parent=canonical;updatePreview()
 }
 @objc func updatePreview(){
  let destination=parent.appendingPathComponent("FotoSort-"+root.lastPathComponent).path
  targetPath.stringValue=destination;targetPath.toolTip=destination
  plan=nil;startButton?.isEnabled=false
  do {
   let p=try PhotoExport.plan(root:root,archive:archive,work:work,parent:parent,format:formats.indexOfSelectedItem,selection:selection.indexOfSelectedItem == 4 ? .photoBook : (ReviewFilter(rawValue:selection.indexOfSelectedItem) ?? .all),period:period)
   plan=p;startButton?.isEnabled = !p.entries.isEmpty
   let videos=p.entries.filter{["mov","mp4","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"].contains($0.source.pathExtension.lowercased())}.count
   preview.stringValue=fsText("Dateien: \(p.entries.count) · Videos: \(videos) · Ausgelassen: \(p.omitted)","Files: \(p.entries.count) · Videos: \(videos) · Omitted: \(p.omitted)")+"\n"+ByteCountFormatter.string(fromByteCount:p.bytes,countStyle:.file)+" · "+fsText("Keine Zielkonflikte","No destination conflicts")
   if selection.indexOfSelectedItem == 4 {
    let count = p.entries.filter { $0.unreviewed }.count
    preview.stringValue += "\n" + fsText("Davon ungesichtet: \(count)", "Of those, unreviewed: \(count)")
   }
   preview.textColor = .labelColor
  } catch {preview.stringValue=error.localizedDescription;preview.textColor = .systemRed}
 }
}

final class FotoSortFlippedView: NSView { override var isFlipped: Bool { true } }

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
 lazy var maintenance = AppMaintenance(controller: self)
 var startProjects = [StartProject]()
 var importWorkspace: NSView?
 var projectStartView: ProjectStartView?
 var viewers=[NSRunningApplication]()
 var viewerStarts=0
 var closing=false
 var closeDeadline=Date()
 let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:800),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
 let source=NSTextField(labelWithString:fsText("Keine Quelle", "No source")), target=NSTextField(labelWithString:fsText("Kein Ziel", "No destination")), year=NSComboBox(), status=NSTextField(wrappingLabelWithString:fsText("Quelle und Ziel wählen.", "Choose source and destination.")), days=NSPopUpButton(), progress=NSProgressIndicator()
 let analysisStatus=NSTextField(wrappingLabelWithString:fsText("Noch keine Importanalyse.", "No import analysis yet."))
 let importStatus=NSTextField(wrappingLabelWithString:fsText("Noch kein Import ausgeführt.", "No import performed yet."))
 var src:URL?, dst:URL?, plan:URL?, process:Process?, busy=false
 var importProgressURL: URL?
 var importStopRequested = false
 var retryImport: (() -> Void)?
 var abandonImport: (() -> Void)?
 var stalledImport: NSAlert?
 var quitAfterImport = false
 var projectTransferView: ImportOperationView?
 var projectTransferAction: (() -> Void)?
 var projectTransferPlan: URL?
 var period: CapturePeriod?
 var calendarDestination: URL?
 var projectYear: Int?
 let captureScope = NSPopUpButton()
 let periodSummary = NSTextField(wrappingLabelWithString: "")
 let yearControls = NSStackView()
 let periodControls = NSStackView()
 let projectYears = NSPopUpButton()
 lazy var cancelButton=NSButton(title:fsText("Abbrechen", "Cancel"),target:self,action:#selector(cancel))
 var stepLabels=[NSTextField](), stepDetails=[NSTextField](), stepBadges=[NSTextField]()
 var exportCancellation:ExportCancellation?
 var activeOperation="", analysisDone=false, importDone=false, viewerOpened=false
 var freeSpaceDestination: URL?
 var surveyCounts=[String:Int](), surveyUnknown=0, surveyTotal=0
 let sourceName=NSTextField(labelWithString:"–"), targetName=NSTextField(labelWithString:"–"), freeSpace=NSTextField(labelWithString:""), yearSummary=NSTextField(wrappingLabelWithString:""), yearBar=NSLevelIndicator()
 var metricValues=[NSTextField]()
 var hoverHints=[(NSView,String)]()
 var hoverTimer:Timer?
 var hoverCandidate:NSView?
 var hoverSince=Date()
 var hoverPopover:NSPanel?
 func registerHint(_ view:NSView,_ text:String){view.toolTip=nil;hoverHints.append((view,text))}
 func hintRect(_ view:NSView)->NSRect {
  guard let field=view as? NSTextField else{return .zero}
  let size=field.intrinsicContentSize
  let bounds=field.bounds
  return NSRect(x:bounds.minX,y:bounds.midY-min(bounds.height,size.height)/2,width:min(bounds.width,size.width),height:min(bounds.height,size.height))
 }
 func hintAt(_ point:NSPoint)->(NSView,String)? {
  return hoverHints.first(where:{ view,_ in
   guard view.window === window, !view.isHiddenOrHasHiddenAncestor, hintRect(view).contains(view.convert(point,from:nil)) else{return false}
   var ancestor=view.superview
   while let parent=ancestor {
    if !parent.bounds.contains(parent.convert(point,from:nil)){return false}
    ancestor=parent.superview
   }
   return true
  })
 }
 func hideHoverHint(){if let panel=hoverPopover {window.removeChildWindow(panel);panel.orderOut(nil)};hoverPopover=nil}
 func updateHoverHint(){
  let point=NSEvent.mouseLocation
  let local=window.convertPoint(fromScreen:point)
  let match=window.isKeyWindow && NSApp.isActive && NSApp.modalWindow == nil ? hintAt(local) : nil
  guard let (view,tip)=match else {hideHoverHint();hoverCandidate=nil;return}
  if hoverCandidate !== view {hideHoverHint();hoverCandidate=view;hoverSince=Date();return}
  guard hoverPopover == nil,Date().timeIntervalSince(hoverSince)>=0.55 else{return}
  let lines=tip.components(separatedBy:"\n");let heading=NSTextField(labelWithString:lines.first ?? fsText("Hinweis", "Note"));heading.font = .boldSystemFont(ofSize:14)
  let body=NSTextField(wrappingLabelWithString:lines.dropFirst().filter{ !$0.isEmpty }.joined(separator:"\n\n"));body.font = .systemFont(ofSize:12)
  let stack=NSStackView(views:[heading,body]);stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8;stack.translatesAutoresizingMaskIntoConstraints=false
  let root=NSView();root.addSubview(stack);NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:14),stack.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-14),stack.topAnchor.constraint(equalTo:root.topAnchor,constant:12),stack.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-12),body.widthAnchor.constraint(equalToConstant:300)])
  root.layoutSubtreeIfNeeded()
  let size=root.fittingSize
  let anchor=window.convertToScreen(view.convert(hintRect(view),to:nil))
  let screen=NSScreen.screens.first(where:{$0.frame.contains(point)})?.visibleFrame ?? window.frame
  let x=max(screen.minX,min(anchor.midX-size.width/2,screen.maxX-size.width))
  let below=anchor.minY-size.height-8
  let y=max(screen.minY,min(below >= screen.minY ? below : anchor.maxY+8,screen.maxY-size.height))
  let panel=NSPanel(contentRect:NSRect(origin:NSPoint(x:x,y:y),size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
  panel.isReleasedWhenClosed=false;panel.ignoresMouseEvents=true;panel.hasShadow=true;panel.backgroundColor = .windowBackgroundColor;panel.contentView=root;panel.appearance=window.effectiveAppearance
  root.wantsLayer=true;root.layer?.cornerRadius=8;root.layer?.borderWidth=1;root.layer?.borderColor=NSColor.separatorColor.cgColor
  hoverPopover=panel;window.addChildWindow(panel,ordered:.above);panel.orderFront(nil)
 }
 func startHoverHints(){let timer=Timer(timeInterval:0.15,repeats:true){[weak self] _ in self?.updateHoverHint()};hoverTimer=timer;RunLoop.main.add(timer,forMode:.common)}
 var buttons=[NSButton](); var dayURLs=[URL]()
 let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/FotoSort-TestData").resolvingSymlinksInPath()
 let fm=FileManager.default
 func button(_ title:String,_ action:Selector)->NSButton {let b=NSButton(title:title,target:self,action:action);buttons.append(b);return b}
 func installStandardMenus(in menu: NSMenu) {
  let editItem = NSMenuItem()
  let edit = NSMenu(title: fsText("Bearbeiten", "Edit"))
  editItem.submenu = edit
  let commands = [(fsText("Ausschneiden", "Cut"), "cut:", "x"),
                  (fsText("Kopieren", "Copy"), "copy:", "c"),
                  (fsText("Einsetzen", "Paste"), "paste:", "v"),
                  (fsText("Alles auswählen", "Select All"), "selectAll:", "a")]
  for (title, action, key) in commands {
   edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
  }
  menu.insertItem(editItem, at: 1)
  let windowItem = NSMenuItem()
  let windows = NSMenu(title: fsText("Fenster", "Window"))
  windowItem.submenu = windows
  windows.addItem(withTitle: fsText("Minimieren", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
  menu.insertItem(windowItem, at: max(2, menu.items.count - 1))
  NSApp.windowsMenu = windows
 }

 func applicationDidFinishLaunching(_ n:Notification) {
  year.isEditable=false;year.addItems(withObjectValues:(1900...2100).map{String($0)});year.selectItem(withObjectValue:String(Calendar.current.component(.year,from:Date())));year.target=self;year.action=#selector(yearChanged);if fsSnapshotDirectory() == nil {restoreSettings()}
  diagnostic("Start Integration 0044",file:"FotoSort.log");window.title=fsText("FotoSort – Import und Fotojahr", "FotoSort – Import and photo year")
  window.contentMinSize=NSSize(width:1040,height:560)
  func label(_ text:String,_ size:CGFloat=13,_ bold:Bool=false)->NSTextField {let l=NSTextField(labelWithString:text);l.font=bold ? .boldSystemFont(ofSize:size) : .systemFont(ofSize:size);return l}
  func column(_ views:[NSView],_ spacing:CGFloat=10)->NSStackView {let s=NSStackView(views:views);s.translatesAutoresizingMaskIntoConstraints=false;s.orientation = .vertical;s.alignment = .leading;s.spacing=spacing;return s}
  func row(_ views:[NSView])->NSStackView {let s=NSStackView(views:views);s.translatesAutoresizingMaskIntoConstraints=false;s.orientation = .horizontal;s.alignment = .centerY;s.spacing=10;return s}
  func card(_ views:[NSView])->NSBox {let b=FotoSortWindowStyle.card();let c=column(views);let holder=NSView();b.contentView=holder;holder.addSubview(c);NSLayoutConstraint.activate([c.leadingAnchor.constraint(equalTo:holder.leadingAnchor,constant:12),c.trailingAnchor.constraint(equalTo:holder.trailingAnchor,constant:-12),c.topAnchor.constraint(equalTo:holder.topAnchor,constant:12),c.bottomAnchor.constraint(lessThanOrEqualTo:holder.bottomAnchor,constant:-12)]);for v in views {v.widthAnchor.constraint(lessThanOrEqualTo:c.widthAnchor).isActive=true;if let l=v as? NSTextField {l.widthAnchor.constraint(equalTo:c.widthAnchor).isActive=true}};return b}
  let flow=label(fsText("ABLAUF", "WORKFLOW"),11,true);flow.textColor = .secondaryLabelColor
  var sideViews:[NSView]=[FotoSortWindowStyle.brand(),flow]
  for (i,title) in [fsText("Quelle", "Source"),fsText("Ziel & Fotojahr", "Destination & year"),fsText("Importanalyse", "Import analysis"),"Import",fsText("Fotos sichten", "Review photos")].enumerated() {
   let badge=label("\(i+1)",14,true);badge.alignment = .center;badge.wantsLayer=true;badge.layer?.cornerRadius=13;badge.widthAnchor.constraint(equalToConstant:26).isActive=true;badge.heightAnchor.constraint(equalToConstant:26).isActive=true
   let heading=label(title,13,true);let detail=label("–",11);detail.textColor = .secondaryLabelColor;detail.lineBreakMode = .byTruncatingMiddle;detail.widthAnchor.constraint(lessThanOrEqualToConstant:150).isActive=true
   stepBadges.append(badge);stepLabels.append(heading);stepDetails.append(detail);sideViews.append(row([badge,column([heading,detail],3)]))
  }
  let sidebar=column(sideViews,18)
  let viewerButton=button(fsText("Viewer starten", "Open viewer"),#selector(openDay));viewerButton.image=NSImage(systemSymbolName:"photo.on.rectangle",accessibilityDescription:nil);viewerButton.imagePosition = .imageLeading
  source.isSelectable=true;target.isSelectable=true;source.lineBreakMode = .byTruncatingMiddle;target.lineBreakMode = .byTruncatingMiddle
  year.widthAnchor.constraint(equalToConstant:112).isActive=true
  let sourceTitle=label(fsText("1 · Quelle", "1 · Source"),12,true);sourceTitle.textColor = .labelColor
  let sourceCard=card([row([sourceTitle,button(fsText("Ändern …", "Change …"),#selector(pickSource))]),sourceName,source,button(fsText("Aufnahmejahre neu ermitteln", "Detect capture years again"),#selector(survey))])
  let targetTitle=label(fsText("2 · Ziel", "2 · Destination"),12,true);targetTitle.textColor = .labelColor
  let yearLabel=label(fsText("Fotojahr", "Photo year"));let yearTip="Fotojahr\n\nBedeutung: Zieljahr des Fotobuchs bzw. der Sammlung.\nAblage: Passende Medien werden nach Aufnahmetag sortiert.\nAndere Aufnahmejahre: Ordner Andere-Jahre.\nOhne Datum: Ordner Datum_unbekannt.\nOriginale bleiben unverändert.";registerHint(yearLabel,yearTip)
  captureScope.addItems(withTitles: [fsText("Kalenderjahr", "Calendar year"), fsText("Zeitraum", "Date range")])
  captureScope.target = self; captureScope.action = #selector(captureScopeChanged(_:))
  captureScope.setAccessibilityLabel(fsText("Zeitraumtyp", "Date selection type"))
  yearControls.alignment = .centerY; yearControls.spacing = 10
  yearControls.addArrangedSubview(yearLabel); yearControls.addArrangedSubview(year)
  periodControls.orientation = .vertical; periodControls.alignment = .leading; periodControls.spacing = 6
  periodControls.addArrangedSubview(periodSummary)
  projectYears.target=self; projectYears.action=#selector(projectYearChanged)
  projectYears.setAccessibilityLabel(fsText("Jahr für die Sichtung", "Year to review"))
  periodControls.addArrangedSubview(row([label(fsText("Sichtungsjahr", "Review year")), projectYears]))
  periodSummary.maximumNumberOfLines = 2
  periodSummary.widthAnchor.constraint(lessThanOrEqualTo: periodControls.widthAnchor).isActive = true
  let targetCard=card([row([targetTitle,button(fsText("Ändern …", "Change …"),#selector(pickTarget))]),targetName,target,row([captureScope,freeSpace]),yearControls,periodControls])
  let cards=row([sourceCard,targetCard]);cards.distribution = .fillEqually;cards.alignment = .top
  for l in [status,analysisStatus,importStatus] {l.maximumNumberOfLines=0;l.setContentCompressionResistancePriority(.required,for:.vertical)}
  let inventoryTitle=label(fsText("Bestand der Quelle", "Source inventory"),16,true);inventoryTitle.textColor = .systemBlue
  let analysisTitle=label(fsText("3 · Importanalyse", "3 · Import analysis"),16,true);analysisTitle.textColor = .systemIndigo
  let importTitle=label("4 · Import",16,true);importTitle.textColor = .systemBlue
  for field in [sourceName,targetName] {field.font = .boldSystemFont(ofSize:17);field.lineBreakMode = .byTruncatingMiddle}
  freeSpace.textColor = .secondaryLabelColor;freeSpace.font = .systemFont(ofSize:11)
  func metric(_ title:String,_ color:NSColor)->NSView {let value=label("–",20,true);value.textColor=color;metricValues.append(value);let caption=label(["Datum unbekannt":fsText("Datum unbekannt","Unknown date"),"Ersatzdatum":fsText("Ersatzdatum","Fallback date"),"Ignoriert":fsText("Ignoriert","Ignored"),"Medien":fsText("Medien","Media"),"Volumen":fsText("Volumen","Size")][title] ?? title,11);caption.textColor = .secondaryLabelColor;let box=column([value,caption],2);let tips=["Datum unbekannt":"Datum unbekannt\n\nBedeutung: Kein verwendbares Aufnahmedatum ermittelt.\nAblage: Datum_unbekannt im gewählten Fotojahr.\nEmpfehlung: Aufnahmezeit manuell prüfen.","Ersatzdatum":"Ersatzdatum\n\nBedeutung: Datum aus einer Ersatzquelle, etwa Dateiname, Video-Erstellungsdatum oder Änderungszeit.\nAchtung: Kann vom tatsächlichen Aufnahmedatum abweichen.\nEmpfehlung: Zuordnung prüfen.","Ignoriert":"Ignoriert\n\nBedeutung: Erfasste Dateien mit nicht unterstützter Dateiendung.\nFolge: Diese Dateien werden nicht importiert.\nOriginale bleiben unverändert."];if let tip=tips[title] {registerHint(caption,tip)};return box}
  let metrics1=row([metric("Medien",.labelColor),metric("Volumen",.labelColor),metric("Datum unbekannt",.secondaryLabelColor)]);metrics1.distribution = .fillEqually
  let metrics2=row([metric("Ersatzdatum",.systemOrange),metric("Ignoriert",.labelColor)]);metrics2.distribution = .fillEqually
  yearBar.minValue=0;yearBar.maxValue=1;yearBar.levelIndicatorStyle = .continuousCapacity;yearBar.heightAnchor.constraint(equalToConstant:10).isActive=true
  yearSummary.font = .systemFont(ofSize:11);yearSummary.textColor = .secondaryLabelColor
  let inventoryCard=card([inventoryTitle,metrics1,metrics2,yearSummary,yearBar,status]);let analysisCard=card([analysisTitle,analysisStatus])
  let results=row([inventoryCard,analysisCard]);results.distribution = .fillEqually;results.alignment = .top
  let compactHeight=sourceCard.heightAnchor.constraint(equalToConstant:145);compactHeight.priority = .defaultLow;compactHeight.isActive=true
  if fsSnapshotDirectory() != nil { NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_LIGHT"] == "1" ? .aqua : .darkAqua) } else { applyAppearance() }
  let content=column([row([button(fsText("Fotojahre", "Photo years"),#selector(showProjectStart)), label(fsText("Import vorbereiten", "Prepare import"),26,true)]),label(fsText("Quelle, Ziel und Aufnahmezeit prüfen – dann analysieren und importieren.", "Check the source, destination and capture period, then analyze and import.")),cards,results,card([importTitle,importStatus])],12)
  NSLayoutConstraint.activate([sourceCard.widthAnchor.constraint(equalTo:targetCard.widthAnchor),sourceCard.widthAnchor.constraint(equalTo:inventoryCard.widthAnchor),sourceCard.widthAnchor.constraint(equalTo:analysisCard.widthAnchor),sourceCard.heightAnchor.constraint(equalTo:targetCard.heightAnchor),inventoryCard.heightAnchor.constraint(equalTo:analysisCard.heightAnchor),sourceCard.heightAnchor.constraint(greaterThanOrEqualToConstant:145)])
  for v in content.arrangedSubviews {v.widthAnchor.constraint(equalTo:content.widthAnchor).isActive=true}
  progress.style = .bar;progress.isIndeterminate=true;progress.isDisplayedWhenStopped=false
  let startButton=button(fsText("Import prüfen …", "Review import …"),#selector(execute));startButton.bezelColor = .systemBlue
  cancelButton.isHidden=true;let actions=row([cancelButton,progress,button(fsText("Export …", "Export …"),#selector(exportYear)),startButton])
  let scroll=NSScrollView();scroll.hasVerticalScroller=true;scroll.drawsBackground=false;let document=FotoSortFlippedView();document.translatesAutoresizingMaskIntoConstraints=false;scroll.documentView=document;content.translatesAutoresizingMaskIntoConstraints=false;document.addSubview(content)
  NSLayoutConstraint.activate([document.leadingAnchor.constraint(equalTo:scroll.contentView.leadingAnchor),document.topAnchor.constraint(equalTo:scroll.contentView.topAnchor),document.widthAnchor.constraint(equalTo:scroll.contentView.widthAnchor),content.leadingAnchor.constraint(equalTo:document.leadingAnchor),content.trailingAnchor.constraint(equalTo:document.trailingAnchor,constant:-8),content.topAnchor.constraint(equalTo:document.topAnchor),content.bottomAnchor.constraint(equalTo:document.bottomAnchor)])
  let menu=NSMenu();let appItem=NSMenuItem();menu.addItem(appItem);let appMenu=NSMenu();appItem.submenu=appMenu;let aboutItem=appMenu.addItem(withTitle:fsText("Über FotoSort", "About FotoSort"),action:#selector(showAbout),keyEquivalent:"");aboutItem.target=self
  appMenu.addItem(withTitle: fsText("Ordner im Viewer öffnen …", "Open folder in viewer …"), action: #selector(openViewerFolder), keyEquivalent: "").target = self
  let updates = appMenu.addItem(withTitle: fsText("Nach Updates suchen …", "Check for Updates …"), action: #selector(checkForUpdates(_:)), keyEquivalent: "")
  updates.target = self
  _ = maintenance
  appMenu.addItem(.separator());let settingsItem=appMenu.addItem(withTitle:fsText("Einstellungen …", "Settings …"),action:#selector(showSettings),keyEquivalent:",");settingsItem.target=self
  let uninstall = appMenu.addItem(withTitle: fsText("FotoSort deinstallieren …", "Uninstall FotoSort …"), action: #selector(requestUninstall(_:)), keyEquivalent: "")
  uninstall.target = self
  appMenu.addItem(.separator());appMenu.addItem(withTitle:fsText("FotoSort beenden", "Quit FotoSort"),action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q");let logItem=NSMenuItem();menu.addItem(logItem);let logMenu=NSMenu(title:fsText("Protokolle", "Logs"));logItem.submenu=logMenu;let item=logMenu.addItem(withTitle:fsText("Logordner öffnen", "Open log folder"),action:#selector(openLogs),keyEquivalent:"");item.target=self;let helpItem=NSMenuItem();menu.addItem(helpItem);let helpMenu=NSMenu(title:fsText("Hilfe", "Help"));helpItem.submenu=helpMenu;let offlineHelp=helpMenu.addItem(withTitle:fsText("FotoSort-Hilfe", "FotoSort Help"),action:#selector(openOfflineHelp),keyEquivalent:"");offlineHelp.target=self;NSApp.helpMenu=helpMenu;installStandardMenus(in:menu);NSApp.mainMenu=menu
  if let help = menu.items.last?.submenu {
   help.addItem(withTitle: fsText("Befehlsübersicht …", "Command Reference…"),
                action: #selector(openCommandReference(_:)), keyEquivalent: "").target = self
   let name = fsText("FotoSort-Befehlsuebersicht", "FotoSort-Command-Reference")
   if Bundle.main.url(forResource: name, withExtension: "pdf") != nil {
    let item = help.addItem(withTitle: fsText("Befehlsübersicht (PDF) …", "Command Reference (PDF)…"),
                            action: #selector(openCommandReference(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = "pdf"
   }
  }
  let v=NSView(frame:NSRect(x:0,y:0,width:1140,height:640));window.contentView=v
  importWorkspace = v
  projectStartView = ProjectStartView(controller: self)
  do {
   let divider=NSBox();divider.boxType = .separator
   for item in [sidebar,viewerButton,divider,scroll,actions] {item.translatesAutoresizingMaskIntoConstraints=false;v.addSubview(item)}
   NSLayoutConstraint.activate([sidebar.leadingAnchor.constraint(equalTo:v.leadingAnchor,constant:20),sidebar.topAnchor.constraint(equalTo:v.topAnchor,constant:24),sidebar.widthAnchor.constraint(equalToConstant:190),viewerButton.leadingAnchor.constraint(equalTo:sidebar.leadingAnchor),viewerButton.bottomAnchor.constraint(equalTo:v.bottomAnchor,constant:-24),divider.leadingAnchor.constraint(equalTo:sidebar.trailingAnchor,constant:12),divider.widthAnchor.constraint(equalToConstant:1),divider.topAnchor.constraint(equalTo:v.topAnchor),divider.bottomAnchor.constraint(equalTo:v.bottomAnchor),scroll.leadingAnchor.constraint(equalTo:divider.trailingAnchor,constant:24),scroll.trailingAnchor.constraint(equalTo:v.trailingAnchor,constant:-24),scroll.topAnchor.constraint(equalTo:v.topAnchor,constant:24),scroll.bottomAnchor.constraint(equalTo:actions.topAnchor,constant:-20),actions.trailingAnchor.constraint(equalTo:scroll.contentView.trailingAnchor,constant:-8),actions.leadingAnchor.constraint(equalTo:scroll.leadingAnchor),actions.bottomAnchor.constraint(equalTo:v.bottomAnchor,constant:-24)])
  }
  refreshDesign()
  let visibleHeight = NSScreen.main.map { window.contentRect(forFrameRect: $0.visibleFrame).height } ?? 888
  let startupHeight = min(880, max(window.contentMinSize.height, visibleHeight - 8))
  window.setContentSize(NSSize(width: 1140, height: startupHeight))
  v.layoutSubtreeIfNeeded();NSLog("FotoSort layout: window=%@ scroll=%@ document=%@ actions=%@",NSStringFromRect(window.frame),NSStringFromRect(scroll.frame),NSStringFromRect(document.frame),NSStringFromRect(actions.frame));NSLog("FotoSort grid: source=%@ target=%@ inventory=%@ analysis=%@",NSStringFromRect(sourceCard.frame),NSStringFromRect(targetCard.frame),NSStringFromRect(inventoryCard.frame),NSStringFromRect(analysisCard.frame));window.delegate=self;window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);if CommandLine.arguments.contains("--layout-smoke-test") { v.layoutSubtreeIfNeeded(); guard hoverHints.count == 4 else { exit(2) }; for (field,tip) in hoverHints { let r=hintRect(field); let center=field.convert(NSPoint(x:r.midX,y:r.midY),to:nil); NSLog("HINT geometry %@ %@",tip.components(separatedBy:"\n").first ?? "",NSStringFromRect(field.convert(r,to:nil))); guard !r.isEmpty, hintAt(center)?.0 === field else { NSLog("HINT hit test failed"); exit(3) }; let outside=field.convert(NSPoint(x:r.maxX+1,y:r.midY),to:nil); guard hintAt(outside)?.0 !== field else { exit(4) } }; NSLog("FOTOSORT_LAYOUT_READY"); exit(0) };if fsSnapshotDirectory() != nil {DispatchQueue.main.asyncAfter(deadline:.now()+0.8) { self.captureDocumentation() };return};startHoverHints();loadStartProjects();showProjectStart()
 }
 func applicationWillTerminate(_ notification: Notification) { maintenance.launchPreparedUninstaller() }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { false }
 func windowShouldClose(_ sender:NSWindow)->Bool { NSApp.terminate(nil);return false }
 func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
  if closing {return .terminateLater}
  if process != nil {
   if activeOperation == "execute" {
    let alert = NSAlert()
    alert.messageText = fsText("Import abbrechen und FotoSort beenden?", "Cancel the import and quit FotoSort?")
    alert.informativeText = fsText("Bereits geprüfte und kopierte Dateien bleiben im Projekt.",
                                   "Already verified and copied files stay in the project.")
    alert.addButton(withTitle: fsText("Weiter kopieren", "Keep copying"))
    alert.addButton(withTitle: fsText("Abbrechen und beenden", "Cancel and quit"))
    guard fsReadableAlert(alert) == .alertSecondButtonReturn else { return .terminateCancel }
   }
   if process == nil { return applicationShouldTerminate(sender) }
   quitAfterImport = true
   retryImport = nil
   cancel()
   return .terminateLater
  }
  if busy || viewerStarts>0 || NSApp.modalWindow != nil {maintenance.cancelUninstall();status.stringValue=fsText("Bitte laufenden Vorgang zuerst abschließen.", "Finish the current operation first.");return .terminateCancel}
  let a=NSAlert();a.messageText=fsText("FotoSort beenden?", "Quit FotoSort?");a.informativeText=fsText("Auch die von diesem Steuerfenster gestarteten Viewer werden geschlossen. Laufende Konvertierungen dürfen nicht unterbrochen werden.", "Viewers opened by this window will also close. Running conversions must not be interrupted.")
  if maintenance.hasUninstallRequest {
   a.informativeText = fsText("FotoSort und seine Viewer werden geschlossen. Anschließend fragt der Deinstaller, ob FotoSort in den Papierkorb gelegt werden soll.", "FotoSort and its viewers will close. The uninstaller will then ask whether to move FotoSort to the Trash.")
  }
  a.addButton(withTitle:fsText("Beenden", "Quit"));a.addButton(withTitle:fsText("Abbrechen", "Cancel"))
  guard fsReadableAlert(a) == .alertFirstButtonReturn else{maintenance.cancelUninstall();return .terminateCancel}
  closing=true;buttons.forEach{$0.isEnabled=false};year.isEnabled=false;saveSettings()
  viewers.removeAll{$0.isTerminated}
  if viewers.isEmpty {return .terminateNow}
  closeDeadline=Date().addingTimeInterval(8)
  // Normaler AppKit-Beendigungswunsch; der Viewer darf ablehnen.
  for viewer in viewers { _ = viewer.terminate() }
  DispatchQueue.main.async {self.awaitViewerClose()}
  return .terminateLater
 }
 func finishQuitAfterImport() {
  closing = true
  saveSettings()
  viewers.removeAll { $0.isTerminated }
  closeDeadline = Date().addingTimeInterval(8)
  for viewer in viewers { _ = viewer.terminate() }
  awaitViewerClose()
 }
 func awaitViewerClose(){
  viewers.removeAll{$0.isTerminated}
  if viewers.isEmpty {NSApp.reply(toApplicationShouldTerminate:true);return}
  if Date() >= closeDeadline {
   closing=false;maintenance.cancelUninstall();buttons.forEach{$0.isEnabled=true};year.isEnabled=true
   status.stringValue=fsText("Nicht alle Viewer konnten beendet werden. Bitte laufende Konvertierungen oder Dialoge abschließen und erneut beenden.", "Not all viewers could close. Finish conversions or dialogs and try quitting again.")
   NSApp.reply(toApplicationShouldTerminate:false);return
  }
  DispatchQueue.main.asyncAfter(deadline:.now()+0.2){self.awaitViewerClose()}
 }
 func choose(_ isTarget:Bool)->URL? {let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=isTarget;p.directoryURL=(isTarget ? dst : src) ?? base;guard p.runModal() == .OK,let u=p.url?.resolvingSymlinksInPath() else{return nil};return u}
 func invalidate(){analysisDone=false;importDone=false;viewerOpened=false;plan=nil;days.removeAllItems();dayURLs=[];status.stringValue=fsText("Analyse erfolgt automatisch vor dem Import.", "Analysis runs automatically before import.");analysisStatus.stringValue=fsText("Noch keine Importanalyse für diese Auswahl.", "No import analysis for this selection yet.");importStatus.stringValue=fsText("Noch kein Import für diese Auswahl.", "No import for this selection yet.")}
 func saveSettings() {
  let defaults = UserDefaults.standard
  defaults.set(src?.path, forKey:"source")
  defaults.set((period == nil ? dst : calendarDestination)?.path, forKey:"target")
  defaults.set(photoYear.map(String.init), forKey:"year")
  defaults.set(period == nil ? nil : dst?.path, forKey:"periodTarget")
  defaults.set(projectYear ?? 0, forKey:"periodYear")
  if fsSnapshotDirectory() == nil, projectStartView != nil {
   rememberStartProject()
   if window.contentView === projectStartView { projectStartView?.display(startProjects, controller: self) }
  }
 }
 func restoreSettings() {
  let defaults = UserDefaults.standard
  if let path = defaults.string(forKey:"source") { src=URL(fileURLWithPath:path); source.stringValue=path }
  if let path = defaults.string(forKey:"target") { dst=URL(fileURLWithPath:path); calendarDestination=dst; target.stringValue=path }
  if let raw = defaults.string(forKey:"year"),let y=Int(raw),(1900...2100).contains(y) { year.stringValue=raw }
  if let path = defaults.string(forKey:"periodTarget") {
   let folder = URL(fileURLWithPath:path)
   if let saved = try? CapturePeriod.read(in:folder) {
    period=saved; dst=folder; target.stringValue=path
    let chosen = defaults.integer(forKey:"periodYear")
    projectYear = saved.years.contains(chosen) ? chosen : saved.years.lowerBound
   }
  }
 }
 @objc func openCommandReference(_ item: NSMenuItem) {
  let name = fsText("FotoSort-Befehlsuebersicht", "FotoSort-Command-Reference")
  let format = item.representedObject as? String ?? "html"
  if let url = Bundle.main.url(forResource: name, withExtension: format)
      ?? Bundle.main.url(forResource: name, withExtension: "html"), NSWorkspace.shared.open(url) { return }
  status.stringValue = fsText("Die Befehlsübersicht konnte nicht geöffnet werden.", "The command reference could not be opened.")
 }
 @objc func openOfflineHelp(){
  guard let url=Bundle.main.url(forResource:fsEnglish ? "HELP_en" : "HELP_de",withExtension:"html"), NSWorkspace.shared.open(url) else {status.stringValue=fsText("Offline-Hilfe konnte nicht geöffnet werden.", "Offline help could not be opened.");return}
 }
 @objc func openLogs(){NSWorkspace.shared.open(fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FotoSort"))}
 @objc func survey(){guard let u=src else{status.stringValue=fsText("Bitte Quelle wählen.", "Choose a source.");return};plan=nil;status.stringValue=fsText("Aufnahmejahre werden ermittelt …", "Detecting capture years …");launch(["survey",u.path]){ok,out in
  guard ok,let data=out.data(using:.utf8),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],let counts=obj["years"] as? [String:Int] else{self.status.stringValue=out;return}
  let ordered=counts.sorted{$0.value == $1.value ? $0.key < $1.key : $0.value > $1.value}
  let previous = self.photoYear
  self.year.removeAllItems()
  self.year.addItems(withObjectValues: ordered.map { "\($0.key) · \($0.value)" })
  let index = ordered.firstIndex { Int($0.key) == previous } ?? 0
  if ordered.indices.contains(index) { self.year.selectItem(at: index); self.saveSettings() }
  else { self.year.stringValue = "" }
  let bytes=(obj["bytes"] as? NSNumber)?.int64Value ?? 0
  self.surveyCounts=counts;self.surveyUnknown=obj["unknown"] as? Int ?? 0;self.surveyTotal=counts.values.reduce(0,+)+self.surveyUnknown
  if self.metricValues.count==5 {let values=[String(self.surveyTotal),ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file),String(self.surveyUnknown),String(obj["uncertain"] as? Int ?? 0),String(obj["ignored"] as? Int ?? 0)];for (field,value) in zip(self.metricValues,values){field.stringValue=value}}
  self.status.stringValue=""
 }}
 @objc func pickSource(){if let u=choose(false){src=u;surveyCounts=[:];surveyTotal=0;metricValues.forEach{$0.stringValue="–"};source.stringValue=u.path;invalidate();saveSettings();survey()}}
 func isAnnualDestination(_ folder: URL) -> Bool {
  if folder.lastPathComponent.range(of: #"^[0-9]{4}$"#, options: .regularExpression) != nil { return true }
  if fm.fileExists(atPath: folder.appendingPathComponent(PhotoYearProject.markerName).path) { return true }
  let children = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
  return children.contains { child in
   guard (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return false }
   let name = child.lastPathComponent
   return name == "Andere-Jahre" || name == "Datum_unbekannt" || dateKey(name, year: "2000") != nil
  }
 }
 func confirmTargetFolder(_ folder: URL) -> Bool {
  guard isAnnualDestination(folder) else { return true }
  let alert = NSAlert()
  alert.alertStyle = .warning
  alert.messageText = fsText("Das Ziel ist bereits ein Jahresordner.", "The destination is already a year folder.")
  alert.informativeText = fsText("FotoSort legt Jahresordner innerhalb des Ziels an. Wähle den übergeordneten Ordner, um verschachtelte Jahresordner zu vermeiden.", "FotoSort creates year folders inside the destination. Select the parent folder to avoid nested year folders.")
  alert.addButton(withTitle: fsText("Anderen Ordner wählen", "Choose another folder"))
  alert.addButton(withTitle: fsText("Ordner trotzdem verwenden", "Use folder anyway"))
  return fsReadableAlert(alert) == .alertSecondButtonReturn
 }
 func resetImportProgress() {
  importDone = false
  importStatus.textColor = .labelColor
  importStatus.stringValue = fsText("Noch kein Import für diesen Durchlauf.", "No import for this run yet.")
  refreshDesign()
 }
 @objc func pickTarget(){
  if period != nil { choosePeriodProject(); return }
  guard let chosen = photoYear else {
   status.stringValue = fsText("Wähle zuerst ein Fotojahr.", "Choose a photo year first.")
   return
  }
  guard let folder = chooseYearDestination(chosen) else { return }
  if CapturePeriod.hasMarker(in: folder) { openPeriodProject(folder); return }
  guard confirmTargetFolder(folder) else { return }
  dst=folder;calendarDestination=folder;target.stringValue=folder.path;invalidate();saveSettings();refreshDesign()
 }
 @objc func yearChanged(){invalidate();if selectedYear() != nil {saveSettings()};refreshDesign()}
 var photoYear: Int? {
  let value = year.stringValue.components(separatedBy: " · ")[0]
  guard value.count == 4, let year = Int(value), (1900...2100).contains(year) else { return nil }
  return year
 }
 func selectedYear() -> Int? {
  guard let photoYear else {
   status.stringValue = fsText("Wähle ein Fotojahr zwischen 1900 und 2100.", "Choose a photo year between 1900 and 2100.")
   return nil
  }
  return photoYear
 }
 @objc func execute(){guard let s=src,let d=dst else{status.stringValue=fsText("Bitte Quelle und Ziel wählen.", "Choose source and destination.");return};guard workingArchiveLocation(s)?.available == true else{status.stringValue=offlineSourceNotice;return};if let period { guard approveImportRoot(d) else {return};saveSettings();plan=nil;runPeriodImport(period,source:s,destination:d);return };guard let y=selectedYear(), approveImportRoot(d.appendingPathComponent(String(y), isDirectory: true)) else{return};saveSettings();diagnostic("Analyse Filterjahr=\(y) Quelle=\(s.path) Ziel=\(d.path)",file:"FotoSort.log");plan=nil;let u=fm.temporaryDirectory.appendingPathComponent("FotoSort-plan-\(UUID().uuidString).json");analysisStatus.stringValue=fsText("Analyse läuft …", "Analysis running …");resetImportProgress();launch(["analyze",s.path,d.path,String(y),u.path]){ok,out in self.analysisStatus.stringValue=out;if ok,let data=try? Data(contentsOf:u),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],let entries=obj["entries"] as? [[String:Any]],!entries.isEmpty {let bytes=entries.reduce(Int64(0)){$0+Int64(($1["bytes"] as? NSNumber)?.int64Value ?? 0)};let unknown=entries.filter{($0["day"] as? String)=="Datum_unbekannt"}.count;let uncertain=entries.filter{($0["provenance"] as? String)?.hasPrefix("Ersatzdatum")==true}.count;self.analysisStatus.stringValue="Analyse – Fotojahr \(y)\nMedien: \(entries.count) (unbekanntes Datum: \(unknown), Ersatzdatum: \(uncertain))\nAndere Jahre: \(obj["outside"] ?? 0); ignoriert: \(obj["ignored"] ?? 0)\nDatenvolumen: \(ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file))";self.analysisDone=true;self.refreshDesign();self.plan=u;self.confirmImport()} else {if ok {self.analysisStatus.stringValue += "\nKeine importierbaren Medien; Import gesperrt."};try? self.fm.removeItem(at:u)}}}
 func confirmImport(){guard let p=plan,let y=selectedYear(),let data=try? Data(contentsOf:p),let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],obj["year"] as? Int == y,let entries=obj["entries"] as? [[String:Any]],!entries.isEmpty else{status.stringValue=fsText("Bitte zuerst das gewählte Jahr analysieren.", "Analyze the selected year first.");return};let a=NSAlert();a.messageText=fsText("Import starten?", "Start import?");let outside = obj["outside"] as? Int ?? 0;let undated = entries.filter{($0["day"] as? String)=="Datum_unbekannt"}.count;let selected = entries.count - outside - undated
  a.informativeText = fsText("Medien in der Quelle: \(entries.count), davon Fotojahr \(y): \(selected), andere Jahre: \(outside) (Ordner Andere-Jahre).", "Media in the source: \(entries.count), in photo year \(y): \(selected), other years: \(outside) (Other Years folder).")
  if undated > 0 { a.informativeText += fsText("\nUnbekanntes Datum: \(undated)", "\nUnknown date: \(undated)") }
  a.informativeText += fsText("\nIgnoriert: \(obj["ignored"] ?? 0)\n\nQuelle:\n\(src?.path ?? "")\nZiel:\n\(selectedOutputRoot()?.path ?? "")\n\nOriginale bleiben unverändert.", "\nIgnored: \(obj["ignored"] ?? 0)\n\nSource:\n\(src?.path ?? "")\nDestination:\n\(selectedOutputRoot()?.path ?? "")\n\nOriginals remain unchanged.");a.informativeText += "\n\n" + importDeduplicationHint;a.addButton(withTitle:fsText("Importieren", "Import"));a.addButton(withTitle:fsText("Abbrechen", "Cancel"));guard fsReadableAlert(a) == .alertFirstButtonReturn else{plan=nil;try? fm.removeItem(at:p);return};importStatus.stringValue=fsText("Import läuft …", "Importing …");launch(["execute",p.path]){ok,out in self.importDone=ok;self.importStatus.textColor=ok ? .systemGreen : .systemOrange;self.importStatus.stringValue=ok ? fsText("Importergebnis: ", "Import result: ")+out : "Import beendet. Erneut starten und fortsetzen.\n"+out;self.plan=nil;try? self.fm.removeItem(at:p)}}
 var settingsWindow:NSWindow?
 func applyAppearance(){let i=UserDefaults.standard.integer(forKey:"appearanceMode");NSApp.appearance=i==1 ? NSAppearance(named:.aqua) : (i==2 ? NSAppearance(named:.darkAqua) : nil)}
 @objc func changeAppearance(_ sender:NSPopUpButton){UserDefaults.standard.set(sender.indexOfSelectedItem,forKey:"appearanceMode");applyAppearance()}
 @objc func showAbout(){
  let credits=NSMutableAttributedString(string:fsText("Fotos importieren, nach Aufnahmejahr ordnen, sichten und bearbeiten.\n\nEntwickler: Volker Fickert\nApache License 2.0\nNative macOS-Anwendung · Swift / AppKit\nFFmpeg · LGPL 2.1 oder neuer\n\n", "Import, organize, review and edit photos.\n\nDeveloper: Volker Fickert\nApache License 2.0\nNative macOS application · Swift / AppKit\nFFmpeg · LGPL 2.1 or later\n\n"),attributes:[.font:NSFont.systemFont(ofSize:12),.foregroundColor:NSColor.labelColor])
  credits.append(NSAttributedString(string:"GitHub-Repository",attributes:[.link:URL(string:"https://github.com/vfi64/FotoSort")!,.font:NSFont.systemFont(ofSize:12)]))
  let style=NSMutableParagraphStyle();style.alignment = .center
  credits.addAttribute(.paragraphStyle,value:style,range:NSRange(location:0,length:credits.length))
  var options:[NSApplication.AboutPanelOptionKey:Any]=[.applicationName:"FotoSort",.credits:credits]
  if let u=Bundle.main.url(forResource:"Logo",withExtension:"png"),let logo=NSImage(contentsOf:u){options[.applicationIcon]=logo}
  NSApp.orderFrontStandardAboutPanel(options:options)
 }
 private func captureDocumentation() {
  if CommandLine.arguments.contains("--documentation-project-start"), let directory = fsSnapshotDirectory() {
   let projects = directory.appendingPathComponent("projects")
   let empty = ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_EMPTY"] == "1"
   let count = ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_MANY"] == "1" ? 11 : 3
   startProjects = empty ? [] : (0..<count).map { offset in
    let year = 2026 - offset
    return StartProject(root: projects.appendingPathComponent(String(year)), range: false, year: year,
                        sources: [directory.appendingPathComponent(offset == 1 ? fsText("Kamera", "Camera") : "iPhone")])
   }
   window.setContentSize(window.contentMinSize)
   showProjectStart()
   DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
    guard fsSnapshot(self.window, "project-start") else { exit(1) }
    let transfer = ImportOperationView(controller: self)
    transfer.heading.stringValue = fsText("Neue Fotos für 2026 suchen", "Find new photos for 2026")
    transfer.context.stringValue = fsText("Quelle  iPhone", "Source  iPhone")
    transfer.display(ImportProgressUpdate(stage: "checking", count: 1240, total: 2895))
    transfer.action(nil)
    self.window.contentMinSize = NSSize(width: 620, height: 300)
    self.window.setContentSize(NSSize(width: 620, height: 300))
    self.window.contentView = transfer
    guard fsSnapshot(self.window, "project-import") else { exit(1) }
    exit(0)
   }
   return
  }
  if !CommandLine.arguments.contains("--documentation-about-only") {
   _ = fsSnapshot(window, "control")
   showSettings()
   if let settingsWindow {
    _ = fsSnapshot(settingsWindow, "settings")
    settingsWindow.orderOut(nil)
   }
  }
  let existing = Set(NSApp.windows.map(\.windowNumber))
  showAbout()
  guard let about = NSApp.windows.first(where: { !existing.contains($0.windowNumber) }),
        fsSnapshot(about, "about") else {
   fputs("FOTOSORT_ABOUT_CAPTURE_FAIL\n", stderr)
   exit(1)
  }
  exit(0)
 }
 @objc func changeLanguage(_ sender:NSPopUpButton){
  let modes=["system","de","en"];guard modes.indices.contains(sender.indexOfSelectedItem) else{return}
  fsLanguagePrefs.set(modes[sender.indexOfSelectedItem],forKey:"mode")
  let a=NSAlert();a.messageText=fsText("Sprache gespeichert","Language saved");a.informativeText=fsText("Die Änderung wird beim nächsten Programmstart wirksam.","The change takes effect the next time FotoSort starts.");fsReadableAlert(a)
 }
 @objc func showSettings(){
  if let w=settingsWindow {w.makeKeyAndOrderFront(nil);return}
  let w=NSWindow(contentRect:NSRect(x:0,y:0,width:420,height:260),styleMask:[.titled,.closable],backing:.buffered,defer:false);w.title=fsText("Einstellungen", "Settings");w.standardWindowButton(.zoomButton)?.isEnabled=false;w.isReleasedWhenClosed=false
  let appearance=NSPopUpButton();appearance.addItems(withTitles:["System",fsText("Hell", "Light"),fsText("Dunkel", "Dark")]);appearance.selectItem(at:max(0,min(2,UserDefaults.standard.integer(forKey:"appearanceMode"))));appearance.target=self;appearance.action=#selector(changeAppearance(_:))
  let heading=NSTextField(labelWithString:fsText("Erscheinungsbild", "Appearance"));heading.font = .boldSystemFont(ofSize:16)
  let description=NSTextField(wrappingLabelWithString:fsText("Wähle die Darstellung von FotoSort. Die Einstellung wird gespeichert.", "Choose the appearance of FotoSort. Your preference is saved."))
  let language=NSPopUpButton();language.addItems(withTitles:["System","Deutsch","English"]);language.selectItem(at:["system","de","en"].firstIndex(of:fsLanguageMode) ?? 0);language.target=self;language.action=#selector(changeLanguage(_:))
  let languageHeading=NSTextField(labelWithString:fsText("Sprache (nach Neustart)","Language (after restart)"));languageHeading.font = .boldSystemFont(ofSize:16)
  let stack=NSStackView(views:[heading,appearance,description,languageHeading,language]);stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=12;stack.translatesAutoresizingMaskIntoConstraints=false
  let root=NSView();w.contentView=root;root.addSubview(stack);NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:24),stack.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-24),stack.topAnchor.constraint(equalTo:root.topAnchor,constant:20),description.widthAnchor.constraint(equalTo:stack.widthAnchor)]);settingsWindow=w;w.center();w.makeKeyAndOrderFront(nil)
 }
 var offlineSourceNotice: String {
  fsText("Quelle nicht erreichbar. Du kannst im Zielprojekt weiterarbeiten.", "Source unavailable. You can continue working in the destination project.")
 }
 func refreshDesign(){
  cancelButton.isHidden = process == nil && exportCancellation == nil; cancelButton.isEnabled = !importStopRequested || exportCancellation != nil
  sourceName.stringValue=src?.lastPathComponent ?? fsText("Keine Quelle", "No source");targetName.stringValue=dst?.lastPathComponent ?? fsText("Kein Ziel", "No destination")
  if freeSpaceDestination != dst {
   freeSpaceDestination = dst
   freeSpace.stringValue = ""
   if let destination = dst {
    DispatchQueue.global(qos: .utility).async {
     let bytes = (try? destination.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity
     DispatchQueue.main.async {
      guard self.dst == destination, let bytes else { return }
      self.freeSpace.stringValue = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) + fsText(" frei", " free")
     }
    }
   }
  }
  target.stringValue = (period != nil ? dst : photoYear.flatMap { value in
   dst?.appendingPathComponent(String(value), isDirectory: true)
  })?.path ?? fsText("Kein Ziel", "No destination")
  target.toolTip = target.stringValue
  syncCaptureScopeControls()
  let done=[src != nil && surveyTotal>0,dst != nil && (period != nil || !year.stringValue.isEmpty),analysisDone,importDone,viewerOpened]
  let sourceDetail = src.map { path in
   surveyTotal > 0 ? path.lastPathComponent + " · \(surveyTotal) " + fsText("Medien", "media") : path.lastPathComponent
  } ?? fsText("Nicht gewählt", "Not selected")
  let details=[sourceDetail,dst.map{$0.lastPathComponent+" · "+selectionTitle} ?? fsText("Nicht gewählt", "Not selected"),["analyze", "analyze-period", "additions"].contains(activeOperation) ? fsText("Läuft …", "Running …") : (analysisDone ? fsText("Abgeschlossen", "Completed") : fsText("Noch nicht ausgeführt", "Not yet performed")),activeOperation=="execute" ? fsText("Läuft …", "Running …") : (importDone ? fsText("Abgeschlossen", "Completed") : fsText("Bereit", "Ready")),viewerOpened ? fsText("Viewer gestartet", "Viewer opened") : fsText("Im Viewer prüfen", "Review in viewer")]
  let current=done.firstIndex(of:false) ?? 4
  for i in stepBadges.indices {let b=stepBadges[i];b.stringValue=done[i] ? "✓" : String(i+1);b.textColor=done[i] ? .white : (i==current ? .systemBlue : .secondaryLabelColor);b.layer?.backgroundColor=(done[i] ? NSColor.systemBlue : NSColor.clear).cgColor;b.layer?.borderWidth=1;b.layer?.borderColor=(done[i] || i==current ? NSColor.systemBlue : NSColor.separatorColor).cgColor;stepDetails[i].stringValue=details[i];stepLabels[i].textColor=i==current ? .systemBlue : .labelColor}
  let hasYearSummary = period == nil && photoYear != nil && surveyTotal > 0
  yearBar.isHidden = !hasYearSummary
  yearSummary.isHidden = !hasYearSummary
  if let photoYear, hasYearSummary {
   let selected = surveyCounts[String(photoYear), default: 0]
   let title = fsText("\(photoYear): \(selected) von \(surveyTotal) Medien", "\(photoYear): \(selected) of \(surveyTotal) media")
   yearSummary.stringValue = title
   yearBar.setAccessibilityLabel(title)
   yearBar.doubleValue = Double(selected) / Double(surveyTotal)
  }
 }
 private func activeViewer() -> NSRunningApplication? {
  viewers.removeAll { $0.isTerminated }
  return (viewers + NSRunningApplication.runningApplications(withBundleIdentifier: "local.fotosort.integration.viewer"))
   .first { !$0.isTerminated }
 }

 @objc func exportYear(){
  guard !busy,!closing,let sourceRoot=src,let work=dst,let project=(period != nil ? dst : selectedOutputRoot()),let archive=canonicalExisting(sourceRoot),let working=canonicalExisting(work) else{return}
  guard activeViewer() == nil,viewerStarts==0 else{status.stringValue=fsText("Bitte alle Viewer vor dem Export schließen.", "Close all viewers before exporting.");return}
  let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true
  guard panel.runModal() == .OK,let parent=panel.url,let canonical=canonicalExisting(parent) else{return}
  guard activeViewer() == nil,viewerStarts==0 else{status.stringValue=fsText("Bitte alle Viewer vor dem Export schließen.", "Close all viewers before exporting.");return}
  let fd=open(working.appendingPathComponent(".fotosort-import.lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600);guard fd>=0 else{status.stringValue=fsText("Sperre nicht verfügbar","Lock unavailable");return};guard flock(fd,LOCK_EX|LOCK_NB)==0 else{close(fd);status.stringValue=fsText("Arbeitsbaum gesperrt","Working tree locked");return}
  do {
   guard protectedSourcePaths.allSatisfy({ source in
    workingArchiveLocation(source).map { !workingRootsOverlap($0.url, canonical) } ?? false
   }) else { throw PhotoExport.problem("Das Exportziel überschneidet sich mit einer Quelle.", "The export destination overlaps a source.") }
   let dialog=NSAlert();dialog.messageText="Export · " + selectionTitle
   dialog.informativeText=fsText("Wähle Dateiformate und Selektionsstatus. Die Vorschau wird automatisch aktualisiert.","Choose file formats and selection status. Preview updates automatically.")
   let controls=ExportOptionsView(root:project,archive:archive,work:working,parent:canonical,period:period)
   dialog.accessoryView=controls;let start=dialog.addButton(withTitle:fsText("Export starten","Start export"));dialog.addButton(withTitle:fsText("Abbrechen","Cancel"));controls.startButton=start;controls.updatePreview()
   guard fsReadableAlert(dialog) == .alertFirstButtonReturn,let plan=controls.plan,!plan.entries.isEmpty else{close(fd);return}
   let cancellation=ExportCancellation();exportCancellation=cancellation;busy=true;activeOperation="export";buttons.forEach{$0.isEnabled=false};year.isEnabled=false;refreshDesign();progress.isIndeterminate=false;progress.minValue=0;progress.maxValue=Double(plan.entries.count);progress.doubleValue=0;progress.isHidden=false
   DispatchQueue.global(qos:.userInitiated).async {
    var result=fsText("Export erfolgreich","Export complete")
    do {try PhotoExport.execute(plan,cancel:cancellation){n in DispatchQueue.main.async{self.progress.doubleValue=Double(n);self.status.stringValue="\(n)/\(plan.entries.count)"}}} catch {result=error.localizedDescription}
    close(fd);DispatchQueue.main.async{self.exportCancellation=nil;self.busy=false;self.activeOperation="";self.buttons.forEach{$0.isEnabled=true};self.year.isEnabled=true;self.progress.stopAnimation(nil);self.progress.isIndeterminate=true;self.refreshDesign();self.status.stringValue=result}
   }
  } catch {close(fd);status.stringValue=error.localizedDescription}
 }
 @objc func refresh(){guard let root=selectedOutputRoot() else{return};days.removeAllItems();dayURLs=( (try? fm.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:.skipsHiddenFiles)) ?? []).filter{u in let v=try? u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]);return v?.isDirectory==true && v?.isSymbolicLink != true && (period.map { $0.contains(folder:u.lastPathComponent,inYear:root.lastPathComponent) } ?? (u.lastPathComponent=="Andere-Jahre" || u.lastPathComponent=="Datum_unbekannt" || u.lastPathComponent.range(of:"^[0-9]{2}-[0-9]{2}$",options:.regularExpression) != nil))}.sorted{$0.lastPathComponent<$1.lastPathComponent};days.addItems(withTitles:dayURLs.map{$0.lastPathComponent});status.stringValue=dayURLs.isEmpty ? fsText("Keine Tagesverzeichnisse gefunden.", "No day folders found.") : "\(dayURLs.count) Tagesverzeichnisse gefunden."}
 @objc func openViewerFolder() {
  let panel = NSOpenPanel()
  panel.canChooseDirectories = true
  panel.canChooseFiles = false
  let includeSubfolders = NSButton(checkboxWithTitle: fsText("Unterordner einbeziehen", "Include subfolders"), target: nil, action: nil)
  includeSubfolders.sizeToFit()
  panel.accessoryView = includeSubfolders
  panel.isAccessoryViewDisclosed = true
  guard panel.runModal() == .OK, let chosen = panel.url, let folder = canonicalExisting(chosen) else { return }
  do {
   let files = try directFolderMedia(folder, recursively: includeSubfolders.state == .on)
   launchViewer(files, day: folder, targetRoot: folder, sourceRoot: folder, direct: true)
  } catch { status.stringValue = error.localizedDescription }
 }
 @objc func openDay() {
  guard let rawDay = selectedOutputRoot(), let rawTarget = dst,
        let day = canonicalExisting(rawDay), let target = canonicalExisting(rawTarget) else {
   status.stringValue = fsText("Quelle, Ziel und Aufnahmezeit wählen.", "Choose source, destination and capture period.")
   return
  }
  do {
   launchViewer(try yearMedia(rawDay, period: period, includeSystem: true),
                day: day, targetRoot: target, sourceRoot: src, direct: false)
   if src == nil {
    status.stringValue = fsText("Projekt geöffnet. Ohne bekannte Quelle stehen nur Vorschauen zur Verfügung.",
                                "Project open. With no known source, only previews are available.")
   } else if let src, workingArchiveLocation(src)?.available == false { status.stringValue = offlineSourceNotice }
   else { status.stringValue = "" }
  }
  catch { status.stringValue = error.localizedDescription }
 }
 func launchViewer(_ files: [URL], day: URL, targetRoot: URL, sourceRoot: URL?, direct: Bool) {
  guard !closing, viewerStarts == 0 else { return }
  if let existing = activeViewer() {
   _ = existing.activate(options: [.activateAllWindows])
   status.stringValue = fsText("Schließe zuerst den offenen Viewer.", "Close the open viewer first.")
   return
  }
  guard let exe = Bundle.main.url(forResource: "viewer", withExtension: nil), !files.isEmpty else {
   status.stringValue = fsText("Keine Medien im gewählten Ordner.", "No media in the selected folder.")
   return
  }
  do {let app=fm.temporaryDirectory.appendingPathComponent("FotoSort-\(UUID().uuidString).app");let c=app.appendingPathComponent("Contents"),m=c.appendingPathComponent("MacOS"),r=c.appendingPathComponent("Resources");try fm.createDirectory(at:m,withIntermediateDirectories:true);try fm.createDirectory(at:r,withIntermediateDirectories:true);try fm.copyItem(at:exe,to:m.appendingPathComponent("Viewer"));if let model=Bundle.main.url(forResource:"LaMa",withExtension:"mlmodelc") {try? fm.createSymbolicLink(at:r.appendingPathComponent("LaMa.mlmodelc"),withDestinationURL:model)};for (name, formats) in [("commands", ["json"]), ("FotoSort-Befehlsuebersicht", ["html", "pdf"]), ("FotoSort-Command-Reference", ["html", "pdf"])] {
 for format in formats {
  if let resource = Bundle.main.url(forResource: name, withExtension: format) {
   try fm.copyItem(at: resource, to: r.appendingPathComponent(resource.lastPathComponent))
  }
 }
};for name in ["HELP_de","HELP_en"] {guard let help=Bundle.main.url(forResource:name,withExtension:"html") else{throw NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:fsText("Offline-Hilfe fehlt", "Offline help missing")])};try fm.copyItem(at:help,to:r.appendingPathComponent(name+".html"))};let images=Bundle.main.resourceURL!.appendingPathComponent("help-assets",isDirectory:true);try fm.copyItem(at:images,to:r.appendingPathComponent("help-assets",isDirectory:true));guard let ff=Bundle.main.url(forResource:"ffmpeg",withExtension:nil) else{throw NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:fsText("Integriertes FFmpeg fehlt", "Bundled FFmpeg missing")])};try fm.copyItem(at:ff,to:m.appendingPathComponent("ffmpeg"));try JSONEncoder().encode(files.map{$0.path}).write(to:r.appendingPathComponent("paths.json"));try JSONEncoder().encode(day.path).write(to:r.appendingPathComponent("day.json"));try JSONEncoder().encode(targetRoot.path).write(to:r.appendingPathComponent("target.json"));if let sourceRoot {try JSONEncoder().encode(sourceRoot.path).write(to:r.appendingPathComponent("source.json"))};if !direct {try JSONEncoder().encode(protectedSourcePaths.map(\.path)).write(to:r.appendingPathComponent("protected-sources.json"))};if direct {try JSONEncoder().encode(day.path).write(to:r.appendingPathComponent("direct-folder.json"))} else if let period {try JSONEncoder().encode(period).write(to:r.appendingPathComponent("period.json"))};if let icon=Bundle.main.url(forResource:"ViewerIcon",withExtension:"icns") ?? Bundle.main.url(forResource:"AppIcon",withExtension:"icns") {try fm.copyItem(at:icon,to:r.appendingPathComponent("ViewerIcon.icns"))};if let logo=Bundle.main.url(forResource:"Logo",withExtension:"png"){try fm.copyItem(at:logo,to:r.appendingPathComponent("Logo.png"))};let info:[String:Any]=["CFBundleLocalizations":["de","en"],"CFBundleDevelopmentRegion":"en","CFBundleExecutable":"Viewer","CFBundleIdentifier":"local.fotosort.integration.viewer","CFBundleName":"FotoSort Viewer","CFBundleIconFile":"ViewerIcon.icns","CFBundlePackageType":"APPL","CFBundleVersion":Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "1","CFBundleShortVersionString":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""];try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0).write(to:c.appendingPathComponent("Info.plist"));let configuration=NSWorkspace.OpenConfiguration();configuration.createsNewApplicationInstance=false;configuration.arguments=["-AppleLanguages",fsEnglish ? "(en)" : "(de)"];viewerStarts+=1;NSWorkspace.shared.openApplication(at:app,configuration:configuration){ running,error in DispatchQueue.main.async {self.viewerStarts-=1;if let running=running {self.viewers.removeAll{$0.isTerminated};self.viewers.append(running);self.viewerOpened=true;self.refreshDesign()};if let error=error {self.status.stringValue="Viewerstart fehlgeschlagen: \(error.localizedDescription)";diagnostic("0069 Viewerstart fehlgeschlagen: \(error.localizedDescription)",file:"FotoSort.log")} else {diagnostic("0069 Viewerprozess gestartet: \(running?.processIdentifier ?? -1)",file:"FotoSort.log")}}}}catch{status.stringValue="Viewerstart fehlgeschlagen: \(error)"}}
}
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--navigation-selftest" {
    do { try navigationSelfTest(); exit(0) }
    catch { fputs("NAVIGATION FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 6 && CommandLine.arguments[1] == "--period-project-selftest" {
    let paths = CommandLine.arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }
    do { try periodProjectSelfTest(paths[0], paths[1], paths[2], paths[3]); exit(0) }
    catch { fputs("PERIOD CONTROLLER FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.contains("--export-selftest") {do{try exportSelfTest();exit(0)}catch{fputs("EXPORT SELFTEST FAIL: \(error.localizedDescription)\n",stderr);exit(1)}}
let app=NSApplication.shared;let controller=Controller();app.setActivationPolicy(.regular);app.delegate=controller;app.run()


// Keep native alert buttons and modality; give long information a readable text column.
@discardableResult func fsReadableAlert(_ alert:NSAlert) -> NSApplication.ModalResponse {
    if alert.accessoryView == nil && !alert.informativeText.isEmpty {
        let width:CGFloat = min(540, max(280, (NSScreen.main?.visibleFrame.width ?? 800)-140))
        let label=NSTextField(wrappingLabelWithString:alert.informativeText)
        label.font=NSFont.systemFont(ofSize:13)
        label.isSelectable=true
        label.preferredMaxLayoutWidth=width
        let height=label.cell?.cellSize(forBounds:NSRect(x:0,y:0,width:width,height:10000)).height ?? 100
        label.frame=NSRect(x:0,y:0,width:width,height:ceil(height)+8)
        alert.informativeText=""
        alert.accessoryView=label
    }
    return runDecisionAlert(alert)
}


// Documentation-only capture; never reads the desktop or other applications.
func fsSnapshotDirectory() -> URL? {
    guard CommandLine.arguments.contains("--documentation-snapshots"), let p=ProcessInfo.processInfo.environment["FOTOSORT_SNAPSHOT_DIR"], !p.isEmpty else{return nil}
    return URL(fileURLWithPath:p,isDirectory:true)
}
@discardableResult func fsSnapshot(_ window:NSWindow,_ name:String)->Bool {
    guard let dir=fsSnapshotDirectory(),let view=window.contentView else{return false}
    window.makeKeyAndOrderFront(nil)
    view.layoutSubtreeIfNeeded();window.displayIfNeeded()
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.15))
    view.layoutSubtreeIfNeeded();view.displayIfNeeded()
    let rect=view.bounds
    guard rect.width>0,rect.height>0,let bitmap=view.bitmapImageRepForCachingDisplay(in:rect) else{return false}
    view.cacheDisplay(in:rect,to:bitmap)
    guard let image=bitmap.cgImage, let context=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return false}
    window.effectiveAppearance.performAsCurrentDrawingAppearance {
        let background = NSColor.windowBackgroundColor.usingColorSpace(.deviceRGB) ?? NSColor.darkGray
        context.setFillColor(background.cgColor)
    }
    let area=CGRect(x:0,y:0,width:CGFloat(image.width),height:CGFloat(image.height))
    context.fill(area);context.draw(image,in:area)
    guard let opaque=context.makeImage(),let data=NSBitmapImageRep(cgImage:opaque).representation(using:.png,properties:[:]) else{return false}
    do {try data.write(to:dir.appendingPathComponent(name+".png"),options:.atomic);return true} catch {NSLog("Snapshot failed: %@",name);return false}
}
