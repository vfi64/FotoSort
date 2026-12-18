import AppKit
import AVFoundation
import Darwin

extension Viewer {
    func editVideo() {
        guard valid,!conversionInProgress,checkedMedia(paths[index]) else{return}
        let source=paths[index]
        do {
            let identity=try EditFileIdentity(source)
            let editor=try VideoEditor(source:source,parent:window)
            guard let edit=editor.run() else{return}
            let hdr = hdrTransfer(editor.asset)
            let inputExtension = source.pathExtension.lowercased()
            let ext = hdr != nil ? (inputExtension == "mp4" ? "mp4" : "mov")
                : (["mov", "mp4", "m4v"].contains(inputExtension) ? inputExtension : "mp4")
            let name = source.deletingPathExtension().lastPathComponent + "-cut." + ext
            let note = hdr.map { _ in
                fsText("Das Video bleibt HDR. Die ursprünglichen Dolby-Vision-Zusatzdaten werden dabei nicht übernommen.",
                       "The video remains HDR. The original Dolby Vision metadata is not carried over.")
            }
            guard let destination = chooseEditDestination(source: source, suggested: name,
                canReplace: inputExtension == ext, note: note) else { return }
            let lock=mediaLock();guard lock>=0 else{throw editOutputError("Arbeitsordner ist gesperrt", "Working folder is locked")};defer{close(lock)}
            guard checkedMedia(source),identity.matches(source) else{throw editOutputError("Quelldatei geändert", "Source file changed")}
            let staging=source.deletingLastPathComponent().appendingPathComponent(".fotosort-edit-"+UUID().uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700]);defer{try? FileManager.default.removeItem(at:staging)}
            let temporary=staging.appendingPathComponent("video."+destination.url.pathExtension)
            let remux = hdr != nil && !editor.asset.tracks(withMediaType: .audio).isEmpty
            let encoded = remux ? staging.appendingPathComponent("encoded.mov") : temporary
            conversionInProgress = true
            defer { conversionInProgress = false; show() }
            do {
                guard try runVideoExport(videoExportSession(source: source, output: encoded, edit: edit)) else { return }
                if remux {
                    guard try runVideoExport(hdrAudioRemux(source: editor.asset, encoded: encoded,
                                                          output: temporary, edit: edit)) else { return }
                }
            } catch where hdr != nil {
                logSight("HDR VIDEO EDIT ERROR " + error.localizedDescription)
                throw editOutputError("HDR-Export mit 10 Bit und unverändertem Ton fehlgeschlagen. Keine Datei wurde geändert.",
                                      "Exporting 10-bit HDR with unchanged audio failed. No file was changed.")
            }
            try verifyVideoEdit(AVURLAsset(url: temporary), source: editor.asset, edit: edit)
            guard checkedMedia(source),identity.matches(source),destination.existing == nil || checkedMedia(destination.url) else{throw editOutputError("Quelldatei oder Ziel geändert", "Source or destination changed")}
            try preserveEditedAttributes(from:source,to:temporary)
            try commitEditOutput(temporary,source:source,identity:identity,destination:destination)
            if let i=paths.firstIndex(of:destination.url) {index=i;discardFileMetadata(for:destination.url)} else {paths.append(destination.url);index=paths.count-1}
            treeNeedsReload=true;generation+=1;cache.removeAll();pending.removeAll();stopVideo();logSight("VIDEO EDIT SAVED "+destination.url.path)
        } catch {operationError(error.localizedDescription)}
    }

    private func runVideoExport(_ session: AVAssetExportSession) throws -> Bool {
        let alert = NSAlert()
        alert.messageText = fsText("Video wird gespeichert …", "Saving video…")
        alert.informativeText = fsText("Bitte warten. Sie können den Export abbrechen.", "Please wait. You can cancel the export.")
        alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
        let progress = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 400, height: 20))
        progress.isIndeterminate = false
        progress.maxValue = 100
        alert.accessoryView = progress
        session.exportAsynchronously {
            DispatchQueue.main.async {
                if NSApp.modalWindow === alert.window { NSApp.stopModal(withCode: .OK) }
            }
        }
        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in progress.doubleValue = Double(session.progress) * 100 }
        RunLoop.main.add(timer, forMode: .modalPanel)
        let answer = alert.runModal()
        timer.invalidate()
        guard answer == .OK else {
            session.cancelExport()
            while session.status == .exporting || session.status == .waiting {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            return false
        }
        guard session.status == .completed else {
            throw session.error ?? editOutputError("Videoexport fehlgeschlagen", "Video export failed")
        }
        return true
    }
}
