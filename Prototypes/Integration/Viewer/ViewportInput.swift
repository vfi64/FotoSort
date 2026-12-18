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
