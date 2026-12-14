import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--folder-locks-selftest" {
    do { try folderLocksSelfTest(); try fileTreePresentationSelfTest(); exit(0) }
    catch { fputs("FOLDER LOCKS FAIL: \(error)\n", stderr); exit(1) }
}
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--navigation-selftest" {
    do { try navigationSelfTest(); exit(0) }
    catch { fputs("NAVIGATION FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
}
if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--conversion-selftest" {
    let input=URL(fileURLWithPath:CommandLine.arguments[2]), output=URL(fileURLWithPath:CommandLine.arguments[3]);guard let kind=conversionKind(input) else{fatalError("Kein Zielformat")};let files=try renderConversion(input,output,kind);print("PASS: Viewer-Konvertierung \(files.map{$0.lastPathComponent})");exit(0)
}
if (CommandLine.arguments.count==5 || CommandLine.arguments.count==6) && CommandLine.arguments[1]=="--edit-selftest" {try editCopy(URL(fileURLWithPath:CommandLine.arguments[2]),URL(fileURLWithPath:CommandLine.arguments[3]),CommandLine.arguments[4],CommandLine.arguments.count==6 ? Double(CommandLine.arguments[5])! : 0);exit(0)}
if CommandLine.arguments.count==2 && CommandLine.arguments[1]=="--print-selftest" {guard abs(printResolution(3000,2400,25.4,20.32)-300)<0.0001,abs(printResolution(3000,2400,50.8,20.32)-150)<0.0001 else{exit(1)};print("PRINT PASS");exit(0)}
if CommandLine.arguments.count==2 && CommandLine.arguments[1]=="--correction-selftest" {
    let bounds=CGRect(x:0,y:0,width:100,height:100)
    // Use whole 8-bit levels for exact before/after comparison across Core Image renderers.
    let background = CIImage(color: CIColor(red: 178.0/255, green: 131.0/255, blue: 102.0/255)).cropped(to: bounds)
    let red=CIImage(color:CIColor(red:1,green:0,blue:0)).cropped(to:CGRect(x:47,y:47,width:6,height:6))
    let remote=CIImage(color:CIColor(red:1,green:0,blue:0)).cropped(to:CGRect(x:2,y:2,width:5,height:5))
    let input=remote.composited(over:red.composited(over:background))
    let eye=Correction(points:[CGPoint(x:0.5,y:0.5)],radius:0.08,intensity:1,automatic:false)
    guard let straight=Correction(horizon:0).render(input),straight.extent==input.extent,let tilted=Correction(horizon:0.2).render(input),tilted.extent.width<input.extent.width,tilted.extent.height<input.extent.height else {print("HORIZON FAIL");exit(1)}
    let quad=Correction(perspective:true,points:[CGPoint(x:0.1,y:0.9),CGPoint(x:0.9,y:0.9),CGPoint(x:0.9,y:0.1),CGPoint(x:0.1,y:0.1)])
    guard let e=eye.render(input),let q=quad.render(input),e.extent==input.extent,q.extent.width>70,q.extent.width<90,Correction(perspective:true,points:Array(repeating:.zero,count:4)).render(input)==nil else{print("CORRECTION FAIL geometry or render");exit(1)}
    // Geometry from the reported false proposal, alongside a broad facade candidate.
    let small=[CGPoint(x:0.159,y:0.505),CGPoint(x:0.443,y:0.500),CGPoint(x:0.513,y:0.067),CGPoint(x:0.097,y:0.066)]
    let facade=[CGPoint(x:0.205,y:0.909),CGPoint(x:0.799,y:0.906),CGPoint(x:0.917,y:0.055),CGPoint(x:0.085,y:0.055)]
    let invalid=[facade[1],facade[0],facade[2],facade[3]]
    guard Correction.perspectiveProposal(in:input,candidates:[small])==nil,
          Correction.perspectiveProposal(in:input,candidates:[small,invalid,facade])?.points==facade else {
        print("PERSPECTIVE PROPOSAL FAIL: expected a broad valid candidate or no proposal");exit(1)
    }
    guard let fullFrame = Correction.fullImagePerspective.render(input), fullFrame.extent == input.extent else {
        print("PERSPECTIVE FALLBACK FAIL: the full frame must stay visible");exit(1)
    }
    print("PERSPECTIVE PROPOSAL PASS")
    let context=CIContext();let color=CGColorSpace(name:CGColorSpace.sRGB)!
    func sample(_ image:CIImage,_ x:Int,_ y:Int)->[UInt8] {
        var pixel=[UInt8](repeating:0,count:4)
        pixel.withUnsafeMutableBytes {context.render(image,toBitmap:$0.baseAddress!,rowBytes:4,bounds:CGRect(x:x,y:y,width:1,height:1),format:.RGBA8,colorSpace:color)}
        return pixel
    }
    let before=sample(input,50,50),after=sample(e,50,50)
    let outside=sample(e,3,3),outsideBefore=sample(input,3,3)
    let skin=sample(e,20,20),skinBefore=sample(input,20,20)
    print("CORRECTION center \(before) -> \(after); remote \(outsideBefore) -> \(outside); background \(skinBefore) -> \(skin)")
    guard before[0]>220,after[0]<30,outside==outsideBefore,skin==skinBefore,context.createCGImage(q,from:q.extent) != nil else{print("CORRECTION FAIL pixel checks");exit(1)}
    print("CORRECTION PASS");exit(0)
}
let manifest = Bundle.main.url(forResource:"paths",withExtension:"json")!
let paths = try JSONDecoder().decode([String].self,from:Data(contentsOf:manifest)).map { URL(fileURLWithPath:$0) }
let app=NSApplication.shared
let viewer=Viewer(paths)
app.setActivationPolicy(.regular); app.delegate=viewer; app.run()
