import Darwin
import Foundation

func mayMoveBetweenWorkingAreas(_ from: URL, _ to: URL, year: URL) -> Bool {
    if comparisonPath(to) == comparisonPath(year) {
        return captureDayFolder(from, in: year).map(comparisonPath) == comparisonPath(from) &&
            comparisonPath(from.deletingLastPathComponent()) != comparisonPath(year)
    }
    guard let fromName = workingArea(from, in: year)?.lastPathComponent,
          let toName = workingArea(to, in: year)?.lastPathComponent else { return false }
    let dedicated: Set<String> = ["Andere-Jahre", "Datum_unbekannt"]
    return fromName == toName || (!dedicated.contains(fromName) && !dedicated.contains(toName))
}

func makeYearFolder(_ input: String, in year: URL, themes: Set<String>) throws -> URL {
    let name = try workingName(input)
    guard isNamedYearFolder(name), validThemeName(name) else { throw WorkingNameError.invalid }
    guard !themes.contains(where: { workNameKey($0) == workNameKey(name) }) else { throw WorkingNameError.occupied }
    let folder = year.appendingPathComponent(name, isDirectory: true)
    guard mkdir(folder.path, 0o755) == 0 else {
        let code = errno
        if code == EEXIST {
            throw WorkingNameError.occupied
        }
        throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }
    return folder
}

enum FolderConflictDecision { case replace, keepBoth }

enum FolderMoveError: LocalizedError {
    case unsafe, changed, incomplete(URL), invalid(String)

    var errorDescription: String? {
        switch self {
        case .unsafe: return fsText("Ordnerzug außerhalb eines sicheren Arbeitsbereichs oder ungültiges Ziel.", "The folder move leaves a safe workspace or has an invalid destination.")
        case .changed: return fsText("Dateien oder Ordner wurden zwischenzeitlich geändert. Der Vorgang wurde gestoppt.", "Files or folders have changed. The operation has been stopped.")
        case .incomplete(let backup): return fsText("Der Vorgang konnte nicht vollständig zurückgesetzt werden. Sicherung: ", "The move could not be fully rolled back. Backup: ") + backup.path
        case .invalid(let message): return message
        }
    }
}

struct FolderEntry: Equatable {
    let url: URL
    let directory: Bool
    let volume: NSNumber?
    private(set) var inode: NSNumber?
    private(set) var size: NSNumber?
    private(set) var modified: Date?

    init(_ url: URL) throws {
        guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path else { throw FolderMoveError.unsafe }
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let kind = attrs[.type] as? FileAttributeType
        directory = kind == .typeDirectory
        guard directory || (kind == .typeRegular && (attrs[.referenceCount] as? NSNumber)?.intValue == 1) else { throw FolderMoveError.unsafe }
        self.url = url
        volume = attrs[.systemNumber] as? NSNumber
        inode = attrs[.systemFileNumber] as? NSNumber
        size = directory ? nil : attrs[.size] as? NSNumber
        modified = directory ? nil : attrs[.modificationDate] as? Date
    }

    func rebinding(_ old: FolderEntry, to new: FolderEntry) -> Self {
        guard directory == old.directory, directory == new.directory, let volume, let inode,
              volume == old.volume, volume == new.volume, inode == old.inode,
              size == old.size, modified == old.modified else { return self }
        var result = self
        result.inode = new.inode
        result.size = new.size
        result.modified = new.modified
        return result
    }
}

final class FolderMove {
    private typealias Step = (from: URL, to: URL, empty: Bool)
    let replacements: [URL: URL]
    let overwritten: Set<URL>
    let destination: URL
    let source: URL
    let copies: Bool
    var prepareDuplicateFile: ((URL, URL) throws -> Void)?

    private let backup: URL
    private var copyStage: URL { backup.appendingPathComponent("copy", isDirectory: true) }
    private let targetParent: URL
    private let steps: [Step]
    private var before: [FolderEntry]
    private var after: [FolderEntry]?
    private var keepBackup = false
    private var ownsBackup = false

    private init(source: URL, destination: URL, targetParent: URL, backup: URL, copies: Bool, steps: [Step], before: [FolderEntry], replacements: [URL: URL], overwritten: Set<URL>) {
        self.source = source; self.destination = destination; self.targetParent = targetParent; self.backup = backup
        self.copies = copies; self.steps = steps; self.before = before; self.replacements = replacements; self.overwritten = overwritten
    }

    deinit {
        if ownsBackup && !keepBackup && isWorkingDirectory(backup) {
            // Every entry here came from an explicitly confirmed workspace move.
            try? FileManager.default.removeItem(at: backup)
        }
    }

    private static func children(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: []).sorted { $0.path < $1.path }
    }

    private static func snapshot(_ url: URL) throws -> [FolderEntry] {
        let item = try FolderEntry(url)
        guard item.directory else { return [item] }
        return try [item] + children(url).flatMap(snapshot)
    }

    static func prepare(_ source: URL, into parent: URL, year: URL, copies: Bool = false,
                        duplicateName: String? = nil, checkFile: (URL) throws -> Void,
                        resolve: (URL, URL) -> FolderConflictDecision?) throws -> FolderMove? {
        let fm = FileManager.default
        let sameParent = comparisonPath(source.deletingLastPathComponent()) == comparisonPath(parent)
        let destinationName = try duplicateName.map { try workingName($0) } ?? source.lastPathComponent
        if duplicateName != nil {
            guard copies, sameParent, dateKey(destinationName, year: year.lastPathComponent) != nil,
                  source.lastPathComponent.prefix(5) == destinationName.prefix(5),
                  captureDayFolder(source, in: year).map(comparisonPath) == comparisonPath(source) else {
                throw FolderMoveError.unsafe
            }
        } else {
            guard !sameParent, mayMoveBetweenWorkingAreas(source, parent, year: year) else { throw FolderMoveError.unsafe }
        }
        guard source.path != parent.path, !parent.path.hasPrefix(source.path + "/"),
              source.lastPathComponent.lowercased() != "aussortiert", parent.lastPathComponent.lowercased() != "aussortiert",
              isWorkingDirectory(source), isWorkingDirectory(parent), isWorkingDirectory(year) else { throw FolderMoveError.unsafe }
        let sourceScan = try snapshot(source)
        let parentEntry = try FolderEntry(parent)
        let yearEntry = try FolderEntry(year)
        guard sourceScan.allSatisfy({ $0.volume == yearEntry.volume }), parentEntry.volume == yearEntry.volume else { throw FolderMoveError.unsafe }
        for entry in sourceScan where !entry.directory { try checkFile(entry.url) }
        let caseSensitive = (try? parent.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames ?? false
        func key(_ name: String) -> String {
            let normalized = name.precomposedStringWithCanonicalMapping
            return caseSensitive ? normalized : normalized.lowercased()
        }
        let rootEntries = try children(parent)
        let occupied = rootEntries.first { key($0.lastPathComponent) == key(destinationName) }
        if duplicateName != nil, occupied != nil { throw WorkingNameError.occupied }
        let dest = occupied ?? parent.appendingPathComponent(destinationName, isDirectory: true)
        guard dest.path != source.path, !dest.path.hasPrefix(source.path + "/"), !source.path.hasPrefix(dest.path + "/") else { throw FolderMoveError.unsafe }
        let targetScan = try occupied.map(snapshot) ?? []
        guard targetScan.allSatisfy({ $0.volume == yearEntry.volume }) else { throw FolderMoveError.unsafe }
        let backup = year.appendingPathComponent(".fotosort-folder-move-" + UUID().uuidString)
        let copyRoot = backup.appendingPathComponent("copy", isDirectory: true)
        var steps: [Step] = []
        var files: [URL: URL] = [:]
        var overwritten: Set<URL> = []
        func stage(_ url: URL, empty: Bool) {
            steps.append((url, backup.appendingPathComponent(String(steps.count)), empty))
        }
        let sourcePath = comparisonPath(source)
        func addMove(_ from: FolderEntry, _ to: URL) {
            let fromPath = comparisonPath(from.url)
            let suffix = fromPath.dropFirst(sourcePath.count).split(separator: "/").map(String.init)
            let input = copies ? suffix.reduce(copyRoot) { $0.appendingPathComponent($1) } : from.url
            steps.append((input, to, false))
            if from.directory {
                let prefix = fromPath + "/"
                for file in sourceScan where !file.directory {
                    let path = comparisonPath(file.url)
                    if path.hasPrefix(prefix) {
                        files[file.url] = to.appendingPathComponent(String(path.dropFirst(prefix.count)))
                    }
                }
            } else { files[from.url] = to }
        }
        func merge(_ from: URL, _ to: URL) throws -> Bool {
            let entries = try children(to)
            var byName = try Dictionary(entries.map { (key($0.lastPathComponent), $0) }, uniquingKeysWith: { _, _ in throw FolderMoveError.unsafe })
            let incoming = try children(from)
            let incomingNames = Set(incoming.map { key($0.lastPathComponent) })
            for url in incoming {
                let item = try FolderEntry(url)
                let name = key(url.lastPathComponent)
                if let existing = byName[name] {
                    let other = try FolderEntry(existing)
                    guard item.directory == other.directory else {
                        throw FolderMoveError.invalid(fsText("Datei und Ordner haben denselben Namen: ", "A file and a folder have the same name: ") + url.lastPathComponent)
                    }
                    if item.directory {
                        guard try merge(url, existing) else { return false }
                    } else {
                        guard let decision = resolve(url, existing) else { return false }
                        switch decision {
                        case .replace:
                            stage(existing, empty: false); overwritten.insert(existing); addMove(item, existing)
                        case .keepBoth:
                            var counter = 1
                            var candidate = themeCandidate(url, to, counter)
                            while byName[key(candidate.lastPathComponent)] != nil || incomingNames.contains(key(candidate.lastPathComponent)) || fm.fileExists(atPath: candidate.path) {
                                counter += 1; candidate = themeCandidate(url, to, counter)
                            }
                            byName[key(candidate.lastPathComponent)] = candidate
                            addMove(item, candidate)
                        }
                    }
                } else {
                    let destination = to.appendingPathComponent(url.lastPathComponent)
                    byName[name] = destination
                    addMove(item, destination)
                }
            }
            if !copies { stage(from, empty: true) }
            return true
        }
        if occupied != nil {
            guard targetScan.first?.directory == true else { throw FolderMoveError.invalid(fsText("Am Ordnerziel liegt bereits eine Datei.", "A file already occupies the destination folder name.")) }
            guard try merge(source, dest) else { return nil }
        } else { addMove(sourceScan[0], dest) }
        return FolderMove(source: source, destination: dest, targetParent: parent, backup: backup, copies: copies, steps: steps,
                          before: [parentEntry] + sourceScan + targetScan, replacements: files, overwritten: overwritten)
    }

    private func current(_ urls: [URL]) throws -> [FolderEntry] {
        try [FolderEntry(targetParent)] + urls.flatMap { url in
            FileManager.default.fileExists(atPath: url.path) ? try Self.snapshot(url) : []
        }
    }

    private func rename(_ step: Step) throws {
        let from = step.from, to = step.to
        guard isWorkingDirectory(from.deletingLastPathComponent()), isWorkingDirectory(to.deletingLastPathComponent()) else { throw FolderMoveError.changed }
        _ = try FolderEntry(from)
        if step.empty, !(try Self.children(from)).isEmpty { throw FolderMoveError.changed }
        guard renamex_np(from.path, to.path, UInt32(RENAME_EXCL)) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    private func run(_ changes: [Step], record: () throws -> Void = {}) throws {
        var done: [Step] = []
        do {
            for step in changes { try rename(step); done.append(step) }
            try record()
        } catch {
            do { for step in done.reversed() { try rename((step.to, step.from, false)) } }
            catch { keepBackup = true; throw FolderMoveError.incomplete(backup) }
            throw error
        }
    }

    func rebindReplacement(_ old: FolderEntry, to new: FolderEntry) {
        before = before.map { $0.rebinding(old, to: new) }
        after = after?.map { $0.rebinding(old, to: new) }
    }

    func verify(_ reverse: Bool) throws {
        if reverse {
            guard let after, try current([source, destination, backup]) == after else { throw FolderMoveError.changed }
        } else {
            guard after == nil, try current([source, destination]) == before else { throw FolderMoveError.changed }
        }
    }

    func preserveBackup() -> URL {
        keepBackup = true
        return backup
    }

    func apply() throws {
        try verify(false)
        if !ownsBackup {
            try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            ownsBackup = true
        }
        guard isWorkingDirectory(backup), try Self.children(backup).isEmpty else { throw FolderMoveError.changed }
        do {
            if copies {
                try FileManager.default.copyItem(at: source, to: copyStage)
                if let prepareDuplicateFile {
                    for url in replacements.keys {
                        guard let relative = PhotoYearProject.relativePath(url, in: source) else { throw FolderMoveError.unsafe }
                        try prepareDuplicateFile(url, copyStage.appendingPathComponent(relative))
                    }
                }
                guard try current([source, destination]) == before else { throw FolderMoveError.changed }
            }
            try run(steps) { self.after = try self.current([self.source, self.destination, self.backup]) }
        } catch {
            if copies && !keepBackup && isWorkingDirectory(copyStage) { try? FileManager.default.removeItem(at: copyStage) }
            throw error
        }
    }

    func undo() throws {
        try verify(true)
        try run(steps.reversed().map { ($0.to, $0.from, false) })
        self.after = nil
        if copies { try? FileManager.default.removeItem(at: copyStage) }
    }
}


struct FolderMoveBatch {
    let moves: [FolderMove]

    init(_ moves: [FolderMove]) throws {
        let paths = moves.flatMap { [comparisonPath($0.source), comparisonPath($0.destination)] }.sorted()
        guard !moves.isEmpty else { throw FolderMoveError.unsafe }
        for (index, path) in paths.enumerated() where paths.dropFirst(index + 1).contains(where: {
            $0 == path || $0.hasPrefix(path + "/")
        }) { throw FolderMoveError.unsafe }
        self.moves = moves
    }

    func execute(reverse: Bool) throws {
        let ordered = reverse ? Array(moves.reversed()) : moves
        for move in ordered { try move.verify(reverse) }
        var finished = [FolderMove]()
        do {
            for move in ordered {
                if reverse { try move.undo() } else { try move.apply() }
                finished.append(move)
            }
        } catch {
            var unresolved = [URL]()
            for move in finished.reversed() {
                do {
                    if reverse { try move.apply() } else { try move.undo() }
                } catch { unresolved.append(move.preserveBackup()) }
            }
            if !unresolved.isEmpty {
                throw FolderMoveError.invalid(fsText("Rücksetzen unvollständig. Sicherungen", "Rollback incomplete. Backups") +
                    "\n" + unresolved.map(\.path).joined(separator: "\n") + "\n" + error.localizedDescription)
            }
            throw error
        }
    }
}
