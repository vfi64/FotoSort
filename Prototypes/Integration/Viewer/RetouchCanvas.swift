import AppKit

final class RetouchCanvas: NSView {
    enum Tool { case object, brush, erase, smudge }
    let source: CGImage
    var displayed: CGImage?
    var mask: RetouchMask { didSet { needsDisplay = true } }
    var tool = Tool.object
    var brushRadius: CGFloat = 24
    var editable = true
    var zoom: CGFloat = 1 { didSet { needsDisplay = true } }
    var pan = CGPoint.zero { didSet { needsDisplay = true } }
    var onObject: ((CGPoint) -> Void)?
    var onStrokeStart: (() -> Void)?
    var onChange: (() -> Void)?
    var onSmudge: ((CGPoint, CGPoint) -> Void)?
    var onStrokeEnd: (() -> Void)?
    var onViewport: (() -> Void)?
    private var lastPoint: CGPoint?
    private var panStart: CGPoint?

    init(_ image: CGImage) throws {
        source = image
        mask = try RetouchMask(width: image.width, height: image.height)
        super.init(frame: NSRect(x: 0, y: 0, width: 480, height: 400))
        wantsLayer = true; layer?.masksToBounds = true
        setAccessibilityLabel(fsText("Retuschebild", "Retouch image"))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    var imageRect: CGRect {
        let scale = min(bounds.width / CGFloat(source.width), bounds.height / CGFloat(source.height)) * zoom
        let size = CGSize(width: CGFloat(source.width) * scale, height: CGFloat(source.height) * scale)
        return CGRect(x: (bounds.width - size.width) / 2 + pan.x * bounds.width,
                      y: (bounds.height - size.height) / 2 + pan.y * bounds.height, width: size.width, height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill(); bounds.fill()
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState(); defer { context.restoreGState() }
        context.clip(to: bounds)
        context.draw(displayed ?? source, in: imageRect)
        if editable, mask.selectedCount > 0, let image = try? mask.image() {
            context.clip(to: imageRect, mask: image)
            context.setFillColor(NSColor.systemRed.withAlphaComponent(0.45).cgColor)
            context.fill(imageRect)
        }
    }
    func normalized(_ point: CGPoint) -> CGPoint {
        CGPoint(x: max(0, min(1, (point.x - imageRect.minX) / imageRect.width)),
                y: max(0, min(1, (point.y - imageRect.minY) / imageRect.height)))
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.option) || !editable {
            if event.clickCount == 2 {
                let fit = fittedMediaSize(CGSize(width: source.width, height: source.height), in: bounds)
                apply(zoom > 1 ? .fit : .zoom(CGFloat(source.width) / max(1, fit.width)))
            } else {
                panStart = point
            }
            return
        }
        guard imageRect.contains(point) else { return }
        let target = normalized(point)
        if tool == .object { onObject?(target); return }
        onStrokeStart?(); lastPoint = target
        if tool == .smudge { onSmudge?(target, target); return }
        mask.paint(from: target, to: target, radius: brushRadius, erase: tool == .erase)
        onChange?()
    }
    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let start = panStart {
            panStart = point
            apply(.pan(CGPoint(x: point.x - start.x, y: point.y - start.y)))
            return
        }
        guard editable, let previous = lastPoint else { return }
        let target = normalized(point)
        if tool == .smudge { onSmudge?(previous, target); lastPoint = target; return }
        mask.paint(from: previous, to: target, radius: brushRadius, erase: tool == .erase)
        lastPoint = target; onChange?()
    }
    override func mouseUp(with event: NSEvent) { if lastPoint != nil { onStrokeEnd?() }; lastPoint = nil; panStart = nil }
    func apply(_ command: ViewportCommand) {
        var offset = CGPoint(x: pan.x * bounds.width, y: pan.y * bounds.height)
        command.apply(zoom: &zoom, offset: &offset, limit: 8)
        // A retouch stroke can reach the edge of an image at fit scale.
        // Keep the existing room to move that edge into the working area.
        let x = offset.x / max(1, bounds.width)
        let y = offset.y / max(1, bounds.height)
        pan = CGPoint(x: min(zoom, max(-zoom, x)), y: min(zoom, max(-zoom, y)))
        onViewport?()
    }
    override func scrollWheel(with event: NSEvent) { apply(.scroll(event)) }
    override func magnify(with event: NSEvent) { apply(.zoom(1 + event.magnification)) }
}
