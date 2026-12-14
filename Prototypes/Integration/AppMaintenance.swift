import AppKit
#if canImport(Sparkle)
import Sparkle
#endif

final class AppMaintenance: NSObject {
    private static let updateRequest = Notification.Name("local.fotosort.integration.checkForUpdates")
    private weak var controller: Controller?
    private var preparedUninstaller: URL?
#if canImport(Sparkle)
    private lazy var updates = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
#endif

    init(controller: Controller) {
        self.controller = controller
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(updateFromViewer),
            name: Self.updateRequest, object: nil, suspensionBehavior: .drop)
    }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    @objc private func updateFromViewer() { checkForUpdates() }

    func checkForUpdates() {
        guard let controller, !controller.busy, !controller.closing, controller.viewerStarts == 0,
              NSApp.modalWindow == nil, controller.window.attachedSheet == nil else {
            tell(fsText("Bitte zuerst den laufenden Vorgang abschließen.", "Finish the current operation first."))
            return
        }
        NSApp.activate(ignoringOtherApps: true)
#if canImport(Sparkle)
        updates.checkForUpdates(nil)
#else
        NSWorkspace.shared.open(URL(string: "https://github.com/vfi64/FotoSort/releases/latest")!)
#endif
    }

    var hasUninstallRequest: Bool { preparedUninstaller != nil }

    func requestUninstall() {
        guard let controller, !controller.busy, !controller.closing, controller.viewerStarts == 0,
              NSApp.modalWindow == nil, controller.window.attachedSheet == nil else {
            tell(fsText("Bitte zuerst den laufenden Vorgang abschließen.", "Finish the current operation first."))
            return
        }
        let installed = URL(fileURLWithPath: "/Applications/FotoSort.app", isDirectory: true)
        guard Bundle.main.bundleURL.resolvingSymlinksInPath().path == installed.path,
              Bundle.main.bundleIdentifier == "local.fotosort.integration",
              let helper = Bundle.main.url(forAuxiliaryExecutable: "FotoSort Uninstall.app") ??
                           Bundle.main.url(forResource: "FotoSort Uninstall", withExtension: "app"),
              Bundle(url: helper)?.bundleIdentifier == "local.fotosort.uninstaller" else {
            tell(fsText("Für diese Kopie verwende bitte den Deinstaller im DMG.", "Use the uninstaller in the DMG for this copy."))
            return
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("FotoSort-Uninstall-" + UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o700])
            let copy = root.appendingPathComponent(helper.lastPathComponent)
            try FileManager.default.copyItem(at: helper, to: copy)
            guard let executable = Bundle(url: copy)?.executableURL,
                  FileManager.default.isExecutableFile(atPath: executable.path) else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            preparedUninstaller = executable
            NSApp.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: root)
            tell(fsText("Deinstaller konnte nicht vorbereitet werden.", "Could not prepare the uninstaller."), detail: error.localizedDescription)
        }
    }

    func cancelUninstall() {
        guard let executable = preparedUninstaller else { return }
        preparedUninstaller = nil
        let staging = executable.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        try? FileManager.default.removeItem(at: staging)
    }

    func launchPreparedUninstaller() {
        guard let executable = preparedUninstaller else { return }
        let process = Process()
        process.executableURL = executable
        do { try process.run() }
        catch { tell(fsText("Deinstaller konnte nicht gestartet werden.", "Could not start the uninstaller."), detail: error.localizedDescription) }
    }

    private func tell(_ message: String, detail: String = "") {
        guard NSApp.modalWindow == nil else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        _ = fsReadableAlert(alert)
    }
}

extension Controller {
    @objc func checkForUpdates(_ sender: Any?) { maintenance.checkForUpdates() }
    @objc func requestUninstall(_ sender: Any?) { maintenance.requestUninstall() }
}
