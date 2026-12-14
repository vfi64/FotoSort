import AppKit

// AppKit opens these windows in a modal loop. Keep the monitor local to that window.
final class DialogKeyboard {
    private let window: NSWindow
    private let actions: [NSButton]
    private let originalDefault: NSButtonCell?
    private weak var keyboardButton: NSButton?
    private weak var fallbackResponder: NSResponder?

    init(window: NSWindow, actions: [NSButton]) {
        self.window = window
        self.actions = actions
        originalDefault = window.defaultButtonCell
    }

    private func controls(in view: NSView) -> [NSControl] {
        guard !view.isHidden else { return [] }
        if let field = view as? NSTextField { return field.isEditable && field.isEnabled ? [field] : [] }
        if let control = view as? NSControl,
           control is NSButton || control is NSSlider || control is NSStepper ||
           control is NSSegmentedControl || control is NSTableView {
            return control.isEnabled ? [control] : []
        }
        return view.subviews.flatMap(controls(in:))
    }

    private func focus(_ control: NSControl) {
        window.makeFirstResponder(control)
        if let button = control as? NSButton, actions.contains(where: { $0 === button }) {
            keyboardButton = button
            fallbackResponder = window.firstResponder === button ? nil : window.firstResponder
            window.defaultButtonCell = button.cell as? NSButtonCell
        } else {
            reset()
        }
    }

    func reset() {
        keyboardButton = nil
        fallbackResponder = nil
        window.defaultButtonCell = originalDefault
    }

    func handle(_ event: NSEvent) -> NSEvent? {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers.isEmpty || (event.keyCode == 48 && modifiers == .shift) else { return event }
        let buttons = actions.filter { $0.isEnabled && !$0.isHiddenOrHasHiddenAncestor }
        guard !buttons.isEmpty else { return event }

        let responder = window.firstResponder
        let actualButton = buttons.first { $0 === responder }
        let selected = (responder === fallbackResponder ? keyboardButton : nil) ?? actualButton
        if selected == nil, keyboardButton != nil { reset() }
        let defaultButton = buttons.first { $0.cell === originalDefault }
            ?? buttons.first { $0.keyEquivalent == "\r" } ?? buttons[0]

        if event.keyCode == 48, let content = window.contentView {
            let inputs = controls(in: content).filter { control in !actions.contains(where: { $0 === control }) }
            let order: [NSControl] = inputs + buttons
            let current = selected ?? order.first { control in
                control === responder || (responder != nil && control.currentEditor() === responder)
            }
            let direction = modifiers.contains(.shift) ? -1 : 1
            if let current, let index = order.firstIndex(where: { $0 === current }) {
                focus(order[(index + direction + order.count) % order.count])
            } else if inputs.isEmpty {
                let index = buttons.firstIndex(where: { $0 === defaultButton }) ?? 0
                focus(buttons[(index + direction + buttons.count) % buttons.count])
            } else {
                focus(direction > 0 ? order[0] : order[order.count - 1])
            }
            return nil
        }

        if (123...126).contains(event.keyCode) {
            // Fields, lists, and sliders retain their own arrow keys.
            let hasInput = window.contentView.map { content in
                controls(in: content).contains { control in
                    !actions.contains(where: { $0 === control }) &&
                        (control === responder || (responder != nil && control.currentEditor() === responder))
                }
            } ?? false
            guard selected != nil || !hasInput else { return event }
            let index = buttons.firstIndex { $0 === (selected ?? defaultButton) } ?? 0
            let direction = event.keyCode == 123 || event.keyCode == 126 ? -1 : 1
            focus(buttons[(index + direction + buttons.count) % buttons.count])
            return nil
        }

        if event.keyCode == 53,
           let cancel = buttons.first(where: { $0.keyEquivalent == "\u{1b}" || ["Abbrechen", "Cancel"].contains($0.title) }) {
            if !event.isARepeat { cancel.performClick(nil) }
            return nil
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            if selected == nil, let editor = responder as? NSTextView, editor.isFieldEditor { return event }
            if !event.isARepeat { (selected ?? defaultButton).performClick(nil) }
            return nil
        }
        return event
    }
}

@discardableResult
func withDialogKeyboard(window: NSWindow, actions: [NSButton],
                        run: () -> NSApplication.ModalResponse) -> NSApplication.ModalResponse {
    let navigation = DialogKeyboard(window: window, actions: actions)
    let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        guard NSApp.modalWindow === window, event.window == nil || event.window === window else { return event }
        return navigation.handle(event)
    }
    defer {
        if let monitor { NSEvent.removeMonitor(monitor) }
        navigation.reset()
    }
    return run()
}

func fotoSortBundleIcon() -> NSImage? {
    if let filename = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String {
        let path = filename as NSString
        let ext = path.pathExtension.isEmpty ? "icns" : path.pathExtension
        if let url = Bundle.main.url(forResource: path.deletingPathExtension, withExtension: ext),
           let icon = NSImage(contentsOf: url) { return icon }
    }
    guard let logo = Bundle.main.url(forResource: "Logo", withExtension: "png") else { return nil }
    return NSImage(contentsOf: logo)
}

@discardableResult
func runDecisionAlert(_ alert: NSAlert) -> NSApplication.ModalResponse {
    if let icon = fotoSortBundleIcon() { alert.icon = icon }
    alert.layout()
    return withDialogKeyboard(window: alert.window, actions: alert.buttons, run: alert.runModal)
}
