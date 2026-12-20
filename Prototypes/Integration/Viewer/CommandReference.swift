import AppKit

struct CommandReference: Decodable {
    struct Group: Decodable {
        let id: String
        let de: String
        let en: String
        let tab: String
    }

    struct Command: Decodable {
        let id: String
        let group: String
        let keys_de: String
        let keys_en: String
        let de: String
        let en: String
        let binding: [String]
        let handlers: [String: String]?
        let menu_actions: [String: String]?
    }

    let groups: [Group]
    let commands: [Command]

    static let bundled = try? load(from: .main)

    static func load(from bundle: Bundle) throws -> Self {
        guard let url = bundle.url(forResource: "commands", withExtension: "json") else {
            throw editOutputError("Befehlsübersicht fehlt.", "Command reference is missing.")
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    static func label(_ markup: String) -> String {
        markup.replacingOccurrences(of: "<br>", with: " · ")
            .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }

    func verify(viewerMenu: NSMenu) throws {
        func require<T: Equatable>(_ actual: T, _ expected: T, _ context: String) throws {
            guard actual == expected else {
                let reason = "\(context) differs from commands.json. App: \(actual) · Reference: \(expected)"
                throw editOutputError(reason, reason)
            }
        }

        var plain: [String: String] = [:]
        var shifted: [String: String] = [:]
        var finder: [String: String] = [:]
        var menus = Set<String>()
        for command in commands {
            for binding in command.binding {
                if binding.hasPrefix("plain:") {
                    let key = String(binding.dropFirst(6))
                    guard plain.updateValue(command.handlers?[key] ?? command.id, forKey: key) == nil else {
                        throw editOutputError("Doppeltes Kürzel: " + key, "Duplicate shortcut: " + key)
                    }
                } else if binding.hasPrefix("plain-shift:") {
                    let key = String(binding.dropFirst("plain-shift:".count))
                    guard shifted.updateValue(command.handlers?[binding] ?? command.id, forKey: key) == nil else {
                        throw editOutputError("Doppeltes Umschaltkürzel: " + key, "Duplicate Shift shortcut: " + key)
                    }
                } else if binding.hasPrefix("finder:") {
                    let key = String(binding.dropFirst(7))
                    finder[key] = command.handlers?[key] ?? key
                } else if binding.hasPrefix("menu:") {
                    let key = String(binding.dropFirst(5))
                    guard let action = command.menu_actions?[key], menus.insert(key + "=" + action).inserted else {
                        throw editOutputError("Ungültiges Menükürzel: " + key, "Invalid menu shortcut: " + key)
                    }
                }
            }
        }
        try require(Viewer.plainShortcuts, plain, "Plain shortcuts")
        try require(Viewer.shiftedShortcuts, shifted, "Shift shortcuts")
        try require(Viewer.finderBindings, finder, "Finder shortcuts")

        func shortcuts(_ menu: NSMenu) -> [String] {
            menu.items.flatMap { item -> [String] in
                if let submenu = item.submenu { return shortcuts(submenu) }
                guard !item.keyEquivalent.isEmpty, let action = item.action else { return [] }
                var flags: [String] = []
                let modifiers = item.keyEquivalentModifierMask
                if modifiers.contains(.control) { flags.append("ctrl") }
                if modifiers.contains(.option) { flags.append("opt") }
                if modifiers.contains(.shift) || item.keyEquivalent != item.keyEquivalent.lowercased() { flags.append("shift") }
                if modifiers.contains(.command) { flags.append("cmd") }
                let keys = ["\r": "return", "\u{7f}": "backspace", "\u{8}": "backspace"]
                let key = keys[item.keyEquivalent] ?? item.keyEquivalent.lowercased()
                let shortcut = flags.isEmpty ? key : flags.joined(separator: "-") + ":" + key
                var identity = NSStringFromSelector(action)
                if let argument = item.representedObject as? String {
                    identity += "/" + argument
                } else if action == #selector(Viewer.selectReviewFilter(_:)) || action == #selector(Viewer.trashMenuAction(_:)) {
                    identity += "/\(item.tag)"
                }
                return [shortcut + "=" + identity]
            }
        }
        let actualMenus = Set(shortcuts(viewerMenu))
        let missing = menus.subtracting(actualMenus).sorted()
        let added = actualMenus.subtracting(menus).sorted()
        guard missing.isEmpty, added.isEmpty else {
            let reason = "Viewer menu shortcuts differ from commands.json. Missing: \(missing) · Added: \(added)"
            throw editOutputError(reason, reason)
        }
    }
}

func commandReferenceSelfTest() throws {
    _ = NSApplication.shared
    let catalog = try CommandReference.load(from: .main)
    let viewer = Viewer([])
    viewer.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    guard let menu = NSApp.mainMenu else { throw editOutputError("Viewer menu missing", "Viewer menu missing") }
    try catalog.verify(viewerMenu: menu)
    guard menu.items.flatMap({ $0.submenu?.items ?? [] }).contains(where: {
        $0.action == #selector(Viewer.openCommandReference(_:))
    }) else { throw editOutputError("Befehlsübersicht fehlt im Hilfemenü.", "Help menu lacks the command reference.") }
    viewer.window.orderOut(nil)
    viewer.panel.orderOut(nil)
    print("COMMAND REFERENCE SELFTEST PASS")
}
