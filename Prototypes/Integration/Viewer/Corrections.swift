import AppKit
import CoreImage
import ImageIO
import Vision

struct Correction: Equatable {
    var toneCurve: [Double] = [0,0.25,0.5,0.75,1]
    var channelCurves = Array(repeating: [0.0,0.25,0.5,0.75,1.0], count: 3)
    var perspective = false
    var points: [CGPoint] = []
    var radius: CGFloat = 0.012
    var intensity: CGFloat = 0.9
    var aspect: CGFloat = 0
    var automatic = true
    var horizon: CGFloat? = nil
    var filterIndex = 0
    var filterIntensity: Double = 1
    var filtering = false
    var coloring = false
    var colorValues: [Double] = [0,0,1,1,0,0,6500,0,0,0,1,0,1,1,1,1,0]
    var optimization: LightOptimization?
    var optimizationStrength: Double = 1
    var optimizeWhiteBalance = false
    var sharpening = false
    var sharpenAmount: CGFloat = 0.6
    var sharpenRadius: CGFloat = 2
    var luminanceAmount: CGFloat = 0.2
    var noiseReduction: CGFloat = 0
    var previewScale: CGFloat = 1
    static let fullImagePerspective = Correction(perspective: true, points: [
        CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 1, y: 0), .zero
    ])

    static func perspectiveProposal(in image: CIImage, candidates: [[CGPoint]]) -> Correction? {
        var best: Correction?
        // A small internal rectangle can be a window or another detail of the subject.
        var bestArea: CGFloat = 0.25
        for points in candidates {
            guard points.count == 4, points.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) }) else { continue }
            let pairs = zip(points, points.dropFirst() + [points[0]])
            let area = abs(pairs.reduce(CGFloat.zero) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }) / 2
            guard area >= bestArea, best == nil || area > bestArea else { continue }
            let candidate = Correction(perspective: true, points: points)
            guard candidate.render(image) != nil else { continue }
            best = candidate
            bestArea = area
        }
        return best
    }

    static func automaticPerspectiveProposal(_ image: CGImage) -> Correction? {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 12
        request.minimumConfidence = 0.85
        request.minimumSize = 0.3
        guard (try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])) != nil else { return nil }
        let candidates = (request.results ?? []).map { [$0.topLeft, $0.topRight, $0.bottomRight, $0.bottomLeft] }
        return perspectiveProposal(in: CIImage(cgImage: image), candidates: candidates)
    }

    func outputImage(_ image: CIImage, source: CGImage, context: CIContext) -> CGImage? {
        guard coloring else { return context.createCGImage(image, from: image.extent) }
        return context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: photoRGBProfile(source))
    }

    func render(_ input: CIImage) -> CIImage? {
        let b = input.extent
        func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x:b.minX+p.x*b.width,y:b.minY+p.y*b.height) }
        if filtering {
            guard filterIntensity.isFinite, (0...1).contains(filterIntensity) else {return nil}
            if filterIndex == 0 || filterIntensity == 0 {return input}
            let names = ["", "CIPhotoEffectMono", "CIPhotoEffectNoir", "CIPhotoEffectTonal", "CISepiaTone", "CIPhotoEffectInstant", "CIPhotoEffectTransfer", "CIPhotoEffectFade", "CIPhotoEffectChrome", "CIPhotoEffectProcess", "CITemperatureAndTint", "CITemperatureAndTint", "CIColorControls", "CIColorControls"]
            guard names.indices.contains(filterIndex) else {return nil}
            var params:[String:Any]=[:]
            switch filterIndex {
            case 4: params=["inputIntensity":1.0]
            case 10,11: params=["inputNeutral":CIVector(x:6500,y:0),"inputTargetNeutral":CIVector(x:filterIndex == 10 ? 4800 : 8500,y:0)]
            case 12: params=["inputContrast":1.35,"inputSaturation":1.1]
            case 13: params=["inputContrast":0.8,"inputSaturation":0.8]
            default: break
            }
            let effect=input.applyingFilter(names[filterIndex],parameters:params).cropped(to:b)
            if filterIntensity == 1 {return effect}
            let mask=CIImage(color:CIColor(red:CGFloat(filterIntensity),green:CGFloat(filterIntensity),blue:CGFloat(filterIntensity),alpha:1)).cropped(to:b)
            return effect.applyingFilter("CIBlendWithMask",parameters:["inputBackgroundImage":input,"inputMaskImage":mask]).cropped(to:b)
        }
        if coloring {
            let v=colorValues
            guard v.count == 17, v.allSatisfy(\.isFinite), v[12] > v[11],
                  (0...1).contains(optimizationStrength),
                  [v[4], v[5], v[16]].allSatisfy({ (-1...1).contains($0) }) else { return nil }
            var image = optimization?.apply(to: input, strength: optimizationStrength, whiteBalance: optimizeWhiteBalance) ?? input
            func apply(_ name:String,_ parameters:[String:Any]) {image=image.applyingFilter(name,parameters:parameters).cropped(to:b)}
            if v[0] != 0 {apply("CIExposureAdjust",["inputEV":v[0]])}
            if v[6] != 6500 || v[7] != 0 {apply("CITemperatureAndTint",["inputNeutral":CIVector(x:CGFloat(v[6]),y:CGFloat(v[7])),"inputTargetNeutral":CIVector(x:6500,y:0)])}
            if v[4] != 0 || v[5] != 0 || v[16] != 0 {
                apply("CIToneCurve", [
                    "inputPoint1": CIVector(x: 0.25, y: 0.25 + 0.11 * v[5]),
                    "inputPoint2": CIVector(x: 0.50, y: 0.50 + 0.11 * v[16]),
                    "inputPoint3": CIVector(x: 0.75, y: 0.75 + 0.11 * v[4]),
                ])
            }
            if v[1] != 0 || v[2] != 1 || v[3] != 1 {apply("CIColorControls",["inputBrightness":v[1],"inputContrast":v[2],"inputSaturation":v[3]])}
            if v[8] != 0 {apply("CIVibrance",["inputAmount":v[8]])}
            if v[9] != 0 {apply("CIHueAdjust",["inputAngle":v[9]*Double.pi/180])}
            if v[10] != 1 {apply("CIGammaAdjust",["inputPower":v[10]])}
            if v[11] != 0 || v[12] != 1 {let scale=CGFloat(1/(v[12]-v[11])),bias=CGFloat(-v[11])*scale;apply("CIColorMatrix",["inputRVector":CIVector(x:scale,y:0,z:0,w:0),"inputGVector":CIVector(x:0,y:scale,z:0,w:0),"inputBVector":CIVector(x:0,y:0,z:scale,w:0),"inputBiasVector":CIVector(x:bias,y:bias,z:bias,w:0)]);apply("CIColorClamp",[:])}
            if v[13] != 1 || v[14] != 1 || v[15] != 1 {apply("CIColorMatrix",["inputRVector":CIVector(x:CGFloat(v[13]),y:0,z:0,w:0),"inputGVector":CIVector(x:0,y:CGFloat(v[14]),z:0,w:0),"inputBVector":CIVector(x:0,y:0,z:CGFloat(v[15]),w:0)]);apply("CIColorClamp",[:])}
            if toneCurve != [0,0.25,0.5,0.75,1] {
                guard toneCurve.count == 5, toneCurve.allSatisfy({$0.isFinite && $0 >= 0 && $0 <= 1}) else {return nil}
                var parameters:[String:Any]=[:]
                for i in 0..<5 {parameters["inputPoint\(i)"]=CIVector(x:CGFloat(i)/4,y:CGFloat(toneCurve[i]))}
                apply("CIToneCurve",parameters)
            }
            let neutral = [0.0,0.25,0.5,0.75,1.0]
            if channelCurves != Array(repeating:neutral,count:3) {
                guard channelCurves.count == 3, channelCurves.allSatisfy({$0.count == 5 && $0.allSatisfy({$0.isFinite && $0 >= 0 && $0 <= 1})}) else {return nil}
                let size=32
                func mapped(_ index:Int,_ channel:Int)->Float {
                    let x=Double(index)*4/Double(size-1), i=min(3,Int(x)), f=x-Double(i)
                    return Float(channelCurves[channel][i]*(1-f)+channelCurves[channel][i+1]*f)
                }
                var cube=[Float]();cube.reserveCapacity(size*size*size*4)
                for b in 0..<size {for g in 0..<size {for r in 0..<size {cube.append(contentsOf:[mapped(r,0),mapped(g,1),mapped(b,2),1])}}}
                let data=cube.withUnsafeBufferPointer {Data(buffer:$0)}
                apply("CIColorCube",["inputCubeDimension":size,"inputCubeData":data])
            }
            return image
        }
        if sharpening {
            var image = input
            if noiseReduction > 0 { image = image.applyingFilter("CINoiseReduction", parameters:["inputNoiseLevel":noiseReduction,"inputSharpness":0.4]) }
            if sharpenAmount > 0 { image = image.clampedToExtent().applyingFilter("CIUnsharpMask", parameters:["inputRadius":max(0.1,sharpenRadius*previewScale),"inputIntensity":sharpenAmount]).cropped(to:b) }
            if luminanceAmount > 0 { image = image.clampedToExtent().applyingFilter("CISharpenLuminance", parameters:["inputSharpness":luminanceAmount]).cropped(to:b) }
            return image.cropped(to:b)
        }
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
            for (candidateEye,pupil) in [(face.landmarks?.leftEye,face.landmarks?.leftPupil),(face.landmarks?.rightEye,face.landmarks?.rightPupil)] {
                guard let eye=candidateEye else{continue}
                func pixel(_ p:CGPoint)->CGPoint {CGPoint(x:b.minX+(face.boundingBox.minX+p.x*face.boundingBox.width)*b.width,y:b.minY+(face.boundingBox.minY+p.y*face.boundingBox.height)*b.height)}
                let polygon=eye.normalizedPoints.map(pixel)
                let pupilCenter=pupil?.normalizedPoints.first.map(pixel)
                guard let x0=polygon.map({$0.x}).min(),let x1=polygon.map({$0.x}).max(),let y0=polygon.map({$0.y}).min(),let y1=polygon.map({$0.y}).max() else{continue}
                let roi=CGRect(x:x0,y:y0,width:x1-x0,height:y1-y0).integral.intersection(b)
                guard roi.width>=3,roi.height>=2,roi.width*roi.height<2_000_000 else{continue}
                let w=Int(roi.width),h=Int(roi.height);var bytes=[UInt8](repeating:0,count:w*h*4)
                bytes.withUnsafeMutableBytes { p in ctx.render(input,toBitmap:p.baseAddress!,rowBytes:w*4,bounds:roi,format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!) }
                let outline=CGMutablePath();outline.addLines(between:polygon);outline.closeSubpath()
                let center=pupilCenter.flatMap{outline.contains($0) ? $0:nil}
                let searchRadius=max(2,min(roi.width*0.2,roi.height*0.4))
                var sx:CGFloat=0,sy:CGFloat=0,weight:CGFloat=0;var count=0
                for y in 0..<h {for x in 0..<w {
                    let q=CGPoint(x:roi.minX+CGFloat(x)+0.5,y:roi.maxY-CGFloat(y)-0.5)
                    guard outline.contains(q),center.map({hypot(q.x-$0.x,q.y-$0.y)<=searchRadius}) ?? true else{continue}
                    let i=(y*w+x)*4,r=Int(bytes[i]),g=Int(bytes[i+1]),bl=Int(bytes[i+2]);let excess=r-max(g,bl)
                    if r>90,excess>35,r>g+bl,r>Int(Double(max(g,bl))*1.35) {let v=CGFloat(excess);sx+=q.x*v;sy+=q.y*v;weight+=v;count+=1}
                }}
                if count>=2,weight>0 {
                    let point=center ?? CGPoint(x:sx/weight,y:sy/weight)
                    found.append(CGPoint(x:(point.x-b.minX)/b.width,y:(point.y-b.minY)/b.height))
                }
            }
        }
        return found

    }
}
final class CorrectionCanvas: NSView {
    let source: CGImage
    var correction: Correction
    var preview: CGImage?
    var comparisonBefore: CGImage?
    var split = ComparisonSplit()
    private var draggingDivider = false
    var visibleImage: CGRect { ComparisonSplit.visibleImage(rect, in: bounds) }
    var dragIndex: Int?
    var guidedCorner: Int?
    var grid = false
    var zoom: CGFloat = 1
    var pan = CGPoint.zero
    var panStart: CGPoint?
    var onPan: (() -> Void)?
    var onSample: ((CGPoint) -> Void)?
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
        if let before = comparisonBefore, let after = preview {
            split.draw(before: before, after: after, frame: rect, bounds: bounds, in: ctx,
                       labels: (fsText("Original","Original"), fsText("Vorschau","Preview")))
            return
        }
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
        for (i,q) in p.enumerated() {
            ctx.strokeEllipse(in:CGRect(x:q.x-r,y:q.y-r,width:2*r,height:2*r))
            if correction.perspective {
                let active = guidedCorner == i
                let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:16), .foregroundColor:active ? NSColor.systemGreen : NSColor.systemYellow, .backgroundColor:NSColor.black.withAlphaComponent(0.8)]
                (String(i+1) as NSString).draw(at:CGPoint(x:max(0,min(bounds.width-22,q.x+8)),y:max(0,min(bounds.height-22,q.y+8))),withAttributes:attrs)
            }
        }
    }
    func normalized(_ e:NSEvent)->CGPoint {let p=convert(e.locationInWindow,from:nil);return CGPoint(x:max(0,min(1,(p.x-rect.minX)/rect.width)),y:max(0,min(1,(p.y-rect.minY)/rect.height)))}
    func apply(_ command: ViewportCommand) {
        var offset = CGPoint(x: pan.x * bounds.width, y: pan.y * bounds.height)
        command.apply(zoom: &zoom, offset: &offset, limit: 5)
        let size = fittedMediaSize(CGSize(width: source.width, height: source.height), in: bounds, zoom: zoom)
        offset = limitedMediaOffset(offset, size: size, bounds: bounds)
        pan = CGPoint(x: offset.x / max(1, bounds.width), y: offset.y / max(1, bounds.height))
        needsDisplay = true
        onPan?()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard comparisonBefore != nil, !visibleImage.isEmpty else { return }
        let visible = visibleImage
        addCursorRect(CGRect(x: split.x(in: visible) - 8, y: visible.minY,
                             width: 16, height: visible.height).intersection(bounds), cursor: .resizeLeftRight)
    }

    override func isAccessibilityElement() -> Bool {
        comparisonBefore != nil || super.isAccessibilityElement()
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        comparisonBefore != nil ? .splitter : super.accessibilityRole()
    }

    override func accessibilityLabel() -> String? {
        comparisonBefore != nil ? fsText("Trennlinie", "Comparison divider") : super.accessibilityLabel()
    }

    override func accessibilityValue() -> Any? {
        comparisonBefore != nil ? "\(Int((split.fraction * 100).rounded())) %" : super.accessibilityValue()
    }

    override func accessibilityPerformIncrement() -> Bool {
        moveDivider(by: 0.05)
    }

    override func accessibilityPerformDecrement() -> Bool {
        moveDivider(by: -0.05)
    }

    private func moveDivider(by amount: CGFloat) -> Bool {
        guard comparisonBefore != nil else { return false }
        let visible = visibleImage
        split.move(to: split.x(in: visible) + visible.width * amount, in: visible)
        dividerChanged()
        return true
    }

    private func dividerChanged() {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if comparisonBefore != nil, !event.modifierFlags.contains(.option), split.hits(point, in: visibleImage) {
            if event.clickCount == 2 { split.fraction = 0.5 }
            else { draggingDivider = true }
            dividerChanged()
            return
        }
        let panning = event.modifierFlags.contains(.option)
            || (onSample == nil && (correction.coloring || correction.filtering || correction.sharpening))
            || preview != nil
        if panning {
            if event.clickCount == 2 {
                let scale = fittedMediaSize(CGSize(width: source.width, height: source.height), in: bounds)
                apply(zoom > 1 ? .fit : .zoom(CGFloat(source.width) / max(1, scale.width)))
            } else {
                panStart = point
            }
            return
        }
        guard rect.contains(point) else { return }
        let p = normalized(event)
        if let sample = onSample { sample(p); return }
        if correction.horizon != nil {
            if correction.points.count >= 2 { correction.points = [] }
            correction.points.append(p)
            if correction.points.count == 2 {
                let a = correction.points[0], b = correction.points[1]
                let dx = (b.x - a.x) * CGFloat(source.width), dy = (b.y - a.y) * CGFloat(source.height)
                if abs(dx) > 1 { correction.horizon = max(-CGFloat.pi / 4, min(CGFloat.pi / 4, -atan(dy / dx))) }
            }
        } else if correction.perspective {
            if let i = guidedCorner, correction.points.indices.contains(i) {
                correction.points[i] = p
                guidedCorner = i == 3 ? nil : i + 1
            } else {
                dragIndex = correction.points.indices.min { a, b in
                    hypot(correction.points[a].x - p.x, correction.points[a].y - p.y)
                        < hypot(correction.points[b].x - p.x, correction.points[b].y - p.y)
                }
                mouseDragged(with: event)
                return
            }
        } else {
            correction.automatic = false
            if let i = correction.points.firstIndex(where: { hypot($0.x - p.x, $0.y - p.y) < correction.radius }) {
                correction.points.remove(at: i)
            } else {
                correction.points.append(p)
            }
        }
        needsDisplay = true
        onChange?()
    }

    override func mouseDragged(with event: NSEvent) {
        if draggingDivider {
            split.move(to: convert(event.locationInWindow, from: nil).x, in: visibleImage)
            dividerChanged()
        } else if let start = panStart {
            let point = convert(event.locationInWindow, from: nil)
            panStart = point
            apply(.pan(CGPoint(x: point.x - start.x, y: point.y - start.y)))
        } else if let i = dragIndex {
            correction.points[i] = normalized(event)
            needsDisplay = true
            onChange?()
        }
    }

    override func mouseUp(with event: NSEvent) { dragIndex = nil; panStart = nil; draggingDivider = false }
    override func scrollWheel(with event: NSEvent) { apply(.scroll(event)) }
    override func magnify(with event: NSEvent) { apply(.zoom(1 + event.magnification)) }
}
private final class CorrectionControlsDocument: NSView {
    override var isFlipped: Bool { true }
}

func chooseCorrection(_ u:URL,_ perspective:Bool, horizon:Bool = false, sharpening:Bool = false, coloring:Bool = false, filtering:Bool = false, parent: NSWindow? = nil)->Correction? {
    guard let src=CGImageSourceCreateWithURL(u as CFURL,nil),CGImageSourceGetCount(src)==1,let thumb=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1200] as CFDictionary),let im=orientedPhoto(thumb,u,preserveRGBProfile:coloring) else{return nil}
    let canvas=CorrectionCanvas(im,perspective)
    if perspective {
        canvas.correction = Correction.automaticPerspectiveProposal(im) ?? .fullImagePerspective
    }
    if horizon {canvas.correction.horizon=0;canvas.correction.points=[]}
    if !perspective && !horizon && !sharpening && !coloring && !filtering {canvas.correction.points=Correction.detect(CIImage(cgImage:im));canvas.correction.automatic=false}
    if filtering {canvas.correction.filtering=true;canvas.correction.points=[]}
    if coloring {canvas.correction.coloring=true;canvas.correction.points=[]}
    if sharpening { canvas.correction.sharpening=true; canvas.correction.points=[] }
    let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any]
    let fullMax=max((props?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? Double(im.width),(props?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? Double(im.height))
    let initial=canvas.correction
    let context=CIContext()
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:coloring ? 1350 : 1200,height:760),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
    window.title=filtering ? fsText("FotoSort · Bildfilter","FotoSort · Image filters") : coloring ? fsText("FotoSort · Licht und Farbe","FotoSort · Light and color") : sharpening ? fsText("FotoSort · Bildschärfung","FotoSort · Sharpen image") : horizon ? fsText("FotoSort · Horizontkorrektur","FotoSort · Horizon correction") : fsText("FotoSort · Bildkorrektur","FotoSort · Image correction")
    window.minSize=NSSize(width:900,height:520);window.isReleasedWhenClosed=false
    let root=NSView();window.contentView=root
    let result=CorrectionCanvas(im,perspective);result.preview=im
    let sidebar=NSStackView();sidebar.orientation = .vertical;sidebar.alignment = .leading;sidebar.spacing=coloring ? 6 : 10
    let panelWidth: CGFloat = coloring ? 340 : 280
    let scroll = NSScrollView();scroll.hasVerticalScroller=true;scroll.autohidesScrollers=true;scroll.drawsBackground=false
    let document = CorrectionControlsDocument();scroll.documentView=document;document.addSubview(sidebar);sidebar.translatesAutoresizingMaskIntoConstraints=false
    NSLayoutConstraint.activate([document.widthAnchor.constraint(equalTo:scroll.contentView.widthAnchor),sidebar.leadingAnchor.constraint(equalTo:document.leadingAnchor),sidebar.trailingAnchor.constraint(equalTo:document.trailingAnchor,constant:-8),sidebar.topAnchor.constraint(equalTo:document.topAnchor),sidebar.bottomAnchor.constraint(equalTo:document.bottomAnchor)])
    document.translatesAutoresizingMaskIntoConstraints=false
    let status=NSTextField(wrappingLabelWithString:"")
    let apply=NSButton(title:fsText("Übernehmen","Apply"),target:nil,action:nil)
    let cancel=NSButton(title:fsText("Abbrechen","Cancel"),target:nil,action:nil)
    let reset=NSButton(title:fsText("Zurücksetzen","Reset"),target:nil,action:nil)
    let auto = NSButton(title: coloring ? fsText("Automatisch optimieren", "Auto enhance") : fsText("Automatischer Vorschlag", "Automatic suggestion"), target: nil, action: nil)
    let autoStrength = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)
    let autoWhiteBalance = NSButton(checkboxWithTitle: fsText("Weißabgleich mitoptimieren", "Include white balance"), target: nil, action: nil)
    autoStrength.isEnabled = false
    autoWhiteBalance.isEnabled = false
    autoWhiteBalance.toolTip = fsText("Verwendet ausreichend neutrale Bildpartien.", "Uses sufficiently neutral areas of the image.")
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
    var readouts: [(NSSlider,NSTextField,Double)] = []
    var resetHandlers: [CorrectionActions] = []
    func sliderRow(_ sl:NSSlider, _ neutral:Double, _ field:NSTextField? = nil)->NSStackView {
        let value=field ?? NSTextField(labelWithString: "")
        value.alignment = .right; value.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
        value.widthAnchor.constraint(equalToConstant:68).isActive=true
        let marker=SliderNeutralMark(frame:.zero);marker.fraction=(neutral-sl.minValue)/(sl.maxValue-sl.minValue)
        marker.heightAnchor.constraint(equalToConstant:8).isActive=true
        let track=NSStackView(views:[sl,marker]);track.orientation = .vertical;track.alignment = .width;track.spacing=0
        let button=NSButton(title:"↺",target:nil,action:nil);button.bezelStyle = .rounded
        button.toolTip=fsText("Diesen Regler zurücksetzen","Reset this slider")
        button.setAccessibilityLabel(button.toolTip ?? "Reset")
        button.widthAnchor.constraint(equalToConstant:30).isActive=true
        let handler=CorrectionActions { [weak sl] in
            guard let sl=sl else {return};sl.doubleValue=neutral
            if let action=sl.action {NSApp.sendAction(action,to:sl.target,from:sl)}
        }
        resetHandlers.append(handler);button.target=handler;button.action=#selector(CorrectionActions.changed(_:))
        let row=NSStackView(views:[track,value,button]);row.orientation = .horizontal;row.spacing=6
        row.widthAnchor.constraint(equalToConstant:panelWidth-20).isActive=true
        if field == nil {readouts.append((sl,value,neutral))}
        return row
    }
    func add(_ text:String,_ control:NSSlider){sidebar.addArrangedSubview(label(text));sidebar.addArrangedSubview(sliderRow(control,control.doubleValue))}
    let amount=NSSlider(value:0.6,minValue:0,maxValue:2,target:nil,action:nil)
    let detailRadius=NSSlider(value:2,minValue:0.5,maxValue:12,target:nil,action:nil)
    let luminance=NSSlider(value:0.2,minValue:0,maxValue:1,target:nil,action:nil)
    let noise=NSSlider(value:0,minValue:0,maxValue:0.1,target:nil,action:nil)
    sidebar.addArrangedSubview(label(filtering ? fsText("BILDFILTER","IMAGE FILTERS") : coloring ? fsText("LICHT UND FARBE","LIGHT AND COLOR") : sharpening ? fsText("BILDSCHÄRFUNG","SHARPEN") : horizon ? fsText("HORIZONT","HORIZON") : perspective ? fsText("GEOMETRIE","GEOMETRY"):fsText("ROTE AUGEN","RED EYE")))
    if !filtering && !horizon { sidebar.addArrangedSubview(auto) }
    if coloring {
        add(fsText("Stärke der Automatik", "Auto enhancement strength"), autoStrength)
        sidebar.addArrangedSubview(autoWhiteBalance)
    }
    add(fsText("Zoom","Zoom"),zoom)
    let filterPicker=NSPopUpButton(frame:.zero,pullsDown:false)
    filterPicker.addItems(withTitles:[fsText("Original","Original"),fsText("Schwarz-Weiß","Monochrome"),"Noir",fsText("Tonwert","Tonal"),"Sepia","Instant","Transfer","Fade","Chrome","Process",fsText("Warm","Warm"),fsText("Kalt","Cool"),fsText("Kontrastreich","High contrast"),fsText("Weich","Soft")])
    let filterStrength=NSSlider(value:1,minValue:0,maxValue:1,target:nil,action:nil)
    let detailButton=NSButton(title:fsText("Detailvergleich 100 %","100% detail comparison"),target:nil,action:nil)
    if filtering {sidebar.addArrangedSubview(filterPicker);add(fsText("Filterintensität","Filter intensity"),filterStrength)}
    if sharpening {sidebar.addArrangedSubview(detailButton)}
    if sharpening {add(fsText("Stärke","Amount"),amount);add(fsText("Radius (Pixel)","Radius (pixels)"),detailRadius);add(fsText("Luminanzschärfung","Luminance sharpening"),luminance);add(fsText("Rauschreduzierung","Noise reduction"),noise)}
    if !horizon && !sharpening && !coloring && !filtering {add(perspective ? fsText("Seitenverhältnis (0 = Auto)","Aspect (0 = Auto)"):fsText("Pupillengröße","Pupil size"),slider)}
    if sharpening || coloring || filtering {} else if horizon {add(fsText("Drehwinkel (Grad)","Rotation (degrees)"),angle)} else if perspective {add(fsText("Vertikal","Vertical"),vertical);add(fsText("Horizontal","Horizontal"),horizontal);add(fsText("Ausrichten (Grad)","Straighten (degrees)"),angle)} else {add(fsText("Stärke","Strength"),strength)}
    if horizon {sidebar.addArrangedSubview(angleRow)}
    if horizon || perspective {sidebar.addArrangedSubview(gridButton)}
    let guideButton=NSButton(title:fsText("Vier Ecken setzen","Set four corners"),target:nil,action:nil)
    let guideLabel=NSTextField(wrappingLabelWithString:fsText("1 oben links · 2 oben rechts · 3 unten rechts · 4 unten links","1 top left · 2 top right · 3 bottom right · 4 bottom left"))
    if perspective {sidebar.addArrangedSubview(guideButton);sidebar.addArrangedSubview(guideLabel);guideLabel.widthAnchor.constraint(equalToConstant:panelWidth-20).isActive=true}
    let histogram=ColorHistogram(frame:.zero)
    let clipping=NSTextField(labelWithString: "")
    let sampleButton=NSButton(checkboxWithTitle:fsText("Weißabgleich: neutrale Fläche wählen","White balance: select neutral area"),target:nil,action:nil)
    let highWarning=NSButton(checkboxWithTitle:fsText("Überbelichtung rot","Highlight clipping red"),target:nil,action:nil)
    let lowWarning=NSButton(checkboxWithTitle:fsText("Unterbelichtung blau","Shadow clipping blue"),target:nil,action:nil)
    func warningImage(_ image:CGImage)->CGImage {
        guard highWarning.state == .on || lowWarning.state == .on else {return image}
        let w=image.width,h=image.height
        var pixels=[UInt8](repeating:0,count:w*h*4)
        return pixels.withUnsafeMutableBytes { raw in
            guard let c=CGContext(data:raw.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {return image}
            c.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            let b=raw.bindMemory(to:UInt8.self)
            for i in stride(from:0,to:b.count,by:4) where b[i+3] == 255 {
                if highWarning.state == .on && min(b[i],min(b[i+1],b[i+2])) >= 250 {b[i]=255;b[i+1]=0;b[i+2]=0}
                else if lowWarning.state == .on && max(b[i],max(b[i+1],b[i+2])) <= 5 {b[i]=0;b[i+1]=80;b[i+2]=255}
            }
            return c.makeImage() ?? image
        }
    }
    clipping.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
    let specs:[(String,String,Double,Double)] = [("Belichtung (EV)","Exposure (EV)",-3,3),("Helligkeit","Brightness",-0.5,0.5),("Kontrast","Contrast",0.5,2),("Sättigung","Saturation",0,2),("Lichter","Highlights",-1,1),("Tiefen","Shadows",-1,1),("Temperatur (K)","Temperature (K)",2500,10000),("Farbstich","Tint",-100,100),("Dynamik","Vibrance",-1,1),("Farbton (°)","Hue (°)",-180,180),("Gamma","Gamma",0.3,3),("Schwarzpunkt","Black point",0,0.45),("Weißpunkt","White point",0.55,1),("Rot","Red",0.5,1.5),("Grün","Green",0.5,1.5),("Blau","Blue",0.5,1.5),("Mitteltöne","Midtones",-1,1)]
    var colorSliders:[NSSlider]=[],colorFields:[NSTextField]=[]
    if coloring {
        let labels = specs.map { NSTextField(labelWithString: fsText($0.0, $0.1)) }
        for (index, spec) in specs.enumerated() {
            let slider = NSSlider(value: initial.colorValues[index], minValue: spec.2, maxValue: spec.3, target: nil, action: nil)
            slider.setAccessibilityLabel(labels[index].stringValue)
            let field = NSTextField(string: String(format: "%.2f", slider.doubleValue))
            field.setAccessibilityLabel(labels[index].stringValue)
            colorSliders.append(slider)
            colorFields.append(field)
        }
        let headings: [Int: String] = [
            0: fsText("Licht und Kontrast", "Light and contrast"),
            5: fsText("Tonwertbereiche", "Tonal ranges"),
            6: fsText("Farbe und Weißabgleich", "Color and white balance"),
            10: fsText("Tonwerte", "Levels"),
            13: fsText("Farbkanäle", "Color channels"),
        ]
        histogram.widthAnchor.constraint(equalToConstant: panelWidth - 20).isActive = true
        histogram.heightAnchor.constraint(equalToConstant: 100).isActive = true
        for index in [5, 16, 4, 0, 1, 2, 6, 7, 3, 8, 9, 10, 11, 12, 13, 14, 15] {
            if index == 0 {
                for control in [histogram, clipping, highWarning, lowWarning] { sidebar.addArrangedSubview(control) }
            }
            if index == 7 { sidebar.addArrangedSubview(sampleButton) }
            if let heading = headings[index] { sidebar.addArrangedSubview(label(heading)) }
            sidebar.addArrangedSubview(labels[index])
            sidebar.addArrangedSubview(sliderRow(colorSliders[index], initial.colorValues[index], colorFields[index]))
        }
    }
    var curveSliders:[NSSlider]=[]
    let curveGraph=ToneCurveGraph(frame:.zero)
    let curveChannel=NSPopUpButton(frame:.zero,pullsDown:false)
    curveChannel.addItems(withTitles:["RGB",fsText("Rot","Red"),fsText("Grün","Green"),fsText("Blau","Blue")])
    func selectedCurve()->[Double] {let i=curveChannel.indexOfSelectedItem;return i <= 0 ? canvas.correction.toneCurve : canvas.correction.channelCurves[i-1]}
    if coloring {
        sidebar.addArrangedSubview(label(fsText("Gradationskurven","Tone curves")));sidebar.addArrangedSubview(curveChannel)
        curveGraph.widthAnchor.constraint(equalToConstant:panelWidth-20).isActive=true
        curveGraph.heightAnchor.constraint(equalToConstant:160).isActive=true
        sidebar.addArrangedSubview(curveGraph)
        for (i,name) in ["0%","25%","50%","75%","100%"].enumerated() {
            let sl=NSSlider(value:initial.toneCurve[i],minValue:0,maxValue:1,target:nil,action:nil)
            add(name,sl);curveSliders.append(sl)
        }
    }
    sidebar.addArrangedSubview(status);status.widthAnchor.constraint(equalToConstant:panelWidth-20).isActive=true
    let footer=NSStackView(views:[reset,cancel,apply]);footer.orientation = coloring ? .horizontal : .vertical;footer.spacing=6
    apply.keyEquivalent="\r";cancel.keyEquivalent="\u{1b}"
    let left=label(fsText("Original · Bearbeitung","Original · Edit")),right=label(fsText("Korrigierte Vorschau","Corrected preview"))
    for v in [canvas,result,scroll,left,right,footer] as [NSView] {v.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(v)}
    let sideConstraints = [result.leadingAnchor.constraint(equalTo: canvas.trailingAnchor, constant: 8),
                           result.widthAnchor.constraint(equalTo: canvas.widthAnchor)]
    NSLayoutConstraint.activate(sideConstraints + [
        scroll.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-16),scroll.topAnchor.constraint(equalTo:root.topAnchor,constant:16),scroll.widthAnchor.constraint(equalToConstant:panelWidth),scroll.bottomAnchor.constraint(equalTo:footer.topAnchor,constant:-8),footer.leadingAnchor.constraint(equalTo:scroll.leadingAnchor),footer.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-12),
        left.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:12),left.topAnchor.constraint(equalTo:root.topAnchor,constant:12),right.leadingAnchor.constraint(equalTo:result.leadingAnchor),right.topAnchor.constraint(equalTo:left.topAnchor),
        canvas.leadingAnchor.constraint(equalTo:left.leadingAnchor),canvas.topAnchor.constraint(equalTo:left.bottomAnchor,constant:8),canvas.bottomAnchor.constraint(equalTo:root.bottomAnchor,constant:-12),
        result.trailingAnchor.constraint(equalTo:scroll.leadingAnchor,constant:-16),result.topAnchor.constraint(equalTo:canvas.topAnchor),result.bottomAnchor.constraint(equalTo:canvas.bottomAnchor)])
    let supportsSplit = coloring || filtering || sharpening
    let comparison = NSSegmentedControl(labels: [fsText("Nebeneinander","Side by side"), fsText("Trennlinie","Split view")],
                                       trackingMode: .selectOne, target: nil, action: nil)
    var comparisonMode = fsSnapshotDirectory() == nil ? CorrectionComparisonMode.saved() : .sideBySide
    var inSplit = false
    var splitInput: CGImage?
    var neutralSplit: CGImage?
    let splitLeading = result.leadingAnchor.constraint(equalTo: canvas.leadingAnchor)
    if supportsSplit {
        comparison.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(comparison)
        root.constraints.first { $0.firstItem === scroll && $0.firstAttribute == .top }?.isActive = false
        NSLayoutConstraint.activate([
            comparison.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            comparison.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            scroll.topAnchor.constraint(equalTo: comparison.bottomAnchor, constant: 8)
        ])
    }
    func comparisonLayout() {
        guard supportsSplit else { return }
        let next = comparisonMode == .split && sampleButton.state != .on && sideConstraints.count == 2
        comparison.selectedSegment = next ? 1 : 0
        guard next != inSplit else { return }
        root.layoutSubtreeIfNeeded()
        let from = inSplit ? result : canvas
        let oldSize = from.bounds.size
        let media = CGSize(width: im.width, height: im.height)
        let oldFit = fittedMediaSize(media, in: from.bounds)
        let oldPan = from.pan, oldZoom = from.zoom
        inSplit = next
        if next {
            NSLayoutConstraint.deactivate(sideConstraints)
            splitLeading.isActive = true
            canvas.isHidden = true
        } else {
            splitLeading.isActive = false
            NSLayoutConstraint.activate(sideConstraints)
            canvas.isHidden = false
        }
        left.isHidden = next
        right.isHidden = next
        root.layoutSubtreeIfNeeded()
        let to = next ? result : canvas
        to.zoom = oldZoom
        to.pan = ComparisonSplit.transferPan(oldPan, fitFrom: oldFit, boundsFrom: oldSize,
                                           fitTo: fittedMediaSize(media, in: to.bounds), boundsTo: to.bounds.size)
        if !next { result.zoom = to.zoom; result.pan = to.pan }
    }
    let syncAngle = {
        guard horizon else { return }
        let value=Double(canvas.correction.horizon ?? 0)*180/Double.pi
        angle.doubleValue=value;angleStep.doubleValue=value
        angleField.stringValue=String(format:"%.1f",value)
    }
    let updateReadouts = {
        for (sl,value,_) in readouts {value.stringValue=String(format:sl.maxValue <= 0.1 ? "%.3f" : "%.2f",sl.doubleValue)}
    }
    let refresh = {
        syncAngle();updateReadouts()
        if perspective {
            let names=[fsText("oben links","top left"),fsText("oben rechts","top right"),fsText("unten rechts","bottom right"),fsText("unten links","bottom left")]
            if let i=canvas.guidedCorner {guideLabel.stringValue=fsText("Ecke \(i+1): \(names[i]) anklicken","Click corner \(i+1): \(names[i])");guideButton.title=fsText("Eckenauswahl beenden","End corner selection")}
            else {guideLabel.stringValue=fsText("1 oben links · 2 oben rechts · 3 unten rechts · 4 unten links","1 top left · 2 top right · 3 bottom right · 4 bottom left");guideButton.title=fsText("Vier Ecken setzen","Set four corners")}
        }
        curveGraph.values=selectedCurve();curveGraph.needsDisplay=true
        var previewCorrection=canvas.correction
        if inSplit, splitInput == nil {
            if let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: CorrectionComparisonMode.maximumPreviewEdge
            ] as CFDictionary) {
                splitInput = orientedPhoto(thumb, u, preserveRGBProfile: coloring)
            }
        }
        let input = inSplit ? splitInput ?? im : im
        if sharpening {previewCorrection.previewScale=CGFloat(Double(max(input.width,input.height))/max(1,fullMax))}
        if inSplit, neutralSplit == nil {
            neutralSplit = previewCorrection.outputImage(CIImage(cgImage: input), source: input, context: context)
        }
        result.comparisonBefore = inSplit ? neutralSplit : nil
        window.invalidateCursorRects(for: result)
        if let output=previewCorrection.render(CIImage(cgImage:input)),let rendered=previewCorrection.outputImage(output, source: input, context: context) {
            result.preview=coloring ? warningImage(rendered) : rendered;if coloring {histogram.update(rendered);let bins=histogram.bins[3];let total=max(1,bins.reduce(0,+));clipping.stringValue=String(format:fsText("Schwarz: %.1f%% · Weiß: %.1f%%","Black: %.1f%% · White: %.1f%%"),100*Double(bins[0])/Double(total),100*Double(bins[255])/Double(total))};apply.isEnabled=(filtering && canvas.correction.filterIndex != 0 && canvas.correction.filterIntensity > 0) || coloring || sharpening || horizon || perspective || !canvas.correction.points.isEmpty
            if perspective && canvas.guidedCorner != nil {apply.isEnabled=false}
            status.stringValue=filtering ? fsText("Filtervorschau · Original bleibt unverändert","Filter preview · original remains unchanged") : coloring ? fsText("RGB / Luminanz · Vorschau","RGB / luminance · preview") : sharpening ? String(format:"%.2f · %.1f px · %.2f · %.3f",amount.doubleValue,detailRadius.doubleValue,luminance.doubleValue,noise.doubleValue) : horizon ? fsText("\(String(format:"%.1f",angle.doubleValue))° · Zwei Punkte auf dem Horizont wählen · automatischer Beschnitt", "\(String(format:"%.1f",angle.doubleValue))° · Select two horizon points · automatic crop") : perspective ? fsText("Ecken ziehen · ⌥ ziehen zum Verschieben","Drag corners · Option-drag to pan") : fsText("Pupillen: \(canvas.correction.points.count) · Anklicken zum Hinzufügen/Entfernen","Pupils: \(canvas.correction.points.count) · Click to add/remove")
            if perspective, canvas.guidedCorner == nil, canvas.correction.points == Correction.fullImagePerspective.points {
                status.stringValue = fsText("Kein eindeutiger Vorschlag. Setze die vier Ecken manuell.",
                                            "No clear suggestion. Set the four corners manually.")
            }
        } else {result.preview=im;apply.isEnabled=false;status.stringValue=fsText("Ungültige Auswahl","Invalid selection")}
        canvas.needsDisplay=true;result.needsDisplay=true
    }
    let comparisonAction = CorrectionActions {
        comparisonMode = CorrectionComparisonMode(rawValue: comparison.selectedSegment) ?? .sideBySide
        comparisonMode.save()
        comparisonLayout()
        refresh()
    }
    comparison.target = comparisonAction
    comparison.action = #selector(CorrectionActions.changed(_:))
    let curveAction=CorrectionActions {let i=curveChannel.indexOfSelectedItem;let values=curveSliders.map{$0.doubleValue};if i <= 0 {canvas.correction.toneCurve=values} else {canvas.correction.channelCurves[i-1]=values};refresh()}
    let channelAction=CorrectionActions {let values=selectedCurve();for i in curveSliders.indices {curveSliders[i].doubleValue=values[i]};refresh()}
    curveChannel.target=channelAction;curveChannel.action=#selector(CorrectionActions.changed(_:))
    curveGraph.onChange={index,value in curveSliders[index].doubleValue=value;curveAction.changed(nil)}
    defer {curveGraph.onChange=nil}
    for sl in curveSliders {sl.target=curveAction;sl.action=#selector(CorrectionActions.changed(_:));sl.isContinuous=true}
    let colorAction=CorrectionActions {for i in colorSliders.indices {canvas.correction.colorValues[i]=colorSliders[i].doubleValue;colorFields[i].stringValue=String(format:"%.2f",colorSliders[i].doubleValue)};refresh()}
    let warningAction=CorrectionActions {refresh()}
    for button in [highWarning,lowWarning] {button.target=warningAction;button.action=#selector(CorrectionActions.changed(_:))}
    let sampleAction=CorrectionActions {
        comparisonLayout()
        refresh()
        if sampleButton.state != .on {canvas.onSample=nil;return}
        status.stringValue=fsText("Neutrale Fläche im Original anklicken","Click a neutral area in the original")
        canvas.onSample={ point in
            sampleButton.state = .off;canvas.onSample=nil
            defer { comparisonLayout(); refresh() }
            let input=CIImage(cgImage:im), extent=input.extent
            let area=CGRect(x:point.x*extent.width-5,y:point.y*extent.height-5,width:11,height:11).intersection(extent)
            guard !area.isEmpty,let average=CIFilter(name:"CIAreaAverage",parameters:[kCIInputImageKey:input,kCIInputExtentKey:CIVector(cgRect:area)])?.outputImage else {return}
            var rgba=[UInt8](repeating:0,count:4)
            rgba.withUnsafeMutableBytes { raw in
                if let ptr=raw.baseAddress {context.render(average,toBitmap:ptr,rowBytes:4,bounds:CGRect(x:0,y:0,width:1,height:1),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.linearSRGB))}
            }
            let r=Double(rgba[0]),g=Double(rgba[1]),b=Double(rgba[2])
            guard rgba[3] == 255,min(r,min(g,b))>12,max(r,max(g,b))<245 else {status.stringValue=fsText("Bitte eine nicht abgeschnittene, neutrale Fläche wählen","Choose an unclipped neutral area");return}
            let mean=(r+g+b)/3
            colorSliders[6].doubleValue=6500;colorSliders[7].doubleValue=0
            for (i,v) in [r,g,b].enumerated() {colorSliders[13+i].doubleValue=max(0.5,min(1.5,mean/v))}
            colorAction.changed(nil)
        }
    }
    sampleButton.target=sampleAction;sampleButton.action=#selector(CorrectionActions.changed(_:))
    defer {canvas.onSample=nil}
    let colorFieldAction=CorrectionActions {for i in colorFields.indices {if let v=Double(colorFields[i].stringValue.replacingOccurrences(of:",",with:".")),v.isFinite {colorSliders[i].doubleValue=max(colorSliders[i].minValue,min(colorSliders[i].maxValue,v))}};colorAction.changed(nil)}
    for sl in colorSliders {sl.target=colorAction;sl.action=#selector(CorrectionActions.changed(_:));sl.isContinuous=true}
    for field in colorFields {field.target=colorFieldAction;field.action=#selector(CorrectionActions.changed(_:))}
    let filterAction=CorrectionActions {canvas.correction.filterIndex=filterPicker.indexOfSelectedItem;canvas.correction.filterIntensity=filterStrength.doubleValue;refresh()}
    filterPicker.target=filterAction;filterPicker.action=#selector(CorrectionActions.changed(_:))
    filterStrength.target=filterAction;filterStrength.action=#selector(CorrectionActions.changed(_:));filterStrength.isContinuous=true
    let detailAction=CorrectionActions {
        guard fullMax <= 10000, ((props?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? fullMax) * ((props?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? fullMax) <= 50_000_000, let fullThumb=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:Int(fullMax)] as CFDictionary),let full=orientedPhoto(fullThumb,u) else {status.stringValue=fsText("Detailbild nicht verfügbar","Detail image unavailable");return}
        let input=CIImage(cgImage:full), extent=input.extent
        let side=min(384,min(extent.width,extent.height))
        guard side > 0 else {return}
        let crop=CGRect(x:floor(extent.midX-side/2),y:floor(extent.midY-side/2),width:side,height:side)
        let padded=crop.insetBy(dx:-64,dy:-64).intersection(extent)
        guard let output=canvas.correction.render(input.cropped(to:padded)),let before=context.createCGImage(input,from:crop),let after=context.createCGImage(output,from:crop) else {return}
        let scale=window.backingScaleFactor
        let size=NSSize(width:side/scale,height:side/scale)
        let views=[before,after].map { image -> NSImageView in
            let view=NSImageView();view.image=NSImage(cgImage:image,size:size);view.imageScaling = .scaleNone
            view.widthAnchor.constraint(equalToConstant:size.width).isActive=true;view.heightAnchor.constraint(equalToConstant:size.height).isActive=true;return view
        }
        let row=NSStackView(views:views);row.orientation = .horizontal;row.spacing=12
        row.frame=NSRect(x:0,y:0,width:size.width*2+12,height:size.height)
        let alert=NSAlert();alert.messageText=fsText("100 % · Bildmitte","100% · image center");alert.informativeText=fsText("Links Original, rechts Schärfung. Ein Bildpixel pro Retina-Gerätepixel.","Original left, sharpened right. One image pixel per Retina device pixel.");alert.accessoryView=row;alert.addButton(withTitle:fsText("Schließen","Close"));_ = runDecisionAlert(alert)
    }
    detailButton.target=detailAction;detailButton.action=#selector(CorrectionActions.changed(_:))
    let sharpAction=CorrectionActions {canvas.correction.sharpenAmount=CGFloat(amount.doubleValue);canvas.correction.sharpenRadius=CGFloat(detailRadius.doubleValue);canvas.correction.luminanceAmount=CGFloat(luminance.doubleValue);canvas.correction.noiseReduction=CGFloat(noise.doubleValue);refresh()}
    for control in [amount,detailRadius,luminance,noise] {control.target=sharpAction;control.action=#selector(CorrectionActions.changed(_:));control.isContinuous=true}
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
    let zoomAction=CorrectionActions {updateReadouts();canvas.zoom=CGFloat(zoom.doubleValue);result.zoom=canvas.zoom;canvas.pan = .zero;result.pan = .zero;canvas.needsDisplay=true;result.needsDisplay=true}
    let guideAction=CorrectionActions {canvas.guidedCorner=canvas.guidedCorner == nil ? 0 : nil;refresh()}
    guideButton.target=guideAction;guideButton.action=#selector(CorrectionActions.changed(_:))
    func setOptimization(_ optimization: LightOptimization?) {
        canvas.correction.optimization = optimization
        autoStrength.isEnabled = optimization != nil
        autoWhiteBalance.isEnabled = optimization?.neutralGains != nil
        if !autoWhiteBalance.isEnabled { autoWhiteBalance.state = .off }
        canvas.correction.optimizeWhiteBalance = autoWhiteBalance.state == .on
        canvas.correction.optimizationStrength = optimization == nil ? 1 : autoStrength.doubleValue
        if coloring {
            auto.title = optimization == nil ? fsText("Automatisch optimieren", "Auto enhance")
                : fsText("Automatik ausschalten", "Turn off auto enhancement")
        }
    }
    let resetAction=CorrectionActions {setOptimization(nil);autoStrength.doubleValue=1;autoWhiteBalance.state = .off;canvas.guidedCorner=nil;canvas.correction=initial;filterPicker.selectItem(at:0);filterStrength.doubleValue=1;curveChannel.selectItem(at:0);for i in curveSliders.indices {curveSliders[i].doubleValue=initial.toneCurve[i]};for i in colorSliders.indices {colorSliders[i].doubleValue=initial.colorValues[i];colorFields[i].stringValue=String(format:"%.2f",initial.colorValues[i])};amount.doubleValue=0.6;detailRadius.doubleValue=2;luminance.doubleValue=0.2;noise.doubleValue=0;slider.doubleValue=perspective ? 0 : Double(initial.radius);strength.doubleValue=Double(initial.intensity);vertical.doubleValue=0;horizontal.doubleValue=0;angle.doubleValue=0;zoom.doubleValue=1;zoomAction.changed(nil);refresh()}
    let autoAction = CorrectionActions {
        if coloring {
            let proposal = canvas.correction.optimization == nil ? LightSample(im, estimateWhiteBalance: true).flatMap(LightOptimization.init(sample:)) : nil
            setOptimization(proposal)
            refresh()
        } else {
            resetAction.changed(nil)
        }
    }
    let autoOptionsAction = CorrectionActions {
        setOptimization(canvas.correction.optimization)
        refresh()
    }
    autoStrength.target = autoOptionsAction
    autoStrength.action = #selector(CorrectionActions.changed(_:))
    autoStrength.isContinuous = true
    autoWhiteBalance.target = autoOptionsAction
    autoWhiteBalance.action = #selector(CorrectionActions.changed(_:))
    let acceptAction=CorrectionActions {if coloring {colorFieldAction.changed(nil)};if horizon, angleField.currentEditor() != nil {fieldAction.changed(nil)};NSApp.stopModal(withCode:.OK)}
    let cancelAction=CorrectionActions {NSApp.stopModal(withCode:.cancel)}
    for (control,action) in [(slider,parameters),(strength,parameters),(vertical,geometry),(horizontal,geometry),(angle,geometry),(zoom,zoomAction)] {control.target=action;control.action=#selector(CorrectionActions.changed(_:));control.isContinuous=true}
    for (button,action) in [(apply,acceptAction),(cancel,cancelAction),(reset,resetAction),(auto,autoAction)] {button.target=action;button.action=#selector(CorrectionActions.changed(_:))}
    canvas.onChange={if horizon {angle.doubleValue=Double(canvas.correction.horizon ?? 0)*180/Double.pi};refresh()}
    func synchronizeViewport(_ from: CorrectionCanvas, _ to: CorrectionCanvas) {
        to.zoom = from.zoom
        to.pan = from.pan
        to.needsDisplay = true
        zoom.doubleValue = Double(from.zoom)
    }
    canvas.onPan = { if !inSplit { synchronizeViewport(canvas, result) } }
    result.onPan = {
        if inSplit {
            zoom.doubleValue = Double(result.zoom)
            window.invalidateCursorRects(for: result)
        } else { synchronizeViewport(result, canvas) }
    }
    defer {canvas.onChange=nil;canvas.onPan=nil;result.onPan=nil;window.orderOut(nil)}
    defer {withExtendedLifetime(resetHandlers) {}}
    let kind = filtering ? "filter" : coloring ? "color" : sharpening ? "sharpen" : horizon ? "horizon" : perspective ? "perspective" : "red-eye"
    let placement = EditorWindowFrame(window, kind: kind, parent: parent)
    defer { placement.save(window) }
    comparisonLayout()
    refresh()
    root.layoutSubtreeIfNeeded()
    scroll.contentView.scroll(to: .zero)
    scroll.reflectScrolledClipView(scroll.contentView)
    let shortcut = filtering ? "b" : coloring ? "c" : sharpening ? "s" : horizon ? "h" : perspective ? "p" : "e"
    let toggleMonitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown]) {event in
        guard NSApp.modalWindow === window else { return event }
        if imageViewportKey(event, in: window, apply: inSplit ? result.apply : canvas.apply) {
            window.invalidateCursorRects(for: result)
            return nil
        }
        guard event.modifierFlags.intersection([.control,.command,.shift,.option]).isEmpty,
              event.charactersIgnoringModifiers?.lowercased() == shortcut else {return event}
        if event.isARepeat {return nil}
        // Commit any pending field edit before comparing the actual correction state.
        if let editor=window.firstResponder as? NSTextView, editor.isFieldEditor {
            if let index=colorFields.firstIndex(where:{$0.currentEditor() === editor}) {
                let expected=String(format:"%.2f",colorSliders[index].doubleValue)
                if editor.string != expected {status.stringValue=fsText("Ungespeicherte Eingabe – bitte bestätigen oder abbrechen.","Uncommitted input – please confirm or cancel.");return nil}
            } else if horizon && angleField.currentEditor() === editor && editor.string != String(format:"%.1f",angle.doubleValue) {return nil}
        }
        if canvas.correction == initial {NSApp.stopModal(withCode:.cancel)}
        else {status.stringValue=fsText("Ungespeicherte Änderungen – bitte übernehmen oder abbrechen.","Unsaved changes – please apply or cancel.");NSSound.beep()}
        return nil
    }
    defer {if let monitor=toggleMonitor {NSEvent.removeMonitor(monitor)}}
    if fsSnapshotDirectory() != nil {
        if ["Kueste.jpg", "Coast.jpg"].contains(u.lastPathComponent) {
            if horizon {
                setAngle(8)
                canvas.correction.points = [CGPoint(x: 0.10, y: 0.63), CGPoint(x: 0.90, y: 0.46)]
                refresh()
            }
            if coloring {
                colorSliders[5].doubleValue = 0.45
                colorSliders[16].doubleValue = 0.12
                colorSliders[4].doubleValue = -0.38
                colorAction.changed(nil)
            }
        }
        let name=filtering ? "filter" : coloring ? "color" : sharpening ? "sharpen" : horizon ? "horizon" : perspective ? "perspective" : "redeye"
        window.orderFront(nil);_ = fsSnapshot(window,name)
        if coloring {
            curveGraph.scrollToVisible(curveGraph.bounds)
            for (i,key) in ["rgb","red","green","blue"].enumerated() {curveChannel.selectItem(at:i);channelAction.changed(nil);_ = fsSnapshot(window,"curve-"+key)}
        }
        if supportsSplit {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            comparisonMode = .split
            comparisonLayout()
            refresh()
            _ = fsSnapshot(window, name + "-split")
        }
        window.orderOut(nil);return nil
    }
    return withExtendedLifetime([comparisonAction,guideAction,filterAction,detailAction,warningAction,sampleAction,autoOptionsAction,channelAction,curveAction,colorAction,colorFieldAction,sharpAction,parameters,geometry,zoomAction,resetAction,autoAction,acceptAction,cancelAction,fieldAction,stepAction,gridAction,angleDelegate] as [NSObject]) {
        withDialogKeyboard(window: window, actions: [reset, cancel, apply]) {
            NSApp.runModal(for: window)
        } == .OK ? canvas.correction : nil
    }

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

final class ColorHistogram:NSView {
    var bins=[[Int]](repeating:[Int](repeating:0,count:256),count:4)
    func update(_ image:CGImage) {
        guard let sample = LightSample(image) else { return }
        bins = sample.bins
        needsDisplay = true
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.setFill();bounds.fill();let peak=max(1,bins.flatMap{$0}.max() ?? 1)
        for (i,color) in [NSColor.systemRed,.systemGreen,.systemBlue,.white].enumerated() {color.setStroke();let path=NSBezierPath();for x in 0..<256 {let p=NSPoint(x:CGFloat(x)*bounds.width/255,y:CGFloat(bins[i][x])*bounds.height/CGFloat(peak));if x==0 {path.move(to:p)} else {path.line(to:p)}};path.stroke()}
    }
}

// Fixed input levels, draggable output levels; the polyline shows control points, not the Core Image spline.
final class ToneCurveGraph:NSView {
    var values:[Double]=[0,0.25,0.5,0.75,1]
    var onChange:((Int,Double)->Void)?
    private var active:Int?
    private var plot:NSRect {bounds.insetBy(dx:12,dy:12)}
    override func draw(_ dirtyRect:NSRect) {
        super.draw(dirtyRect)
        NSColor.black.setFill();bounds.fill()
        let r=plot
        guard r.width>0,r.height>0,values.count==5 else{return}
        func point(_ i:Int,_ v:Double)->NSPoint {NSPoint(x:r.minX+r.width*CGFloat(i)/4,y:r.minY+r.height*CGFloat(v))}
        NSColor.darkGray.setStroke()
        for i in 0...4 {
            let line=NSBezierPath();line.move(to:point(i,0));line.line(to:point(i,1));line.stroke()
            let h=NSBezierPath();h.move(to:point(0,Double(i)/4));h.line(to:point(4,Double(i)/4));h.stroke()
        }
        let diagonal=NSBezierPath();diagonal.move(to:point(0,0));diagonal.line(to:point(4,1));diagonal.stroke()
        NSColor.systemBlue.setStroke();let line=NSBezierPath();line.lineWidth=2;line.move(to:point(0,values[0]))
        for i in 1..<5 {line.line(to:point(i,values[i]))};line.stroke()
        NSColor.white.setFill()
        for i in 0..<5 {let p=point(i,values[i]);NSBezierPath(ovalIn:NSRect(x:p.x-4,y:p.y-4,width:8,height:8)).fill()}
    }
    override func mouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil),r=plot
        guard r.width>0,r.height>0 else{return}
        active=max(0,min(4,Int(((p.x-r.minX)/r.width*4).rounded())))
        mouseDragged(with:event)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let i=active,plot.height>0 else{return}
        let p=convert(event.locationInWindow,from:nil)
        onChange?(i,max(0,min(1,Double((p.y-plot.minY)/plot.height))))
    }
    override func mouseUp(with event:NSEvent) {active=nil}
}

private final class SliderNeutralMark: NSView {
    var fraction: Double = 0
    override func draw(_ dirtyRect:NSRect) {
        super.draw(dirtyRect)
        let x=7+CGFloat(max(0,min(1,fraction)))*max(0,bounds.width-14)
        NSColor.secondaryLabelColor.setStroke()
        let path=NSBezierPath();path.move(to:NSPoint(x:x,y:bounds.maxY-1));path.line(to:NSPoint(x:x,y:bounds.minY+1));path.lineWidth=1.5;path.stroke()
    }
}
