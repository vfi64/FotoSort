import AppKit
import CoreImage
import ImageIO
import Vision

struct Correction {
    var perspective = false
    var points: [CGPoint] = []
    var radius: CGFloat = 0.012
    var intensity: CGFloat = 0.9
    var aspect: CGFloat = 0
    var automatic = true
    func render(_ input: CIImage) -> CIImage? {
        let b = input.extent
        func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x:b.minX+p.x*b.width,y:b.minY+p.y*b.height) }
        if perspective {
            guard points.count == 4 else { return nil }
            let p = points.map(pixel)
            let cross = (0..<4).map { i -> CGFloat in
                let a=p[i], c=p[(i+1)%4], d=p[(i+2)%4]
                return (c.x-a.x)*(d.y-c.y)-(c.y-a.y)*(d.x-c.x)
            }
            guard cross.allSatisfy({$0 < -b.width*b.height*0.001}) else {return nil}
            let result=input.applyingFilter("CIPerspectiveCorrection",parameters:["inputTopLeft":CIVector(cgPoint:p[0]),"inputTopRight":CIVector(cgPoint:p[1]),"inputBottomRight":CIVector(cgPoint:p[2]),"inputBottomLeft":CIVector(cgPoint:p[3])])
            guard !result.extent.isInfinite, result.extent.width>1,result.extent.height>1,result.extent.width<=b.width*2,result.extent.height<=b.height*2 else{return nil}
            if aspect > 0 { return result.transformed(by:CGAffineTransform(scaleX:aspect*result.extent.height/result.extent.width,y:1)) }
            return result
        }
        let targets = automatic && points.isEmpty ? Self.detect(input) : points
        guard !targets.isEmpty else { return input }
        guard let kernel = CIColorKernel(source: """
        kernel vec4 pupil(__sample c, vec2 center, float radius, float strength) {
            vec4 p = unpremultiply(c);
            float d = distance(destCoord(), center) / radius;
            float excess = p.r - max(p.g,p.b);
            float mask = (1.0-smoothstep(0.65,1.0,d))*smoothstep(0.045,0.20,excess)*strength;
            float neutral = min(p.r, (p.g+p.b)*0.5);
            vec3 corrected = vec3(neutral, min(p.g,neutral), min(p.b,neutral));
            return premultiply(vec4(mix(p.rgb,corrected,mask),p.a));
        }
        """) else { return nil }
        var result=input
        for point in targets {
            guard let next=kernel.apply(extent:b,arguments:[result,CIVector(cgPoint:pixel(point)),max(1,radius*min(b.width,b.height)),intensity]) else{return nil}
            result=next
        }
        return result.cropped(to:b)
    }
    static func detect(_ input:CIImage)->[CGPoint] {
        let b=input.extent.integral
        guard b.width>0,b.height>0 else{return []}
        let request=VNDetectFaceLandmarksRequest()
        guard (try? VNImageRequestHandler(ciImage:input,options:[:]).perform([request])) != nil else{return []}
        let ctx=CIContext();var found:[CGPoint]=[]
        for face in request.results ?? [] {
            for eye in [face.landmarks?.leftEye,face.landmarks?.rightEye].compactMap({$0}) {
                let polygon=eye.normalizedPoints.map { p in CGPoint(x:b.minX+(face.boundingBox.minX+p.x*face.boundingBox.width)*b.width,y:b.minY+(face.boundingBox.minY+p.y*face.boundingBox.height)*b.height) }
                guard let x0=polygon.map({$0.x}).min(),let x1=polygon.map({$0.x}).max(),let y0=polygon.map({$0.y}).min(),let y1=polygon.map({$0.y}).max() else{continue}
                let roi=CGRect(x:x0,y:y0,width:x1-x0,height:y1-y0).integral.intersection(b)
                guard roi.width>=3,roi.height>=2,roi.width*roi.height<2_000_000 else{continue}
                let w=Int(roi.width),h=Int(roi.height);var bytes=[UInt8](repeating:0,count:w*h*4)
                bytes.withUnsafeMutableBytes { p in ctx.render(input,toBitmap:p.baseAddress!,rowBytes:w*4,bounds:roi,format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!) }
                let outline=CGMutablePath();outline.addLines(between:polygon);outline.closeSubpath()
                var sx:CGFloat=0,sy:CGFloat=0,weight:CGFloat=0;var count=0
                for y in 0..<h {for x in 0..<w {
                    let q=CGPoint(x:roi.minX+CGFloat(x)+0.5,y:roi.minY+CGFloat(y)+0.5)
                    guard outline.contains(q) else{continue}
                    let i=(y*w+x)*4,r=Int(bytes[i]),g=Int(bytes[i+1]),bl=Int(bytes[i+2]);let excess=r-max(g,bl)
                    if r>90,excess>35,r>Int(Double(max(g,bl))*1.35) {let v=CGFloat(excess);sx+=q.x*v;sy+=q.y*v;weight+=v;count+=1}
                }}
                if count>=2,weight>0 {found.append(CGPoint(x:(sx/weight-b.minX)/b.width,y:(sy/weight-b.minY)/b.height))}
            }
        }
        return found

    }
}
final class CorrectionCanvas: NSView {
    let source: CGImage
    var correction: Correction
    var preview: CGImage?
    var dragIndex: Int?
    var onChange: (() -> Void)?
    var rect: CGRect { let s=min(bounds.width/CGFloat(source.width),bounds.height/CGFloat(source.height));let w=CGFloat(source.width)*s,h=CGFloat(source.height)*s;return CGRect(x:(bounds.width-w)/2,y:(bounds.height-h)/2,width:w,height:h) }
    init(_ image:CGImage,_ perspective:Bool) {source=image;correction=Correction(perspective:perspective,points:perspective ? [CGPoint(x:0.05,y:0.95),CGPoint(x:0.95,y:0.95),CGPoint(x:0.95,y:0.05),CGPoint(x:0.05,y:0.05)]:[]);super.init(frame:NSRect(x:0,y:0,width:560,height:350))}
    required init?(coder:NSCoder){fatalError()}
    func screen(_ p:CGPoint)->CGPoint {CGPoint(x:rect.minX+p.x*rect.width,y:rect.minY+p.y*rect.height)}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.setFill();bounds.fill()
        guard let ctx=NSGraphicsContext.current?.cgContext else{return}
        if let im=preview {let s=min(bounds.width/CGFloat(im.width),bounds.height/CGFloat(im.height));let w=CGFloat(im.width)*s,h=CGFloat(im.height)*s;ctx.draw(im,in:CGRect(x:(bounds.width-w)/2,y:(bounds.height-h)/2,width:w,height:h));return}
        ctx.draw(source,in:rect);ctx.setStrokeColor(NSColor.systemYellow.cgColor);ctx.setLineWidth(2)
        let p=correction.points.map(screen)
        if correction.perspective,p.count==4 {ctx.addLines(between:p+[p[0]]);ctx.strokePath();for t in [CGFloat(1.0/3),CGFloat(2.0/3)] {func mix(_ a:CGPoint,_ b:CGPoint)->CGPoint{CGPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t)};ctx.move(to:mix(p[0],p[1]));ctx.addLine(to:mix(p[3],p[2]));ctx.move(to:mix(p[0],p[3]));ctx.addLine(to:mix(p[1],p[2]));ctx.strokePath()}}
        let r=correction.perspective ? CGFloat(6):correction.radius*min(rect.width,rect.height)
        for q in p {ctx.strokeEllipse(in:CGRect(x:q.x-r,y:q.y-r,width:2*r,height:2*r))}
    }
    func normalized(_ e:NSEvent)->CGPoint {let p=convert(e.locationInWindow,from:nil);return CGPoint(x:max(0,min(1,(p.x-rect.minX)/rect.width)),y:max(0,min(1,(p.y-rect.minY)/rect.height)))}
    override func mouseDown(with e:NSEvent){guard preview==nil,rect.contains(convert(e.locationInWindow,from:nil)) else{return};let p=normalized(e);if correction.perspective {dragIndex=correction.points.indices.min{a,b in hypot(correction.points[a].x-p.x,correction.points[a].y-p.y)<hypot(correction.points[b].x-p.x,correction.points[b].y-p.y)};mouseDragged(with:e)} else {correction.automatic=false;correction.points.append(p);needsDisplay=true;onChange?()}}
    override func mouseDragged(with e:NSEvent){if let i=dragIndex {correction.points[i]=normalized(e);needsDisplay=true;onChange?()}}
    override func mouseUp(with e:NSEvent){dragIndex=nil}
}
func chooseCorrection(_ u:URL,_ perspective:Bool)->Correction? {
    guard let src=CGImageSourceCreateWithURL(u as CFURL,nil),CGImageSourceGetCount(src)==1,let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1200] as CFDictionary),let im=turnedImage(thumb,imageTurns(u)) else{return nil}
    let canvas=CorrectionCanvas(im,perspective)
    if perspective {
        let request=VNDetectRectanglesRequest()
        request.maximumObservations=1;request.minimumConfidence=0.85;request.minimumSize=0.3
        if (try? VNImageRequestHandler(cgImage:im,options:[:]).perform([request])) != nil, let r=request.results?.first {
            let proposal=Correction(perspective:true,points:[r.topLeft,r.topRight,r.bottomRight,r.bottomLeft])
            if proposal.render(CIImage(cgImage:im)) != nil {canvas.correction=proposal}
        }
    }
    if !perspective {canvas.correction.points=Correction.detect(CIImage(cgImage:im));canvas.correction.automatic=false}
    let initial=canvas.correction
    let context=CIContext()
    let a=NSAlert();a.messageText=perspective ? fsText("Perspektive korrigieren","Correct perspective"):fsText("Rote Augen automatisch korrigieren","Automatically correct red eyes")
    a.informativeText=perspective ? fsText("Eckpunkte links ziehen. Rechts erscheint die korrigierte Vorschau.","Drag corners on the left. The corrected preview appears on the right."):fsText("Pupillen links anklicken; rechts erscheint die Korrektur. Größe und Stärke einstellen.","Click pupils on the left; adjust size and strength. Preview on the right.")
    let panel=NSView(frame:NSRect(x:0,y:0,width:760,height:370))
    canvas.frame=NSRect(x:0,y:90,width:375,height:280);panel.addSubview(canvas)
    let result=NSImageView(frame:NSRect(x:385,y:90,width:375,height:280));result.imageScaling = .scaleProportionallyUpOrDown;panel.addSubview(result)
    let status=NSTextField(labelWithString:"");status.frame=NSRect(x:0,y:0,width:760,height:24);panel.addSubview(status)
    let controls=NSStackView(frame:NSRect(x:0,y:30,width:760,height:50));controls.orientation = .horizontal;controls.spacing=12;panel.addSubview(controls)
    let slider=NSSlider(value:perspective ? 0 : Double(canvas.correction.radius),minValue:perspective ? 0 : 0.002,maxValue:perspective ? 2.5 : 0.05,target:nil,action:nil)
    let strength=NSSlider(value:0.9,minValue:0,maxValue:1,target:nil,action:nil)
    controls.addArrangedSubview(NSTextField(labelWithString:perspective ? fsText("Seitenverhältnis (0 = Auto)","Aspect (0 = Auto)"):fsText("Pupillengröße","Pupil size")))
    controls.addArrangedSubview(slider);slider.widthAnchor.constraint(equalToConstant:180).isActive=true
    if !perspective {controls.addArrangedSubview(NSTextField(labelWithString:fsText("Stärke","Strength")));controls.addArrangedSubview(strength);strength.widthAnchor.constraint(equalToConstant:180).isActive=true}
    a.accessoryView=panel;a.addButton(withTitle:fsText("Übernehmen","Apply"));a.addButton(withTitle:fsText("Abbrechen","Cancel"));a.addButton(withTitle:fsText("Zurücksetzen","Reset"))
    let refresh = {
        if let output=canvas.correction.render(CIImage(cgImage:im)),let rendered=context.createCGImage(output,from:output.extent) {
            result.image=NSImage(cgImage:rendered,size:.zero);a.buttons[0].isEnabled=perspective || !canvas.correction.points.isEmpty;status.stringValue=perspective ? fsText("Vorschau","Preview") : fsText("Pupillen: \(canvas.correction.points.count)","Pupils: \(canvas.correction.points.count)")
        } else {result.image=nil;a.buttons[0].isEnabled=false;status.stringValue=fsText("Ungültige Auswahl","Invalid selection")}
    }
    let actions=CorrectionActions { [weak canvas] in
        guard let canvas=canvas else{return}
        if perspective {canvas.correction.aspect=slider.doubleValue<0.5 ? 0 : CGFloat(slider.doubleValue)} else {canvas.correction.radius=CGFloat(slider.doubleValue);canvas.correction.intensity=CGFloat(strength.doubleValue)}
        canvas.needsDisplay=true;refresh()
    }
    slider.target=actions;slider.action=#selector(CorrectionActions.changed(_:));strength.target=actions;strength.action=#selector(CorrectionActions.changed(_:))
    canvas.onChange=refresh
    defer {canvas.onChange=nil}
    refresh()
    while true {let response=a.runModal();if response == .alertFirstButtonReturn{return canvas.correction};if response == .alertThirdButtonReturn {canvas.correction=initial;slider.doubleValue=perspective ? 0 : Double(initial.radius);strength.doubleValue=Double(initial.intensity);canvas.needsDisplay=true;refresh();continue};return nil}
}

final class CorrectionActions:NSObject {
    let callback:()->Void
    init(_ callback:@escaping ()->Void){self.callback=callback}
    @objc func changed(_ sender:Any?){callback()}
}
