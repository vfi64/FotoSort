import Foundation
import Darwin

enum WorkingNameError: LocalizedError {
    case invalid, occupied, busy, recovery

    var errorDescription: String? {
        switch self {
        case .invalid: return fsText("Ungültiger oder reservierter Name.", "Invalid or reserved name.")
        case .occupied: return fsText("Diesen Namen gibt es hier bereits.", "This name already exists here.")
        case .busy: return fsText("Der Arbeitsordner ist gerade gesperrt.", "The working folder is locked.")
        case .recovery: return fsText("Der alte Name konnte nicht wiederhergestellt werden.", "The previous name could not be restored.")
        }
    }
}

func workingName(_ input: String, prefix: String = "", suffix: String = "", acceptsEmpty: Bool = false) throws -> String {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    guard !name.isEmpty || acceptsEmpty,
          !name.hasPrefix("."), !name.contains("/"), !name.contains(":"),
          !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
          (prefix + name + suffix).utf8.count <= 255 else { throw WorkingNameError.invalid }
    return name
}

func workingNameAvailable(from: URL, to: URL) -> Bool {
    var target = stat(), source = stat()
    if lstat(to.path, &target) != 0 { return errno == ENOENT }
    return workNameKey(from.lastPathComponent) == workNameKey(to.lastPathComponent)
        && lstat(from.path, &source) == 0 && target.st_dev == source.st_dev && target.st_ino == source.st_ino
}

/// Move a verified working entry without overwriting. APFS may resolve the new spelling to the old entry.
func renameWorkingEntry(_ from: URL, to: URL) throws {
    guard from.path != to.path else { return }
    guard workingNameAvailable(from: from, to: to) else { throw WorkingNameError.occupied }
    func exclusive(_ source: URL, _ destination: URL) throws {
        if renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) != 0 {
            if errno == EEXIST { throw WorkingNameError.occupied }
            throw FolderMoveError.changed
        }
    }
    var disk = stat()
    if lstat(to.path, &disk) != 0 {
        try exclusive(from, to)
    } else {
        let intermediate = from.deletingLastPathComponent().appendingPathComponent(".fotosort-rename-" + UUID().uuidString)
        try exclusive(from, intermediate)
        do { try exclusive(intermediate, to) }
        catch {
            do { try exclusive(intermediate, from) }
            catch { throw WorkingNameError.recovery }
            throw error
        }
    }
}

func rebaseWorkingProjectPaths(_ project: inout PhotoYearProject, using renames: [(URL, URL)], year: URL) {
    let pairs = renames.compactMap { from, to -> (String, String)? in
        guard let old = PhotoYearProject.relativePath(from, in: year),
              let new = PhotoYearProject.relativePath(to, in: year) else { return nil }
        return (old, new)
    }
    func rebase(_ path: String) -> String {
        guard let (old, new) = pairs.first(where: { path == $0.0 || path.hasPrefix($0.0 + "/") }) else { return path }
        return new + path.dropFirst(old.count)
    }
    if var reviews = project.reviews {
        let changed = reviews.filter { rebase($0.key) != $0.key }
        for path in changed.keys { reviews.removeValue(forKey: path) }
        for (path, backup) in changed { reviews[rebase(path)] = backup }
        project.reviews = reviews
    }
    project.lastMedia = project.lastMedia.map(rebase)
    project.manualDays = project.manualDays.map { Set($0.map(rebase)) }
    project.locked = Set(project.locked.map(rebase))
    project.previousLocks = Set(project.previousLocks.map(rebase))
}
