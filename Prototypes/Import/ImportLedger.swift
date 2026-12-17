/// The working files and the journal answer different questions. A working
/// file can be edited or removed while its completed import remains known.
struct ImportLedger {
    enum Status {
        case new
        case present
        case previouslyImported
    }

    private var present = Set<String>()
    private var completed = Set<String>()

    mutating func recordPresent(_ hash: String) {
        present.insert(hash)
    }

    mutating func addCompleted(_ hashes: Set<String>) {
        completed.formUnion(hashes)
    }

    func status(of hash: String) -> Status {
        if present.contains(hash) { return .present }
        if completed.contains(hash) { return .previouslyImported }
        return .new
    }
}
