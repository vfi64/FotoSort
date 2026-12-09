
import AppKit
import ImageIO
import AVFoundation
import CoreMedia
import AVKit

final class PreviewView: NSView {
    var image: NSImage? { didSet { needsDisplay = true } }
    var zoom: CGFloat = 1 { didSet { clampPan(); needsDisplay = true } }
    var pan = NSPoint.zero
    func clampPan() {
        guard let im = image, im.size.width > 0, im.size.height > 0 else { pan = .zero; return }
        let scale = min(bounds.width/im.size.width,bounds.height/im.size.height)*zoom
        let x = max(0,(im.size.width*scale-bounds.width)/2)
        let y = max(0,(im.size.height*scale-bounds.height)/2)
        pan.x = min(x,max(-x,pan.x)); pan.y = min(y,max(-y,pan.y))
    }
    func shift(_ x:CGFloat,_ y:CGFloat) { pan.x += x; pan.y += y; clampPan(); needsDisplay = true }
    func actualSize() { guard let im=image else{return}; zoom=max(1,1/min(bounds.width/im.size.width,bounds.height/im.size.height)) }
    override func mouseDown(with event:NSEvent) { if event.clickCount==2 { if zoom>1 { zoom=1; pan = .zero } else { actualSize() } } }
    override func mouseDragged(with event:NSEvent) { shift(event.deltaX,-event.deltaY) }
    override func scrollWheel(with event:NSEvent) { if event.modifierFlags.contains(.command) { zoom=min(4,max(1,zoom*(1+event.scrollingDeltaY*0.02))) } else { shift(event.scrollingDeltaX,-event.scrollingDeltaY) } }
    override func magnify(with event:NSEvent) { zoom = min(4,max(1,zoom*(1+event.magnification))) }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill(); NSBezierPath(rect: bounds).fill()
        guard let image = image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = min(bounds.width/image.size.width, bounds.height/image.size.height) * zoom
        let w = image.size.width * scale, h = image.size.height * scale
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        image.draw(in: NSRect(x: (bounds.width-w)/2+pan.x, y: (bounds.height-h)/2+pan.y, width:w,height:h), from:.zero, operation:.sourceOver, fraction:1)
        NSGraphicsContext.restoreGraphicsState()
    }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); clampPan(); needsDisplay = true }
}

final class GroupHandle: NSTextField {
    var onDrag: ((NSEvent,Int)->Void)?
    override func mouseDown(with event:NSEvent) { onDrag?(event,0) }
    override func mouseDragged(with event:NSEvent) { onDrag?(event,1) }
    override func mouseUp(with event:NSEvent) { onDrag?(event,2) }
}
final class GroupBox: NSBox {
    var groupName = ""
    func updatePalette() {
        let dark = effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        fillColor = dark ? NSColor(srgbRed:0.19,green:0.23,blue:0.30,alpha:1) : NSColor(srgbRed:0.92,green:0.95,blue:0.99,alpha:1)
        borderColor = dark ? NSColor(srgbRed:0.39,green:0.45,blue:0.54,alpha:1) : NSColor(srgbRed:0.81,green:0.85,blue:0.91,alpha:1)
        needsDisplay = true
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updatePalette()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePalette()
    }
}
final class ToolCanvas: NSView { override var isFlipped: Bool { true } }

final class Viewer: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let paths: [URL]
    let window = NSWindow(contentRect: NSRect(x:0,y:0,width:1000,height:700), styleMask:[.titled,.closable,.resizable,.miniaturizable], backing:.buffered,defer:false)
    let picture = PreviewView()
    let video = AVPlayerView()
    var isVideo: Bool { ["mov","mp4","m4v","mpg"].contains(paths[index].pathExtension.lowercased()) }
    let controls = NSStackView()
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:950,height:310),styleMask:[.titled,.utilityWindow,.resizable,.closable],backing:.buffered,defer:false)
    let dock = NSView()
    var groupOrder: [String] = []
    var hiddenGroups: Set<String> = []
    var showCaptions = false
    let customize = NSButton(title:"Werkzeuge anpassen …",target:nil,action:nil)
    var mode = 0
    var separate = true
    var hidden = false
    var states: [Int] = []
    var undo: [(Int,Int,Int)] = []
    var redo: [(Int,Int,Int)] = []
    var quality = 1600
    var generation = 0
    var playing = false
    var visible: [Int] { paths.indices.filter { mode == 0 || states[$0] == mode } }
    var valid: Bool { visible.contains(index) }
    var buttons: [String:NSButton] = [:]
    let commands: [(String,String,String)] = [
      ("first","⏮","Erstes Bild · ⌘↑"),("back10","−10","Zehn zurück · Ctrl↑"),("back","◀","Zurück · ↑ / ⇧Leertaste"),("next","▶","Behalten und weiter · ↓ / Leertaste"),("forward10","+10","Zehn vor · Ctrl↓"),("last","⏭","Letztes Bild · ⌘↓"),("reject","🔴","Aussortieren und weiter · A"),("restore","↩","Zurücklegen · B"),("undo","↶","Rückgängig · ⌘Z"),("redo","↷","Wiederholen · ⌘⇧Z"),
      ("all","Alle","Alle · F1"),("keep","🟢","Behaltene · F2"),("red","🔴","Aussortierte · F3"),("yellow","🟡","Ungesichtete · F4"),("minus","−","Verkleinern · −"),("fit","Einpassen","Einpassen · 0"),("plus","+","Vergrößern · +"),("actual","100%","100 Prozent · Doppelklick"),("left","←","Ausschnitt links · ⇧←"),("right","→","Ausschnitt rechts · ⇧→"),("up","↑","Ausschnitt oben · ⇧↑"),("down","↓","Ausschnitt unten · ⇧↓"),
      ("q1","1","Schnelle Vorschau · 1"),("q2","2","Standard · 2"),("q3","3","Detail · 3"),("play","⏯","Video starten/pausieren · K"),("full","⛶","Vollbild · Ctrl⌘F"),("toggle","Leiste","Ein-/ausblenden · T"),("detach","↗","Integriert/separat · ⇧T"),("help","?","Tastaturübersicht · ?")]
    func save() { UserDefaults.standard.set(states,forKey:"states"); UserDefaults.standard.set(mode,forKey:"filter"); UserDefaults.standard.set(separate,forKey:"separate"); UserDefaults.standard.set(hidden,forKey:"hidden") }
    func filter(_ m:Int) { mode=m; if !valid { index=visible.first ?? index }; save(); show() }
    func change(_ value:Int, advance:Bool) {
        guard valid else { return }; let old=states[index]; let i=index; let list=visible; let pos=list.firstIndex(of:i) ?? 0
        if old != value { states[i]=value; undo.append((i,old,value)); redo.removeAll() }
        if advance || !valid { let v=visible; if !v.isEmpty { index=v[min(pos + (v.contains(i) && advance ? 1:0),v.count-1)] } }
        save(); show()
    }
    func history(_ reverse:Bool) { if reverse { guard let a=undo.popLast() else{return}; states[a.0]=a.1; redo.append(a); index=a.0 } else { guard let a=redo.popLast() else{return}; states[a.0]=a.2; undo.append(a); index=a.0 }; if !valid { index=visible.first ?? index }; save(); show() }
    @objc func clicked(_ sender:NSButton) { perform(sender.identifier?.rawValue ?? "") }
    func perform(_ c:String, repeatKey:Bool=false) {
        switch c {
        case "first": move(-paths.count); case "last": move(paths.count); case "back": move(-1); case "back10": move(-10); case "forward10": move(10)
        case "next": if repeatKey || !valid || states[index]==2 { move(1) } else { change(1,advance:true) }
        case "reject": if !repeatKey && valid && states[index] != 2 { change(2,advance:true) }
        case "restore": if !repeatKey && valid && states[index]==2 { change(1,advance:false) }
        case "undo": if !repeatKey { history(true) }; case "redo": if !repeatKey { history(false) }
        case "all": filter(0); case "keep": filter(1); case "red": filter(2); case "yellow": filter(3)
        case "minus": zoomOut(); case "plus": zoomIn(); case "fit": resetZoom(); case "actual": picture.actualSize()
        case "left": picture.shift(40,0); case "right": picture.shift(-40,0); case "up": picture.shift(0,-40); case "down": picture.shift(0,40)
        case "q1","q2","q3": quality = c == "q1" ? 512 : (c == "q2" ? 1600 : 2560); generation += 1; cache.removeAll(); pending.removeAll(); show()
        case "play": if valid && isVideo { if video.player?.timeControlStatus == .playing { video.player?.pause(); playing=false } else { picture.isHidden=true; video.isHidden=false; if video.player == nil { startVideo() } else { video.player?.play(); playing=true } } }
        case "full": window.toggleFullScreen(nil)
        case "toggle": if repeatKey { break }; hidden.toggle(); layoutTools(); save()
        case "detach": if repeatKey { break }; storeLayout(); separate.toggle(); loadLayout(); rebuildGroups(); layoutTools(); save()
        case "help": let a=NSAlert(); a.messageText="FotoSort – Bedienung"; a.informativeText=commands.map{$0.2}.joined(separator:"\n"); a.runModal()
        default: break
        }
        refreshButtons()
    }
    func refreshButtons() { for (key,b) in buttons { b.state = ((key == ["all","keep","red","yellow"][mode]) || (key == (quality==512 ? "q1":quality==1600 ? "q2":"q3"))) ? .on : .off; b.isEnabled = !(["reject","restore","next","play"].contains(key) && !valid) && !(key=="restore" && states[index] != 2) && !(key=="reject" && states[index]==2) && !(key=="play" && !isVideo) } }
    func layoutTools() {
        NSLayoutConstraint.deactivate(toolConstraints); toolScroll.removeFromSuperview(); panel.orderOut(nil); dock.isHidden=hidden || separate
        if !hidden {
            let host = separate ? panel.contentView! : dock
            host.addSubview(toolScroll)
            toolConstraints=[toolScroll.leadingAnchor.constraint(equalTo:host.leadingAnchor),toolScroll.trailingAnchor.constraint(equalTo:host.trailingAnchor),toolScroll.topAnchor.constraint(equalTo:host.topAnchor),toolScroll.bottomAnchor.constraint(equalTo:host.bottomAnchor)]
            NSLayoutConstraint.activate(toolConstraints)
            if separate { panel.orderFront(nil) }
        }
        buttons["detach"]?.title = showCaptions ? (separate ? "Integrieren" : "Separieren") : ""
        buttons["detach"]?.toolTip = separate ? "Werkzeuge integrieren · ⇧T" : "Werkzeuge in separates Fenster verschieben · ⇧T"
        resizeCanvas()
        synchronizeWindows(from: window)
    }
    var dockHeight:NSLayoutConstraint?
    var toolConstraints: [NSLayoutConstraint] = []
    let toolScroll = NSScrollView()
    let toolDocument = ToolCanvas(frame:NSRect(x:0,y:0,width:960,height:300))
    var positions: [String:NSPoint] = [:]
    var boxes: [String:NSView] = [:]
    var dragStart = NSPoint.zero
    var dragOrigin = NSPoint.zero
    var layoutKey: String { separate ? "palette" : "dock" }
    var autoplay = true
    var videoEnd: NSObjectProtocol?
    var currentVideoIndex: Int?
    func storeLayout() {
        let d=UserDefaults.standard; d.set(positions.mapValues { [Double($0.x),Double($0.y)] },forKey:layoutKey+"Positions"); d.set(Array(hiddenGroups),forKey:"sharedHidden"); d.set(showCaptions,forKey:"sharedCaptions")
    }
    func loadLayout() {
        let d=UserDefaults.standard; positions=[:]; for (k,v) in d.dictionary(forKey:layoutKey+"Positions") ?? UserDefaults(suiteName:"local.fotosort.preview.v26")?.dictionary(forKey:layoutKey+"Positions") ?? [:] { if let a=v as? [Double], a.count==2, a.allSatisfy({$0.isFinite && $0>=0 && $0<10000}) { positions[k]=NSPoint(x:a[0],y:a[1]) } }; hiddenGroups=Set(d.stringArray(forKey:"sharedHidden") ?? UserDefaults(suiteName:"local.fotosort.preview.v26")?.stringArray(forKey:"sharedHidden") ?? []); showCaptions=d.object(forKey:"sharedCaptions") as? Bool ?? UserDefaults(suiteName:"local.fotosort.preview.v26")?.object(forKey:"sharedCaptions") as? Bool ?? false
    }
    func snap(_ x:CGFloat)->CGFloat { max(8,(x/8).rounded()*8) }
    func free(_ r:NSRect,_ name:String)->Bool { !boxes.contains { $0.key != name && $0.value.frame.insetBy(dx:-4,dy:-4).intersects(r) } }
    func resizeCanvas() { let w=boxes.values.map{$0.frame.maxX}.max() ?? 0; let h=boxes.values.map{$0.frame.maxY}.max() ?? 40; toolDocument.frame.size=NSSize(width:max(300,w+8),height:max(40,h+8)); dockHeight?.constant=hidden || separate ? 0 : min(max(80,window.contentRect(forFrameRect:window.frame).height-180),h+8); if separate && !hidden { let desired=min(h+8, (panel.screen ?? NSScreen.main)?.visibleFrame.height ?? 700); if abs((panel.contentView?.bounds.height ?? 0)-desired)>2 { panel.setContentSize(NSSize(width:panel.contentView?.bounds.width ?? 950,height:desired)) } } }
    func drag(_ name:String,_ event:NSEvent,_ phase:Int) {
        guard let box=boxes[name] else{return}; let point=toolDocument.convert(event.locationInWindow,from:nil)
        if phase==0 { dragStart=point; dragOrigin=box.frame.origin; return }
        let proposed=NSPoint(x:snap(dragOrigin.x+point.x-dragStart.x),y:snap(dragOrigin.y+point.y-dragStart.y)); let r=NSRect(origin:proposed,size:box.frame.size); let ok=free(r,name)
        if phase==1 { box.frame.origin=proposed; box.alphaValue=ok ? 0.8 : 0.4; return }
        box.alphaValue=1; box.frame.origin=ok ? proposed : dragOrigin; positions[name]=box.frame.origin; resizeCanvas(); storeLayout()
    }
    let groups: [(String,[String])] = [
        ("Navigation",["first","back10","back","next","forward10","last"]),
        ("Sichtung",["reject","restore","undo","redo"]),
        ("Anzeigen",["all","yellow","keep","red"]),
        ("Zoom",["minus","fit","plus","actual"]),
        ("Vorschauqualität",["q1","q2","q3"]),
        ("Fenster und Hilfe",["detach","toggle","full","help"])]
    let icons: [String:String] = ["first":"backward.end.fill","back10":"backward.fill","back":"chevron.left","next":"chevron.right","forward10":"forward.fill","last":"forward.end.fill","reject":"xmark.circle.fill","restore":"arrow.uturn.backward.circle","undo":"arrow.uturn.backward","redo":"arrow.uturn.forward","all":"square.grid.2x2","yellow":"circle.fill","keep":"circle.fill","red":"circle.fill","minus":"minus.magnifyingglass","fit":"arrow.up.left.and.arrow.down.right","plus":"plus.magnifyingglass","actual":"1.magnifyingglass","left":"arrow.left","right":"arrow.right","up":"arrow.up","down":"arrow.down","q1":"hare","q2":"photo","q3":"photo.on.rectangle","play":"playpause.fill","full":"arrow.up.left.and.arrow.down.right","toggle":"rectangle.bottomthird.inset.filled","detach":"macwindow.on.rectangle","help":"questionmark.circle"]
    let captions: [String:String] = ["first":"Anfang","back10":"10 zurück","back":"Zurück","next":"Behalten / weiter","forward10":"10 vor","last":"Ende","reject":"Aussortieren","restore":"Zurücklegen","undo":"Rückgängig","redo":"Wiederholen","all":"Alle","yellow":"Ungesichtet","keep":"Behalten","red":"Aussortiert","minus":"Kleiner","fit":"Einpassen","plus":"Größer","actual":"100 %","left":"Links","right":"Rechts","up":"Oben","down":"Unten","q1":"Schnell","q2":"Standard","q3":"Detail","play":"Play / Pause","full":"Vollbild","toggle":"Ausblenden","detach":"Separieren","help":"Hilfe"]
    func makeGroup(_ title:String,_ keys:[String]) -> NSView {
        let box=GroupBox(); box.groupName=title; box.titlePosition = .noTitle; box.boxType = .custom
        box.borderWidth=1.5; box.cornerRadius=7; box.borderColor = .separatorColor
        box.updatePalette()
        let row=NSStackView(); row.orientation = .horizontal; row.spacing=5; row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints=false
        let host=NSView(); box.contentView=host; host.addSubview(row)
        let header=NSStackView(); header.orientation = .horizontal; header.spacing=6; header.translatesAutoresizingMaskIntoConstraints=false
        let handle=GroupHandle(frame:.zero); handle.stringValue="⠿  " + title; handle.isEditable=false; handle.isSelectable=false; handle.isBordered=false; handle.drawsBackground=false; handle.font = .boldSystemFont(ofSize:12); handle.toolTip="Gruppe frei auf dem Raster verschieben"; handle.onDrag = { [weak self] e,phase in self?.drag(title,e,phase) }
        let close=NSButton(title:"",target:self,action:#selector(hideGroup(_:))); close.identifier=NSUserInterfaceItemIdentifier(title); close.image=NSImage(systemSymbolName:"xmark.circle.fill",accessibilityDescription:"Gruppe ausblenden"); close.isBordered=false; close.toolTip="Gruppe ausblenden – über Werkzeuge anpassen wieder einblenden"
        handle.setContentCompressionResistancePriority(.required,for:.horizontal); handle.setContentHuggingPriority(.defaultHigh,for:.horizontal); header.addArrangedSubview(handle); header.addArrangedSubview(NSView()); header.addArrangedSubview(close); host.addSubview(header)
        NSLayoutConstraint.activate([header.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:6),header.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-6),header.topAnchor.constraint(equalTo:host.topAnchor,constant:5),close.widthAnchor.constraint(equalToConstant:22)])
        for key in keys {
            guard let command=commands.first(where:{$0.0==key}) else {continue}
            let b=NSButton(title:captions[key] ?? key,target:self,action:#selector(clicked(_:)))
            b.identifier=NSUserInterfaceItemIdentifier(key); b.bezelStyle = .rounded; b.controlSize = .regular
            b.font = NSFont.systemFont(ofSize:11); b.imagePosition = showCaptions ? .imageAbove : .imageOnly; if !showCaptions { b.title = "" }
            b.image=NSImage(systemSymbolName:icons[key] ?? "questionmark",accessibilityDescription:command.2)
            b.toolTip=command.2; b.setAccessibilityLabel(command.2)
            if ["yellow","keep","red","reject"].contains(key) {
                let color:NSColor = key == "yellow" ? .systemYellow : key == "keep" ? .systemGreen : .systemRed
                let dot=NSImage(size:NSSize(width:16,height:16),flipped:false) { rect in
                    color.setFill(); let circle=NSBezierPath(ovalIn:rect.insetBy(dx:2,dy:2)); circle.fill(); NSColor.labelColor.withAlphaComponent(0.55).setStroke(); circle.lineWidth=1; circle.stroke(); return true
                }; dot.isTemplate=false; b.image=dot
            }
            b.setButtonType(["all","yellow","keep","red","q1","q2","q3"].contains(key) ? .pushOnPushOff : .momentaryPushIn)
            buttons[key]=b; row.addArrangedSubview(b)
            b.heightAnchor.constraint(greaterThanOrEqualToConstant:showCaptions ? 48 : 32).isActive=true
        }
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo:host.leadingAnchor,constant:6),row.trailingAnchor.constraint(equalTo:host.trailingAnchor,constant:-6),row.topAnchor.constraint(equalTo:header.bottomAnchor,constant:5),row.bottomAnchor.constraint(equalTo:host.bottomAnchor,constant:-3)])
        return box
    }


    func rebuildGroups() {
        for v in toolDocument.subviews { v.removeFromSuperview() }; boxes.removeAll(); buttons.removeAll()
        let active = groupOrder.filter { !hiddenGroups.contains($0) }
        let required = active.reduce(CGFloat(8)) { total, name in
            guard let g=groups.first(where:{$0.0==name}) else { return total }
            return total + ceil((max(CGFloat(name.count)*8+76,CGFloat(g.1.count)*(showCaptions ? 104 : 44)+16)+4)/8)*8
        } + 8
        if !separate {
            let screen = (window.screen ?? NSScreen.main)?.visibleFrame
            let needed = required + 16
            if let screen=screen, window.frame.width < needed, needed <= screen.width {
                var f=window.frame; f.size.width=needed; f.origin.x=min(max(f.origin.x,screen.minX),screen.maxX-needed)
                window.setFrame(f,display:false)
            }
        }
        let limit:CGFloat = max(300, separate ? (panel.contentView?.bounds.width ?? 950) : window.contentRect(forFrameRect:window.frame).width-16)
        if !separate && required <= limit { positions.removeAll() }
        for name in groupOrder where !hiddenGroups.contains(name) {
            guard let g=groups.first(where:{$0.0==name}) else {continue}
            let box=makeGroup(g.0,g.1); let width:CGFloat=max(CGFloat(name.count)*8+76,CGFloat(g.1.count)*(showCaptions ? 104 : 44)+16); let height:CGFloat=showCaptions ? 88 : 72
            var r=NSRect(x:8,y:8,width:width,height:height)
            if let pos=positions[name] { r.origin=pos }
            if positions[name]==nil || r.maxX > limit-8 || !free(r,name) {
                var found=false
                for y in stride(from:8,through:10000,by:8) { for x in stride(from:8,through:max(8,Int(limit-width-8)),by:8) { r.origin=NSPoint(x:x,y:y); if free(r,name) { found=true; break } }; if found {break} }
            }
            box.frame=r; toolDocument.addSubview(box); boxes[name]=box; positions[name]=r.origin
        }
        resizeCanvas(); refreshButtons(); storeLayout()
    }
    @objc func openCustomization(_ sender: Any?) {
        let menu=NSMenu(title:"Werkzeuge anpassen")
        func item(_ title:String,_ action:Selector,_ value:String="") -> NSMenuItem {
            let m=NSMenuItem(title:title,action:action,keyEquivalent:""); m.target=self; m.representedObject=value; return m
        }
        let labels=item("Icon-Beschriftungen anzeigen",#selector(toggleCaptions)); labels.state=showCaptions ? .on : .off; menu.addItem(labels)
        menu.addItem(.separator())
        for name in groupOrder {
            let group=NSMenuItem(title:name,action:nil,keyEquivalent:""); let sub=NSMenu(title:name); group.submenu=sub
            let visible=item("Gruppe anzeigen",#selector(toggleGroup(_:)),name); visible.state=hiddenGroups.contains(name) ? .off : .on; sub.addItem(visible)
            sub.autoenablesItems=false
            menu.addItem(group)
        }
        menu.addItem(.separator()); menu.addItem(item("Standardanordnung wiederherstellen",#selector(resetGroups)))
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }
    @objc func hideGroup(_ sender:NSButton) { if let name=sender.identifier?.rawValue { hiddenGroups.insert(name); updateGroups() } }
    func updateGroups() { rebuildGroups(); layoutTools() }
    @objc func toggleCaptions() { showCaptions.toggle(); updateGroups() }
    @objc func toggleGroup(_ sender:NSMenuItem) { guard let name=sender.representedObject as? String else{return}; if hiddenGroups.contains(name) { hiddenGroups.remove(name) } else { hiddenGroups.insert(name) }; updateGroups() }
    @objc func moveGroup(_ sender:NSMenuItem) { guard let value=sender.representedObject as? String, let i=groupOrder.firstIndex(of:String(value.dropFirst())) else{return}; let j=i+(value.hasPrefix("-") ? -1 : 1); guard groupOrder.indices.contains(j) else{return}; groupOrder.swapAt(i,j); updateGroups() }
    @objc func resetGroups() { groupOrder=["Navigation","Sichtung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; hiddenGroups=Set<String>(); positions.removeAll(); showCaptions=false; updateGroups() }

    let status = NSTextField(labelWithString: "")
    var index = 0
    var cache: [Int: CGImage] = [:]
    var pending: Set<Int> = []
    let queue = DispatchQueue(label:"FotoSort.preview", qos:.userInitiated)
    var monitor: Any?
    init(_ paths: [URL]) { self.paths = paths; super.init(); states = (UserDefaults.standard.array(forKey:"states") ?? UserDefaults(suiteName:"local.fotosort.preview.v26")?.array(forKey:"states")) as? [Int] ?? Array(repeating:3,count:paths.count); if states.count != paths.count || states.contains(where: { !(1...3).contains($0) }) { states=Array(repeating:3,count:paths.count) }; let d=UserDefaults.standard; let old=UserDefaults(suiteName:"local.fotosort.preview.v26"); mode=min(3,max(0,(d.object(forKey:"filter") as? Int) ?? old?.integer(forKey:"filter") ?? 0)); separate=(d.object(forKey:"separate") as? Bool) ?? true; hidden=(d.object(forKey:"hidden") as? Bool) ?? false; index=visible.first ?? 0 }
    let pathField = NSTextField(labelWithString: "")
    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "FotoSort – Vorschauprototyp (nur Lesen)"
        let root = NSView(); window.contentView = root
        window.contentMinSize = NSSize(width:420,height:300)
        let menu = NSMenu()
        let appItem = NSMenuItem(); menu.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle:"FotoSort beenden", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        NSApp.mainMenu = menu
        let viewItem=NSMenuItem(title:"Ansicht",action:nil,keyEquivalent:""); menu.addItem(viewItem); let viewMenu=NSMenu(title:"Ansicht"); viewItem.submenu=viewMenu
        for (title,key,action) in [("Werkzeugleiste","t",#selector(toggleTools)),("Leiste umschalten","T",#selector(detachTools))] { let item=viewMenu.addItem(withTitle:title,action:action,keyEquivalent:key); item.target=self }
        panel.title="FotoSort – Werkzeuge"; panel.isReleasedWhenClosed=false; panel.hidesOnDeactivate=true; panel.isFloatingPanel=true
        controls.orientation = .vertical; controls.alignment = .leading; controls.spacing=5; controls.translatesAutoresizingMaskIntoConstraints=false
        let defaults = UserDefaults.standard

        groupOrder=["Navigation","Sichtung","Anzeigen","Zoom","Vorschauqualität","Fenster und Hilfe"]; loadLayout(); autoplay=defaults.object(forKey:"autoplay") as? Bool ?? UserDefaults(suiteName:"local.fotosort.preview.v26")?.object(forKey:"autoplay") as? Bool ?? true
        panel.delegate=self; window.delegate=self
        let auto=viewMenu.addItem(withTitle:"Videos automatisch starten",action:#selector(toggleAutoplay(_:)),keyEquivalent:""); auto.target=self; auto.state=autoplay ? .on : .off
        customize.target=self; customize.action=#selector(openCustomization(_:)); customize.toolTip="Werkzeuggruppen einblenden, verschieben und Beschriftungen ändern"
        if let screen=NSScreen.main {
            let f=screen.visibleFrame
            let required = groups.reduce(CGFloat(16)) { total, group in
                let width = max(CGFloat(group.0.count)*8+76, CGFloat(group.1.count)*44+16)
                return total + ceil((width+4)/8)*8
            }
            let pw = min(f.width-24, max(300,required)), ph:CGFloat=100
            panel.setFrame(NSRect(x:f.minX+12,y:f.minY+8,width:pw,height:ph),display:false)
            window.setFrame(NSRect(x:f.minX+12,y:f.minY+ph+16,width:pw,height:max(300,f.height-ph-28)),display:false)
        }
        rebuildGroups()
        let customizeItem=viewMenu.addItem(withTitle:"Werkzeuge anpassen …",action:#selector(openCustomization(_:)),keyEquivalent:""); customizeItem.target=self
        toolScroll.translatesAutoresizingMaskIntoConstraints=false; toolScroll.hasHorizontalScroller=true; toolScroll.hasVerticalScroller=true; toolScroll.autohidesScrollers=true
        toolScroll.documentView=toolDocument
        dock.translatesAutoresizingMaskIntoConstraints=false; root.addSubview(dock); dockHeight=dock.heightAnchor.constraint(equalToConstant:132); dockHeight?.isActive=true
        picture.setContentHuggingPriority(.defaultLow, for:.horizontal)
        picture.setContentHuggingPriority(.defaultLow, for:.vertical)
        status.lineBreakMode = .byTruncatingTail
        picture.translatesAutoresizingMaskIntoConstraints = false
        status.translatesAutoresizingMaskIntoConstraints = false
        status.alignment = .center
        root.addSubview(picture); root.addSubview(status)
        pathField.translatesAutoresizingMaskIntoConstraints=false
        pathField.isSelectable=true; pathField.lineBreakMode = .byTruncatingMiddle
        pathField.font = .systemFont(ofSize:11); pathField.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
        root.addSubview(pathField)
        video.translatesAutoresizingMaskIntoConstraints = false
        video.controlsStyle = .inline
        video.isHidden = true
        root.addSubview(video)
        NSLayoutConstraint.activate([
            video.topAnchor.constraint(equalTo:picture.topAnchor),
            video.bottomAnchor.constraint(equalTo:picture.bottomAnchor),
            video.leadingAnchor.constraint(equalTo:picture.leadingAnchor),
            video.trailingAnchor.constraint(equalTo:picture.trailingAnchor)])
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo:root.topAnchor,constant:12),
            picture.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),
            picture.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-12),
            picture.bottomAnchor.constraint(equalTo:status.topAnchor,constant:-4),
            dock.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:8), dock.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-8),
            dock.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-8),
            status.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),
            status.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-12),
            status.bottomAnchor.constraint(equalTo:pathField.topAnchor,constant:-4),
            pathField.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),
            pathField.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-12),
            pathField.bottomAnchor.constraint(equalTo:dock.topAnchor,constant:-4)])
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self=self, self.window.isKeyWindow || self.panel.isKeyWindow else { return event }
            let f=event.modifierFlags; let sh=f.contains(.shift), cmd=f.contains(.command), ctrl=f.contains(.control)
            var c:String?=nil
            switch event.keyCode {
            case 126: c=sh ? "up":cmd ? "first":ctrl ? "back10":"back"
            case 125: c=sh ? "down":cmd ? "last":ctrl ? "forward10":"next"
            case 123: if sh { c="left" }; case 124: if sh { c="right" }
            case 49: c=sh ? "back":"next"
            case 122: c="all"; case 120: c="keep"; case 99: c="red"; case 118: c="yellow"
            default:
                let k=event.charactersIgnoringModifiers?.lowercased() ?? ""
                if cmd { if k=="z" { c=sh ? "redo":"undo" } else { return event } }
                else { c=["a":"reject","b":"restore","k":"play","+":"plus","=":"plus","-":"minus","0":"fit","1":"q1","2":"q2","3":"q3","?":"help","t":sh ? "detach":"toggle"][k] }
            }
            if let c=c { self.perform(c,repeatKey:event.isARepeat); return nil }; return event
        }
        layoutTools()
        if !separate { rebuildGroups(); layoutTools() }; synchronizeWindows(from:window); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true); show()
    }
    @objc func toggleAutoplay(_ sender:NSMenuItem) { autoplay.toggle(); UserDefaults.standard.set(autoplay,forKey:"autoplay"); sender.state=autoplay ? .on : .off }
    var synchronizingWindows = false
    func synchronizeWindows(from source: NSWindow) {
        guard separate, !hidden, !synchronizingWindows else { return }
        synchronizingWindows = true; defer { synchronizingWindows = false }
        let screen = (source.screen ?? window.screen ?? NSScreen.main)?.visibleFrame
        var viewer = window.frame
        var tools = panel.frame
        let width = min(max(420, source.frame.width), screen?.width ?? source.frame.width)
        let x = screen.map { min(max(source.frame.minX, $0.minX), $0.maxX-width) } ?? source.frame.minX
        viewer.origin.x=x; viewer.size.width=width
        tools.origin.x=x; tools.size.width=width
        if let screen=screen {
            let available=max(300,screen.height-tools.height-4)
            viewer.size.height=min(viewer.height,available)
            viewer.origin.y=min(max(viewer.minY,screen.minY+tools.height+4),screen.maxY-viewer.height)
        }
        tools.origin.y=viewer.minY-tools.height-4
        if window.frame != viewer { window.setFrame(viewer,display:true) }
        if panel.frame != tools { panel.setFrame(tools,display:true) }
    }
    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w=notification.object as? NSWindow, !synchronizingWindows, w === window || (separate && w === panel) else{return}
        synchronizeWindows(from:w)
        positions.removeAll(); rebuildGroups(); layoutTools()
    }
    func windowShouldClose(_ sender:NSWindow)->Bool { if sender === panel { hidden=true; layoutTools(); save(); return false }; return true }
    func stopVideo() { if let token=videoEnd { NotificationCenter.default.removeObserver(token); videoEnd=nil }; video.player?.pause(); video.player=nil; currentVideoIndex=nil }
    func startVideo() { stopVideo(); let player=AVPlayer(url:paths[index]); video.player=player; currentVideoIndex=index; picture.isHidden=true; video.isHidden=false; player.actionAtItemEnd = .pause; if let item=player.currentItem { videoEnd=NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in self?.playing=false } }; player.play(); playing=true; label("Video") }
    @objc func toggleTools() { perform("toggle") }
    @objc func detachTools() { perform("detach") }
    @objc func zoomIn() { picture.zoom = min(4,picture.zoom * 1.25) }
    @objc func zoomOut() { picture.zoom = max(1,picture.zoom / 1.25) }
    @objc func resetZoom() { picture.pan = .zero; picture.zoom = 1 }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    func move(_ delta:Int) { let v=visible; guard !v.isEmpty else{return}; let next=v[max(0,min(v.count-1,(v.firstIndex(of:index) ?? 0)+delta))]; if next != index { index=next; show() } }
    func show() {
        refreshButtons()
        if !valid { picture.image=nil; stopVideo(); video.isHidden=true; picture.isHidden=false; window.title="FotoSort"; window.representedURL=nil; pathField.stringValue=""; pathField.toolTip=nil; status.stringValue="Keine passenden Medien"; return }
        window.title = "FotoSort – " + paths[index].lastPathComponent
        window.representedURL = paths[index]
        pathField.stringValue = paths[index].path
        pathField.toolTip = paths[index].path
        if isVideo && currentVideoIndex == index { return }
        playing=false; resetZoom()
        cache = cache.filter { abs($0.key-index)<=2 }
        picture.image = nil
        stopVideo()
        video.isHidden=true; picture.isHidden=false
        if isVideo && autoplay { startVideo(); return }
        if let im=cache[index] { display(im,"RAM-Cache") } else { label("Lädt …"); request(index) }
        let v=visible; if let pos=v.firstIndex(of:index) { for d in [1,-1,2,-2] where v.indices.contains(pos+d) { request(v[pos+d]) } }
    }
    func label(_ text:String) { status.stringValue = "\(["","🟢 Behalten","🔴 Aussortiert","🟡 Ungesichtet"][states[index]]) · \(index+1)/\(paths.count) · \(paths[index].pathExtension.uppercased()) · \(text) · Leertaste / ⇧ Leertaste: Blättern" }
    func display(_ im:CGImage,_ text:String) {
        guard valid, video.isHidden else { return }
        picture.image = NSImage(cgImage:im,size:NSSize(width:im.width,height:im.height)); label(text)
    }
    func request(_ i:Int) {
        guard paths.indices.contains(i), cache[i]==nil, !pending.contains(i) else { return }
        pending.insert(i); let url=paths[i]; let size=quality; let gen=generation
        queue.async { [weak self] in
            let start=DispatchTime.now().uptimeNanoseconds
            let im:CGImage? = autoreleasepool {
                if ["mov","mp4","m4v","mpg"].contains(url.pathExtension.lowercased()) {
                    let g=AVAssetImageGenerator(asset:AVURLAsset(url:url)); g.appliesPreferredTrackTransform=true
                    g.maximumSize=CGSize(width:size,height:size)
                    let done=DispatchSemaphore(value:0)
                    var result:CGImage?
                    Task { result = try? await g.image(at:.zero).image; done.signal() }
                    done.wait(); return result
                }
                guard let src=CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceShouldCacheImmediately:true,kCGImageSourceThumbnailMaxPixelSize:size] as CFDictionary)
            }
            let ms=Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
            DispatchQueue.main.async { [weak self] in
                guard let self=self, self.generation==gen else { return }; self.pending.remove(i)
                guard self.valid, let pos=self.visible.firstIndex(of:i), let current=self.visible.firstIndex(of:self.index), abs(pos-current)<=2 else { return }
                if let im=im { self.cache[i]=im; if i==self.index { self.display(im,String(format:"Dekodierung %.1f ms",ms)) } }
                else if i==self.index { self.label(self.isVideo ? "Videovorschau nicht verfügbar – K für Wiedergabe" : "Vorschau nicht verfügbar") }
            }
        }
    }
}
let manifest = Bundle.main.url(forResource:"paths",withExtension:"json")!
let paths = try JSONDecoder().decode([String].self,from:Data(contentsOf:manifest)).map { URL(fileURLWithPath:$0) }
let app=NSApplication.shared
let viewer=Viewer(paths)
app.setActivationPolicy(.regular); app.delegate=viewer; app.run()
