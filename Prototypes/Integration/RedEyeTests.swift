import Foundation
import CoreImage
import ImageIO
import CryptoKit

// Synthetic image_gen portrait, 2026-12-13; no real person or private photo.
@main enum RedEyeRegression {
    static func main() {
        do { try run() }
        catch { fputs("RED_EYE_REGRESSION_FAIL: \(error.localizedDescription)\n", stderr); exit(1) }
    }
    static func run() throws {
        func check(_ ok: Bool, _ label: String) throws {
            guard ok else { throw NSError(domain:"RedEyeRegression",code:1,userInfo:[NSLocalizedDescriptionKey:label]) }
            print("PASS:",label)
        }
        guard CommandLine.arguments.count == 2 else { throw NSError(domain:"Fixture argument required",code:1) }
        let url=URL(fileURLWithPath:CommandLine.arguments[1]), data=try Data(contentsOf:url)
        let digest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
        try check(digest == "190439342d92697912f14fcbcb0f657bfbdfd730b257a741610591563511ed69", "fixture identity")
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil) else { throw NSError(domain:"Fixture decode",code:1) }
        let input=CIImage(cgImage:image), context=CIContext(), color=CGColorSpace(name:CGColorSpace.sRGB)!
        func sample(_ image:CIImage,_ x:Int,_ y:Int)->[UInt8] {
            var pixel=[UInt8](repeating:0,count:4)
            pixel.withUnsafeMutableBytes{context.render(image,toBitmap:$0.baseAddress!,rowBytes:4,
                bounds:CGRect(x:x,y:y,width:1,height:1),format:.RGBA8,colorSpace:color)}
            return pixel
        }
        try check(Correction.detect(input).count == 2, "both pupils detected")
        guard let output=Correction(intensity:1,automatic:true).render(input) else { throw NSError(domain:"Render",code:1) }
        // Full strength isolates automatic targeting from the intentional partial default mix.
        // Annotated red rim pixels exclude white flash catchlights; coordinates are lower-left.
        for (x,y) in [(654,603),(909,607)] {
            let before=sample(input,x,y), after=sample(output,x,y)
            try check(Int(before[0])-max(Int(before[1]),Int(before[2])) > 80, "red fixture pixel \(x)")
            try check(Int(after[0])-max(Int(after[1]),Int(after[2])) < 30, "automatic correction \(x)")
        }
        try check(sample(input,384,102) == sample(output,384,102), "red shirt unchanged")
        // Soft mask edges may retain some red. Use fully neutralized pupils for the negative case.
        guard let neutral=Correction(points:Correction.detect(input),radius:0.025,intensity:1,automatic:false).render(input) else {throw NSError(domain:"Neutral fixture",code:1)}
        try check(Correction.detect(neutral).isEmpty, "neutral pupils do not create false positives")
        let plain=CIImage(color:CIColor(red:0.9,green:0.1,blue:0.1)).cropped(to:CGRect(x:0,y:0,width:400,height:300))
        try check(Correction.detect(plain).isEmpty, "red area without face ignored")
        try check(try Data(contentsOf:url) == data, "original bytes unchanged")
        print("RED_EYE_REGRESSION_PASS")
    }
}
