import AppKit

// Linked into the viewer: every function under test is the production function.
func navigationSelfTest() throws {
    let fm = FileManager.default
    let raw = fm.temporaryDirectory.appendingPathComponent("FotoSort-navigation-" + UUID().uuidString)
    try fm.createDirectory(at: raw, withIntermediateDirectories: true)
    let base = raw.resolvingSymlinksInPath()
    defer { try? fm.removeItem(at: base) }
    var count = 0
    func check(_ condition: Bool, _ id: String, _ description: String) throws {
        guard condition else { throw NSError(domain: "NavigationSelfTest", code: 1,
            userInfo: [NSLocalizedDescriptionKey: id + " " + description]) }
        count += 1
        print("PASS: \(id) \(description)")
    }
    let keys = ["x": "AAA-topic", "y": "ZZZ-topic"]
    // Volatile argument domain affects this process only; never writes user prefs.
    themePrefs.setVolatileDomain(["keys": keys, "known": ["Retired-topic"]],
                                forName: UserDefaults.argumentDomain)
    themeKeys = keys
    let source = base.appendingPathComponent("source")
    let target = base.appendingPathComponent("target")
    let year = target.appendingPathComponent("2020")
    let day = year.appendingPathComponent("02-06")
    let day2 = year.appendingPathComponent("03-01")
    let red = day.appendingPathComponent("aussortiert")
    let topic = year.appendingPathComponent("AAA-topic")
    let empty = year.appendingPathComponent("ZZZ-topic")
    for folder in [source, red, day2, topic, empty] {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let first = day.appendingPathComponent("a.jpg")
    let second = day.appendingPathComponent("z.jpg")
    let rejected = red.appendingPathComponent("b.jpg")
    let nextDay = day2.appendingPathComponent("c.jpg")
    let themed = topic.appendingPathComponent("family.jpg")
    for file in [first, second, rejected, nextDay, themed] { try Data([1]).write(to: file) }
    try check(safeSightRoot(day, target, source), "T01", "valid sighting root")
    try check(!safeSightRoot(day, target, target), "T02", "archive equals target rejected")
    try check(!safeSightRoot(day, base, source), "T03", "incorrect target ancestry rejected")
    try check(!safeSightRoot(day, source, target), "T04", "unrelated target rejected")
    let link = year.appendingPathComponent("02-07")
    try fm.createSymbolicLink(at: link, withDestinationURL: source)
    try check(!safeSightRoot(link, target, source), "T05", "symbolic day rejected")
    try check(navCommand(126, false, false, false) == "back", "T06a", "up arrow")
    try check(navCommand(125, false, false, false) == "next", "T06b", "down arrow")
    try check(navCommand(49, false, false, false) == "switchState", "T06c", "space")
    try check(navCommand(49, true, false, false) == "switchState", "T07", "shift-space switches state")
    try check(navCommand(125, false, true, false) == "last", "T08", "command-down")
    try check(navCommand(126, false, false, true) == "back10", "T09", "control-up")
    try check(sightState(first) == 1, "T10", "kept state")
    try check(sightState(rejected) == 2, "T11", "rejected state")
    try check(mediaDay(rejected).path == day.path, "T13", "rejected media belongs to day")
    try check(orderedIndices([rejected, second, nextDay], 0) == [0, 1, 2], "T14", "rejected before kept")
    try check(navCommand(123, false, false, false) == nil && navCommand(124, false, false, false) == nil,
              "T15", "unmodified horizontal arrows unused")
    try check(nextBeforeMove([2, 0, 1], 0) == 1, "T16", "previous successor")
    try check(nextBeforeMove([2, 0, 1], 1) == nil, "T17", "end of year")
    try check(nextBeforeMove([2, 0, 1], 2) == 0, "T18", "first successor")
    let before = [first, second, nextDay]
    let successor = nextBeforeMove(orderedIndices(before, 0), 0)
    var after = before
    after[0] = red.appendingPathComponent("a.jpg")
    try check(successor == 1 && orderedIndices(after, 0).contains(1), "T19", "successor survives state move")
    try check(nextBeforeMove(orderedIndices(before, 0), 1) == 2, "T20", "day boundary")
    let paths = [first, rejected, nextDay, themed]
    try check(orderedIndices(paths, 0).last == 3, "T23", "custom topic reachable")
    try check(orderedIndices(paths, 0).last == 3, "T25", "topics after days")
    try check(rmdir(topic.path) != 0, "T26", "nonempty fixture directory retained")
    try check(rmdir(empty.path) == 0, "T27", "empty fixture directory removable")
    let restored = day.appendingPathComponent("family.jpg")
    try fm.moveItem(at: themed, to: restored)
    try check(rmdir(topic.path) == 0, "T28", "fixture directory empty after return move")
    try fm.createDirectory(at: topic, withIntermediateDirectories: false)
    try fm.moveItem(at: restored, to: themed)
    let alias = base.appendingPathComponent("alias-year")
    try fm.createSymbolicLink(at: alias, withDestinationURL: year)
    try check(comparisonPath(alias) == comparisonPath(year), "T30", "canonical alias comparison")
    try check(themeFile(themed, alias), "T31", "topic classification through year alias")
    let mixed = [year.appendingPathComponent("ZZZ-topic/b.jpg"), themed, first,
                 topic.appendingPathComponent("z.jpg"), nextDay]
    let order = orderedIndices(mixed, 0)
    try check(order == [2, 4, 1, 3, 0], "T33", "common tree order")
    try check(nextBeforeMove(order, 4) == 1 && nextBeforeMove(order, 3) == 0, "T34", "forward transitions")
    try check(directoryStep(mixed, order, 4, 1) == 1 && directoryStep(mixed, order, 1, -1) == 4,
              "T35", "day-topic boundary")
    try check(directoryStep(mixed, order, 3, 1) == 0 && directoryStep(mixed, order, 0, -1) == 1,
              "T36", "topic transitions")
    try check(directoryStep(mixed, order, 0, 1) == nil && directoryStep(mixed, order, 2, -1) == nil,
              "T37", "directory bounds")
    try check(themePrefs.dictionary(forKey: "keys") as? [String: String] == keys &&
              knownThemes.contains("Retired-topic"), "V01", "isolated configured and historical topics")
    try check(themeFile(topic.appendingPathComponent("aussortiert/a.jpg"), year), "V02", "rejected topic media")
    try check(!themeFile(first, year) && !themeFile(base.appendingPathComponent("AAA-topic/a.jpg"), year) &&
              !themeFile(target.appendingPathComponent("2021/AAA-topic/a.jpg"), year),
              "V03", "topic ancestry and year limits")
    try check(themeCandidate(first, topic, 0).lastPathComponent == "a.jpg" &&
              themeCandidate(first, topic, 1).lastPathComponent == "a_1.jpg", "V04", "collision names")
    try check(themeCandidate(day.appendingPathComponent("no-extension"), topic, 2).lastPathComponent == "no-extension_2",
              "V05", "extensionless collision name")
    try check(orderedIndices(paths, 1) == [0, 2, 3] && orderedIndices(paths, 2) == [1], "V06", "state filters")
    try check(orderedIndices([], 0).isEmpty && directoryStep([], [], 0, 1) == nil &&
              nextBeforeMove([], 0) == nil, "V07", "empty navigation")
    try check(orderedIndices([year.appendingPathComponent("Retired-topic/a.jpg"), first], 0) == [1, 0],
              "V08", "historical topic order")
    try check(!safeSightRoot(day, target, day) && !safeSightRoot(day, target, base),
              "V09", "nested archives rejected")
    try check(navCommand(123, true, false, false) == "left" && navCommand(124, true, false, false) == "right" &&
              navCommand(126, true, false, false) == "up" && navCommand(125, true, false, false) == "down",
              "V10", "shift navigation")
    try check(navCommand(125, false, false, true) == "forward10" && navCommand(126, false, true, false) == "first" &&
              navCommand(49, false, true, false) == nil && navCommand(49, false, false, true) == nil,
              "V11", "modifier bounds")
    try check(defaultThemes.values.allSatisfy { themeFile(year.appendingPathComponent($0 + "/a.jpg"), year) },
              "V12", "existing default topic recognition")
    print("NAVIGATION VIEWER PASS \(count)")
}
