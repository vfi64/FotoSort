import AppKit

@main struct FullScreenRegression {
 static func main() {
  let app=NSApplication.shared;app.setActivationPolicy(.regular)
  let launch=Timer(timeInterval:0.5,repeats:false){_ in
   do {try run();fflush(stdout);exit(0)}
   catch {fputs("FULLSCREEN_REGRESSION_FAIL: \(error)\n",stderr);fflush(stdout);exit(1)}
  }
  RunLoop.main.add(launch,forMode:.common);app.activate(ignoringOtherApps:true);app.run()
 }
 static func run() throws {
  let app=NSApplication.shared,viewer=Viewer([])
  viewer.applicationDidFinishLaunching(Notification(name:NSApplication.didFinishLaunchingNotification))
  var failures=[String](),count=0
  func check(_ ok:Bool,_ name:String) {count+=1;print((ok ? "PASS: ":"FAIL: ")+name);fflush(stdout);if !ok {failures.append(name)}}
  func pump(_ ready:()->Bool,_ seconds:Double=10)->Bool {
   let deadline=Date().addingTimeInterval(seconds)
   while !ready() && Date()<deadline {
    while let event=app.nextEvent(matching:.any,until:Date(),inMode:.default,dequeue:true){app.sendEvent(event)}
    RunLoop.current.run(until:Date().addingTimeInterval(0.02))
   }
   return ready()
  }
  func settle() {_ = pump({false},0.1);viewer.window.contentView?.layoutSubtreeIfNeeded()}
  func same(_ a:NSRect,_ b:NSRect)->Bool {abs(a.minX-b.minX)<2 && abs(a.minY-b.minY)<2 && abs(a.width-b.width)<2 && abs(a.height-b.height)<2}
  func allOff() {viewer.setTreeDisplay(0);viewer.setMetadataDisplay(0);viewer.setHelpDisplay(0);viewer.hidden=true;viewer.layoutTools();settle()}
  allOff();viewer.window.makeKeyAndOrderFront(nil)
  guard pump({
   app.activate(ignoringOtherApps:true)
   return app.isActive && viewer.window.isKeyWindow
  },30) else {throw NSError(domain:"GUI precondition: fullscreen test app must be active with a key window",code:2)}
  let ordinary=viewer.window.frame
  var entered=false,exited=false
  let center=NotificationCenter.default
  let a=center.addObserver(forName:NSWindow.didEnterFullScreenNotification,object:viewer.window,queue:nil){_ in entered=true}
  let b=center.addObserver(forName:NSWindow.didExitFullScreenNotification,object:viewer.window,queue:nil){_ in exited=true}
  defer {center.removeObserver(a);center.removeObserver(b)}
  viewer.window.toggleFullScreen(nil)
  guard pump({entered && viewer.window.styleMask.contains(.fullScreen)}) else {throw NSError(domain:"Native fullscreen entry timed out",code:1)}
  settle();check(true,"native fullscreen entry")
  let full=viewer.window.frame,base=viewer.picture.frame
  viewer.picture.zoom=2
  for d in 0...2 {for m in 0...2 {for i in 0...2 {for h in 0...2 {
   viewer.setTreeDisplay(d);viewer.setMetadataDisplay(m);viewer.setHelpDisplay(h)
   viewer.hidden=i==0;viewer.separate=i==2;viewer.rebuildGroups();viewer.layoutTools();viewer.window.contentView?.layoutSubtreeIfNeeded()
   let sides=CGFloat(d==0 ? 0:(d==1 ? 260:300))+CGFloat(m==0 ? 0:300)+CGFloat(h==0 ? 0:300)
   let actual=viewer.picture.frame
   let ok=same(viewer.window.frame,full) && abs(actual.width-(base.width-sides))<2 && abs(actual.height+(viewer.dockHeight?.constant ?? 0)-base.height)<2
   if !ok {print("FULLSCREEN_DIAG",d,m,i,h,"window",viewer.window.frame,"picture",actual,"baseline",base,"sides",sides,"dock",viewer.dockHeight?.constant ?? -1,"content",viewer.window.contentView!.bounds,"help",viewer.helpSide.frame,"helpWidth",viewer.helpWidth?.constant ?? -1,"metadata",viewer.metadataSide.frame)}
   check(ok,"fullscreen D\(d) M\(m) I\(i) ?\(h)")
  }}}}
  check(viewer.picture.zoom==2,"fullscreen display cycles preserve zoom")
  allOff();viewer.window.toggleFullScreen(nil)
  guard pump({exited && !viewer.window.styleMask.contains(.fullScreen)}) else {throw NSError(domain:"Native fullscreen exit timed out",code:1)}
  settle();check(true,"native fullscreen exit")
  check(same(viewer.window.frame,ordinary),"exit restores maximum ordinary frame")
  viewer.setMetadataDisplay(2);viewer.setHelpDisplay(2);viewer.hidden=false;viewer.separate=true;viewer.layoutTools();entered=false;exited=false
  viewer.window.toggleFullScreen(nil)
  guard pump({entered && viewer.window.styleMask.contains(.fullScreen)}) else {throw NSError(domain:"Second fullscreen entry timed out",code:1)}
  check(true,"fullscreen entry with auxiliary panels")
  allOff();viewer.window.toggleFullScreen(nil)
  guard pump({exited && !viewer.window.styleMask.contains(.fullScreen)}) else {throw NSError(domain:"Second fullscreen exit timed out",code:1)}
  settle();check(true,"second native fullscreen exit")
  check(same(viewer.window.frame,ordinary),"changed fullscreen panels restore maximum frame")
  // Replay late ordinary-frame restoration without relying on animation timing.
  viewer.window.delegate=nil
  let late=NSRect(x:ordinary.minX,y:ordinary.minY+120,width:ordinary.width-100,height:ordinary.height-120)
  viewer.window.setFrame(late,display:true);viewer.window.delegate=viewer
  viewer.window.delegate?.windowDidExitFullScreen?(Notification(name:NSWindow.didExitFullScreenNotification,object:viewer.window))
  settle();check(same(viewer.window.frame,ordinary),"exit callback refits late ordinary-frame restoration")
  print(failures.isEmpty ? "FULLSCREEN_REGRESSION_PASS \(count)":"FULLSCREEN_REGRESSION_FAIL \(failures.count)")
  if !failures.isEmpty {throw NSError(domain:"Fullscreen layout failures",code:failures.count)}
 }
}
