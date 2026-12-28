import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UniformTypeIdentifiers
import Vision
import simd

enum PhotoStitch {
    static func accepts(_ files: [URL]) -> Bool {
        (2...8).contains(files.count) && files.allSatisfy {
            UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true
        }
    }

    struct Frame {
        let image: CIImage
        let preview: CGImage
        let scale: CGFloat
    }
    private static let context = CIContext()
    private static let outputColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    static func render(_ urls: [URL]) throws -> CGImage {
        guard (2...8).contains(urls.count) else {
            throw editOutputError("Wähle zwei bis acht Bilder.", "Select two to eight images.")
        }
        let frames = try urls.map { url -> Frame in
            guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
                  !image.extent.isEmpty else { throw editOutputError("Bild nicht lesbar: " + url.lastPathComponent, "Cannot read image: " + url.lastPathComponent) }
            let upright = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
            let scale = min(1, 850 / max(upright.extent.width, upright.extent.height))
            let small = upright.transformed(by: .init(scaleX: scale, y: scale))
            guard let preview = renderPixels(small) else {
                throw editOutputError("Vorschau nicht lesbar.", "Cannot read preview.")
            }
            return Frame(image: upright, preview: preview, scale: scale)
        }
        let anchor = frames.count / 2
        var transforms: [Int: simd_float3x3] = [anchor: matrix_identity_float3x3]
        while transforms.count < frames.count {
            var best: (index: Int, matrix: simd_float3x3, score: Double)?
            for (known, placement) in transforms.sorted(by: { $0.key < $1.key }) {
                for index in frames.indices where transforms[index] == nil {
                    if let match = register(frames[index], to: frames[known]), best == nil || match.score > best!.score {
                        best = (index, placement * match.matrix, match.score)
                    }
                }
            }
            guard let best else {
                let names = urls.indices.filter { transforms[$0] == nil }.map { urls[$0].lastPathComponent }.joined(separator: ", ")
                throw editOutputError("Keine sichere Überlappung: " + names, "No reliable overlap: " + names)
            }
            transforms[best.index] = best.matrix
        }
        var result = frames[anchor].image
        for index in frames.indices where index != anchor {
            let frame = frames[index], target = frames[anchor]
            let matrix = scale(1 / target.scale) * transforms[index]! * scale(frame.scale)
            guard let placed = warp(frame.image, matrix) else { throw editOutputError("Ausrichtung ist instabil.", "Alignment is unstable.") }
            let extent = result.extent.union(placed.extent).integral
            guard extent.width <= 24_000, extent.height <= 24_000, extent.width * extent.height <= 90_000_000 else {
                throw editOutputError("Das zusammengefügte Bild ist zu groß.", "The stitched image is too large.")
            }
            let overlap = result.extent.intersection(placed.extent)
            if !overlap.isEmpty {
                // In the common area, softly transition from the existing image
                // towards the edge where this frame extends the canvas.
                let a = result.extent, b = placed.extent
                let horizontal = abs(a.midX - b.midX) >= abs(a.midY - b.midY)
                let feather = min(40, (horizontal ? overlap.width : overlap.height) * 0.08)
                let from = horizontal ? CGPoint(x: overlap.midX - feather, y: overlap.midY) : CGPoint(x: overlap.midX, y: overlap.midY - feather)
                let to = horizontal ? CGPoint(x: overlap.midX + feather, y: overlap.midY) : CGPoint(x: overlap.midX, y: overlap.midY + feather)
                let extendsPositive = horizontal ? b.midX > a.midX : b.midY > a.midY
                let gradient = CIFilter.linearGradient()
                gradient.point0 = from; gradient.point1 = to
                gradient.color0 = extendsPositive ? .black : .white
                gradient.color1 = extendsPositive ? .white : .black
                if let mask = gradient.outputImage {
                    let interior = CIFilter.blendWithMask()
                    interior.inputImage = placed
                    interior.backgroundImage = result
                    interior.maskImage = mask.cropped(to: overlap)
                    // The blend overlays an ordinary union so transparent
                    // corners still retain any pixels already present.
                    result = (interior.outputImage?.cropped(to: overlap) ?? placed.cropped(to: overlap))
                        .composited(over: placed.composited(over: result)).cropped(to: extent)
                } else { result = placed.composited(over: result).cropped(to: extent) }
            } else { result = placed.composited(over: result).cropped(to: extent) }
        }
        guard let output = renderPixels(result) else {
            throw editOutputError("Zusammenfügen fehlgeschlagen.", "Stitching failed.")
        }
        return output
    }

    private static func renderPixels(_ image: CIImage) -> CGImage? {
        if let rendered = context.createCGImage(image, from: image.extent.integral, format: .RGBA8, colorSpace: outputColorSpace) {
            return rendered
        }
        guard let png = context.pngRepresentation(of: image, format: .RGBA8, colorSpace: outputColorSpace),
              let source = CGImageSourceCreateWithData(png as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func scale(_ factor: CGFloat) -> simd_float3x3 {
        simd_float3x3(diagonal: SIMD3(Float(factor), Float(factor), 1))
    }

    private static func translation(_ x: Int, _ y: Int) -> simd_float3x3 {
        simd_float3x3(columns: (SIMD3(1,0,0), SIMD3(0,1,0), SIMD3(Float(x),Float(y),1)))
    }

    private static func warp(_ image: CIImage, _ matrix: simd_float3x3) -> CIImage? {
        let e = image.extent
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint? {
            let p = matrix * SIMD3(Float(x), Float(y), 1)
            guard p.z > 0.1, p.x.isFinite, p.y.isFinite, abs(p.x/p.z) < 50_000, abs(p.y/p.z) < 50_000 else { return nil }
            return CGPoint(x: CGFloat(p.x/p.z), y: CGFloat(p.y/p.z))
        }
        guard let tl = point(e.minX,e.maxY), let tr = point(e.maxX,e.maxY),
              let bl = point(e.minX,e.minY), let br = point(e.maxX,e.minY),
              tr.x > tl.x, br.x > bl.x, tl.y > bl.y, tr.y > br.y else { return nil }
        let filter = CIFilter.perspectiveTransform()
        filter.inputImage = image
        filter.topLeft = tl; filter.topRight = tr; filter.bottomLeft = bl; filter.bottomRight = br
        return filter.outputImage
    }

    private static func register(_ moving: Frame, to fixed: Frame) -> (matrix: simd_float3x3, score: Double)? {
        let a = moving.preview, b = fixed.preview
        let w = min(a.width,b.width), h = min(a.height,b.height)
        let fixedImage = CIImage(cgImage: b)
        var best: (matrix: simd_float3x3, score: Double)?
        var cropOrigins: [(Int, Int, Int, Int, Int, Int)] = []
        for fraction in [0.35, 0.55, 0.75, 1.0] {
            for horizontal in [true, false] {
                for reverse in [true, false] {
                    let cw = horizontal ? Int(Double(w)*fraction) : w
                    let ch = horizontal ? h : Int(Double(h)*fraction)
                    let ax = horizontal && reverse ? a.width-cw : 0
                    let bx = horizontal && !reverse ? b.width-cw : 0
                    let ay = !horizontal && reverse ? a.height-ch : 0
                    let by = !horizontal && !reverse ? b.height-ch : 0
                    cropOrigins.append((ax, ay, bx, by, cw, ch))
                }
            }
        }
        for offset in coarseOffsets(a, b) {
            let ax = max(0, -offset.x), bx = max(0, offset.x)
            let ay = max(0, -offset.y), by = max(0, offset.y)
            cropOrigins.insert((ax, ay, bx, by, min(a.width-ax,b.width-bx), min(a.height-ay,b.height-by)), at: 0)
        }
        let movingImage = CIImage(cgImage: a)
        for (ax, ay, bx, by, cw, ch) in cropOrigins where cw >= 32 && ch >= 32 {
            guard let movingCrop = a.cropping(to:CGRect(x:ax,y:ay,width:cw,height:ch)),
                  let fixedCrop = b.cropping(to:CGRect(x:bx,y:by,width:cw,height:ch)) else { continue }
            let request = VNHomographicImageRegistrationRequest(targetedCGImage: fixedCrop)
            var candidates = [matrix_identity_float3x3]
            if (try? VNImageRequestHandler(cgImage: movingCrop).perform([request])) != nil,
               let alignment = request.results?.first {
                let flipY = simd_float3x3(columns: (SIMD3(1,0,0), SIMD3(0,-1,0), SIMD3(0,Float(ch),1)))
                let transform = alignment.warpTransform
                candidates += [transform, transform.inverse, flipY * transform * flipY, flipY * transform.inverse * flipY]
            }
            let origin = translation(bx,b.height-ch-by)
            let unoffset = translation(-ax,-(a.height-ch-ay))
            for candidate in candidates {
                guard abs(candidate[2][2]) > 0.0001 else { continue }
                let matrix = origin * (candidate * (1 / candidate[2][2])) * unoffset
                guard let placed = warp(movingImage,matrix),
                      let confidence = similarity(placed, fixedImage),
                      best == nil || confidence > best!.score else { continue }
                best = (matrix, confidence)
            }
        }
        guard var refined = best, refined.score >= 0.48,
              let area = warp(movingImage, refined.matrix)?.extent else { return nil }
        let pivotX = Int(area.midX), pivotY = Int(area.midY)
        for step in [12, 6, 3, 1] {
            for _ in 0..<2 {
                for parameter in 0..<6 {
                    var improved = refined
                    for direction in [-1, 1] {
                        var adjust = matrix_identity_float3x3
                        if parameter < 2 {
                            adjust[2][parameter] = Float(step * direction)
                        } else {
                            let index = parameter - 2
                            adjust[index / 2][index % 2] += Float(step * direction) / Float(max(w,h) / 2)
                        }
                        let matrix = translation(pivotX,pivotY) * adjust * translation(-pivotX,-pivotY) * refined.matrix
                        if let placed = warp(movingImage,matrix), let score = similarity(placed,fixedImage), score > improved.score {
                            improved = (matrix, score)
                        }
                    }
                    refined = improved
                }
            }
        }
        return refined.score >= 0.74 ? refined : nil
    }

    private static func coarseOffsets(_ moving: CGImage, _ fixed: CGImage) -> [(x: Int, y: Int)] {
        let factor = 100.0 / Double(max(moving.width, moving.height, fixed.width, fixed.height))
        func sample(_ image: CGImage) -> (width: Int, height: Int, data: [UInt8])? {
            let width = Int(Double(image.width) * factor), height = Int(Double(image.height) * factor)
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width*4, space: outputColorSpace,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let data = context.data else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return (width, height, Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: width*height*4)))
        }
        guard let a = sample(moving), let b = sample(fixed) else { return [] }
        var best = Array(repeating: (x: 0, y: 0, score: -Double.infinity), count: 8)
        for dy in (-a.height*3/4)...(b.height*3/4) {
            let top = max(0,dy), bottom = min(b.height,a.height+dy)
            for dx in (-a.width*3/4)...(b.width*3/4) {
                let left = max(0,dx), right = min(b.width,a.width+dx)
                let area = (right-left)*(bottom-top)
                guard area >= min(a.width*a.height,b.width*b.height)/5 else { continue }
                var error = 0, count = 0, contrast = 0
                for y in stride(from: top, to: bottom, by: 3) {
                    for x in stride(from: left, to: right, by: 3) {
                        let i = ((y-dy)*a.width+x-dx)*4, j = (y*b.width+x)*4
                        let ar = Int(a.data[i]), ag = Int(a.data[i+1]), ab = Int(a.data[i+2])
                        let br = Int(b.data[j]), bg = Int(b.data[j+1]), bb = Int(b.data[j+2])
                        let saturation = max(abs(ar-ag), abs(ab-ag), abs(br-bg), abs(bb-bg))
                        let weight = 1 + saturation/18
                        error += weight * (abs((ar-ag)-(br-bg)) + abs((ab-ag)-(bb-bg)) + abs(ag-bg)/2)
                        contrast += weight * (abs(ar-ag) + abs(ab-ag) + abs(br-bg) + abs(bb-bg))
                        count += 1
                    }
                }
                let score = (Double(contrast - error) / Double(max(1, contrast + count*15))) * pow(Double(area), 0.18)
                let direction = abs(dx) >= abs(dy) ? (dx < 0 ? 0 : 1) : (dy < 0 ? 2 : 3)
                let slot = 2*direction + (max(abs(dx),abs(dy)) > 50 ? 1 : 0)
                if score > best[slot].score { best[slot] = (dx, dy, score) }
            }
        }
        return best.filter { $0.score.isFinite }.map {
            (Int((Double($0.x)/factor).rounded()), Int((Double($0.y)/factor).rounded()))
        }
    }

    private static func similarity(_ placed: CIImage, _ fixed: CIImage) -> Double? {
        let overlap = placed.extent.intersection(fixed.extent).integral
        guard overlap.width * overlap.height >= fixed.extent.width * fixed.extent.height * 0.12 else { return nil }
        let sample = CGAffineTransform(scaleX: 48/overlap.width, y: 48/overlap.height)
        func pixels(_ image: CIImage) -> [UInt8] {
            let image = image.cropped(to: overlap).transformed(by: .init(translationX:-overlap.minX,y:-overlap.minY)).transformed(by:sample)
            var bytes = [UInt8](repeating:0,count:48*48*4)
            context.render(image,toBitmap:&bytes,rowBytes:48*4,bounds:CGRect(x:0,y:0,width:48,height:48),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
            return bytes
        }
        let a=pixels(placed), b=pixels(fixed)
        var x=[Double](), y=[Double]()
        for i in stride(from:0,to:a.count,by:4) where a[i+3] >= 240 && b[i+3] >= 240 {
            x.append(0.21*Double(a[i])+0.72*Double(a[i+1])+0.07*Double(a[i+2]))
            y.append(0.21*Double(b[i])+0.72*Double(b[i+1])+0.07*Double(b[i+2]))
        }
        guard x.count >= 750 else { return nil }
        let mx=x.reduce(0,+)/Double(x.count), my=y.reduce(0,+)/Double(y.count)
        var xx=0.0, yy=0.0, xy=0.0
        for i in x.indices {
            let a=x[i]-mx,b=y[i]-my
            xx+=a*a; yy+=b*b; xy+=a*b
        }
        guard min(xx,yy)>Double(x.count)*30 else { return nil }
        let correlation=xy/sqrt(xx*yy)
        return correlation
    }
}

extension Viewer {
    @objc func stitchPhotos(_ sender: Any?) {
        guard let files = (sender as? NSMenuItem)?.representedObject as? [URL] else { return }
        stitchSelectedPhotos(files)
    }

    private func stitchSelectedPhotos(_ files: [URL]) {
        guard PhotoStitch.accepts(files), files.allSatisfy({ paths.contains($0) && checkedMedia($0) }),
              !conversionInProgress, window.attachedSheet == nil,
              resolvePhotoPasteBeforeLeaving({ [weak self] in self?.stitchSelectedPhotos(files) }) else { return }
        let alert = NSAlert()
        alert.messageText = fsText("Bilder werden ausgerichtet …", "Aligning images …")
        conversionInProgress = true
        alert.addButton(withTitle: fsText("Bitte warten", "Please wait")).isEnabled = false
        alert.beginSheetModal(for: window, completionHandler: nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try PhotoStitch.render(files) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.conversionInProgress = false
                self.window.endSheet(alert.window)
                do { try self.previewStitchedImage(result.get(), folder: files.first?.deletingLastPathComponent()) }
                catch { self.operationError(error.localizedDescription) }
            }
        }
    }

    private func previewStitchedImage(_ image: CGImage, folder: URL?) throws {
        let preview = NSImageView(frame: CGRect(x: 0, y: 0, width: 580, height: 330))
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.image = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        let alert = NSAlert()
        alert.messageText = fsText("Zusammengesetztes Bild", "Stitched image")
        alert.accessoryView = preview
        alert.addButton(withTitle: fsText("Als neue Datei speichern …", "Save as new file …"))
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        guard fsReadableAlert(alert) == .alertFirstButtonReturn else { return }
        let save = NSSavePanel()
        save.directoryURL = folder
        save.allowedContentTypes = [.png, .jpeg]
        save.nameFieldStringValue = "FotoSort-Panorama.png"
        guard save.runModal() == .OK, let url = save.url else { return }
        try saveStitchedImage(image, to: url)
    }

    func saveStitchedImage(_ image: CGImage, to url: URL) throws {
        let format: UTType = ["jpeg", "jpg"].contains(url.pathExtension.lowercased()) ? .jpeg : .png
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, format.identifier as CFString, 1, nil) else {
            throw editOutputError("Die Ausgabe konnte nicht erstellt werden.", "Could not create the output.")
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else {
            throw editOutputError("Das Bild konnte nicht gespeichert werden.", "Could not save the image.")
        }
        try (data as Data).write(to: url, options: .withoutOverwriting)

        revealMergedPhotos([url])
    }

    func revealMergedPhotos(_ outputs: [URL]) {
        var positions: [Int] = []
        for url in outputs {
            let file = url.standardizedFileURL
            guard checkedMedia(file) else { continue }
            let canonicalPath = comparisonPath(file)
            if let existing = paths.firstIndex(where: { comparisonPath($0) == canonicalPath }) {
                positions.append(existing)
            } else {
                positions.append(paths.count)
                paths.append(file)
            }
        }
        guard !positions.isEmpty else { return }
        prepareCaptureTimes()
        treeNeedsReload = true
        let visibleBeforeReset = visible
        if !positions.allSatisfy(visibleBeforeReset.contains) {
            mode = 0
            formatFilter = 0
        }
        if let position = positions.first(where: visible.contains) {
            index = position
            preserveTreeSelection = false
            reviewCursorFolder = nil
        }
        show()
    }
}
