import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

func conversionKind(_ u:URL)->String? {
        if imageRotationExtensions.contains(u.pathExtension.lowercased()),(imageTurns(u) != 0 || imageMirror(u) != 0) {return ["png","gif","webp","tif","tiff","psd","bmp"].contains(u.pathExtension.lowercased()) ? "png":"jpg"}
        if videoRotationExtensions.contains(u.pathExtension.lowercased()),imageTurns(u) != 0 {return "mp4"}
        switch u.pathExtension.lowercased() {
        case "heic","heif","nef","arw","dng","crw","nrw","sr2","srf","raw","cr2","cr3","raf","orf","rw2":return "jpg"
        case "pdf","tif","tiff","bmp","webp","gif","psd":return "png"
        case "mov","mpg","mpeg","m4v","avi","mkv","webm","wmv","3gp":return "mp4"
        default:return nil
        }
    }

// TIFF variants that ImageIO cannot decode may be decoded by the bundled FFmpeg.
// Never write to the source; refuse ambiguous multi-page documents.
func tiffFallback(_ u:URL, maxSize:Int?=nil)->CGImage? {
    guard ["tif","tiff"].contains(u.pathExtension.lowercased()),
          let source=CGImageSourceCreateWithURL(u as CFURL,nil), CGImageSourceGetCount(source)==1,
          let ff=Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"),
          FileManager.default.isExecutableFile(atPath:ff.path) else{return nil}
    return ffmpegFrame(u,maxSize:maxSize)
}
func ffmpegFrame(_ u:URL,maxSize:Int?=nil)->CGImage? {
    guard let ff=Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"),FileManager.default.isExecutableFile(atPath:ff.path) else{return nil}
    let fm=FileManager.default
    let folder=fm.temporaryDirectory.appendingPathComponent("FotoSort-TIFF-"+UUID().uuidString,isDirectory:true)
    do {try fm.createDirectory(at:folder,withIntermediateDirectories:false)} catch {return nil}
    defer {try? fm.removeItem(at:folder)}
    let output=folder.appendingPathComponent("decoded.bmp")
    let p=Process();p.executableURL=ff
    p.arguments=["-v","error","-nostdin","-n","-i",u.path,"-map","0:v:0","-frames:v","1"] + (maxSize.map{["-vf","scale=w='min(iw,\($0))':h='min(ih,\($0))':force_original_aspect_ratio=decrease"]} ?? []) + [output.path]
    p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
    do {try p.run();p.waitUntilExit()} catch {return nil}
    guard p.terminationStatus==0,let data=try? Data(contentsOf:output),let decoded=CGImageSourceCreateWithData(data as CFData,nil) else{return nil}
    return CGImageSourceCreateImageAtIndex(decoded,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
}
func renderConversion(_ u:URL,_ staging:URL,_ kind:String,pdfPage:Int?=nil,pdfDPI:Int=300)throws->[URL] {
 let fm=FileManager.default;let stem=u.deletingPathExtension().lastPathComponent;var temporary=[URL]()
                func problem(_ s:String)->NSError {NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:s])}
                func writeImage(_ image:CGImage,_ dest:URL,_ type:UTType,_ props:[CFString:Any]) throws {
                    guard let d=CGImageDestinationCreateWithURL(dest as CFURL,type.identifier as CFString,1,nil) else{throw problem(fsText("Bildziel nicht verfügbar", "Image destination unavailable"))};CGImageDestinationAddImage(d,image,props as CFDictionary);guard CGImageDestinationFinalize(d),let check=CGImageSourceCreateWithURL(dest as CFURL,nil),CGImageSourceCreateImageAtIndex(check,0,nil) != nil else{throw problem(fsText("Bildprüfung fehlgeschlagen", "Image validation failed"))}
                }
                if kind=="mp4" {
                    let turns=imageTurns(u);let dest=staging.appendingPathComponent(stem+(turns != 0 ? "-rotiert":"")+".mp4")
                    let candidates=[Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg").path ?? ""]
                    guard let ff=candidates.first(where:{fm.isExecutableFile(atPath:$0)}) else{throw problem("FFmpeg nicht installiert; Videokonvertierung nicht verfügbar")}
                    let p=Process();p.executableURL=URL(fileURLWithPath:ff);p.arguments=["-nostdin","-n","-i",u.path,"-map","0:v:0","-map","0:a?"] + (turns == 0 ? [] : ["-vf",["","transpose=clock","hflip,vflip","transpose=cclock"][turns]]) + ["-c:v","h264_videotoolbox","-q:v","65","-pix_fmt","yuv420p","-c:a","aac","-b:a","192k","-movflags","+faststart",dest.path];p.standardOutput=FileHandle.nullDevice;let err=staging.appendingPathComponent("ffmpeg.stderr");guard fm.createFile(atPath:err.path,contents:nil) else{throw problem("FFmpeg-Protokoll nicht verfügbar")};let handle=try FileHandle(forWritingTo:err);defer{try? handle.close()};p.standardError=handle;try p.run();p.waitUntilExit();guard p.terminationStatus==0,AVURLAsset(url:dest).tracks(withMediaType:.video).count>0 else{let detail=(try? String(contentsOf:err,encoding:.utf8)) ?? "";throw problem("Videokonvertierung fehlgeschlagen (\(p.terminationStatus)): "+String(detail.suffix(2000)))};temporary=[dest]
                } else if u.pathExtension.lowercased()=="pdf" {
                    guard let doc=PDFDocument(url:u),!doc.isLocked,doc.pageCount>0 else{throw problem(fsText("PDF nicht lesbar", "PDF unreadable"))}
                    guard [150,300,600].contains(pdfDPI), pdfPage.map({(0..<doc.pageCount).contains($0)}) ?? true else{throw problem("Invalid PDF export options")}; for i in (pdfPage.map{[$0]} ?? Array(0..<doc.pageCount)) {guard let page=doc.page(at:i) else{throw problem(fsText("PDF-Seite fehlt", "PDF page missing"))};let b=page.bounds(for:.mediaBox);let w=Int(ceil(b.width*CGFloat(pdfDPI)/72)),h=Int(ceil(b.height*CGFloat(pdfDPI)/72));guard w>0,h>0,w<=16000,h<=16000,w*h<=80000000,let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{throw problem("PDF-Seite zu groß")};ctx.setFillColor(CGColor(gray:1,alpha:1));ctx.fill(CGRect(x:0,y:0,width:w,height:h));ctx.scaleBy(x:CGFloat(w)/b.width,y:CGFloat(h)/b.height);ctx.translateBy(x:-b.minX,y:-b.minY);page.draw(with:.mediaBox,to:ctx);guard let im=ctx.makeImage() else{throw problem("PDF-Rendering fehlgeschlagen")};let dest=staging.appendingPathComponent(stem+String(format:"-Seite-%03d",i+1)+"."+kind);guard let rotated=turnedImage(im,pdfPageTurns(u,i)) else{throw problem("PDF rotation failed")};try writeImage(rotated,dest,kind=="jpg" ? .jpeg:.png,[kCGImagePropertyDPIWidth:pdfDPI,kCGImagePropertyDPIHeight:pdfDPI,kCGImageDestinationLossyCompressionQuality:1.0]);temporary.append(dest)}
                } else {
                    guard let src=CGImageSourceCreateWithURL(u as CFURL,nil) else{throw problem(fsText("Bild nicht dekodierbar", "Image cannot be decoded"))}
                    let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any] ?? [:]
                    let w=props[kCGImagePropertyPixelWidth] as? Int ?? 0, h=props[kCGImagePropertyPixelHeight] as? Int ?? 0
                    let native = w>0 && h>0 ? CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:max(w,h)] as CFDictionary) : nil
                    guard let im=native ?? (u.pathExtension.lowercased()=="psd" ? CGImageSourceCreateImageAtIndex(src,0,nil):nil) ?? tiffFallback(u) else{throw problem(fsText("Bild nicht dekodierbar", "Image cannot be decoded"))}
                    guard CGImageSourceGetCount(src)==1 || u.pathExtension.lowercased()=="gif" else{throw problem("Animiertes Bild: Orientierung bleibt erhalten; Export einzelner Frames nicht automatisch")}
                    let turns=imageTurns(u);guard let rotated=orientedPhoto(im,u) else{throw problem(fsText("Rotation beim Export fehlgeschlagen", "Rotation during export failed"))}
                    let dest=staging.appendingPathComponent(stem+(CGImageSourceGetCount(src)>1 ? "-Frame-001":"")+(turns != 0 || imageMirror(u) != 0 ? "-rotiert":"")+"."+kind);var metadata=props;metadata[kCGImagePropertyOrientation]=1;metadata[kCGImagePropertyPixelWidth]=rotated.width;metadata[kCGImagePropertyPixelHeight]=rotated.height;metadata[kCGImageDestinationLossyCompressionQuality]=1.0;try writeImage(rotated,dest,kind=="jpg" ? .jpeg:.png,metadata);temporary=[dest]
                }

 return temporary
}

func editCopy(_ u:URL,_ dest:URL,_ mode:String,_ seconds:Double=0,_ correction:Correction?=nil,_ retouch:RetouchRequest?=nil)throws {
    func fail()->NSError {NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:fsText("Bearbeitung fehlgeschlagen", "Editing failed")])}
    var result:CGImage?;var props=[CFString:Any]()
    if mode=="frame" {
        guard seconds.isFinite,seconds>=0,let ff=Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg") else{throw fail()}
        let bmp=dest.deletingLastPathComponent().appendingPathComponent("frame.bmp")
        let p=Process();p.executableURL=ff;p.arguments=["-v","error","-nostdin","-n","-ss",String(seconds),"-i",u.path,"-map","0:v:0","-frames:v","1",bmp.path];p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice;try p.run();p.waitUntilExit()
        guard p.terminationStatus==0,let src=CGImageSourceCreateWithURL(bmp as CFURL,nil),let im=CGImageSourceCreateImageAtIndex(src,0,nil) else{throw fail()};result=turnedImage(im,imageTurns(u))
    } else {
        guard ["horizontal","vertical","rotateRight","date","redeye","perspective","horizon","sharpen","color","filter","retouch","smudge"].contains(mode),let src=CGImageSourceCreateWithURL(u as CFURL,nil),CGImageSourceGetCount(src)==1 else{throw fail()}
        props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any] ?? [:]
        if mode=="retouch" || mode=="smudge" {
            guard let retouch=retouch else{throw fail()}
            try retouch.validate(u);result=retouch.renderedImage
        } else {
        let w=props[kCGImagePropertyPixelWidth] as? Int ?? 0,h=props[kCGImagePropertyPixelHeight] as? Int ?? 0
        guard w>0,h>0,let im=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:max(w,h)] as CFDictionary) ?? tiffFallback(u),let rotated=orientedPhoto(im,u,preserveRGBProfile:correction?.coloring == true) else{throw fail()}
        if mode=="rotateRight" {result=turnedImage(rotated,1)} else if let correction=correction {guard let ci=correction.render(CIImage(cgImage:rotated)) else{throw fail()};result=correction.outputImage(ci, source: rotated, context: CIContext())} else if mode=="date" {result=rotated;let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyy:MM:dd HH:mm:ss";let value=formatter.string(from:Date(timeIntervalSince1970:seconds));var exif=props[kCGImagePropertyExifDictionary] as? [CFString:Any] ?? [:];exif[kCGImagePropertyExifDateTimeOriginal]=value;exif[kCGImagePropertyExifDateTimeDigitized]=value;props[kCGImagePropertyExifDictionary]=exif;var tiff=props[kCGImagePropertyTIFFDictionary] as? [CFString:Any] ?? [:];tiff[kCGImagePropertyTIFFDateTime]=value;props[kCGImagePropertyTIFFDictionary]=tiff} else {let source=CIImage(cgImage:rotated);let bounds=source.extent;let transform = mode=="horizontal" ? CGAffineTransform(a:-1,b:0,c:0,d:1,tx:bounds.minX+bounds.maxX,ty:0) : CGAffineTransform(a:1,b:0,c:0,d:-1,tx:0,ty:bounds.minY+bounds.maxY);let ci=source.transformed(by:transform);result=CIContext().createCGImage(ci,from:ci.extent)}
        }
    }
    guard let im=result,let d=CGImageDestinationCreateWithURL(dest as CFURL,UTType.png.identifier as CFString,1,nil) else{throw fail()}
    if var tiff=props[kCGImagePropertyTIFFDictionary] as? [CFString:Any] {tiff[kCGImagePropertyTIFFOrientation]=1;props[kCGImagePropertyTIFFDictionary]=tiff};props[kCGImagePropertyOrientation]=1;props[kCGImagePropertyPixelWidth]=im.width;props[kCGImagePropertyPixelHeight]=im.height
    CGImageDestinationAddImage(d,im,props as CFDictionary);guard CGImageDestinationFinalize(d),let check=CGImageSourceCreateWithURL(dest as CFURL,nil),let decoded=CGImageSourceCreateImageAtIndex(check,0,nil),decoded.width==im.width,decoded.height==im.height else{throw fail()}
}

func printResolution(_ w:Double,_ h:Double,_ cmW:Double,_ cmH:Double)->Double {min(w*2.54/cmW,h*2.54/cmH)}

// Only a distinct regular, single-link file with unchanged identity may be replaced.
func safeCorrectionTarget(_ source:URL,_ dest:URL,_ expected:stat)->Bool {
    var a=stat(),b=stat()
    guard source.path != dest.path,lstat(source.path,&a)==0,lstat(dest.path,&b)==0 else{return false}
    return (b.st_mode & S_IFMT)==S_IFREG && b.st_nlink==1 && (a.st_dev != b.st_dev || a.st_ino != b.st_ino) && b.st_dev==expected.st_dev && b.st_ino==expected.st_ino && b.st_size==expected.st_size && b.st_mtimespec.tv_sec==expected.st_mtimespec.tv_sec && b.st_mtimespec.tv_nsec==expected.st_mtimespec.tv_nsec
}
