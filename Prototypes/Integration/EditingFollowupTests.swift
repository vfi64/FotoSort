import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@main struct Diagnostic {
 static func main() throws {
  let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
  var failures=[String]()
  func check(_ ok:Bool,_ name:String) {print((ok ? "PASS: ":"FAIL: ")+name);if !ok {failures.append(name)}}
  let output=URL(fileURLWithPath:CommandLine.arguments[2]); let context=CIContext();let color=CGColorSpace(name:CGColorSpace.sRGB)!
  let bounds=CGRect(x:0,y:0,width:800,height:400)
  let background=CIImage(color:CIColor(red:0.75,green:0.8,blue:0.65)).cropped(to:bounds)
  let cases:[(String,CGRect)]=[("left",CGRect(x:0,y:160,width:60,height:80)),("right",CGRect(x:740,y:160,width:60,height:80)),("bottom",CGRect(x:370,y:0,width:60,height:80)),("top",CGRect(x:370,y:320,width:60,height:80)),("top-left",CGRect(x:0,y:320,width:60,height:80)),("bottom-right",CGRect(x:740,y:0,width:60,height:80)),("bottom-left",CGRect(x:0,y:0,width:60,height:80)),("top-right",CGRect(x:740,y:320,width:60,height:80))]
  let engine=RetouchEngine(modelURL:URL(fileURLWithPath:CommandLine.arguments[1]))
  func save(_ image:CGImage,_ name:String) {
   let destination=CGImageDestinationCreateWithURL(output.appendingPathComponent(name+".png") as CFURL,UTType.png.identifier as CFString,1,nil)!
   CGImageDestinationAddImage(destination,image,nil);precondition(CGImageDestinationFinalize(destination))
  }
  for (name,rect) in cases {
   let object=CIImage(color:CIColor(red:0.95,green:0.05,blue:0.05)).cropped(to:rect)
   let input=context.createCGImage(object.composited(over:background),from:bounds)!
   let selected=rect.insetBy(dx:-10,dy:-10).intersection(bounds)
   let maskCI=CIImage(color:.white).cropped(to:selected).composited(over:CIImage(color:.black).cropped(to:bounds))
   let mask=try RetouchMask(image:context.createCGImage(maskCI,from:bounds)!,width:800,height:400)
   let result=try engine.render(input,mask:mask)
   var pixel=[UInt8](repeating:0,count:4)
   pixel.withUnsafeMutableBytes {context.render(CIImage(cgImage:result),toBitmap:$0.baseAddress!,rowBytes:4,bounds:CGRect(x:rect.midX,y:rect.midY,width:1,height:1),format:.RGBA8,colorSpace:color)}
   print("EDGE",name,"center",pixel)
   check(zip(pixel.prefix(3),[191,204,166]).allSatisfy{abs(Int($0)-$1)<45},"edge fill "+name)
   var bytes=[UInt8](repeating:0,count:800*400*4)
   bytes.withUnsafeMutableBytes {context.render(CIImage(cgImage:result),toBitmap:$0.baseAddress!,rowBytes:800*4,bounds:bounds,format:.RGBA8,colorSpace:color)}
   var maximum=0
   for y in Int(selected.minY)..<Int(selected.maxY) {for x in Int(selected.minX)..<Int(selected.maxX) {
    let i=((399-y)*800+x)*4
    for c in 0..<3 {maximum=max(maximum,abs(Int(bytes[i+c])-[191,204,166][c]))}
   }}
   check(maximum<45,"entire selected edge region "+name)
   save(input,name+"-input");save(result,name+"-result")
  }
  // Distinct backgrounds expose misplaced context that uniform edge tests hide.
  let sceneBounds=CGRect(x:0,y:0,width:1200,height:800)
  let grass=CIImage(color:CIColor(red:0.1,green:0.6,blue:0.08)).cropped(to:sceneBounds)
  let sky=CIImage(color:CIColor(red:0.3,green:0.7,blue:1)).cropped(to:CGRect(x:0,y:480,width:1200,height:320))
  let scene=sky.composited(over:grass)
  let contextCases:[(String,CGRect,[Int])]=[
   ("left-grass",CGRect(x:0,y:180,width:180,height:40),[26,153,20]),
   ("right-grass",CGRect(x:1020,y:180,width:180,height:40),[26,153,20]),
   ("bottom-grass",CGRect(x:400,y:0,width:180,height:60),[26,153,20]),
   ("top-sky",CGRect(x:400,y:740,width:180,height:60),[77,179,255]),
   ("interior-grass",CGRect(x:400,y:180,width:180,height:40),[26,153,20])]
  for (name,rect,expected) in contextCases {for constructor in ["paint","image"] {
   let input=context.createCGImage(CIImage(color:CIColor(red:0.95,green:0.05,blue:0.05)).cropped(to:rect).composited(over:scene),from:sceneBounds)!
   var mask=try RetouchMask(width:1200,height:800)
   if constructor=="paint" {
    mask.paint(from:CGPoint(x:rect.minX/1200,y:rect.midY/800),to:CGPoint(x:rect.maxX/1200,y:rect.midY/800),radius:40)
   } else {
    let selected=rect.insetBy(dx:-10,dy:-10).intersection(sceneBounds)
    let image=CIImage(color:.white).cropped(to:selected).composited(over:CIImage(color:.black).cropped(to:sceneBounds))
    mask=try RetouchMask(image:context.createCGImage(image,from:sceneBounds)!,width:1200,height:800)
   }
   let result=try engine.render(input,mask:mask)
   var bytes=[UInt8](repeating:0,count:1200*800*4)
   bytes.withUnsafeMutableBytes {context.render(CIImage(cgImage:result),toBitmap:$0.baseAddress!,rowBytes:1200*4,bounds:sceneBounds,format:.RGBA8,colorSpace:color)}
   var maximum=0
   for i in mask.pixels.indices where mask.pixels[i]>0 {
    for c in 0..<3 {maximum=max(maximum,abs(Int(bytes[i*4+c])-expected[c]))}
   }
   print("CONTEXT",name,constructor,"maximum error",maximum)
   check(maximum<45,"local background "+name+" "+constructor)
   save(input,"context-"+name+"-"+constructor+"-input");save(result,"context-"+name+"-"+constructor+"-result")
  }}
  let viewer=Viewer([]); viewer.applicationDidFinishLaunching(Notification(name:NSApplication.didFinishLaunchingNotification))
  viewer.setHelpDisplay(0); viewer.setMetadataDisplay(0); viewer.hidden=true; viewer.layoutTools()
  let screen=viewer.window.screen!.visibleFrame
  viewer.window.setFrame(screen.insetBy(dx:12,dy:12),display:true)
  let before=viewer.window.frame
  viewer.setMetadataDisplay(2);let shrunk=viewer.window.frame;viewer.setMetadataDisplay(0)
  print("LAYOUT_METADATA", "before",before,"during",shrunk,"after",viewer.window.frame,"restored",abs(viewer.window.frame.width-before.width)<2)
  viewer.window.setFrame(before,display:true);viewer.setHelpDisplay(2);viewer.setHelpDisplay(0)
  print("LAYOUT_HELP", "before",before,"after",viewer.window.frame,"restored",abs(viewer.window.frame.width-before.width)<2)
  check(Viewer.plainShortcuts["o"]=="retouch","O invokes object removal")
  check(Viewer.plainCommand("w")=="smudge" && Viewer.plainCommand("W")=="smudge","W invokes smudge")
  check(Viewer.plainCommand("W",shifted:true)==nil,"Shift-W leaves the single smudge binding unambiguous")
  check(abs(viewer.window.frame.width-before.width)<2,"help releases window width")
  viewer.window.setFrame(before,display:true);viewer.setMetadataDisplay(2);viewer.setMetadataDisplay(0)
  check(abs(viewer.window.frame.width-before.width)<2,"metadata releases window width")
  viewer.hidden=false;viewer.separate=true;viewer.layoutTools();let withTools=viewer.window.frame
  viewer.hidden=true;viewer.layoutTools()
  check(viewer.window.frame.height>withTools.height+20,"I releases palette height")
  viewer.setTreeDisplay(1);viewer.window.contentView?.layoutSubtreeIfNeeded();let withTree=viewer.picture.frame.width
  viewer.setTreeDisplay(0);viewer.window.contentView?.layoutSubtreeIfNeeded()
  check(viewer.picture.frame.width>withTree+240,"D releases picture width")
  viewer.setTreeDisplay(0);viewer.setMetadataDisplay(0);viewer.setHelpDisplay(0);viewer.hidden=true;viewer.layoutTools()
  viewer.picture.zoom=2
  for key in ["d","m","i","?"] {
   for _ in 0..<3 {viewer.perform(Viewer.plainShortcuts[key]!)}
   check(abs(viewer.window.frame.width-before.width)<2 && abs(viewer.window.frame.height-before.height)<2,"complete display cycle "+key)
   check(viewer.picture.zoom==2,"display cycle preserves zoom "+key)
  }
  print(failures.isEmpty ? "EDITING_FOLLOWUP_PASS":"EDITING_FOLLOWUP_FAIL")
  exit(failures.isEmpty ? 0:1)
 }
}
