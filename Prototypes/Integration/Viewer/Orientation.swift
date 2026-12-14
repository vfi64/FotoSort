import AppKit
import Darwin
import ImageIO
import AVFoundation
import CoreMedia
import AVKit
import PDFKit
import CoreImage
import UniformTypeIdentifiers

let imageRotationExtensions:Set<String> = ["jpg","jpeg","heic","heif","png","tif","tiff","bmp","gif","webp","psd","nef","arw","dng","crw","nrw","sr2","srf","raw","cr2","cr3","raf","orf","rw2"]
let rotationAttribute = "local.fotosort.rotation"
func imageTurns(_ u:URL)->Int {
    var b:UInt8=0
    let n=getxattr(u.path,rotationAttribute,&b,1,0,XATTR_NOFOLLOW)
    return n==1 && b<4 ? Int(b):0
}
func setImageTurns(_ u:URL,_ turns:Int)throws {
    var b=UInt8((turns%4+4)%4)
    guard setxattr(u.path,rotationAttribute,&b,1,0,XATTR_NOFOLLOW)==0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
    guard imageTurns(u)==Int(b) else {throw NSError(domain:"FotoSort",code:1,userInfo:[NSLocalizedDescriptionKey:fsText("Orientierung nicht gespeichert", "Orientation not saved")])}
}
func pdfPageTurns(_ u:URL,_ page:Int)->Int {
    var b:UInt8=0
    let n=getxattr(u.path,"local.fotosort.pdf.rotation.\(page)",&b,1,0,XATTR_NOFOLLOW)
    return (imageTurns(u)+(n==1 && b<4 ? Int(b):0))%4
}
func setPDFPageTurns(_ u:URL,_ page:Int,_ turns:Int)throws {
    var b=UInt8(((turns-imageTurns(u))%4+4)%4)
    guard setxattr(u.path,"local.fotosort.pdf.rotation.\(page)",&b,1,0,XATTR_NOFOLLOW)==0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
    guard pdfPageTurns(u,page)==(turns%4+4)%4 else {throw NSError(domain:"FotoSort",code:1)}
}
func photoRGBProfile(_ image: CGImage) -> CGColorSpace? {
    guard let profile = image.colorSpace, profile.model == .rgb, profile.copyICCData() != nil else {
        return CGColorSpace(name: CGColorSpace.sRGB)
    }
    return profile
}

private func renderOrientation(_ image: CIImage, source: CGImage, preserveRGBProfile: Bool) -> CGImage? {
    let context = CIContext()
    if preserveRGBProfile {
        return context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: photoRGBProfile(source))
    }
    return context.createCGImage(image, from: image.extent)
}

func turnedImage(_ im: CGImage, _ turns: Int, preserveRGBProfile: Bool = false) -> CGImage? {
    let n=(turns%4+4)%4
    if n==0{return im}
    let orientation:Int32 = [1,6,3,8][n]
    let ci=CIImage(cgImage:im).oriented(forExifOrientation:orientation)
    return renderOrientation(ci, source: im, preserveRGBProfile: preserveRGBProfile)
}

let videoRotationExtensions:Set<String> = ["mov","mp4","m4v","mpg","mpeg","avi","mkv","webm","wmv","3gp"]
func videoTransform(_ size:CGSize,_ base:CGAffineTransform,_ turns:Int)->(CGAffineTransform,CGSize) {
    let r=CGAffineTransform(rotationAngle:CGFloat(turns)*CGFloat.pi/2)
    let t=base.concatenating(r)
    let b=CGRect(origin:.zero,size:size).applying(t).standardized
    return (t.concatenating(CGAffineTransform(translationX:-b.minX,y:-b.minY)),CGSize(width:round(b.width),height:round(b.height)))
}
func videoComposition(_ asset:AVAsset,_ turns:Int)->AVMutableVideoComposition? {
    guard let track=asset.tracks(withMediaType:.video).first else{return nil}
    let (transform,size)=videoTransform(track.naturalSize,track.preferredTransform,turns)
    guard size.width>0,size.height>0,CMTimeGetSeconds(asset.duration).isFinite,CMTimeGetSeconds(asset.duration)>0 else{return nil}
    let layer=AVMutableVideoCompositionLayerInstruction(assetTrack:track);layer.setTransform(transform,at:.zero)
    let instruction=AVMutableVideoCompositionInstruction();instruction.timeRange=CMTimeRange(start:.zero,duration:asset.duration);instruction.layerInstructions=[layer]
    let composition=AVMutableVideoComposition();composition.instructions=[instruction];composition.renderSize=size
    let frame=track.minFrameDuration;composition.frameDuration=CMTimeGetSeconds(frame).isFinite && CMTimeGetSeconds(frame)>0 ? frame:CMTime(value:1,timescale:30)
    return composition
}



@MainActor
func playbackComposition(_ asset:AVAsset,_ turns:Int) async -> AVMutableVideoComposition? {
    do {
        guard let track = try await asset.loadTracks(withMediaType:.video).first else{return nil}
        let naturalSize = try await track.load(.naturalSize)
        let preferredTransform = try await track.load(.preferredTransform)
        let duration = try await asset.load(.duration)
        let frame = try await track.load(.minFrameDuration)
        let (transform,size)=videoTransform(naturalSize,preferredTransform,turns)
        guard size.width>0,size.height>0,CMTimeGetSeconds(duration).isFinite,CMTimeGetSeconds(duration)>0 else{return nil}
        let layer=AVMutableVideoCompositionLayerInstruction(assetTrack:track);layer.setTransform(transform,at:.zero)
        let instruction=AVMutableVideoCompositionInstruction();instruction.timeRange=CMTimeRange(start:.zero,duration:duration);instruction.layerInstructions=[layer]
        let composition=AVMutableVideoComposition();composition.instructions=[instruction];composition.renderSize=size
        composition.frameDuration=CMTimeGetSeconds(frame).isFinite && CMTimeGetSeconds(frame)>0 ? frame:CMTime(value:1,timescale:30)
        return composition
    } catch {return nil}
}

// Mirror bits are in the unrotated, EXIF-normalized image coordinates.
func imageMirror(_ u:URL)->UInt8 {
    var b:UInt8=0
    return getxattr(u.path,"local.fotosort.mirror",&b,1,0,XATTR_NOFOLLOW)==1 && b<4 ? b:0
}
func toggleImageMirror(_ u:URL,_ horizontal:Bool)throws {
    let bit:UInt8 = (horizontal != (imageTurns(u)%2 != 0)) ? 1:2
    var b=imageMirror(u)^bit
    guard setxattr(u.path,"local.fotosort.mirror",&b,1,0,XATTR_NOFOLLOW)==0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
    guard imageMirror(u)==b else {throw NSError(domain:"FotoSort",code:1)}
}
func orientedPhoto(_ im: CGImage, _ u: URL, preserveRGBProfile: Bool = false) -> CGImage? {
    let bits=imageMirror(u)
    if bits == 0 { return turnedImage(im, imageTurns(u), preserveRGBProfile: preserveRGBProfile) }
    let ci=CIImage(cgImage:im).oriented(forExifOrientation:[Int32(1),2,4,3][Int(bits)])
    guard let mirrored = renderOrientation(ci, source: im, preserveRGBProfile: preserveRGBProfile) else { return nil }
    return turnedImage(mirrored, imageTurns(u), preserveRGBProfile: preserveRGBProfile)
}
