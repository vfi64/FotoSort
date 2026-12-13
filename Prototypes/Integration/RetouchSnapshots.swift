import AppKit
import ImageIO

@main struct RetouchSnapshots {
    static func main() {
        do { try run() }
        catch { fputs("EDITING_SNAPSHOTS_FAIL: \(error)\n", stderr); exit(1) }
    }
    static func run() throws {
        func argument(_ key: String) throws -> String {
            guard let index = CommandLine.arguments.firstIndex(of: key), index+1 < CommandLine.arguments.count else {
                throw RetouchError.invalidMask
            }
            return CommandLine.arguments[index+1]
        }
        guard let output = fsSnapshotDirectory() else { throw RetouchError.invalidMask }
        let fixtures = URL(fileURLWithPath: try argument("--fixtures"))
        let model = URL(fileURLWithPath: try argument("--model"))
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        app.appearance = NSAppearance(named: .aqua)
        let portrait = fixtures.appendingPathComponent("redeye-synthetic.png")
        let building = fixtures.appendingPathComponent("perspective-synthetic.png")
        let input = fixtures.appendingPathComponent("object-removal-synthetic.png")
        let originals = try [portrait, building, input].map { try retouchSourceDigest($0) }
        _ = chooseCorrection(portrait, false)
        _ = chooseCorrection(building, true)
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw RetouchError.invalidMask }
        let editor = try RetouchWindow(url: input, image: image, sourceDigest: retouchSourceDigest(input),
            sourceTurns: imageTurns(input), sourceMirror: imageMirror(input), modelURL: model)
        editor.window.appearance = NSAppearance(named: .aqua)
        editor.original.mask.paint(from: CGPoint(x: 0.5, y: 0.18), to: CGPoint(x: 0.5, y: 0.30), radius: 125)
        editor.original.mask.paint(from: CGPoint(x: 0.36, y: 0.12), to: CGPoint(x: 0.56, y: 0.12), radius: 25)
        editor.original.onChange?(); editor.window.makeKeyAndOrderFront(nil)
        editor.renderPreview()
        let deadline = Date().addingTimeInterval(30)
        while editor.preview.displayed == nil && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        guard editor.preview.displayed != nil, fsSnapshot(editor.window, "retouch") else { throw RetouchError.invalidModel }
        editor.window.orderOut(nil)
        for name in ["redeye", "perspective", "retouch"] {
            guard FileManager.default.fileExists(atPath: output.appendingPathComponent(name+".png").path) else { throw RetouchError.invalidMask }
        }
        guard try [portrait, building, input].map({ try retouchSourceDigest($0) }) == originals else { throw RetouchError.sourceChanged }
        print("EDITING_SNAPSHOTS_PASS", fsEnglish ? "en" : "de")
    }
}
