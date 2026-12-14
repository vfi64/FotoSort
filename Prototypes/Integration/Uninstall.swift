import AppKit
import Foundation
let fm = FileManager.default
let german = Locale.preferredLanguages.first?.lowercased().hasPrefix("de") ?? false
func tr(_ de:String,_ en:String) -> String { german ? de : en }
let app = URL(fileURLWithPath: "/Applications/FotoSort.app")
let bundleID = "local.fotosort.integration"
let domains = Array(Set([bundleID,"local.fotosort.integration.viewer","local.fotosort.language","local.fotosort.themes"])).sorted()
func fail(_ s:String) -> NSError { NSError(domain:"FotoSortUninstall",code:1,userInfo:[NSLocalizedDescriptionKey:s]) }
func validate(_ u:URL, _ id:String) throws {
    guard u.resolvingSymlinksInPath().path == u.path, let b=Bundle(url:u), b.bundleIdentifier == id else { throw fail(tr("Anwendung fehlt, ist ein Alias oder hat eine fremde Identität.","Application is missing, is an alias, or has an unexpected identity.")) }
}
func command(_ executable:String,_ args:[String]) throws -> (Int32,String) {
    let p=Process(); p.executableURL=URL(fileURLWithPath:executable); p.arguments=args
    let pipe=Pipe(); p.standardOutput=pipe; p.standardError=FileHandle.nullDevice
    try p.run(); let data=pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return (p.terminationStatus,String(decoding:data,as:UTF8.self))
}
func idle(_ u:URL,_ ids:[String]) throws {
    let (rc,output)=try command("/bin/ps",["-axo","comm="])
    guard rc == 0 else { throw fail(tr("Prozessprüfung fehlgeschlagen.","Process check failed.")) }
    let running=NSWorkspace.shared.runningApplications.contains { a in ids.contains(a.bundleIdentifier ?? "") || (a.executableURL?.path.hasPrefix(u.path+"/") ?? false) }
    guard !running && !output.split(separator:"\n").contains(where:{$0.contains(u.path+"/Contents/")}) else { throw fail(tr("FotoSort läuft. Bitte alle Arbeiten abschließen und FotoSort schließen.","FotoSort is running. Finish all work and quit FotoSort.")) }
}
func trash(_ u:URL) throws { var result:NSURL?; try fm.trashItem(at:u,resultingItemURL:&result) }
func remove(_ u:URL,_ id:String,_ settings:[String],_ reset:Bool, viewerID: String? = "local.fotosort.integration.viewer") throws {
    let runningIDs = [id] + (viewerID.map { [$0] } ?? [])
    try validate(u,id); try idle(u,runningIDs)
    let backup=fm.temporaryDirectory.appendingPathComponent("FotoSort-Einstellungen-"+UUID().uuidString)
    var existing:[String]=[]
    if reset {
        try fm.createDirectory(at:backup,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { if fm.fileExists(atPath:backup.path) { try? fm.removeItem(at:backup) } }
        for d in settings {
            if try command("/usr/bin/defaults",["read",d]).0 == 0 {
                guard try command("/usr/bin/defaults",["export",d,backup.appendingPathComponent(d+".plist").path]).0 == 0 else { throw fail(tr("Einstellungssicherung fehlgeschlagen.","Settings backup failed.")) }; existing.append(d)
            }
        }
        if !existing.isEmpty { try trash(backup) }
    }
    try idle(u,runningIDs); try validate(u,id); try trash(u)
    guard !fm.fileExists(atPath:u.path) else { throw fail(tr("Anwendung nicht entfernt.","Application was not removed.")) }
    for d in existing { guard try command("/usr/bin/defaults",["delete",d]).0 == 0 else { throw fail(tr("Anwendung entfernt; Einstellungsreset unvollständig. Sicherung im Papierkorb.","Application removed; settings reset incomplete. Backup is in the Trash.")) } }
}
@main
enum FotoSortUninstall {
    static func main() throws {
        if CommandLine.arguments == [CommandLine.arguments[0],"--selftest"] {
            let root=fm.temporaryDirectory.appendingPathComponent("FotoSort-test-"+UUID().uuidString)
            try fm.createDirectory(at:root,withIntermediateDirectories:false); defer {try? fm.removeItem(at:root)}
            let id="local.fotosort.uninstalltest."+UUID().uuidString
            defer {_ = try? command("/usr/bin/defaults",["delete",id])}
            let media=root.appendingPathComponent("media.jpg"); let bytes=Data("synthetic".utf8); try bytes.write(to:media)
            for reset in [false,true] {
                let u=root.appendingPathComponent("Test-\(reset).app"); let contents=u.appendingPathComponent("Contents"); try fm.createDirectory(at:contents,withIntermediateDirectories:true)
                let info:[String:Any]=["CFBundleIdentifier":id,"CFBundlePackageType":"APPL"]
                try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0).write(to:contents.appendingPathComponent("Info.plist"))
                do {try validate(u,"foreign"); fatalError("foreign accepted")} catch {}
                let mac=contents.appendingPathComponent("MacOS"); try fm.createDirectory(at:mac,withIntermediateDirectories:false)
                let sleeper=mac.appendingPathComponent("test-sleep"); try fm.copyItem(at:URL(fileURLWithPath:"/bin/sleep"),to:sleeper)
                let p=Process(); p.executableURL=sleeper; p.arguments=["30"]; try p.run()
                var blocked=false; do {try idle(u,[id])} catch {blocked=true}; p.terminate(); p.waitUntilExit(); guard blocked else {throw fail("Laufender Testprozess nicht erkannt")}
                guard try command("/usr/bin/defaults",["write",id,"marker","-string","test"]).0 == 0 else {throw fail("Test defaults")}
                try remove(u,id,[id],reset,viewerID:nil)
                guard !fm.fileExists(atPath:u.path), try Data(contentsOf:media)==bytes, (try command("/usr/bin/defaults",["read",id,"marker"]).0 == 0) == !reset else {throw fail("Test fehlgeschlagen")}
            }
            print("PASS native uninstall: preserve/reset, active process, foreign identity, media")
        } else {
            let application=NSApplication.shared; application.setActivationPolicy(.regular); application.activate(ignoringOtherApps:true)
            let alert=NSAlert(); alert.messageText=tr("FotoSort deinstallieren?","Uninstall FotoSort?"); alert.informativeText=tr("/Applications/FotoSort.app wird in den Papierkorb gelegt. Fotos, Videos, Arbeitsverzeichnisse und Journale bleiben erhalten. Einstellungen bleiben standardmäßig erhalten.","/Applications/FotoSort.app will be moved to the Trash. Photos, videos, working folders and journals are preserved. Settings are kept by default.")
            let checkbox=NSButton(checkboxWithTitle:tr("Auch FotoSort-Einstellungen zurücksetzen (Sicherung im Papierkorb)","Also reset FotoSort settings (backup in Trash)"),target:nil,action:nil); alert.accessoryView=checkbox
            alert.addButton(withTitle:tr("Abbrechen","Cancel")); alert.addButton(withTitle:tr("In den Papierkorb","Move to Trash"))
            if runDecisionAlert(alert) == .alertSecondButtonReturn {
                let result=NSAlert()
                do {try remove(app,bundleID,domains,checkbox.state == .on); result.messageText=tr("FotoSort wurde in den Papierkorb gelegt.","FotoSort was moved to the Trash.")} catch {result.alertStyle = .warning; result.messageText=tr("Deinstallation nicht vollständig ausgeführt","Uninstallation incomplete"); result.informativeText=error.localizedDescription}
                runDecisionAlert(result)
            }
        }
    }
}
