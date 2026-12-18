import AppKit

struct EditorWindowFrame {
    private let key: String
    private let initial: NSRect
    private let defaults: UserDefaults

    init(_ window: NSWindow, kind: String, parent: NSWindow? = nil, defaults: UserDefaults = .standard) {
        key = "EditorFrame." + kind
        self.defaults = defaults
        if let screen = parent?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.minSize = NSSize(width: min(window.minSize.width, frame.width),
                                    height: min(window.minSize.height, frame.height))
            let saved = defaults.string(forKey: key).map(NSRectFromString)
            let accepted = saved.flatMap { candidate -> NSRect? in
                guard candidate.width >= window.minSize.width, candidate.height >= window.minSize.height,
                      NSScreen.screens.contains(where: { $0.visibleFrame.contains(candidate) }) else { return nil }
                return candidate
            }
            window.setFrame(accepted ?? frame, display: false)
        }
        initial = window.frame
    }

    func save(_ window: NSWindow) {
        let frame = window.frame
        guard frame != initial, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) else { return }
        defaults.set(NSStringFromRect(frame), forKey: key)
    }
}
