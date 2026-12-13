import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@main struct SmudgeRegression {
 static func main() {
  let app=NSApplication.shared;app.setActivationPolicy(.regular)
  let launch = Timer(timeInterval:0.5,repeats:false) { _ in
   do {try run();fflush(stdout);exit(0)}
   catch {fputs("SMUDGE_REGRESSION_FAIL: \(error)\n",stderr);fflush(stdout);exit(1)}
  }
  RunLoop.main.add(launch,forMode:.common)
  app.activate(ignoringOtherApps:true);app.run()
 }
 static func run() throws {
  let app=NSApplication.shared
  let folder=URL(fileURLWithPath:CommandLine.arguments[1]);let context=CIContext(), color=CGColorSpace(name:CGColorSpace.sRGB)!
  var count=0
  func check(_ ok:Bool,_ name:String) throws {guard ok else {throw NSError(domain:"SmudgeRegression",code:1,userInfo:[NSLocalizedDescriptionKey:name])};count+=1;print("PASS:",name)}
  func pixels(_ image:CGImage)->[UInt8] {var data=[UInt8](repeating:0,count:image.width*image.height*4);data.withUnsafeMutableBytes{context.render(CIImage(cgImage:image),toBitmap:$0.baseAddress!,rowBytes:image.width*4,bounds:CGRect(x:0,y:0,width:image.width,height:image.height),format:.RGBA8,colorSpace:color)};return data}
  func save(_ image:CGImage,_ url:URL) {let d=CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!;CGImageDestinationAddImage(d,image,nil);precondition(CGImageDestinationFinalize(d))}
  let bounds=CGRect(x:0,y:0,width:128,height:64)
  let blue=CIImage(color:CIColor(red:0,green:0,blue:1)).cropped(to:bounds)
  let red=CIImage(color:CIColor(red:1,green:0,blue:0)).cropped(to:CGRect(x:0,y:0,width:64,height:64))
  let input=context.createCGImage(red.composited(over:blue),from:bounds)!, before=pixels(input),engine=SmudgeEngine()
  let stroke=SmudgeStroke(points:[CGPoint(x:0.35,y:0.5),CGPoint(x:0.7,y:0.5)],radius:0.15,strength:1)
  let result=try engine.render(input,strokes:[stroke]), after=pixels(result)
  try check(result.width==128 && result.height==64,"full image dimensions")
  let target=(32*128+72)*4
  try check(after[target]>before[target]+30 && after[target+2]<before[target+2],"stroke transports colours along drag")
  try check(Array(after[0..<(128*4)])==Array(before[0..<(128*4)]),"outside brush footprint unchanged")
  try check(pixels(engine.render(input,strokes:[stroke]))==after,"deterministic replay")
  try check(pixels(engine.render(input,strokes:[]))==before,"empty strokes preserve image")
  try check(pixels(engine.render(input,strokes:[SmudgeStroke(points:stroke.points,radius:stroke.radius,strength:0)]))==before,"zero strength preserves image")
  let flat=context.createCGImage(CIImage(color:CIColor(red:0.7,green:0.8,blue:0.6)).cropped(to:bounds),from:bounds)!
  let cornerStrokes=[SmudgeStroke(points:[.zero,CGPoint(x:1,y:0),CGPoint(x:1,y:1),CGPoint(x:0,y:1),.zero],radius:0.2,strength:1)]
  let flatResult=try engine.render(flat,strokes:cornerStrokes)
  try check(zip(pixels(flat),pixels(flatResult)).allSatisfy{abs(Int($0)-Int($1))<=1},"all edges sample only image pixels")
  let cancelled=RetouchCancellation();cancelled.cancel()
  do {_ = try engine.render(input,strokes:[stroke],cancellation:cancelled);throw NSError(domain:"cancel ignored",code:1)} catch RetouchError.cancelled {try check(true,"cancellation")}
  do {_ = try engine.render(input,strokes:[SmudgeStroke(points:[.zero],radius:.nan,strength:1)]);throw NSError(domain:"invalid accepted",code:1)} catch RetouchError.invalidMask {try check(true,"invalid brush rejected")}
  let file=folder.appendingPathComponent("source.png");save(input,file);let original=try Data(contentsOf:file),digest=try retouchSourceDigest(file)
  let large=CIImage(cgImage:input).transformed(by:CGAffineTransform(scaleX:2,y:2));let full=context.createCGImage(large,from:large.extent)!
  let editor=try SmudgeWindow(url:file,image:input,fullImage:full,sourceDigest:digest,sourceTurns:imageTurns(file),sourceMirror:imageMirror(file))
  editor.apply();try check(editor.accepted==nil,"unreviewed apply blocked")
  editor.beginStroke();editor.drag(from:stroke.points[0],to:stroke.points[1]);editor.endStroke()
  try check(editor.strokes.count==1,"native canvas stroke history")
  editor.undoStroke();try check(editor.strokes.isEmpty && pixels(editor.preview.displayed!)==before,"undo restores image")
  editor.redoStroke();try check(editor.strokes.count==1,"redo restores stroke")
  editor.window.makeKeyAndOrderFront(nil);app.activate(ignoringOtherApps:true)
  let activationDeadline=Date().addingTimeInterval(30)
  while (!app.isActive || !editor.window.isKeyWindow) && Date()<activationDeadline {
   app.activate(ignoringOtherApps:true);editor.window.makeKeyAndOrderFront(nil)
   RunLoop.current.run(until:Date().addingTimeInterval(0.05))
  }
  guard app.isActive && editor.window.isKeyWindow else {
   throw NSError(domain:"SmudgeRegression",code:2,userInfo:[NSLocalizedDescriptionKey:"GUI precondition: test app must be active with a key window"])
  }
  for size in [NSSize(width:1100,height:720),NSSize(width:900,height:650)] {
   editor.window.setContentSize(size);editor.window.contentView!.layoutSubtreeIfNeeded()
   let a=editor.original.convert(editor.original.bounds,to:editor.window.contentView), b=editor.preview.convert(editor.preview.bounds,to:editor.window.contentView)
   try check(a.width>200 && b.width>200 && a.maxX<=b.minX && a.minY>=0 && b.minY>=0,"native two-pane layout \(size.width)")
  }
  func mouseDrag(_ canvas:RetouchCanvas,_ modifiers:NSEvent.ModifierFlags) {
   let rect=canvas.imageRect
   let a=canvas.convert(CGPoint(x:rect.minX+rect.width*0.4,y:rect.midY),to:nil)
   let b=canvas.convert(CGPoint(x:rect.minX+rect.width*0.6,y:rect.midY),to:nil)
   for (i,pair) in [(NSEvent.EventType.leftMouseDown,a),(.leftMouseDragged,b),(.leftMouseUp,b)].enumerated() {
    let event=NSEvent.mouseEvent(with:pair.0,location:pair.1,modifierFlags:modifiers,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:editor.window.windowNumber,context:nil,eventNumber:i,clickCount:1,pressure:1)!
    editor.window.sendEvent(event)
   }
  }
  for (name,canvas) in [("right",editor.preview),("left",editor.original)] {
   editor.reset();editor.fit();editor.window.contentView!.layoutSubtreeIfNeeded()
   let center=canvas.convert(CGPoint(x:canvas.imageRect.midX,y:canvas.imageRect.midY),to:editor.window.contentView)
   try check(editor.window.contentView!.hitTest(center) === canvas,"mouse hit target \(name)")
   mouseDrag(canvas,[])
   print("MOUSE_DIAG",name,"active",app.isActive,"key",editor.window.isKeyWindow,"editable",canvas.editable,"strokes",editor.strokes.count,"pan",canvas.pan,"changed",pixels(editor.preview.displayed!) != before);fflush(stdout)
   try check(editor.strokes.count==1 && pixels(editor.preview.displayed!) != before && editor.original.pan == .zero && editor.preview.pan == .zero,"left-button drag retouches without panning \(name)")
   editor.fit();let strokes=editor.strokes.count
   mouseDrag(canvas,.option)
   try check(editor.strokes.count==strokes && canvas.pan != .zero && editor.original.pan==editor.preview.pan,"Option-drag only pans \(name)")
  }
  try check(pixels(editor.original.source)==before,"mouse editing preserves original pane")
  editor.fit()
  editor.renderPreview();try check(!editor.original.editable && !editor.preview.editable,"rendering disables both input panes");let deadline=Date().addingTimeInterval(15)
  while (editor.preview.displayed?.width != full.width) && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.02))}
  try check(editor.preview.displayed?.width==full.width,"review uses full resolution")
  try check(editor.original.editable && editor.preview.editable,"rendering restores both input panes")
  let timer=Timer(timeInterval:0.05,repeats:false){_ in editor.apply()};RunLoop.current.add(timer,forMode:.modalPanel)
  let code=app.runModal(for:editor.window);editor.window.orderOut(nil)
  try check(code == .OK && editor.accepted != nil,"reviewed apply accepted")
  let request=editor.accepted!,destination=folder.appendingPathComponent("smudge.png")
  try editCopy(file,destination,"smudge",0,nil,request)
  let decoded=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(destination as CFURL,nil)!,0,nil)!
  try check(decoded.width==full.width && zip(pixels(decoded),pixels(request.renderedImage)).allSatisfy{abs(Int($0)-Int($1))<=1},"PNG is exactly the reviewed result")
  try check(try Data(contentsOf:file)==original,"original file unchanged")
  save(flat,file)
  do {try editCopy(file,folder.appendingPathComponent("refused.png"),"smudge",0,nil,request);throw NSError(domain:"changed source accepted",code:1)} catch RetouchError.sourceChanged {try check(!FileManager.default.fileExists(atPath:folder.appendingPathComponent("refused.png").path),"changed source rejected before export")}
  try original.write(to:file)
  let cancelEditor=try SmudgeWindow(url:file,image:input,fullImage:input,sourceDigest:digest,sourceTurns:imageTurns(file),sourceMirror:imageMirror(file))
  cancelEditor.window.makeKeyAndOrderFront(nil)
  let cancelTimer=Timer(timeInterval:0.05,repeats:false){_ in cancelEditor.cancel()};RunLoop.current.add(cancelTimer,forMode:.modalPanel)
  let cancelCode=app.runModal(for:cancelEditor.window);cancelEditor.window.orderOut(nil)
  try check(cancelCode == .cancel && cancelEditor.accepted==nil && Data(contentsOf:file)==original,"cancel writes nothing")
  try check(Viewer([]).commands.contains{$0.0=="smudge"},"viewer exposes manual retouch")
  print("SMUDGE_REGRESSION_PASS",count)
 }
}
