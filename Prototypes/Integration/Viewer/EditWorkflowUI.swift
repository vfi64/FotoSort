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
            let ext = ["mov","mp4","m4v"].contains(source.pathExtension.lowercased()) ? source.pathExtension.lowercased():"mp4"
            let name=source.deletingPathExtension().lastPathComponent+"-cut."+ext
            guard let destination=chooseEditDestination(source:source,suggested:name,canReplace:["mov","mp4","m4v"].contains(source.pathExtension.lowercased())) else{return}
            let lock=mediaLock();guard lock>=0 else{throw editOutputError("Arbeitsordner ist gesperrt", "Working folder is locked")};defer{close(lock)}
            guard checkedMedia(source),identity.matches(source) else{throw editOutputError("Quelldatei geändert", "Source file changed")}
            let staging=source.deletingLastPathComponent().appendingPathComponent(".fotosort-edit-"+UUID().uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700]);defer{try? FileManager.default.removeItem(at:staging)}
            let temporary=staging.appendingPathComponent("video."+destination.url.pathExtension)
            let session=try videoExportSession(source:source,output:temporary,edit:edit)
            conversionInProgress=true;defer{conversionInProgress=false;show()}
            let alert=NSAlert();alert.messageText=fsText("Video wird gespeichert …", "Saving video…");alert.informativeText=fsText("Bitte warten. Sie können den Export abbrechen.", "Please wait. You can cancel the export.");alert.addButton(withTitle:fsText("Abbrechen", "Cancel"))
            let progress=NSProgressIndicator(frame:NSRect(x:0,y:0,width:400,height:20));progress.isIndeterminate=false;progress.maxValue=100;alert.accessoryView=progress
            // Queue completion on the main run loop, after the progress dialog has entered its modal loop.
            session.exportAsynchronously {DispatchQueue.main.async{if NSApp.modalWindow === alert.window {NSApp.stopModal(withCode:.OK)}}}
            let timer=Timer(timeInterval:0.1,repeats:true){_ in progress.doubleValue=Double(session.progress)*100}
            RunLoop.main.add(timer,forMode:.modalPanel)
            let answer=alert.runModal();timer.invalidate()
            if answer != .OK {session.cancelExport();while session.status == .exporting || session.status == .waiting {RunLoop.current.run(until:Date(timeIntervalSinceNow:0.02))};return}
            guard session.status == .completed else{throw session.error ?? editOutputError("Videoexport fehlgeschlagen", "Video export failed")}
            let result=AVURLAsset(url:temporary)
            guard let track=result.tracks(withMediaType:.video).first,
                  abs(result.duration.seconds-(edit.end-edit.start)) < 0.15,
                  track.naturalSize.width >= 2,track.naturalSize.height >= 2,
                  result.tracks(withMediaType:.audio).count == editor.asset.tracks(withMediaType:.audio).count else{throw editOutputError("Videoausgabe konnte nicht verifiziert werden", "Video output could not be verified")}
            guard checkedMedia(source),identity.matches(source),destination.existing == nil || checkedMedia(destination.url) else{throw editOutputError("Quelldatei oder Ziel geändert", "Source or destination changed")}
            try preserveEditedAttributes(from:source,to:temporary)
            try commitEditOutput(temporary,source:source,identity:identity,destination:destination)
            if let i=paths.firstIndex(of:destination.url) {index=i;discardFileMetadata(for:destination.url)} else {paths.append(destination.url);index=paths.count-1}
            treeNeedsReload=true;generation+=1;cache.removeAll();pending.removeAll();stopVideo();logSight("VIDEO EDIT SAVED "+destination.url.path)
        } catch {operationError(error.localizedDescription)}
    }
}
