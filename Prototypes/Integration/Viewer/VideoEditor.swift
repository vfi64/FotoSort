import AppKit
import AVKit

// Source pixels must never become minimum window dimensions.
final class FittedVideoImageView: NSImageView {
    override var intrinsicContentSize: NSSize { NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric) }
}
final class FittedVideoPlayerView: AVPlayerView {
    override var intrinsicContentSize: NSSize { NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric) }
}

final class FittedVideoThumbnail: NSButton {
    override var intrinsicContentSize: NSSize { NSSize(width:NSView.noIntrinsicMetric,height:46) }
}

private final class VideoEditorViewport: NSView {
    var resized: (() -> Void)?
    weak var cropOverlay: VideoCropOverlay?

    override func layout() { super.layout(); resized?() }
    // The preview has no playback controls of its own. In both preview modes
    // use the same surface for scrolling, zooming and crop input.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        return cropOverlay
    }
}

final class VideoCropOverlay: NSView {
    var imageRect = CGRect.zero
    var crop = CGRect(x:0,y:0,width:1,height:1)
    var changed: (() -> Void)?
    private var anchor: CGPoint?
    private var starting = CGRect.zero
    private var moving = false
    private var panning = false
    var showsCrop = true
    var viewportCommand: ((ViewportCommand) -> Void)?
    var toggleFit: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard showsCrop, imageRect.width > 0 else { return }
        let rect = CGRect(x:imageRect.minX+crop.minX*imageRect.width,y:imageRect.minY+crop.minY*imageRect.height,width:crop.width*imageRect.width,height:crop.height*imageRect.height)
        let shade = NSBezierPath(rect:imageRect); shade.appendRect(rect); shade.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.55).setFill(); shade.fill()
        NSColor.white.setStroke(); let border = NSBezierPath(rect:rect); border.lineWidth=2; border.stroke()
        for i in 1...2 {
            let lines=NSBezierPath(); let f=CGFloat(i)/3
            lines.move(to:CGPoint(x:rect.minX+rect.width*f,y:rect.minY));lines.line(to:CGPoint(x:rect.minX+rect.width*f,y:rect.maxY))
            lines.move(to:CGPoint(x:rect.minX,y:rect.minY+rect.height*f));lines.line(to:CGPoint(x:rect.maxX,y:rect.minY+rect.height*f));lines.lineWidth=0.5;lines.stroke()
        }
        for p in [CGPoint(x:rect.minX,y:rect.minY),CGPoint(x:rect.maxX,y:rect.minY),CGPoint(x:rect.minX,y:rect.maxY),CGPoint(x:rect.maxX,y:rect.maxY)] { NSColor.white.setFill(); NSBezierPath(ovalIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)).fill() }
    }
    private func normalized(_ e: NSEvent) -> CGPoint {
        let p=convert(e.locationInWindow,from:nil)
        return CGPoint(x:max(0,min(1,(p.x-imageRect.minX)/max(1,imageRect.width))),y:max(0,min(1,(p.y-imageRect.minY)/max(1,imageRect.height))))
    }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { anchor = nil; toggleFit?(); return }
        panning = event.modifierFlags.contains(.option)
        guard !panning, showsCrop, imageRect.contains(convert(event.locationInWindow,from:nil)) else { return }
        let p=normalized(event);anchor=p;starting=crop
        let corners=[CGPoint(x:crop.minX,y:crop.minY),CGPoint(x:crop.maxX,y:crop.minY),CGPoint(x:crop.minX,y:crop.maxY),CGPoint(x:crop.maxX,y:crop.maxY)]
        if let nearest=corners.min(by:{hypot($0.x-p.x,$0.y-p.y)<hypot($1.x-p.x,$1.y-p.y)}),
           hypot((nearest.x-p.x)*imageRect.width,(nearest.y-p.y)*imageRect.height)<14 {
            anchor=CGPoint(x:abs(nearest.x-crop.minX)<0.001 ? crop.maxX:crop.minX,y:abs(nearest.y-crop.minY)<0.001 ? crop.maxY:crop.minY);moving=false;return
        }
        moving = crop.insetBy(dx:0.015,dy:0.015).contains(p) && (crop.width < 0.99 || crop.height < 0.99)
    }
    override func mouseDragged(with event: NSEvent) {
        if panning {
            viewportCommand?(.pan(CGPoint(x: event.deltaX, y: -event.deltaY)))
            return
        }
        guard let a=anchor else { return };let p=normalized(event)
        if moving { crop.origin=CGPoint(x:max(0,min(1-starting.width,starting.minX+p.x-a.x)),y:max(0,min(1-starting.height,starting.minY+p.y-a.y))) }
        else { crop=CGRect(x:min(a.x,p.x),y:min(a.y,p.y),width:max(0.02,abs(p.x-a.x)),height:max(0.02,abs(p.y-a.y)));crop=crop.intersection(CGRect(x:0,y:0,width:1,height:1)) }
        needsDisplay=true;changed?()
    }
    override func mouseUp(with event: NSEvent) { anchor=nil; panning=false }
    override func scrollWheel(with event: NSEvent) { viewportCommand?(.scroll(event)) }
    override func magnify(with event: NSEvent) { viewportCommand?(.zoom(1 + event.magnification)) }
}

final class VideoEditor: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    let window: NSWindow
    let source: URL
    let asset: AVURLAsset
    let player = AVPlayer()
    private let host = VideoEditorViewport()
    let view = FittedVideoPlayerView()
    private var zoom: CGFloat = 1
    private var offset = CGPoint.zero
    let overlay = VideoCropOverlay()
    let poster = FittedVideoImageView()
    var posterTime = Double.nan
    var posterGeneration = 0
    var imageGenerator: AVAssetImageGenerator?
    let start = NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    let end = NSSlider(value:1,minValue:0,maxValue:1,target:nil,action:nil)
    let startField = NSTextField(string:"0"), endField = NSTextField(string:"")
    let status = NSTextField(labelWithString:"")
    let playhead = NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    let clock = NSTextField(labelWithString:"0.000 s")
    let preview = NSButton(checkboxWithTitle:fsText("Ergebnisvorschau", "Result preview"),target:nil,action:nil)
    let progress = NSProgressIndicator()
    var edit: VideoEdit
    var accepted: VideoEdit?
    var exportSession: AVAssetExportSession?
    var isExporting = false
    var observer: Any?
    var timer: Timer?
    private let size: CGSize
    private var placement: EditorWindowFrame?
    init(source: URL, parent: NSWindow? = nil) throws {
        self.source=source;asset=AVURLAsset(url:source)
        guard asset.duration.seconds.isFinite, asset.duration.seconds>0,let track=asset.tracks(withMediaType:.video).first else { throw editOutputError("Video nicht lesbar", "Video cannot be read") }
        edit=VideoEdit(start:0,end:asset.duration.seconds)
        size=videoTransform(track.naturalSize,track.preferredTransform,imageTurns(source)).1
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:820),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        super.init();window.delegate=self;window.isReleasedWhenClosed=false;window.minSize=NSSize(width:800,height:740);window.title=fsText("Video kürzen und zuschneiden", "Trim and crop video")
        build()
        placement = EditorWindowFrame(window, kind: "video", parent: parent)
        refresh()
    }
    deinit { if let observer { player.removeTimeObserver(observer) };timer?.invalidate() }
    private func button(_ title:String,_ action:Selector)->NSButton { let b=NSButton(title:title,target:self,action:action);b.bezelStyle = .rounded;return b }
    private func row(_ views:[NSView])->NSStackView { let s=NSStackView(views:views);s.orientation = .horizontal;s.spacing=10;s.alignment = .centerY;return s }
    private func build() {
        let heading=NSTextField(wrappingLabelWithString:fsText("1. Anfang und Ende wählen · 2. Ausschnitt im Bild ziehen · 3. Ergebnis prüfen", "1. Choose start and end · 2. Drag a crop in the picture · 3. Review the result"))
        host.wantsLayer=true;host.layer?.backgroundColor=NSColor.black.cgColor;host.layer?.masksToBounds=true
        view.player=player;view.controlsStyle = .none;view.videoGravity = .resizeAspect
        poster.imageScaling = .scaleProportionallyUpOrDown
        for imageView in [view as NSView,poster] {
            imageView.wantsLayer=true;imageView.layer?.masksToBounds=true
            imageView.setContentCompressionResistancePriority(.init(1),for:.horizontal)
            imageView.setContentCompressionResistancePriority(.init(1),for:.vertical)
        }
        for v in [view, poster, overlay] { host.addSubview(v) }
        host.cropOverlay = overlay
        host.resized = { [weak self] in self?.layoutCrop() }
        overlay.viewportCommand = { [weak self] in self?.applyViewport($0) }
        overlay.toggleFit = { [weak self] in
            guard let self else { return }
            if zoom > 1 { applyViewport(.fit) }
            else {
                let fit = fittedMediaSize(previewSize, in: host.bounds)
                zoom = max(1, previewSize.width / max(1, fit.width))
                layoutCrop()
            }
        }
        host.heightAnchor.constraint(greaterThanOrEqualToConstant:300).isActive=true
        overlay.changed = { [weak self] in guard let self else{return};self.edit.crop=self.overlay.crop;self.updateLabel() }
        let duration=asset.duration.seconds
        playhead.maxValue=duration;playhead.target=self;playhead.action=#selector(seek);playhead.setAccessibilityLabel(fsText("Abspielposition", "Playback position"))
        start.maxValue=duration;end.maxValue=duration;end.doubleValue=duration
        start.target=self;start.action=#selector(rangeChanged(_:));end.target=self;end.action=#selector(rangeChanged(_:))
        for (f,label) in [(startField,fsText("Anfang in Sekunden", "Start in seconds")),(endField,fsText("Ende in Sekunden", "End in seconds"))] {f.delegate=self;f.widthAnchor.constraint(equalToConstant:100).isActive=true;f.setAccessibilityLabel(label)}
        start.setAccessibilityLabel(fsText("Anfang", "Start"));end.setAccessibilityLabel(fsText("Ende", "End"))
        preview.target=self;preview.action=#selector(togglePreview)
        progress.isIndeterminate=false;progress.minValue=0;progress.maxValue=100;progress.isHidden=true
        let apply=button(fsText("Speichern …", "Save…"),#selector(apply));apply.keyEquivalent="\r"
        let cancel=button(fsText("Abbrechen", "Cancel"),#selector(cancel));cancel.keyEquivalent="\u{1b}"
        let strip=NSStackView();strip.orientation = .horizontal;strip.spacing=2;strip.distribution = .fillEqually
        for i in 0..<8 {
            let thumbnail=FittedVideoThumbnail(image:NSImage(size:CGSize(width:80,height:46)),target:self,action:#selector(thumbnailSeek(_:)))
            thumbnail.imageScaling = .scaleProportionallyUpOrDown;thumbnail.isBordered=false;thumbnail.tag=i
            thumbnail.heightAnchor.constraint(equalToConstant:46).isActive=true
            thumbnail.toolTip=String(format:"%.2f s",duration*Double(i)/8);strip.addArrangedSubview(thumbnail)
            let generator=AVAssetImageGenerator(asset:asset);generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:160,height:90)
            generator.videoComposition=videoComposition(asset,imageTurns(source))
            generator.generateCGImagesAsynchronously(forTimes:[NSValue(time:CMTime(seconds:duration*Double(i)/8,preferredTimescale:600))]){_,image,_,result,_ in
                guard let image,result == .succeeded else{return};DispatchQueue.main.async{thumbnail.image=NSImage(cgImage:image,size:.zero)}
            }
        }
        let controls=row([button("◀",#selector(previousFrame)),button(fsText("Wiedergabe / Pause", "Play / pause"),#selector(play)),button("▶",#selector(nextFrame)),preview,button(fsText("Ganzer Bildausschnitt", "Full picture"),#selector(resetCrop))])
        let aspect=NSPopUpButton(frame:.zero,pullsDown:false);aspect.addItems(withTitles:[fsText("Freier Ausschnitt", "Free crop"),"16:9","4:3","1:1","9:16"]);aspect.target=self;aspect.action=#selector(aspectChanged(_:))
        let layout=NSStackView(views:[heading,host,strip,controls,row([NSTextField(labelWithString:fsText("Seitenverhältnis", "Aspect ratio")),aspect]),row([NSTextField(labelWithString:fsText("Abspielposition", "Position")),playhead,clock]),row([NSTextField(labelWithString:fsText("Anfang (s)", "Start (s)")),start,startField,button(fsText("Hier beginnen", "Start here"),#selector(startHere))]),row([NSTextField(labelWithString:fsText("Ende (s)", "End (s)")),end,endField,button(fsText("Hier enden", "End here"),#selector(endHere))]),status,progress,row([cancel,apply])])
        layout.orientation = .vertical;layout.alignment = .leading;layout.spacing=12;layout.translatesAutoresizingMaskIntoConstraints=false
        window.contentView!.addSubview(layout)
        for v in [heading,host,strip,controls,layout.views[5],layout.views[6],layout.views[7],progress] {v.widthAnchor.constraint(equalTo:layout.widthAnchor).isActive=true}
        NSLayoutConstraint.activate([layout.leadingAnchor.constraint(equalTo:window.contentView!.leadingAnchor,constant:18),layout.trailingAnchor.constraint(equalTo:window.contentView!.trailingAnchor,constant:-18),layout.topAnchor.constraint(equalTo:window.contentView!.topAnchor,constant:18),layout.bottomAnchor.constraint(equalTo:window.contentView!.bottomAnchor,constant:-18)])
        observer=player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.1,preferredTimescale:600),queue:.main) { [weak self] _ in
            guard let self else{return};self.layoutCrop();self.playhead.doubleValue=self.player.currentTime().seconds;self.clock.stringValue=String(format:"%.3f s",self.player.currentTime().seconds)
            if self.player.currentTime().seconds >= self.edit.end { self.player.pause() }; self.updatePoster()
        }
        endField.stringValue=String(format:"%.3f",edit.end)
    }
    private func updatePoster() {
        let time=player.currentTime().seconds
        guard player.rate==0,time.isFinite else{poster.isHidden=true;return}
        guard !posterTime.isFinite || abs(posterTime-time)>0.001 else{poster.isHidden=poster.image==nil;return}
        posterTime=time;posterGeneration+=1;let generation=posterGeneration
        imageGenerator?.cancelAllCGImageGeneration()
        let generator=AVAssetImageGenerator(asset:asset);generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:1600,height:1200)
        generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero
        generator.videoComposition=player.currentItem?.videoComposition
        imageGenerator=generator
        generator.generateCGImagesAsynchronously(forTimes:[NSValue(time:CMTime(seconds:time,preferredTimescale:60000))]){[weak self] _,image,_,result,_ in
            guard let image,result == .succeeded else{return}
            DispatchQueue.main.async{guard let self,self.posterGeneration==generation,self.player.rate==0 else{return};self.poster.image=NSImage(cgImage:image,size:.zero);self.poster.isHidden=false}
        }
    }
    private var previewSize: CGSize {
        preview.state == .on ? CGSize(width: size.width * edit.crop.width, height: size.height * edit.crop.height) : size
    }

    private func layoutCrop() {
        let bounds = host.bounds
        let image = fittedMediaSize(previewSize, in: bounds, zoom: zoom)
        offset = limitedMediaOffset(offset, size: image, bounds: bounds)
        let rect = CGRect(x: bounds.midX - image.width / 2 + offset.x,
                          y: bounds.midY - image.height / 2 + offset.y,
                          width: image.width, height: image.height)
        overlay.frame = bounds
        overlay.imageRect = rect
        overlay.needsDisplay = true
        view.frame = rect
        poster.frame = rect
    }

    func applyViewport(_ command: ViewportCommand) {
        command.apply(zoom: &zoom, offset: &offset, limit: 8)
        layoutCrop()
    }
    private func updateLabel() { status.stringValue=String(format:fsText("Auswahl %.3f s · Bildausschnitt %.0f × %.0f Pixel", "Selection %.3f s · Crop %.0f × %.0f pixels"),edit.end-edit.start,floor(size.width*edit.crop.width/2)*2,floor(size.height*edit.crop.height/2)*2) }
    private func refresh() {
        let position=player.currentTime();let item=AVPlayerItem(asset:asset)
        item.videoComposition = preview.state == .on ? try? edit.composition(asset:asset,turns:imageTurns(source)) : videoComposition(asset,imageTurns(source))
        if preview.state == .on { item.appliesPerFrameHDRDisplayMetadata = false }
        posterTime = .nan
        player.replaceCurrentItem(with:item);item.reversePlaybackEndTime=CMTime(seconds:edit.start,preferredTimescale:60000);item.forwardPlaybackEndTime=CMTime(seconds:edit.end,preferredTimescale:60000)
        let seconds = max(edit.start, min(edit.end, position.seconds.isFinite ? position.seconds : edit.start))
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 60_000),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            if finished { DispatchQueue.main.async { self?.updatePoster() } }
        }
        overlay.showsCrop = preview.state == .off
        layoutCrop()
        updateLabel()
    }
    @objc func rangeChanged(_ sender:NSSlider) {
        let frame=max(0.001,Double(asset.tracks(withMediaType:.video).first?.minFrameDuration.seconds ?? 0.033))
        if sender === start {edit.start=max(0,min(start.doubleValue,edit.end-frame))} else {edit.end=min(asset.duration.seconds,max(end.doubleValue,edit.start+frame))}
        start.doubleValue=edit.start;end.doubleValue=edit.end;startField.stringValue=String(format:"%.3f",edit.start);endField.stringValue=String(format:"%.3f",edit.end);refresh();player.seek(to:CMTime(seconds:sender === start ? edit.start:max(edit.start,edit.end-frame),preferredTimescale:60000),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        guard let f=notification.object as? NSTextField,let n=Double(f.stringValue.replacingOccurrences(of:",",with:".")),n.isFinite else{return}
        let slider=f === startField ? start:end;slider.doubleValue=n;rangeChanged(slider)
    }
    @objc func thumbnailSeek(_ sender:NSButton) {playhead.doubleValue=asset.duration.seconds*Double(sender.tag)/8;seek()}
    @objc func seek() {player.pause();player.seek(to:CMTime(seconds:playhead.doubleValue,preferredTimescale:60000),toleranceBefore:.zero,toleranceAfter:.zero)}
    @objc func aspectChanged(_ sender:NSPopUpButton) {
        let ratios:[CGFloat]=[0,16/9,4/3,1,9/16];let ratio=ratios[sender.indexOfSelectedItem];guard ratio>0 else{return}
        var w:CGFloat=1,h:CGFloat=1
        if size.width/size.height>ratio {w=ratio*size.height/size.width} else {h=size.width/size.height/ratio}
        edit.crop=CGRect(x:(1-w)/2,y:(1-h)/2,width:w,height:h);overlay.crop=edit.crop;refresh()
    }
    @objc func startHere() {start.doubleValue=player.currentTime().seconds;rangeChanged(start)}
    @objc func endHere() {end.doubleValue=player.currentTime().seconds;rangeChanged(end)}
    @objc func play() {if player.rate != 0 {player.pause();updatePoster()} else {poster.isHidden=true; if player.currentTime().seconds >= edit.end {player.seek(to:CMTime(seconds:edit.start,preferredTimescale:60000))};player.play()} }
    @objc func previousFrame() {player.pause();player.currentItem?.step(byCount:-1)}
    @objc func nextFrame() {player.pause();player.currentItem?.step(byCount:1)}
    @objc func togglePreview() {player.pause();refresh()}
    @objc func resetCrop() {edit.crop=CGRect(x:0,y:0,width:1,height:1);overlay.crop=edit.crop;refresh()}
    @objc func apply() {guard !isExporting else{return};player.pause();do{try edit.validate(duration:asset.duration.seconds);accepted=edit;NSApp.stopModal(withCode:.OK)}catch{status.stringValue=error.localizedDescription}}
    @objc func cancel() {player.pause();accepted=nil;exportSession?.cancelExport();NSApp.stopModal(withCode:.cancel)}
    func windowShouldClose(_ sender:NSWindow)->Bool {cancel();return false}
    func run() -> VideoEdit? {
        let monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] event in
            guard let self, NSApp.modalWindow === self.window else { return event }
            if imageViewportKey(event, in: window, apply: applyViewport) { return nil }
            guard !(window.firstResponder is NSTextView),
                  event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }
            switch event.keyCode {case 49:self.play();return nil;case 123:self.previousFrame();return nil;case 124:self.nextFrame();return nil;default:return event}
        }
        defer{if let monitor {NSEvent.removeMonitor(monitor)}}
        window.makeKeyAndOrderFront(nil)
        NSApp.runModal(for: window)
        placement?.save(window)
        player.pause()
        window.orderOut(nil)
        return accepted
    }
}
