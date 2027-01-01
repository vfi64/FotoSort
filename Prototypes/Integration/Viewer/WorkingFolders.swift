import Foundation

func workingRootsOverlap(_ first: URL, _ second: URL) -> Bool {
    let a = first.standardizedFileURL.pathComponents
    let b = second.standardizedFileURL.pathComponents
    return a.starts(with: b) || b.starts(with: a)
}

// A disconnected archive still has a protected location. Resolve its nearest
// existing directory so a symlink in the surviving path cannot hide overlap.
func workingArchiveLocation(_ archive: URL) -> (url: URL, available: Bool)? {
    var directory = archive.standardizedFileURL
    var missing: [String] = []
    var attributes = stat()
    while lstat(directory.path, &attributes) != 0 {
        guard errno == ENOENT, directory.path != "/" else { return nil }
        missing.append(directory.lastPathComponent)
        directory.deleteLastPathComponent()
    }
    guard (attributes.st_mode & S_IFMT) == S_IFDIR,
          let resolved = realpath(directory.path, nil) else { return nil }
    defer { free(resolved) }
    var location = URL(fileURLWithPath: String(cString: resolved), isDirectory: true).standardizedFileURL
    for component in missing.reversed() {
        location.appendPathComponent(component, isDirectory: true)
    }
    return (location, missing.isEmpty)
}

private func workingPathBelow(_ item: URL, _ folder: URL) -> [String]? {
    func relative(_ parts: [String], _ root: [String]) -> [String]? {
        guard parts.starts(with: root), parts.count > root.count else { return nil }
        let suffix = Array(parts.dropFirst(root.count))
        return suffix.allSatisfy { !$0.hasPrefix(".") } ? suffix : nil
    }
    // Foundation can standardize an existing /private/var path differently from a missing child.
    return relative(item.pathComponents, folder.pathComponents)
        ?? relative(item.standardizedFileURL.pathComponents, folder.standardizedFileURL.pathComponents)
}

// A work area keeps its established day or theme directory at the root of the year.
func workingArea(_ item: URL, in year: URL) -> URL? {
    guard let name = workingPathBelow(item, year)?.first else { return nil }
    return year.appendingPathComponent(name, isDirectory: true)
}

enum YearFolderKind: Equatable {
    case day, period, theme, system
}

func isSystemYearFolder(_ name: String) -> Bool {
    ["andere-jahre", "datum_unbekannt"].contains(name.lowercased())
}

func dateKey(_ name: String, year: String) -> String? {
    let key = String(name.prefix(5))
    guard name.count == 5 || (name.count > 6 && name.dropFirst(5).first == "-"),
          CapturePeriod.validDate(year + "-" + key) else { return nil }
    return key
}

func workNameKey(_ name: String) -> String {
    name.precomposedStringWithCanonicalMapping.lowercased()
}

let themeFolderPrefix = "SD-"

func hasThemeFolderPrefix(_ name: String) -> Bool {
    name.prefix(themeFolderPrefix.count).uppercased() == themeFolderPrefix
}

func themeDisplayName(_ physicalName: String) -> String {
    hasThemeFolderPrefix(physicalName) ? String(physicalName.dropFirst(themeFolderPrefix.count)) : physicalName
}

func themeFolder(_ name: String, in year: URL) -> URL {
    year.appendingPathComponent(themeFolderPrefix + name, isDirectory: true)
}

func existingThemeFolders(in year: URL, themes: Set<String>) -> [URL] {
    workDirectories(year).filter { yearFolderKind($0, in: year, themes: themes) == .theme }
}

func hasDayChildren(_ folder: URL, in year: URL) -> Bool {
    workDirectories(folder).contains { dateKey($0.lastPathComponent, year: year.lastPathComponent) != nil }
}

func isNamedYearFolder(_ name: String) -> Bool {
    !name.isEmpty && !name.hasPrefix(".") && !hasThemeFolderPrefix(name) && name.lowercased() != "aussortiert" && !isSystemYearFolder(name) &&
        name.range(of: "^[0-9]{2}-[0-9]{2}($|-)", options: .regularExpression) == nil
}

func importerThemeNames() -> Set<String> {
    let settings = UserDefaults(suiteName: "local.fotosort.themes")
    let defaults = ["Kathrin", "Volker", "Schule", "Haus-und-Garten", "Cartoon", "Wir", "Enkel", "Familie"]
    let active = (settings?.dictionary(forKey: "keys") as? [String: String]).map { Array($0.values) } ?? []
    return Set(defaults + active + (settings?.stringArray(forKey: "known") ?? []))
}

private let legacyPeriodPrefix = "^[0-9]{2}-[0-9]{2}-(?:until|bis)-(?:[0-9]{2}-)?[0-9]{2}-"

func periodTitle(_ folder: URL, days: [String], connector: String = "until") -> String {
    let name = folder.lastPathComponent
    guard let first = days.min(), let last = days.max() else { return name }
    let prefix = name.range(of: legacyPeriodPrefix, options: .regularExpression)
        ?? name.range(of: "^[0-9]{2}-[0-9]{2}-", options: .regularExpression)
    let base = prefix.map { String(name[$0.upperBound...]) } ?? name
    let span = first == last ? first : first + "-" + connector + "-" + last
    return span + "-" + (base.isEmpty ? name : base)
}

func yearFolderKind(_ folder: URL, in year: URL, themes: Set<String>) -> YearFolderKind {
    let name = folder.lastPathComponent
    if isSystemYearFolder(name) { return .system }
    if themes.contains(where: { workNameKey($0) == workNameKey(name) }) { return .theme }
    if hasThemeFolderPrefix(name), !themeDisplayName(name).isEmpty,
       !hasDayChildren(folder, in: year) { return .theme }
    guard dateKey(name, year: year.lastPathComponent) != nil else { return .period }
    if name.range(of: legacyPeriodPrefix, options: .regularExpression) != nil { return .period }
    if name.count > 5 {
        // Old manually named periods can begin with their first day.
        let children = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [], options: .skipsHiddenFiles)) ?? []
        if !children.isEmpty && children.allSatisfy({
            isWorkingDirectory($0) && dateKey($0.lastPathComponent, year: year.lastPathComponent) != nil
        }) { return .period }
    }
    return .day
}

func captureDayFolder(_ item: URL, in year: URL, themes: Set<String> = []) -> URL? {
    guard let area = workingArea(item, in: year) else { return nil }
    switch yearFolderKind(area, in: year, themes: themes) {
    case .day: return area
    case .period:
        guard let day = workingPathBelow(item, area)?.first,
              dateKey(day, year: year.lastPathComponent) != nil else { return nil }
        return area.appendingPathComponent(day, isDirectory: true)
    case .theme, .system: return nil
    }
}

func groupedDayFolders(_ area: URL, in year: URL, themes: Set<String> = []) -> [URL] {
    guard area.deletingLastPathComponent().resolvingSymlinksInPath().path == year.resolvingSymlinksInPath().path,
          yearFolderKind(area, in: year, themes: themes) == .period,
          area.lastPathComponent.lowercased() != "aussortiert" else { return [] }
    return workDirectories(area).filter { dateKey($0.lastPathComponent, year: year.lastPathComponent) != nil }
}

func groupedDayLocations(in year: URL, themes: Set<String> = []) -> [String: [URL]] {
    Dictionary(grouping: workDirectories(year).flatMap { groupedDayFolders($0, in: year, themes: themes) },
               by: { String($0.lastPathComponent.prefix(5)) })
}

func directDayLocations(in year: URL, themes: Set<String> = []) -> [String: [URL]] {
    let days = workDirectories(year).filter { yearFolderKind($0, in: year, themes: themes) == .day }
    return Dictionary(grouping: days, by: { String($0.lastPathComponent.prefix(5)) })
}

func isWorkingDirectory(_ url: URL) -> Bool {
    guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
          let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return false }
    return attrs[.type] as? FileAttributeType == .typeDirectory
}

func workDirectories(_ folder: URL) -> [URL] {
    let children = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [], options: [.skipsHiddenFiles])) ?? []
    return children.filter(isWorkingDirectory)
}

func isRejectedWorkFile(_ url: URL) -> Bool {
    url.deletingLastPathComponent().lastPathComponent == "aussortiert"
}

let workMediaExtensions: Set<String> = ["jpg","jpeg","heic","heif","nef","arw","dng","cr2","cr3","raf","orf","rw2","crw","nrw","sr2","srf","png","gif","webp","psd","mov","mp4","m4v","mpg","pdf","tif","tiff","bmp","mpeg","avi","mkv","webm","wmv","3gp"]
