import Foundation

// Linked into the controller; no yearMedia/canonicalExisting implementation copy.
func navigationSelfTest() throws {
    let fm = FileManager.default
    let raw = fm.temporaryDirectory.appendingPathComponent("FotoSort-controller-navigation-" + UUID().uuidString)
    try fm.createDirectory(at: raw, withIntermediateDirectories: true)
    let base = canonicalExisting(raw)!
    defer { try? fm.removeItem(at: base) }
    var count = 0
    func check(_ condition: Bool, _ id: String, _ description: String) throws {
        guard condition else { throw NSError(domain: "NavigationSelfTest", code: 1,
            userInfo: [NSLocalizedDescriptionKey: id + " " + description]) }
        count += 1
        print("PASS: \(id) \(description)")
    }
    let keys = ["x": "AAA-topic", "y": "ZZZ-topic"]
    themePrefs.setVolatileDomain(["keys": keys, "known": ["Retired-topic"]],
                                forName: UserDefaults.argumentDomain)
    themeKeys = keys
    let year = base.appendingPathComponent("2020")
    let day = year.appendingPathComponent("02-06")
    let day2 = year.appendingPathComponent("03-01")
    let topic = year.appendingPathComponent("AAA-topic")
    let empty = year.appendingPathComponent("ZZZ-topic")
    let other = year.appendingPathComponent("Andere-Jahre")
    let retired = year.appendingPathComponent("Retired-topic")
    for folder in [day, day2, topic, empty, other, retired] {
        try fm.createDirectory(at: folder.appendingPathComponent("aussortiert"), withIntermediateDirectories: true)
    }
    let a = day.appendingPathComponent("a.jpg")
    let b = day.appendingPathComponent("aussortiert/b.jpg")
    let c = day2.appendingPathComponent("c.jpg")
    let themed = topic.appendingPathComponent("family.jpg")
    let otherFile = other.appendingPathComponent("foreign-year.jpg")
    let otherRed = other.appendingPathComponent("aussortiert/rejected.jpg")
    let expected = [a, b, c, themed, otherFile, otherRed]
    for file in expected { try Data([1]).write(to: file) }
    let external = base.appendingPathComponent("outside.jpg")
    try Data([2]).write(to: external)
    try fm.createSymbolicLink(at: day.appendingPathComponent("foreign.jpg"), withDestinationURL: external)
    func identities(_ urls: [URL]) -> [String] { urls.map { $0.standardizedFileURL.path } }
    let all = try yearMedia(year)
    try check(all.filter { mediaDay($0).standardizedFileURL.path == day.path || mediaDay($0).standardizedFileURL.path == day2.path }.map { $0.standardizedFileURL.path } == identities([a, b, c]),
              "T12", "annual day list excludes foreign links")
    try check(identities(all).contains(themed.path), "T21", "configured topic loaded")
    try check(all.count == expected.count && Set(identities(all)) == Set(identities(expected)), "T22", "exact common annual list")
    try check(!all.contains { mediaDay($0).standardizedFileURL.path == empty.path }, "T24", "empty topic has no media")
    let restored = day.appendingPathComponent("family.jpg")
    try fm.moveItem(at: themed, to: restored)
    try fm.removeItem(at: topic)
    try fm.createDirectory(at: topic, withIntermediateDirectories: false)
    try fm.moveItem(at: restored, to: themed)
    try check(try identities(yearMedia(year)).contains(themed.path), "T29", "recreated topic loaded")
    let alias = base.appendingPathComponent("alias-year")
    try fm.createSymbolicLink(at: alias, withDestinationURL: year)
    try check(try yearMedia(alias).isEmpty, "T32", "symbolic year excluded")
    let rejectedTopic = topic.appendingPathComponent("aussortiert/topic.jpg")
    try fm.createDirectory(at: rejectedTopic.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([3]).write(to: rejectedTopic)
    try check(try identities(yearMedia(year)).contains(rejectedTopic.path), "C01", "rejected topic media loaded")
    let historical = retired.appendingPathComponent("old.jpg")
    try Data([4]).write(to: historical)
    try check(try identities(yearMedia(year)).contains(historical.path), "C02", "historical topic loaded")
    let unsupported = day.appendingPathComponent("notes.txt")
    try Data([5]).write(to: unsupported)
    try check(try !identities(yearMedia(year)).contains(unsupported.path), "C03", "unsupported extension excluded")
    try check(identities(all).contains(otherFile.path) && identities(all).contains(otherRed.path), "C04", "other years in both states")
    try check(mediaDay(rejectedTopic).path == topic.path, "C05", "rejected topic parent")
    try check(canonicalExisting(alias)?.path == year.path && canonicalExisting(base.appendingPathComponent("missing")) == nil,
              "C06", "canonical alias and missing path")
    let link = year.appendingPathComponent("04-01")
    try fm.createSymbolicLink(at: link, withDestinationURL: day)
    try check(try !yearMedia(year).contains { $0.standardizedFileURL.path.hasPrefix(link.path + "/") }, "C07", "symbolic day excluded")
    try check(themePrefs.dictionary(forKey: "keys") as? [String: String] == keys && knownThemes.contains("Retired-topic"),
              "C08", "isolated configuration")
    try check(try Data(contentsOf: external) == Data([2]) && Data(contentsOf: a) == Data([1]),
              "C09", "synthetic originals unchanged")
    print("NAVIGATION CONTROLLER PASS \(count)")
}
