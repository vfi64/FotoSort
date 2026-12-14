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
        app.appearance = NSAppearance(named: .darkAqua)
        let portrait = fixtures.appendingPathComponent("redeye-synthetic.png")
        let building = fixtures.appendingPathComponent("perspective-synthetic.png")
        let horizon = fixtures.appendingPathComponent("horizon-synthetic.png")
        let input = fixtures.appendingPathComponent("object-removal-synthetic.png")
        let originals = try [portrait, building, horizon, input].map { try retouchSourceDigest($0) }
        _ = chooseCorrection(portrait, false)
        _ = chooseCorrection(building, true)
        _ = chooseCorrection(horizon, false, horizon: true)
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw RetouchError.invalidMask }
        let editor = try RetouchWindow(url: input, image: image, sourceDigest: retouchSourceDigest(input),
            sourceTurns: imageTurns(input), sourceMirror: imageMirror(input), modelURL: model)
        editor.window.appearance = NSAppearance(named: .darkAqua)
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
        guard let coastSource = CGImageSourceCreateWithURL(horizon as CFURL, nil),
              let coast = CGImageSourceCreateImageAtIndex(coastSource, 0, nil) else { throw RetouchError.invalidMask }
        let manual = try SmudgeWindow(url: horizon, image: coast, fullImage: coast,
            sourceDigest: retouchSourceDigest(horizon), sourceTurns: imageTurns(horizon), sourceMirror: imageMirror(horizon))
        manual.window.appearance = NSAppearance(named: .darkAqua)
        // Software capture avoids intermittent empty backing-layer snapshots.
        manual.original.wantsLayer = false
        manual.preview.wantsLayer = false
        // Carry texture from a dark foreground rock into the sand where it is visible at reading size.
        let sliders = manual.window.contentView?.subviews.compactMap { $0 as? NSStackView }.first?
            .arrangedSubviews.compactMap { $0 as? NSStackView }.first?
            .arrangedSubviews.compactMap { $0 as? NSSlider } ?? []
        guard sliders.count == 2 else { throw RetouchError.invalidMask }
        sliders[0].doubleValue = 9
        manual.sizeChanged(sliders[0])
        sliders[1].doubleValue = 86
        manual.strengthChanged(sliders[1])
        manual.beginStroke()
        manual.drag(from: CGPoint(x: 0.16, y: 0.20), to: CGPoint(x: 0.32, y: 0.14))
        manual.endStroke()
        manual.window.makeKeyAndOrderFront(nil);manual.renderPreview()
        let manualDeadline = Date().addingTimeInterval(30)
        while !manual.hasReviewedPreview && Date()<manualDeadline {RunLoop.current.run(until:Date().addingTimeInterval(0.05))}
        guard manual.hasReviewedPreview,fsSnapshot(manual.window,"smudge") else {throw RetouchError.invalidMask}
        manual.window.orderOut(nil)
        for name in ["redeye", "perspective", "horizon", "retouch", "smudge"] {
            guard FileManager.default.fileExists(atPath: output.appendingPathComponent(name+".png").path) else { throw RetouchError.invalidMask }
        }
        guard try [portrait, building, horizon, input].map({ try retouchSourceDigest($0) }) == originals else { throw RetouchError.sourceChanged }
        print("EDITING_SNAPSHOTS_PASS", fsEnglish ? "en" : "de")
    }
}
