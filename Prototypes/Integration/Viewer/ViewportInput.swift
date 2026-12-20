import AppKit

enum ViewportCommand {
    case zoom(CGFloat)
    case pan(CGPoint)
    case fit

    init?(_ event: NSEvent, allowPan: Bool = true) {
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if flags == .command || flags == [.command, .shift] {
            switch event.charactersIgnoringModifiers {
            case "+", "=": self = .zoom(1.25)
            case "-", "−": self = .zoom(0.8)
            case "0" where flags == .command: self = .fit
            default: return nil
            }
        } else if flags == .option, allowPan {
            switch event.keyCode {
            case 123: self = .pan(CGPoint(x: 40, y: 0))
            case 124: self = .pan(CGPoint(x: -40, y: 0))
            case 125: self = .pan(CGPoint(x: 0, y: 40))
            case 126: self = .pan(CGPoint(x: 0, y: -40))
            default: return nil
            }
        } else {
            return nil
        }
    }

    static func scroll(_ event: NSEvent) -> ViewportCommand {
        if event.modifierFlags.contains(.option) { return .zoom(1 + event.scrollingDeltaY * 0.02) }
        return .pan(CGPoint(x: event.scrollingDeltaX, y: -event.scrollingDeltaY))
    }

    func apply(zoom: inout CGFloat, offset: inout CGPoint, limit: CGFloat) {
        switch self {
        case .zoom(let multiplier): zoom = min(limit, max(1, zoom * multiplier))
        case .pan(let delta): offset.x += delta.x; offset.y += delta.y
        case .fit: zoom = 1; offset = .zero
        }
    }
}

func fittedMediaSize(_ size: CGSize, in bounds: CGRect, zoom: CGFloat = 1) -> CGSize {
    guard size.width > 0, size.height > 0 else { return .zero }
    let scale = min(bounds.width / size.width, bounds.height / size.height) * zoom
    return CGSize(width: size.width * scale, height: size.height * scale)
}

func limitedMediaOffset(_ offset: CGPoint, size: CGSize, bounds: CGRect) -> CGPoint {
    let x = max(0, (size.width - bounds.width) / 2)
    let y = max(0, (size.height - bounds.height) / 2)
    return CGPoint(x: min(x, max(-x, offset.x)), y: min(y, max(-y, offset.y)))
}

func imageViewportKey(_ event: NSEvent, in window: NSWindow, apply: (ViewportCommand) -> Void) -> Bool {
    guard event.window === window, !(window.firstResponder is NSTextView),
          let command = ViewportCommand(event) else { return false }
    apply(command)
    return true
}

final class PreviewView: NSView {
    override var acceptsFirstResponder: Bool { true }
    var image: NSImage? { didSet { needsDisplay = true } }
    var zoom: CGFloat = 1 { didSet { clampPan(); needsDisplay = true } }
    var pan = NSPoint.zero
    var onViewportChange: (() -> Void)?
    private var panLimit: NSPoint {
        guard let im = image, im.size.width > 0, im.size.height > 0 else { return .zero }
        let scale = min(bounds.width/im.size.width,bounds.height/im.size.height)*zoom
        return NSPoint(x: max(0,(im.size.width*scale-bounds.width)/2), y: max(0,(im.size.height*scale-bounds.height)/2))
    }
    func clampPan() {
        let limit = panLimit
        pan.x = min(limit.x,max(-limit.x,pan.x)); pan.y = min(limit.y,max(-limit.y,pan.y))
    }
    var normalizedPan: NSPoint {
        let limit = panLimit
        return NSPoint(x: limit.x > 0 ? pan.x / limit.x : 0, y: limit.y > 0 ? pan.y / limit.y : 0)
    }
    func applyViewport(zoom: CGFloat, offset: NSPoint) {
        self.zoom = zoom
        let limit = panLimit
        pan = NSPoint(x: offset.x * limit.x, y: offset.y * limit.y)
        clampPan()
        needsDisplay = true
    }
    func shift(_ x:CGFloat,_ y:CGFloat) { pan.x += x; pan.y += y; clampPan(); needsDisplay = true }
    func actualSize() { guard let im=image else{return}; zoom=max(1,1/min(bounds.width/im.size.width,bounds.height/im.size.height)) }
    func apply(_ command: ViewportCommand) {
        var nextZoom = zoom
        var nextPan = pan
        command.apply(zoom: &nextZoom, offset: &nextPan, limit: 4)
        zoom = nextZoom
        pan = nextPan
        clampPan()
        needsDisplay = true
        onViewportChange?()
    }

    var regionSource: PhotoRegionSource? {
        didSet {
            if let previous = oldValue, previous.url == regionSource?.url, previous.identity.matches(previous.url) { return }
            clearPhotoRegion()
            if photoPaste?.source.url != regionSource?.url { photoPaste = nil }
        }
    }
    private(set) var region: PhotoRegion? { didSet { updateSelectionAnimation() } }
    private(set) var photoMask: PhotoMask? { didSet { updateSelectionAnimation() } }
    private var maskOutline: NSBezierPath?
    var onPhotoToolClick: ((CGPoint, Bool) -> Bool)?
    var onPhotoPasteOutsideClick: (() -> Void)?
    var drawPhotoTransparency = false { didSet { needsDisplay = true } }

    func setPhotoMask(_ mask: PhotoMask?) {
        clearPhotoRegion()
        maskOutline = mask?.outline()
        photoMask = mask
    }
    var photoPaste: PhotoPaste? {
        didSet {
            if oldValue == nil, let photoPaste {
                pasteImagePreview = NSImage(cgImage: photoPaste.image, size: photoPaste.imageSize)
            } else if photoPaste == nil {
                pasteImagePreview = nil
                pasteDrag = nil
            }
            updateSelectionAnimation()
        }
    }
    private(set) var pasteImagePreview: NSImage?
    private var pasteDrag: (PhotoPlacement.Handle, CGPoint, PhotoPlacement)?
    private var regionStart: NSPoint?
    private var dragPans = false
    private var selectionTimer: Timer?
    private var dashPhase: CGFloat = 0

    deinit { selectionTimer?.invalidate() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateSelectionAnimation()
    }

    private func updateSelectionAnimation() {
        needsDisplay = true
        guard window != nil, region != nil || photoPaste != nil || photoMask != nil else {
            selectionTimer?.invalidate()
            selectionTimer = nil
            dashPhase = 0
            return
        }
        guard selectionTimer == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                guard self.dashPhase != 0 else { return }
                self.dashPhase = 0
            } else {
                self.dashPhase = (self.dashPhase + 1).truncatingRemainder(dividingBy: 8)
            }
            self.needsDisplay = true
        }
        selectionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func drawSelectionOutline(_ outline: NSBezierPath) {
        NSColor.black.setStroke()
        outline.lineWidth = 2
        outline.stroke()
        NSColor.white.setStroke()
        outline.setLineDash([4, 4], count: 2, phase: dashPhase)
        outline.stroke()
    }

    func clearPhotoRegion() {
        regionStart = nil
        region = nil
        photoMask = nil
        maskOutline = nil
    }

    var imageFrame: CGRect {
        guard let image else { return .zero }
        let size = fittedMediaSize(image.size, in: bounds, zoom: zoom)
        return CGRect(x: bounds.midX - size.width / 2 + pan.x, y: bounds.midY - size.height / 2 + pan.y,
                      width: size.width, height: size.height)
    }

    var contextProvider: (() -> NSMenu?)?
    override func menu(for event: NSEvent) -> NSMenu? { contextProvider?() }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        let option = event.modifierFlags.contains(.option)
        if onPhotoToolClick?(point, option) == true {
            dragPans = false
            window?.makeFirstResponder(self)
            return
        }
        dragPans = regionSource == nil || option
        if let paste = photoPaste, !dragPans {
            window?.makeFirstResponder(self)
            if let handle = pasteHandle(at: point, in: paste) {
                let pixel = point.applying(imageToView(paste.source.pixelSize).inverted())
                pasteDrag = (handle, pixel, paste.placement)
            } else {
                onPhotoPasteOutsideClick?()
            }
            return
        }
        if event.clickCount == 2 {
            clearPhotoRegion()
            if zoom > 1 { apply(.fit) }
            else { actualSize(); onViewportChange?() }
            return
        }
        guard !dragPans else { return }
        window?.makeFirstResponder(self)
        clearPhotoRegion()
        if imageFrame.contains(point) { regionStart = point }
    }
    override func mouseDragged(with event: NSEvent) {
        if dragPans || regionSource == nil {
            apply(.pan(CGPoint(x: event.deltaX, y: -event.deltaY)))
        } else if var paste = photoPaste, let (handle, start, placement) = pasteDrag {
            let pixel = convert(event.locationInWindow, from: nil).applying(imageToView(paste.source.pixelSize).inverted())
            paste.placement = placement.changing(handle, from: start, to: pixel,
                                                proportional: event.modifierFlags.contains(.shift))
            photoPaste = paste
        } else if let regionStart {
            region = PhotoRegion(from: regionStart, to: convert(event.locationInWindow, from: nil), in: imageFrame)
        }
    }
    override func mouseUp(with event: NSEvent) {
        if pasteDrag != nil { mouseDragged(with: event); pasteDrag = nil }
        if let regionStart, region != nil {
            region = PhotoRegion(from: regionStart, to: convert(event.locationInWindow, from: nil), in: imageFrame)
        }
        regionStart = nil
    }
    override func scrollWheel(with event: NSEvent) { apply(.scroll(event)) }
    override func magnify(with event: NSEvent) { apply(.zoom(1 + event.magnification)) }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill(); NSBezierPath(rect: bounds).fill()
        guard let image, !imageFrame.isEmpty else { return }
        let frame = imageFrame
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        if drawPhotoTransparency { drawCheckerboard(frame.intersection(dirtyRect), within: frame) }
        image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1)
        if let photoPaste { drawPhotoPaste(photoPaste) }
        else if let region { drawSelectionOutline(NSBezierPath(rect: region.bounds(in: frame))) }
        else if let mask = photoMask, let outline = maskOutline?.copy() as? NSBezierPath {
            let transform = AffineTransform(m11: frame.width / CGFloat(mask.width), m12: 0, m21: 0,
                                            m22: -frame.height / CGFloat(mask.height),
                                            tX: frame.minX, tY: frame.maxY)
            outline.transform(using: transform)
            drawSelectionOutline(outline)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCheckerboard(_ dirty: CGRect, within image: CGRect) {
        guard !dirty.isEmpty else { return }
        let tile = 10.0
        let first = Int(floor((dirty.minX - image.minX) / tile))
        let last = Int(ceil((dirty.maxX - image.minX) / tile))
        let bottom = Int(floor((dirty.minY - image.minY) / tile))
        let top = Int(ceil((dirty.maxY - image.minY) / tile))
        NSColor(white: 0.76, alpha: 1).setFill()
        dirty.fill()
        NSColor(white: 0.58, alpha: 1).setFill()
        for row in bottom..<top {
            for column in first..<last where (row + column).isMultiple(of: 2) {
                CGRect(x: image.minX + Double(column) * tile, y: image.minY + Double(row) * tile,
                       width: tile, height: tile).intersection(dirty).fill()
            }
        }
    }

    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); clampPan(); needsDisplay = true }
}
