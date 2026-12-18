import AppKit
import Darwin

extension Viewer {
    @discardableResult
    func treeTransfer(_ file: URL, _ folder: URL, _ move: Bool, _ duplicate: Bool) -> Bool {
        batchTransfer([file], folder, move, duplicate)
    }

    @discardableResult
    func batchTransfer(_ files: [URL], _ folder: URL?, _ move: Bool, _ duplicate: Bool) -> Bool {
        runWorkingCommand(.transfer(folder, move: move, duplicate: duplicate), target: .files(files))
    }

    @discardableResult
    func transferWorkingFiles(_ urls:[URL],_ folder:URL?,_ move:Bool,_ duplicate:Bool) -> Bool {
        guard !urls.isEmpty,urls.allSatisfy({checkedMedia($0) && paths.contains($0)}),folder.map(canPlaceMedia) ?? duplicate else {
            operationError(fsText("Unsichere Auswahl","Unsafe selection"));return false
        }
        let before = captureWorkingPosition()
        let countBefore = paths.count
        if !duplicate, let folder, isYearTarget(folder) {
            let success = placeFilesInYear(urls, move: move)
            let affected = Set(urls).subtracting(paths)
            if !affected.isEmpty || paths.count != countBefore {
                applyWorkingPosition(before, affected: affected, advances: move)
                show()
            }
            return success
        }
        if !duplicate,let folder=folder {
            let destinations=urls.map{folder.appendingPathComponent($0.lastPathComponent).path}
            guard Set(destinations).count == destinations.count,destinations.allSatisfy({!FileManager.default.fileExists(atPath:$0)}) else {operationError(fsText("Zielkonflikt. Nichts übertragen.","Destination conflict. Nothing transferred."));return false}
        }
        let historyStart = undo.count
        var succeeded = true
        for u in urls where !transferSingleWorkingFile(u, folder ?? u.deletingLastPathComponent(), move, duplicate) {
            succeeded = false
        }
        if move, undo.count > historyStart + 1 {
            let entries = Array(undo[historyStart...])
            undo.removeSubrange(historyStart...)
            undo.append(.batch(entries))
        }
        let affected = Set(urls).subtracting(paths)
        if !affected.isEmpty || paths.count != countBefore {
            treeNeedsReload = true
            applyWorkingPosition(before, affected: affected, advances: move)
            show()
        }
        return succeeded
    }
    @discardableResult
    private func transferSingleWorkingFile(_ from:URL,_ folder:URL,_ move:Bool,_ duplicate:Bool) -> Bool {
        if !duplicate, isYearTarget(folder) { return placeFilesInYear([from], move: move) }
        guard !conversionInProgress, checkedMedia(from), !folderLocks.skips(from),
              let i = paths.firstIndex(of: from), canPlaceMedia(in: folder) else {
            operationError(fsText("Nur Arbeitsdateien und offene Ziele im aktuellen Fotojahr sind erlaubt.",
                                  "Only working files and unlocked destinations in the current photo year are allowed."))
            return false
        }
        if move, let year = dayURL, !isThemeMedia(from, in: year),
           isThemeMedia(folder.appendingPathComponent(from.lastPathComponent), in: year) {
            if let dest = themeMove(i, folder.appendingPathComponent(from.lastPathComponent), false) {
                undo.append(.theme(historyFile(i), from, dest))
                redo.removeAll()
                return true
            }
            return false
        }
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt","Destination locked"));return false};defer{close(fd)}
        guard checkedMedia(from),canPlaceMedia(in: folder) else{return false}
        let fm=FileManager.default;var dest=folder.appendingPathComponent(from.lastPathComponent)
        if duplicate {let stem=from.deletingPathExtension().lastPathComponent;var n=1;repeat {let name=stem+" Kopie"+(n==1 ? "":" \(n)");dest=folder.appendingPathComponent(name).appendingPathExtension(from.pathExtension);n+=1} while fm.fileExists(atPath:dest.path)}
        guard dest != from,!fm.fileExists(atPath:dest.path) else{operationError(fsText("Ziel existiert bereits. Nichts überschrieben.","Destination exists. Nothing overwritten."));return false}
        do {
            if move {
                stopVideo()
                guard renamex_np(from.path, dest.path, UInt32(RENAME_EXCL)) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                paths[i] = dest
                undo.append(.move(historyFile(i), from, dest))
                redo.removeAll()
                syncReviewBackups(adding: [dest], removing: [from])
                removeEmptiedDay(for: from)
            }
            else {let staging=folder.appendingPathComponent(".fotosort-copy-"+UUID().uuidString);defer{try? fm.removeItem(at:staging)};try fm.copyItem(at:from,to:staging)
                if let year = dayURL, isThemeMedia(dest, in: year), !isThemeMedia(from, in: year),
                   let day = captureDayFolder(from, in: year, themes: knownThemes),
                   let key = dateKey(day.lastPathComponent, year: year.lastPathComponent) {
                    try storeOrigin(staging, year.lastPathComponent + "/" + key)
                }
                guard renamex_np(staging.path,dest.path,UInt32(RENAME_EXCL))==0 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))};paths.append(dest)}
            logSight((move ? "TREE MOVE " : "TREE COPY ") + from.path + " -> " + dest.path)
            generation += 1
            cache.removeAll()
            pending.removeAll()
            return true
        }catch{operationError(fsText("Dateivorgang fehlgeschlagen: ","File operation failed: ")+error.localizedDescription);return false}
    }

    func themeMove(_ i:Int,_ destination:URL,_ chooseName:Bool)->URL? {
        guard paths.indices.contains(i),let year=dayURL,safeYear(year) else{return nil}
        let from=paths[i].standardizedFileURL, requested=destination.standardizedFileURL
        let fd=mediaLock();guard fd>=0 else{operationError(fsText("Ziel gesperrt", "Destination locked"));return nil};defer{close(fd)}
        let outward=isThemeMedia(requested,in:year), inward=isThemeMedia(from,in:year)
        guard outward || inward else {
            operationError(fsText("Quelle und Ziel liegen außerhalb eines Sonderverzeichnisses.",
                                  "Neither the source nor the destination is in a theme folder."))
            return nil
        }
        guard from.deletingLastPathComponent().path != requested.deletingLastPathComponent().path else {
            let name = requested.deletingLastPathComponent().lastPathComponent
            operationError(fsText("Die Datei liegt bereits in „\(name)“.", "The file is already in “\(name)”."))
            return nil
        }
        guard checkedMedia(from) else {
            operationError(fsText("Die Quelldatei ist nicht sicher erreichbar.", "The source file cannot be accessed safely."))
            return nil
        }
        guard !folderLocks.skips(from), !folderLocks.skips(requested) else {
            operationError(fsText("Der Quell- oder Zielordner ist verriegelt.", "The source or destination folder is locked."))
            return nil
        }
        guard let area = workingArea(outward ? from : requested, in: year) else {
            operationError(fsText("Die Datei liegt außerhalb des Arbeitsbereichs des Fotojahrs.",
                                  "The file is outside the working area of the photo year."))
            return nil
        }
        let parent=requested.deletingLastPathComponent()
        let date = captureDayFolder(outward ? from : requested, in: year, themes: knownThemes) ?? area
        guard outward ? checkedMedia(from) : [date.path,date.appendingPathComponent("aussortiert").path].contains(parent.path) else{operationError(fsText("Ungültiger Themenvorgang", "Invalid theme operation"));return nil}
        var created: [URL] = []
        do {
            if !outward { try prepareThemeReturn(parent, in: year, created: &created) }
            guard treeSafeFolder(parent) else { throw FolderMoveError.unsafe }
            if outward && !inward {try storeOrigin(from,year.lastPathComponent+"/"+(dateKey(date.lastPathComponent, year: year.lastPathComponent) ?? date.lastPathComponent))}
            stopVideo();var dest=requested;var n=0
            while renamex_np(from.path,dest.path,UInt32(RENAME_EXCL)) != 0 {
                let err=errno;guard chooseName,err==EEXIST,n<10000 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(err))};n+=1;dest=themeCandidate(from,parent,n)
            }
            paths[i]=dest;removeEmptiedDay(for: from);generation+=1;cache.removeAll();pending.removeAll();logSight("THEME \(from.path) -> \(dest.path)")
            return dest
        } catch {for folder in created.reversed() { _ = rmdir(folder.path) };operationError("Themensortierung fehlgeschlagen: \(error)");return nil}
    }

    func returnDay(_ u:URL,_ year:URL)->URL? {
        let prefix=year.lastPathComponent+"/"
        func valid(_ day:String)->Bool {
            if viewingPeriod == nil && (day == "Datum_unbekannt" || day == "Andere-Jahre") { return true }
            return validDayName(day)
        }
        func resolve(_ name: String) -> URL? {
            let direct = year.appendingPathComponent(name, isDirectory: true)
            let key = dateKey(name, year: year.lastPathComponent) ?? name
            let candidates = (directDayLocations(in: year, themes: knownThemes)[key] ?? [])
                + (groupedDayLocations(in: year, themes: knownThemes)[key] ?? [])
            guard candidates.count > 1 else { return candidates.first ?? direct }
            let alert = NSAlert()
            alert.messageText = fsText("Tagesverzeichnis auswählen", "Choose a Day Folder")
            alert.informativeText = u.lastPathComponent
            alert.addButton(withTitle: fsText("Zurücklegen", "Restore"))
            alert.addButton(withTitle: fsText("Abbrechen", "Cancel"))
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
            picker.addItems(withTitles: candidates.map { String($0.path.dropFirst(year.path.count + 1)) })
            alert.accessoryView = picker
            guard fsReadableAlert(alert) == .alertFirstButtonReturn,
                  candidates.indices.contains(picker.indexOfSelectedItem) else { return nil }
            return candidates[picker.indexOfSelectedItem]
        }
        if let saved=savedOrigin(u),saved.hasPrefix(prefix) {let d=String(saved.dropFirst(prefix.count));if valid(d){return resolve(d)}}
        let a=NSAlert();a.messageText=fsText("Ursprünglichen Aufnahmetag bestätigen", "Confirm original capture date");a.informativeText=u.lastPathComponent + (viewingPeriod == nil ? " – MM-TT, Andere-Jahre oder Datum_unbekannt" : fsText(" – MM-TT innerhalb des Projektzeitraums", " – MM-DD within the project date range"));a.addButton(withTitle:fsText("Bestätigen", "Confirm"));a.addButton(withTitle:fsText("Abbrechen", "Cancel"))
        let field=NSTextField(string:"");field.frame=NSRect(x:0,y:0,width:300,height:24);a.accessoryView=field
        if let src=CGImageSourceCreateWithURL(u as CFURL,nil),let p=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any],let ex=p[kCGImagePropertyExifDictionary as String] as? [String:Any],let raw=ex[kCGImagePropertyExifDateTimeOriginal as String] as? String,raw.count >= 10 {
            let day = String(raw.prefix(10)).replacingOccurrences(of: ":", with: "-")
            let short = String(day.suffix(5))
            if captureDay(short) == day { field.stringValue = short }
        }
        guard fsReadableAlert(a) == .alertFirstButtonReturn,valid(field.stringValue) else{return nil};return resolve(field.stringValue)
    }
    func returnThemes(_ files: [URL]) {
        guard !conversionInProgress, let year = dayURL,
              !files.isEmpty, files.allSatisfy({ isThemeMedia($0, in: year) }) else { return }
        var moves: [(Int, URL, URL)] = []
        for source in files {
            guard let i = paths.firstIndex(of: source), let day = returnDay(source, year) else { return }
            moves.append((i, source, day.appendingPathComponent(source.lastPathComponent)))
        }
        let before = captureWorkingPosition()
        var affected = Set<URL>()
        let edits = moves.compactMap { i, source, destination -> Edit? in
            guard let result = themeMove(i, destination, true) else { return nil }
            affected.insert(source)
            return .theme(historyFile(i), source, result)
        }
        guard !edits.isEmpty else { return }
        undo.append(edits.count == 1 ? edits[0] : .batch(edits))
        redo.removeAll()
        treeNeedsReload = true
        applyWorkingPosition(before, affected: affected, advances: true)
        show()
    }

}
