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
    var horizon: CGFloat? = nil
    func render(_ input: CIImage) -> CIImage? {
        let b = input.extent
        func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x:b.minX+p.x*b.width,y:b.minY+p.y*b.height) }
        if let angle = horizon {
            guard angle.isFinite, abs(angle) <= .pi/4, b.width > 2, b.height > 2 else { return nil }
            if angle == 0 { return input }
            let c = abs(cos(angle)), t = abs(sin(angle))
            let scale = min(b.width/(b.width*c+b.height*t), b.height/(b.width*t+b.height*c))
            let w = floor(b.width*scale)-2, h = floor(b.height*scale)-2
            guard w > 1, h > 1 else { return nil }
            let centered = input.transformed(by: CGAffineTransform(translationX: -b.midX, y: -b.midY))
            let rotated = centered.transformed(by: CGAffineTransform(rotationAngle: angle))
            return rotated.cropped(to: CGRect(x: -w/2,y: -h/2,width:w,height:h)).transformed(by: CGAffineTransform(translationX:w/2,y:h/2))
        }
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
    var grid = false
    var zoom: CGFloat = 1
    var pan = CGPoint.zero
    var panStart: CGPoint?
    var onPan: (() -> Void)?
    var onChange: (() -> Void)?
    var rect: CGRect { let s=min(bounds.width/CGFloat(source.width),bounds.height/CGFloat(source.height));let w=CGFloat(source.width)*s*zoom,h=CGFloat(source.height)*s*zoom;return CGRect(x:(bounds.width-w)/2+pan.x*bounds.width,y:(bounds.height-h)/2+pan.y*bounds.height,width:w,height:h) }
    init(_ image:CGImage,_ perspective:Bool) {source=image;correction=Correction(perspective:perspective,points:perspective ? [CGPoint(x:0.05,y:0.95),CGPoint(x:0.95,y:0.95),CGPoint(x:0.95,y:0.05),CGPoint(x:0.05,y:0.05)]:[]);super.init(frame:NSRect(x:0,y:0,width:560,height:350));wantsLayer=true;layer?.masksToBounds=true}
    required init?(coder:NSCoder){fatalError()}
    override var wantsDefaultClipping: Bool { true }
    func drawGrid(_ ctx: CGContext, _ frame: CGRect) {
        guard grid else { return }
        ctx.saveGState(); defer { ctx.restoreGState() }
        ctx.clip(to: frame)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.65).cgColor)
        ctx.setLineWidth(1)
        for i in 1..<6 {
            let t = CGFloat(i)/6
            let x = frame.minX + t*frame.width, y = frame.minY + t*frame.height
            ctx.move(to: CGPoint(x:x,y:frame.minY)); ctx.addLine(to:CGPoint(x:x,y:frame.maxY))
            ctx.move(to: CGPoint(x:frame.minX,y:y)); ctx.addLine(to:CGPoint(x:frame.maxX,y:y))
        }
        ctx.strokePath()
    }
    func screen(_ p:CGPoint)->CGPoint {CGPoint(x:rect.minX+p.x*rect.width,y:rect.minY+p.y*rect.height)}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.setFill();bounds.fill()
        guard let ctx=NSGraphicsContext.current?.cgContext else{return}
        // Each canvas is an independent viewport, including its editing overlays.
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)
        if let im=preview {let s=min(bounds.width/CGFloat(im.width),bounds.height/CGFloat(im.height));let w=CGFloat(im.width)*s*zoom,h=CGFloat(im.height)*s*zoom;let frame=CGRect(x:(bounds.width-w)/2+pan.x*bounds.width,y:(bounds.height-h)/2+pan.y*bounds.height,width:w,height:h);ctx.draw(im,in:frame);drawGrid(ctx,frame);return}
        ctx.draw(source,in:rect);drawGrid(ctx,rect);ctx.setStrokeColor(NSColor.systemYellow.cgColor);ctx.setLineWidth(2)
        let p=correction.points.map(screen)
        if correction.horizon != nil {
            if p.count == 2 {ctx.addLines(between:p);ctx.strokePath()}
            for q in p {ctx.strokeEllipse(in:CGRect(x:q.x-5,y:q.y-5,width:10,height:10))}
            return
        }
        if correction.perspective,p.count==4 {ctx.addLines(between:p+[p[0]]);ctx.strokePath();for t in [CGFloat(1.0/3),CGFloat(2.0/3)] {func mix(_ a:CGPoint,_ b:CGPoint)->CGPoint{CGPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t)};ctx.move(to:mix(p[0],p[1]));ctx.addLine(to:mix(p[3],p[2]));ctx.move(to:mix(p[0],p[3]));ctx.addLine(to:mix(p[1],p[2]));ctx.strokePath()}}
        let r=correction.perspective ? CGFloat(6):correction.radius*min(rect.width,rect.height)
        for q in p {ctx.strokeEllipse(in:CGRect(x:q.x-r,y:q.y-r,width:2*r,height:2*r))}
    }
    func normalized(_ e:NSEvent)->CGPoint {let p=convert(e.locationInWindow,from:nil);return CGPoint(x:max(0,min(1,(p.x-rect.minX)/rect.width)),y:max(0,min(1,(p.y-rect.minY)/rect.height)))}
    override func mouseDown(with e:NSEvent){if e.modifierFlags.contains(.option) || preview != nil {panStart=convert(e.locationInWindow,from:nil);return};guard rect.contains(convert(e.locationInWindow,from:nil)) else{return};let p=normalized(e);if correction.horizon != nil {if correction.points.count >= 2 {correction.points=[]};correction.points.append(p);if correction.points.count == 2 {let a=correction.points[0],b=correction.points[1];let dx=(b.x-a.x)*CGFloat(source.width),dy=(b.y-a.y)*CGFloat(source.height);if abs(dx)>1 {correction.horizon=max(-CGFloat.pi/4,min(CGFloat.pi/4,-atan(dy/dx)))}};needsDisplay=true;onChange?();return};if correction.perspective {dragIndex=correction.points.indices.min{a,b in hypot(correction.points[a].x-p.x,correction.points[a].y-p.y)<hypot(correction.points[b].x-p.x,correction.points[b].y-p.y)};mouseDragged(with:e)} else {correction.automatic=false;if let i=correction.points.firstIndex(where:{hypot($0.x-p.x,$0.y-p.y)<correction.radius}) {correction.points.remove(at:i)} else {correction.points.append(p)};needsDisplay=true;onChange?()}}
    override func mouseDragged(with e:NSEvent){if let start=panStart {let q=convert(e.locationInWindow,from:nil);pan.x += (q.x-start.x)/max(1,bounds.width);pan.y += (q.y-start.y)/max(1,bounds.height);panStart=q;needsDisplay=true;onPan?();return};if let i=dragIndex {correction.points[i]=normalized(e);needsDisplay=true;onChange?()}}
    override func mouseUp(with e:NSEvent){dragIndex=nil;panStart=nil}
}
func chooseCorrection(_ u:URL,_ perspective:Bool, horizon:Bool = false)->Correction? {
    guard let src=CGImageSourceCreateWithURL(u as CFURL,nil),CGImageSourceGetCount(src)==1,let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1200] as CFDictionary),let im=orientedPhoto(thumb,u) else{return nil}
    let canvas=CorrectionCanvas(im,perspective)
    if perspective {
        let request=VNDetectRectanglesRequest()
        request.maximumObservations=1;request.minimumConfidence=0.85;request.minimumSize=0.3
        if (try? VNImageRequestHandler(cgImage:im,options:[:]).perform([request])) != nil, let r=request.results?.first {
            let proposal=Correction(perspective:true,points:[r.topLeft,r.topRight,r.bottomRight,r.bottomLeft])
            if proposal.render(CIImage(cgImage:im)) != nil {canvas.correction=proposal}
        }
    }
    if horizon {canvas.correction.horizon=0;canvas.correction.points=[]}
    if !perspective && !horizon {canvas.correction.points=Correction.detect(CIImage(cgImage:im));canvas.correction.automatic=false}
    let initial=canvas.correction
    let context=CIContext()
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1100,height:650),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
    window.title=horizon ? fsText("FotoSort · Horizontkorrektur","FotoSort · Horizon correction") : fsText("FotoSort · Bildkorrektur","FotoSort · Image correction")
    window.minSize=NSSize(width:800,height:480);window.isReleasedWhenClosed=false
    let root=NSView();window.contentView=root
    let result=CorrectionCanvas(im,perspective);result.preview=im
    let sidebar=NSStackView();sidebar.orientation = .vertical;sidebar.alignment = .leading;sidebar.spacing=10
    let status=NSTextField(wrappingLabelWithString:"")
    let apply=NSButton(title:fsText("Übernehmen","Apply"),target:nil,action:nil)
    let cancel=NSButton(title:fsText("Abbrechen","Cancel"),target:nil,action:nil)
    let reset=NSButton(title:fsText("Zurücksetzen","Reset"),target:nil,action:nil)
    let auto=NSButton(title:fsText("Automatischer Vorschlag","Automatic suggestion"),target:nil,action:nil)
    let zoom=NSSlider(value:1,minValue:1,maxValue:5,target:nil,action:nil)
    let slider=NSSlider(value:perspective ? 0 : Double(initial.radius),minValue:perspective ? 0 : 0.002,maxValue:perspective ? 2.5 : 0.05,target:nil,action:nil)
    let strength=NSSlider(value:Double(initial.intensity),minValue:0,maxValue:1,target:nil,action:nil)
    let vertical=NSSlider(value:0,minValue:-0.35,maxValue:0.35,target:nil,action:nil)
    let horizontal=NSSlider(value:0,minValue:-0.35,maxValue:0.35,target:nil,action:nil)
    let angle=NSSlider(value:0,minValue:horizon ? -45 : -15,maxValue:horizon ? 45 : 15,target:nil,action:nil)
    let angleField=NSTextField(string:"0.0")
    let angleStep=NSStepper()
    angleStep.minValue = -45; angleStep.maxValue = 45; angleStep.increment = 0.1; angleStep.valueWraps = false
    angleField.alignment = .right
    angleField.setAccessibilityLabel(fsText("Drehwinkel in Grad","Rotation in degrees"))
    let angleRow=NSStackView(views:[angleField,angleStep]);angleRow.orientation = .horizontal
    angleField.widthAnchor.constraint(equalToConstant:100).isActive=true
    let gridButton=NSButton(checkboxWithTitle:fsText("Hilfslinienraster","Alignment grid"),target:nil,action:nil)
    func label(_ text:String)->NSTextField {let l=NSTextField(labelWithString:text);l.font = .systemFont(ofSize:13,weight:.semibold);return l}
    func add(_ text:String,_ control:NSView){sidebar.addArrangedSubview(label(text));sidebar.addArrangedSubview(control);control.widthAnchor.constraint(equalToConstant:210).isActive=true}
    sidebar.addArrangedSubview(label(horizon ? fsText("HORIZONT","HORIZON") : perspective ? fsText("GEOMETRIE","GEOMETRY"):fsText("ROTE AUGEN","RED EYE")))
    sidebar.addArrangedSubview(auto)
    add(fsText("Zoom","Zoom"),zoom)
    if !horizon {add(perspective ? fsText("Seitenverhältnis (0 = Auto)","Aspect (0 = Auto)"):fsText("Pupillengröße","Pupil size"),slider)}
    if horizon {add(fsText("Drehwinkel (Grad)","Rotation (degrees)"),angle)} else if perspective {add(fsText("Vertikal","Vertical"),vertical);add(fsText("Horizontal","Horizontal"),horizontal);add(fsText("Ausrichten (Grad)","Straighten (degrees)"),angle)} else {add(fsText("Stärke","Strength"),strength)}
    if horizon {sidebar.addArrangedSubview(angleRow)}
    if horizon || perspective {sidebar.addArrangedSubview(gridButton)}
    sidebar.addArrangedSubview(status);status.widthAnchor.constraint(equalToConstant:210).isActive=true
    sidebar.addArrangedSubview(reset);sidebar.addArrangedSubview(cancel);sidebar.addArrangedSubview(apply)
    apply.keyEquivalent="\r";cancel.keyEquivalent="\u{1b}"
    let left=label(fsText("Original · Bearbeitung","Original · Edit")),right=label(fsText("Korrigierte Vorschau","Corrected preview"))
    for v in [canvas,result,sidebar,left,right] as [NSView] {v.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(v)}
    NSLayoutConstraint.activate([
        sidebar.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-16),sidebar.topAnchor.constraint(equalTo:root.topAnchor,constant:16),sidebar.widthAnchor.constraint(equalToConstant:220),sidebar.bottomAnchor.constraint(lessThanOrEqualTo:root.bottomAnchor,constant:-12),
        left.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),left.topAnchor.constraint(equalTo:root.topAnchor,constant:12),right.leadingAnchor.constraint(equalTo:result.leadingAnchor),right.topAnchor.constraint(equalTo:left.topAnchor),
        canvas.leadingAnchor.constraint(equalTo:left.leadingAnchor),canvas.topAnchor.constraint(equalTo:left.bottomAnchor,constant:8),canvas.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-12),
        result.leadingAnchor.constraint(equalTo:canvas.trailingAnchor,constant:8),result.trailingAnchor.constraint(equalTo:sidebar.leadingAnchor,constant:-16),result.topAnchor.constraint(equalTo:canvas.topAnchor),result.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),result.widthAnchor.constraint(equalTo:canvas.widthAnchor)])
    let syncAngle = {
        guard horizon else { return }
        let value=Double(canvas.correction.horizon ?? 0)*180/Double.pi
        angle.doubleValue=value;angleStep.doubleValue=value
        angleField.stringValue=String(format:"%.1f",value)
    }
    let refresh = {
        syncAngle()
        if let output=canvas.correction.render(CIImage(cgImage:im)),let rendered=context.createCGImage(output,from:output.extent) {
            result.preview=rendered;apply.isEnabled=horizon || perspective || !canvas.correction.points.isEmpty
            status.stringValue=horizon ? fsText("\(String(format:"%.1f",angle.doubleValue))° · Zwei Punkte auf dem Horizont wählen · automatischer Beschnitt", "\(String(format:"%.1f",angle.doubleValue))° · Select two horizon points · automatic crop") : perspective ? fsText("Ecken ziehen · ⌥ ziehen zum Verschieben","Drag corners · Option-drag to pan") : fsText("Pupillen: \(canvas.correction.points.count) · Anklicken zum Hinzufügen/Entfernen","Pupils: \(canvas.correction.points.count) · Click to add/remove")
        } else {result.preview=im;apply.isEnabled=false;status.stringValue=fsText("Ungültige Auswahl","Invalid selection")}
        canvas.needsDisplay=true;result.needsDisplay=true
    }
    let parameters=CorrectionActions {
        if perspective {canvas.correction.aspect=slider.doubleValue<0.5 ? 0 : CGFloat(slider.doubleValue)} else {canvas.correction.radius=CGFloat(slider.doubleValue);canvas.correction.intensity=CGFloat(strength.doubleValue)};refresh()
    }
    let geometry=CorrectionActions {
        if horizon {angle.doubleValue=(angle.doubleValue*10).rounded()/10;canvas.correction.horizon=CGFloat(angle.doubleValue)*CGFloat.pi/180;canvas.correction.points=[];refresh();return}
        let v=CGFloat(vertical.doubleValue),h=CGFloat(horizontal.doubleValue),a=CGFloat(angle.doubleValue)*CGFloat.pi/180
        let points=[CGPoint(x:0.05+v/2,y:0.95-h/2),CGPoint(x:0.95-v/2,y:0.95+h/2),CGPoint(x:0.95+v/2,y:0.05-h/2),CGPoint(x:0.05-v/2,y:0.05+h/2)]
        let w=CGFloat(im.width),hh=CGFloat(im.height)
        canvas.correction.points=points.map {p in let x=(p.x-0.5)*w,y=(p.y-0.5)*hh;return CGPoint(x:max(0,min(1,0.5+(x*cos(a)-y*sin(a))/w)),y:max(0,min(1,0.5+(x*sin(a)+y*cos(a))/hh)))};refresh()
    }
    let setAngle: (Double)->Void = { value in
        guard value.isFinite else { syncAngle(); return }
        angle.doubleValue=max(-45,min(45,value));geometry.changed(nil)
    }
    let fieldAction=CorrectionActions {
        let raw=angleField.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:",",with:".")
        if let value=Double(raw),value.isFinite {setAngle(value)} else {syncAngle();NSSound.beep()}
    }
    let stepAction=CorrectionActions {setAngle(angleStep.doubleValue)}
    let angleDelegate=HorizonAngleDelegate { delta in
        let raw=angleField.stringValue.replacingOccurrences(of:",",with:".")
        let value=Double(raw).flatMap { $0.isFinite ? $0 : nil } ?? angle.doubleValue
        setAngle(value+delta)
        if let editor=angleField.currentEditor() {editor.string=angleField.stringValue}
    }
    angleField.delegate=angleDelegate;angleField.target=fieldAction;angleField.action=#selector(CorrectionActions.changed(_:))
    angleStep.target=stepAction;angleStep.action=#selector(CorrectionActions.changed(_:))
    let gridAction=CorrectionActions {canvas.grid=gridButton.state == .on;result.grid=canvas.grid;canvas.needsDisplay=true;result.needsDisplay=true}
    gridButton.target=gridAction;gridButton.action=#selector(CorrectionActions.changed(_:))
    gridButton.state = horizon ? .on : .off
    gridAction.changed(nil)
    let zoomAction=CorrectionActions {canvas.zoom=CGFloat(zoom.doubleValue);result.zoom=canvas.zoom;canvas.pan = .zero;result.pan = .zero;canvas.needsDisplay=true;result.needsDisplay=true}
    let resetAction=CorrectionActions {canvas.correction=initial;slider.doubleValue=perspective ? 0 : Double(initial.radius);strength.doubleValue=Double(initial.intensity);vertical.doubleValue=0;horizontal.doubleValue=0;angle.doubleValue=0;zoom.doubleValue=1;zoomAction.changed(nil);refresh()}
    let autoAction=CorrectionActions {
        if !horizon {resetAction.changed(nil);return}
        let request=VNDetectHorizonRequest()
        guard (try? VNImageRequestHandler(cgImage:im,options:[:]).perform([request])) != nil, let observation=request.results?.first else {status.stringValue=fsText("Kein Horizont erkannt","No horizon detected");return}
        let transform=observation.transform
        angle.doubleValue=max(-45,min(45,Double(atan2(transform.b,transform.a))*180/Double.pi))
        geometry.changed(nil)
    }
    let acceptAction=CorrectionActions {if horizon, angleField.currentEditor() != nil {fieldAction.changed(nil)};NSApp.stopModal(withCode:.OK)}
    let cancelAction=CorrectionActions {NSApp.stopModal(withCode:.cancel)}
    for (control,action) in [(slider,parameters),(strength,parameters),(vertical,geometry),(horizontal,geometry),(angle,geometry),(zoom,zoomAction)] {control.target=action;control.action=#selector(CorrectionActions.changed(_:));control.isContinuous=true}
    for (button,action) in [(apply,acceptAction),(cancel,cancelAction),(reset,resetAction),(auto,autoAction)] {button.target=action;button.action=#selector(CorrectionActions.changed(_:))}
    canvas.onChange={if horizon {angle.doubleValue=Double(canvas.correction.horizon ?? 0)*180/Double.pi};refresh()}
    canvas.onPan={result.pan=canvas.pan;result.needsDisplay=true};result.onPan={canvas.pan=result.pan;canvas.needsDisplay=true}
    defer {canvas.onChange=nil;canvas.onPan=nil;result.onPan=nil;window.orderOut(nil)}
    refresh();window.center()
    return withExtendedLifetime([parameters,geometry,zoomAction,resetAction,autoAction,acceptAction,cancelAction,fieldAction,stepAction,gridAction,angleDelegate] as [NSObject]) {NSApp.runModal(for:window) == .OK ? canvas.correction:nil}

}

final class CorrectionActions:NSObject {
    let callback:()->Void
    init(_ callback:@escaping ()->Void){self.callback=callback}
    @objc func changed(_ sender:Any?){callback()}
}

final class HorizonAngleDelegate: NSObject, NSTextFieldDelegate {
    let step: (Double)->Void
    init(_ step: @escaping (Double)->Void) { self.step=step }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.moveUp(_:)) {step(0.1);return true}
        if commandSelector == #selector(NSResponder.moveDown(_:)) {step(-0.1);return true}
        return false
    }
}
