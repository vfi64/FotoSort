import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import Darwin

func editWorkflowSelfTest() throws {
    func check(_ ok:Bool,_ text:String)throws {guard ok else{throw editOutputError(text,text)};print("EDIT WORKFLOW PASS \(text)")}
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent("FotoSort-edit-tests-"+UUID().uuidString).resolvingSymlinksInPath()
    try fm.createDirectory(at:root,withIntermediateDirectories:true);defer{try? fm.removeItem(at:root)}
    let source=root.appendingPathComponent("input.png"),stage=root.appendingPathComponent(".fotosort-edit-test")
    try fm.createDirectory(at:stage,withIntermediateDirectories:false)
    let data=Data("source".utf8);try data.write(to:source)
    let identity=try EditFileIdentity(source),out=stage.appendingPathComponent("output.png"),dest=root.appendingPathComponent("copy.png")
    try Data("edited".utf8).write(to:out)
    try commitEditOutput(out,source:source,identity:identity,destination:EditDestination(url:dest,existing:nil,replacesSource:false))
    try check(try Data(contentsOf:source)==data && Data(contentsOf:dest)==Data("edited".utf8),"copy leaves source intact")
    try Data("next".utf8).write(to:out)
    do {try commitEditOutput(out,source:source,identity:identity,destination:EditDestination(url:dest,existing:nil,replacesSource:false));throw editOutputError("collision accepted","collision accepted")} catch {try check(try Data(contentsOf:dest)==Data("edited".utf8),"unconfirmed overwrite is rejected")}
    let expected=try EditFileIdentity(dest)
    try Data("changed".utf8).write(to:dest)
    do {try commitEditOutput(out,source:source,identity:identity,destination:EditDestination(url:dest,existing:expected,replacesSource:false));throw editOutputError("stale destination accepted","stale destination accepted")} catch {try check(try Data(contentsOf:dest)==Data("changed".utf8),"changed destination is preserved")}
    let target=try EditFileIdentity(dest)
    try commitEditOutput(out,source:source,identity:identity,destination:EditDestination(url:dest,existing:target,replacesSource:false))
    try check(try Data(contentsOf:source)==data && Data(contentsOf:dest)==Data("next".utf8),"confirmed replacement affects only the copy")
    try Data("replacement".utf8).write(to:out)
    try commitEditOutput(out,source:source,identity:identity,destination:EditDestination(url:source,existing:identity,replacesSource:true))
    try check(try Data(contentsOf:source)==Data("replacement".utf8),"explicit working-file replacement commits atomically")
    let symlink=root.appendingPathComponent("link.png");try fm.createSymbolicLink(at:symlink,withDestinationURL:source)
    try check((try? EditFileIdentity(symlink)) == nil,"symlink destination is rejected")
    for edit in [VideoEdit(start:-1,end:2),VideoEdit(start:2,end:1),VideoEdit(start:0,end:5),VideoEdit(start:.nan,end:1),VideoEdit(start:0,end:1,crop:CGRect(x:-1,y:0,width:1,height:1))] {
        try check((try? edit.validate(duration:4)) == nil,"invalid trim or crop is rejected")
    }
    func destination(_ responses:[NSApplication.ModalResponse],replace:Bool=true)->EditDestination? {
        var pending=responses;var windows=Set<ObjectIdentifier>()
        let timer=Timer(timeInterval:0.03,repeats:true){_ in
            guard let w=NSApp.modalWindow,!pending.isEmpty,windows.insert(ObjectIdentifier(w)).inserted else{return}
            NSApp.stopModal(withCode:pending.removeFirst())
        }
        RunLoop.main.add(timer,forMode:.modalPanel);defer{timer.invalidate()}
        return chooseEditDestination(source:source,suggested:"new.png",canReplace:replace)
    }
    try check(destination([.alertSecondButtonReturn]) == nil,"Cancel in the save dialog produces no destination")
    let chosen=destination([.alertFirstButtonReturn,.alertFirstButtonReturn])
    try check(chosen?.url.lastPathComponent=="new.png" && chosen?.existing == nil,"Create copy asks for a filename")
    let named=root.appendingPathComponent("new.png");try Data("existing copy".utf8).write(to:named)
    try check(destination([.alertFirstButtonReturn,.alertFirstButtonReturn,.alertFirstButtonReturn])==nil && (try? Data(contentsOf:named))==Data("existing copy".utf8),"Cancel at a name conflict leaves the existing copy intact")
    let replacing=destination([.alertThirdButtonReturn,.alertSecondButtonReturn])
    try check(replacing?.replacesSource==true && replacing?.url==source,"working-file replacement needs the separate confirmation")
    try check(destination([.alertThirdButtonReturn],replace:false)==nil,"disabled replacement cannot be selected")
    let valid=VideoEdit(start:1,end:3,crop:CGRect(x:0.5,y:0,width:0.5,height:1));try valid.validate(duration:4)
    try check(editableImageTypes["nef"] == nil && editableImageTypes["jpg"] == .jpeg,"RAW replacement is disabled and JPEG preserves its type")
    let bitmap=CGContext(data:nil,width:24,height:16,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
    bitmap.setFillColor(CGColor(red:0.2,green:0.4,blue:0.8,alpha:1));bitmap.fill(CGRect(x:0,y:0,width:24,height:16))
    let rendered=root.appendingPathComponent("rendered.png")
    let writer=CGImageDestinationCreateWithURL(rendered as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(writer,bitmap.makeImage()!,nil);try check(CGImageDestinationFinalize(writer),"create real image fixture")
    for suffix in ["png","jpg","tiff","heic"] {
        let output=stage.appendingPathComponent("converted."+suffix)
        try encodedEditImage(rendered,replacing:root.appendingPathComponent("working."+suffix),to:output)
        let decoded=CGImageSourceCreateWithURL(output as CFURL,nil)!
        try check(CGImageSourceGetType(decoded) as String? == editableImageTypes[suffix]!.identifier,"replacement uses the declared \(suffix) format")
    }
    let fd=open(rendered.path,O_RDWR|O_NOFOLLOW);defer{close(fd)}
    try MediaReview.kept.write(fd);try storeOrigin(rendered,"07-14");try setImageTurns(rendered,1)
    let attributed=stage.appendingPathComponent("attributes.png");try Data(contentsOf:rendered).write(to:attributed)
    try preserveEditedAttributes(from:rendered,to:attributed)
    try check(MediaReview.read(attributed).kept && savedOrigin(attributed)=="07-14" && imageTurns(attributed)==0,"review and origin survive while rendered orientation is reset")
    let selectionViewer = Viewer([rendered])
    selectionViewer.mode = ReviewFilter.all.rawValue
    selectionViewer.video.isHidden = true
    let picture = selectionViewer.picture
    picture.frame = NSRect(x: 0, y: 0, width: 240, height: 240)
    selectionViewer.window.contentView?.addSubview(picture)
    selectionViewer.request(0)
    let deadline = Date().addingTimeInterval(5)
    while picture.image == nil && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    try check(picture.image != nil, "Load a still image in the viewer")
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: picture.convert(point, to: nil), modifierFlags: [],
                           timestamp: 0, windowNumber: selectionViewer.window.windowNumber,
                           context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    picture.mouseDown(with: mouse(.leftMouseDown, NSPoint(x: 40, y: 70)))
    picture.mouseDragged(with: mouse(.leftMouseDragged, NSPoint(x: 150, y: 140)))
    picture.mouseUp(with: mouse(.leftMouseUp, NSPoint(x: 150, y: 140)))
    let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                  windowNumber: selectionViewer.window.windowNumber, context: nil,
                                  characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                  isARepeat: false, keyCode: 53)!
    try check(picture.region != nil && !selectionViewer.canPastePhoto,
              "The read-only fixture has a rectangle but cannot start an edit session")
    try check(selectionViewer.handleViewerKey(escape, responder: picture) == nil && picture.region == nil,
              "Escape clears the rectangle without requiring a writable working area")
    print("EDIT WORKFLOW SELFTEST PASS")
}

func videoEditSelfTest(_ source: URL, _ output: URL) throws {
    func check(_ ok:Bool,_ text:String)throws {guard ok else{throw editOutputError(text,text)};print("VIDEO EDIT PASS \(text)")}
    if ProcessInfo.processInfo.environment["FOTOSORT_VIDEO_TEST_TURNS"] == "1" {try setImageTurns(source,1)}
    let input=AVURLAsset(url:source);let digest=try retouchSourceDigest(source)
    let spec=VideoEdit(start:1,end:3,crop:CGRect(x:0.5,y:0,width:0.5,height:1))
    let session=try videoExportSession(source:source,output:output,edit:spec)
    var done=false
    session.exportAsynchronously {DispatchQueue.main.async{done=true}}
    let deadline=Date(timeIntervalSinceNow:60)
    while !done && Date()<deadline {RunLoop.current.run(until:Date(timeIntervalSinceNow:0.02))}
    guard done,session.status == .completed else{throw session.error ?? editOutputError("Export timeout","Export timeout")}
    let result=AVURLAsset(url:output)
    let originalTrack=input.tracks(withMediaType:.video).first!,track=result.tracks(withMediaType:.video).first!
    let expected=videoTransform(originalTrack.naturalSize,originalTrack.preferredTransform,imageTurns(source)).1
    try check(abs(result.duration.seconds-2)<0.1,"trimmed duration is two seconds")
    try check(track.naturalSize == CGSize(width:floor(expected.width/4)*2,height:floor(expected.height/2)*2),"crop dimensions follow oriented source")
    try check(result.tracks(withMediaType:.audio).count == input.tracks(withMediaType:.audio).count,"audio tracks survive trimming")
    let g=AVAssetImageGenerator(asset:result);g.appliesPreferredTrackTransform=true
    let frame=try g.copyCGImage(at:CMTime(seconds:0.5,preferredTimescale:600),actualTime:nil)
    let cs=CGColorSpaceCreateDeviceRGB();var pixel=[UInt8](repeating:0,count:4)
    let context=CGContext(data:&pixel,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(frame,in:CGRect(x:0,y:0,width:1,height:1))
    if imageTurns(source)==0 {try check(Int(pixel[2]) > Int(pixel[0])+80,"right-half crop contains blue pixels")} else {try check(track.naturalSize.height>track.naturalSize.width,"portrait orientation is baked into the output")}
    try check(try retouchSourceDigest(source)==digest,"source bytes are unchanged")
    let editor=try VideoEditor(source:source)
    let requestedWindow=editor.window.frame.size
    editor.start.doubleValue=1;editor.rangeChanged(editor.start);editor.end.doubleValue=3;editor.rangeChanged(editor.end)
    try check(editor.edit.start==1 && editor.edit.end==3,"time controls edit the selected interval")
    editor.preview.state = .on;editor.togglePreview()
    try check(editor.player.currentItem?.videoComposition != nil && !editor.overlay.showsCrop,"result preview applies composition and hides selection overlay")
    editor.preview.state = .off;editor.togglePreview()
    try check(editor.overlay.showsCrop,"return to crop editing restores the overlay")
    editor.window.center();editor.window.makeKeyAndOrderFront(nil)
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.3));editor.window.contentView!.layoutSubtreeIfNeeded()
    try check(editor.start.frame.width > 100 && editor.end.frame.width > 100 && editor.overlay.bounds.height >= 300,"video editor gives controls and preview usable space")
    if editor.window.frame.size != requestedWindow {print("VIDEO LAYOUT requested",requestedWindow,"actual",editor.window.frame.size,"minimum",editor.window.contentMinSize)}
    try check(editor.window.frame.size==requestedWindow,"loading a video frame preserves the initial window size")
    let normalSize=editor.window.frame.size
    let fit = editor.overlay.imageRect
    let unchangedCrop = editor.edit.crop
    editor.applyViewport(.zoom(2))
    editor.applyViewport(.pan(CGPoint(x: 35, y: 30)))
    try check(editor.overlay.imageRect.width > fit.width && editor.overlay.imageRect.midY != fit.midY,
              "video viewport zooms and pans without affecting its controls")
    try check(editor.edit.crop == unchangedCrop, "viewport gestures do not modify the video crop")
    editor.applyViewport(.fit)
    try check(editor.overlay.imageRect == fit, "video viewport fits and centers again")
    var modalPhase=0
    var modalFailure:Error?
    let modalTimer=Timer(timeInterval:0.35,repeats:true){_ in
        do {
            switch modalPhase {
            case 0:editor.start.doubleValue=0.5;editor.rangeChanged(editor.start)
            case 1:editor.preview.state = .on;editor.togglePreview()
            case 2:editor.preview.state = .off;editor.togglePreview()
            case 3:editor.nextFrame()
            default:
                try check(editor.window.frame.size==normalSize,"modal video operations retain the editor window size")
                let content=editor.window.contentView!, previewRect=editor.overlay.convert(editor.overlay.bounds,to:editor.window.contentView!)
                for control in [editor.start,editor.end,editor.preview] as [NSView] {
                    let rect=control.convert(control.bounds,to:content)
                    try check(content.bounds.contains(rect) && !previewRect.intersects(rect),"modal video controls remain inside the window")
                }
                editor.cancel()
            }
        } catch {modalFailure=error;editor.cancel()}
        modalPhase+=1
    }
    RunLoop.main.add(modalTimer,forMode:.modalPanel)
    _=editor.run();modalTimer.invalidate()
    if let modalFailure {throw modalFailure}
    let fixedWindow=editor.window.frame.size
    let largeFrame=NSImage(cgImage:frame,size:NSSize(width:4096,height:3072))
    for action in 0..<4 {
        switch action {
        case 0:editor.start.doubleValue=0.5;editor.rangeChanged(editor.start)
        case 1:editor.preview.state = .on;editor.togglePreview()
        case 2:editor.preview.state = .off;editor.togglePreview()
        default:editor.resetCrop()
        }
        editor.poster.image=largeFrame;editor.poster.isHidden=false
        RunLoop.current.run(until:Date(timeIntervalSinceNow:0.1))
        editor.window.contentView!.layoutSubtreeIfNeeded()
        try check(editor.poster.fittingSize.width <= editor.overlay.bounds.width && editor.poster.fittingSize.height <= editor.overlay.bounds.height,"large preview cannot require more space than the video viewport")
        try check(editor.window.frame.size==fixedWindow,"large video frames do not resize the editor window")
        let content=editor.window.contentView!
        let imageRect=editor.overlay.convert(editor.overlay.bounds,to:content)
        for control in [editor.start,editor.end,editor.preview,editor.startField,editor.endField] as [NSView] {
            let rect=control.convert(control.bounds,to:content)
            try check(content.bounds.contains(rect) && !imageRect.intersects(rect),"video controls stay visible outside the preview")
        }
    }
    if let snapshot=ProcessInfo.processInfo.environment["FOTOSORT_VIDEO_TEST_SNAPSHOT"],let image=editor.window.contentView!.bitmapImageRepForCachingDisplay(in:editor.window.contentView!.bounds) {
        editor.window.contentView!.cacheDisplay(in:editor.window.contentView!.bounds,to:image)
        let ctx=CGContext(data:nil,width:image.pixelsWide,height:image.pixelsHigh,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor((editor.window.backgroundColor.usingColorSpace(.deviceRGB) ?? NSColor.darkGray).cgColor)
        ctx.fill(CGRect(x:0,y:0,width:image.pixelsWide,height:image.pixelsHigh));ctx.draw(image.cgImage!,in:CGRect(x:0,y:0,width:image.pixelsWide,height:image.pixelsHigh))
        let opaque=NSBitmapImageRep(cgImage:ctx.makeImage()!)
        try opaque.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:snapshot))
    }
    editor.window.orderOut(nil);editor.player.pause()
    print("VIDEO EDIT SELFTEST PASS")
}


func videoStillSelfTest(_ source: URL, directory: URL, decoder: URL) throws {
    func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw editOutputError(message, message) }
    }
    let asset = AVURLAsset(url: source)
    let duration = asset.duration.seconds
    let track = asset.tracks(withMediaType: .video).first!
    let size = track.naturalSize.applying(track.preferredTransform)
    let digest = try retouchSourceDigest(source)
    let folder = directory.appendingPathComponent("still-" + source.pathExtension, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let partner = source.deletingPathExtension().appendingPathExtension("HEIC")
    try Data("partner fixture".utf8).write(to: partner)
    for (number, time) in [0, duration / 2, duration, duration + 1].enumerated() {
        let frame = try captureVideoStill(source, at: time, staging: folder, decoder: decoder)
        try check(frame.seconds >= 0 && frame.seconds < duration, "Capture stays within the video")
        try check(frame.image.width == Int(abs(size.width)) && frame.image.height == Int(abs(size.height)),
                  "Standbild dimensions follow the embedded rotation")
        let format: PhotoCopyFormat = number.isMultiple(of: 2) ? .jpeg : .heic
        try frame.write(to: folder.appendingPathComponent("capture-\(number).\(format.rawValue)"), format: format)
        let suggested = try frame.suggestedName(for: source)
        try check((suggested as NSString).deletingPathExtension != partner.deletingPathExtension().lastPathComponent,
                  "The still filename differs from the Live Photo partner")
        if number == 0 {
            let colliding = source.deletingLastPathComponent().appendingPathComponent(suggested)
            try Data().write(to: colliding)
            try check(try frame.suggestedName(for: source) != suggested, "An existing still name gets a suffix")
        }
    }
    try check(try retouchSourceDigest(source) == digest, "Video source remains byte-for-byte unchanged")
    print("VIDEO STILL SELFTEST PASS")
}
