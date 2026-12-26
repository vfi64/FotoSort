import AppKit
import ImageIO
import UniformTypeIdentifiers
import Darwin

struct EditFileIdentity {
    let value: stat
    init(_ url: URL) throws {
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_mode & S_IFMT == S_IFREG,
              st.st_nlink == 1, url.standardizedFileURL.path == url.resolvingSymlinksInPath().path else { throw editOutputError("Unsichere oder mehrfach verknüpfte Datei", "Unsafe file or multiple hard links") }
        value = st
    }
    func matches(_ url: URL) -> Bool {
        guard let other = try? EditFileIdentity(url) else { return false }
        let b = other.value, a = value
        return a.st_dev == b.st_dev && a.st_ino == b.st_ino && a.st_size == b.st_size && a.st_mtimespec.tv_sec == b.st_mtimespec.tv_sec && a.st_mtimespec.tv_nsec == b.st_mtimespec.tv_nsec && a.st_ctimespec.tv_sec == b.st_ctimespec.tv_sec && a.st_ctimespec.tv_nsec == b.st_ctimespec.tv_nsec
    }
}
func editOutputError(_ de: String, _ en: String) -> NSError {
    NSError(domain: "FotoSort.EditOutput", code: 1, userInfo: [NSLocalizedDescriptionKey: fsText(de,en)])
}
let editableImageTypes: [String: UTType] = ["png": .png, "jpg": .jpeg, "jpeg": .jpeg, "tif": .tiff, "tiff": .tiff, "heic": .heic, "heif": .heic]

struct EditDestination {
    let url: URL
    let existing: EditFileIdentity?
    let replacesSource: Bool
}

// The prepared output stays beside its destination and is committed with one rename.
func commitEditOutput(_ temporary: URL, source: URL, identity: EditFileIdentity, destination: EditDestination) throws {
    guard identity.matches(source), temporary.deletingLastPathComponent().deletingLastPathComponent() == destination.url.deletingLastPathComponent(),
          source.deletingLastPathComponent() == destination.url.deletingLastPathComponent(),
          destination.replacesSource == (source == destination.url) else { throw editOutputError("Quelldatei oder Ziel geändert", "Source or destination changed") }
    if let expected = destination.existing {
        guard expected.matches(destination.url) else { throw editOutputError("Zieldatei wurde inzwischen geändert", "Destination changed since confirmation") }
        if !destination.replacesSource {
            guard expected.value.st_dev != identity.value.st_dev || expected.value.st_ino != identity.value.st_ino else { throw editOutputError("Ziel ist die Quelldatei", "Destination is the source file") }
        }
        guard rename(temporary.path, destination.url.path) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    } else {
        guard renamex_np(temporary.path, destination.url.path, UInt32(RENAME_EXCL)) == 0 else { throw editOutputError("Speichern fehlgeschlagen. Keine vorhandene Datei überschrieben.", "Saving failed. No existing file overwritten.") }
    }
}

func encodedEditImage(_ png: URL, replacing source: URL, to output: URL) throws {
    guard let type = editableImageTypes[source.pathExtension.lowercased()],
          let input = CGImageSourceCreateWithURL(png as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(input, 0, nil),
          let writer = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else { throw editOutputError("Dieses Format kann nur als Kopie gespeichert werden", "This format can only be saved as a copy") }
    var metadata = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any] ?? [:]
    metadata[kCGImageDestinationLossyCompressionQuality] = 1.0
    CGImageDestinationAddImage(writer, image, metadata as CFDictionary)
    guard CGImageDestinationFinalize(writer), let check = CGImageSourceCreateWithURL(output as CFURL,nil), CGImageSourceGetType(check) as String? == type.identifier,
          let decoded = CGImageSourceCreateImageAtIndex(check,0,nil), decoded.width == image.width, decoded.height == image.height else { throw editOutputError("Ausgabebild konnte nicht geprüft werden", "Cannot verify output image") }
}

private final class PhotoCopyNameView: NSView {
    let nameField: NSTextField
    let picker: NSPopUpButton
    let formats: [PhotoCopyFormat]
    let source: URL

    init(suggested: String, formats: [PhotoCopyFormat], source: URL) {
        self.formats = formats
        self.source = source
        nameField = NSTextField(string: suggested)
        picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 130, height: 28))
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 62))
        nameField.frame = NSRect(x: 0, y: 34, width: 400, height: 28)
        picker.addItems(withTitles: formats.map(\.title))
        picker.toolTip = fsText("Dateiformat der Kopie", "File format of the copy")
        picker.setAccessibilityLabel(picker.toolTip)
        picker.target = self
        picker.action = #selector(updateExtension)
        addSubview(nameField)
        addSubview(picker)
    }

    required init?(coder: NSCoder) { nil }

    var fileExtension: String { formats[picker.indexOfSelectedItem].fileExtension(for: source) }

    @objc private func updateExtension() {
        let stem = (nameField.stringValue as NSString).deletingPathExtension
        nameField.stringValue = stem + "." + fileExtension
    }
}

func chooseEditDestination(source: URL, suggested: String, canReplace: Bool, preview: NSView? = nil, note: String? = nil,
                           copyFormats: [PhotoCopyFormat] = [], allowOverwritingCopy: Bool = true) -> EditDestination? {
    let dialog = NSAlert()
    dialog.messageText = fsText("Bearbeitung speichern", "Save edit")
    dialog.informativeText = fsText("Eine Kopie erhält die Arbeitsdatei. Beim Ersetzen wird nur diese Arbeitsdatei geändert.", "A copy keeps the working file. Replacing changes only this working file.")
    if let note { dialog.informativeText += "\n\n" + note }
    dialog.accessoryView = preview
    dialog.addButton(withTitle: fsText("Kopie erstellen …", "Create copy…"))
    dialog.addButton(withTitle: fsText("Abbrechen", "Cancel"))
    let replace = dialog.addButton(withTitle: fsText("Arbeitsdatei ersetzen", "Replace working file"))
    replace.isEnabled = canReplace
    if !canReplace { replace.toolTip = fsText("Für dieses Format bitte eine Kopie erstellen.", "Please create a copy for this format.") }
    let answer = fsReadableAlert(dialog)
    if answer == .alertThirdButtonReturn && canReplace {
        let confirm = NSAlert(); confirm.alertStyle = .warning
        confirm.messageText = fsText("Arbeitsdatei ersetzen?", "Replace working file?")
        confirm.informativeText = source.lastPathComponent + "\n" + fsText("Die bisherige Arbeitsdatei wird ersetzt. Das Originalarchiv bleibt erhalten. Dies lässt sich hier nicht rückgängig machen.", "The previous working file will be replaced. The original archive is preserved. This cannot be undone here.")
        confirm.addButton(withTitle: fsText("Abbrechen", "Cancel")); confirm.addButton(withTitle: fsText("Ersetzen", "Replace"))
        guard fsReadableAlert(confirm) == .alertSecondButtonReturn, let id = try? EditFileIdentity(source) else { return nil }
        return EditDestination(url: source, existing: id, replacesSource: true)
    }
    guard answer == .alertFirstButtonReturn else { return nil }
    // Keep copies in the checked working folder. A name field avoids selecting an archive as the destination.
    let name = NSAlert(); name.messageText = fsText("Kopie erstellen", "Create copy")
    name.informativeText = fsText("Name im aktuellen Arbeitsordner", "Name in the current working folder")
    let formatView = copyFormats.count > 1 ? PhotoCopyNameView(suggested: suggested, formats: copyFormats, source: source) : nil
    let field = formatView?.nameField ?? NSTextField(string: suggested)
    if formatView == nil { field.frame = NSRect(x: 0, y: 0, width: 400, height: 28) }
    name.accessoryView = formatView ?? field
    name.addButton(withTitle: fsText("Speichern", "Save")); name.addButton(withTitle: fsText("Abbrechen", "Cancel"))
    while fsReadableAlert(name) == .alertFirstButtonReturn {
        guard let text = try? workingName(field.stringValue) else {
            name.informativeText = WorkingNameError.invalid.localizedDescription
            continue
        }
        let suffix = formatView?.fileExtension ?? (suggested as NSString).pathExtension.lowercased()
        guard (text as NSString).pathExtension.lowercased() == suffix else {
            name.informativeText = fsText("Die Dateiendung bleibt erhalten.", "Keep the same file extension.")
            continue
        }
        let url = source.deletingLastPathComponent().appendingPathComponent(text)
        guard url != source else { name.informativeText = fsText("Zum Ersetzen bitte „Arbeitsdatei ersetzen“ wählen.", "Use Replace working file to replace the source."); continue }
        var st = stat()
        if lstat(url.path, &st) == 0 {
            guard allowOverwritingCopy else { name.informativeText = WorkingNameError.occupied.localizedDescription; continue }
            guard let id = try? EditFileIdentity(url) else { name.informativeText = fsText("Dieses Ziel kann nicht ersetzt werden.", "This destination cannot be replaced."); continue }
            let conflict = NSAlert(); conflict.alertStyle = .warning; conflict.messageText = WorkingNameError.occupied.localizedDescription; conflict.informativeText = text
            conflict.addButton(withTitle: fsText("Abbrechen", "Cancel")); conflict.addButton(withTitle: fsText("Überschreiben", "Replace"))
            guard fsReadableAlert(conflict) == .alertSecondButtonReturn else { return nil }
            return EditDestination(url: url, existing: id, replacesSource: false)
        }
        guard errno == ENOENT else { return nil }
        return EditDestination(url: url, existing: nil, replacesSource: false)
    }
    return nil
}

func preserveEditedAttributes(from source: URL, to output: URL) throws {
        guard copyfile(source.path, output.path, nil, copyfile_flags_t(COPYFILE_XATTR | COPYFILE_STAT)) == 0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        // Pixel rotation and mirroring have already been baked into the rendered output.
        for name in [rotationAttribute,"local.fotosort.mirror"] {removexattr(output.path,name,XATTR_NOFOLLOW)}
    }
