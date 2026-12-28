import AppKit

enum CorrectionComparisonMode: Int {
    case sideBySide, split
    static let key = "CorrectionComparisonMode"
    static let maximumPreviewEdge = 2800

    static func saved(in defaults: UserDefaults = .standard) -> Self {
        Self(rawValue: defaults.integer(forKey: key)) ?? .sideBySide
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.key)
    }
}

struct ComparisonSplit {
    var fraction: CGFloat = 0.5

    static func visibleImage(_ image: CGRect, in bounds: CGRect) -> CGRect {
        image.intersection(bounds)
    }

    func x(in visible: CGRect) -> CGFloat {
        visible.minX + fraction * visible.width
    }

    mutating func move(to x: CGFloat, in visible: CGRect) {
        guard visible.width > 0 else { return }
        fraction = min(1, max(0, (x - visible.minX) / visible.width))
    }

    func hits(_ point: CGPoint, in visible: CGRect) -> Bool {
        !visible.isEmpty && point.y >= visible.minY && point.y <= visible.maxY &&
        abs(point.x - x(in: visible)) <= 8
    }

    func draw(before: CGImage, after: CGImage, frame: CGRect, bounds: CGRect, in context: CGContext,
              labels: (String, String)) {
        let visible = Self.visibleImage(frame, in: bounds)
        guard !visible.isEmpty else { return }
        let line = x(in: visible)
        context.saveGState()
        context.clip(to: CGRect(x: line, y: visible.minY, width: visible.maxX - line, height: visible.height))
        context.draw(after, in: frame)
        context.restoreGState()
        context.saveGState()
        context.clip(to: CGRect(x: visible.minX, y: visible.minY, width: line - visible.minX, height: visible.height))
        context.draw(before, in: frame)
        context.restoreGState()
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: visible)
        let grip = CGRect(x: line - 5, y: visible.midY - 5, width: 10, height: 10)
        for (color, width) in [(NSColor.black, CGFloat(3)), (.white, 1)] {
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(width)
            context.move(to: CGPoint(x: line, y: visible.minY))
            context.addLine(to: CGPoint(x: line, y: visible.maxY))
            context.strokePath()
        }
        context.setFillColor(NSColor.white.cgColor)
        context.fillEllipse(in: grip)
        context.setStrokeColor(NSColor.black.cgColor)
        context.strokeEllipse(in: grip)
        let style: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white, .backgroundColor: NSColor.black.withAlphaComponent(0.7)
        ]
        let right = labels.1 as NSString
        (labels.0 as NSString).draw(at: CGPoint(x: visible.minX + 8, y: visible.maxY - 22), withAttributes: style)
        right.draw(at: CGPoint(x: visible.maxX - 8 - right.size(withAttributes: style).width,
                               y: visible.maxY - 22), withAttributes: style)
    }

    static func transferPan(_ pan: CGPoint, fitFrom: CGSize, boundsFrom: CGSize,
                            fitTo: CGSize, boundsTo: CGSize) -> CGPoint {
        guard fitFrom.width > 0, fitFrom.height > 0, boundsTo.width > 0, boundsTo.height > 0 else { return pan }
        return CGPoint(x: pan.x * boundsFrom.width / fitFrom.width * fitTo.width / boundsTo.width,
                       y: pan.y * boundsFrom.height / fitFrom.height * fitTo.height / boundsTo.height)
    }
}
