#!/usr/bin/env python3
"""Native AppKit regression using instrumented temporary source copies, not XCUITest."""
import os, pathlib, subprocess, tempfile, shutil, json, plistlib, re, uuid, hashlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
STORE=Path.home()/"Library/Application Support/FotoSort-Development/ReferenceData-v1/synthetic"
def need(ok,msg):
    if not ok: raise RuntimeError(msg)
def run(*args,timeout=180,env=None):
    p=subprocess.run(list(map(str,args)),cwd=ROOT,text=True,capture_output=True,timeout=timeout,env=env)
    print('GUI COMMAND',args[0], 'RC',p.returncode,flush=True)
    print(p.stdout+p.stderr,flush=True);need(p.returncode==0,'GUI command failed');return p.stdout+p.stderr
HOOK='        DispatchQueue.main.async { [self] in\n        func check(_ ok:Bool,_ label:String) { if !ok { print("GUI_FAIL "+label); exit(9) }; print("GUI_PASS "+label) }\n        check(fsEnglish == (ProcessInfo.processInfo.environment["FOTOSORT_GUI_LANGUAGE"] == "en"),"language")\n        check(window.isVisible && window.contentView != nil,"window")\n        check(tree.numberOfRows > 0,"tree")\n        check(pdfCount == 3 && pdfIndex == 0 && !pdfBar.isHidden && picture.image != nil,"PDF initial")\n        check(pdfLabel.stringValue == fsText("Seite","Page")+" 1 / 3","PDF label")\n        guard let next=pdfBar.arrangedSubviews.compactMap({$0 as? NSButton}).first(where:{$0.tag==1}),let rotate=pdfBar.arrangedSubviews.compactMap({$0 as? NSButton}).first(where:{$0.tag==11}) else {exit(10)}\n        next.performClick(nil);check(pdfIndex==1,"PDF next button")\n        check(valid,"PDF selection valid")\n        let selected=paths[index]\n        print("GUI_DIAG selected",selected.path,"pdf",pdfURL?.path ?? "nil")\n        check(pdfURL==selected,"PDF URL equality")\n        guard let year=dayURL,let target=manifestURL("target"),let source=manifestURL("source") else {print("GUI_FAIL missing manifests");exit(9)}\n        let day=mediaDay(selected),parent=selected.deletingLastPathComponent()\n        print("GUI_DIAG year",year.path,"day",day.path,"target",target.path,"source",source.path)\n        for u in [day,target,source,parent,selected] {\n            let rv=try? u.resourceValues(forKeys:[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey])\n            print("GUI_DIAG path",u.path,"resolved",u.resolvingSymlinksInPath().path,"directory",String(describing:rv?.isDirectory),"regular",String(describing:rv?.isRegularFile),"symlink",String(describing:rv?.isSymbolicLink))\n        }\n        check(day.deletingLastPathComponent().path==year.path,"PDF year boundary")\n        check(safeSightRoot(day,target,source),"PDF safe root")\n        check(checkedMedia(selected),"PDF checked media")\n        check(rotate.isEnabled && rotate.target === self,"PDF rotation target")\n        print("GUI_DIAG before rotation",pdfIndex,pdfPageTurns(paths[index],1),undo.count)\n        rotate.performClick(nil)\n        let rotationDeadline=Date().addingTimeInterval(2)\n        while pdfPageTurns(paths[index],1)==0 && Date()<rotationDeadline {RunLoop.current.run(until:Date().addingTimeInterval(0.05))}\n        print("GUI_DIAG after rotation",pdfIndex,pdfPageTurns(paths[index],0),pdfPageTurns(paths[index],1),pdfPageTurns(paths[index],2),undo.count)\n        check(pdfPageTurns(paths[index],1)==1 && pdfPageTurns(paths[index],0)==0 && pdfPageTurns(paths[index],2)==0,"PDF rotation button")\n        perform("undo");check(pdfPageTurns(paths[index],1)==0,"undo")\n        perform("redo");check(pdfPageTurns(paths[index],1)==1,"redo")\n        perform("next");check(paths[index].pathExtension=="png" && pdfBar.isHidden,"next media")\n        let deadline=Date().addingTimeInterval(10)\n        func awaitPreview() {\n            if picture.image == nil && Date()<deadline {\n                DispatchQueue.main.asyncAfter(deadline:.now()+0.05) { awaitPreview() }\n                return\n            }\n            print("GUI_DIAG preview",status.stringValue,"pending",pending,"cache",cache.keys.sorted(),"generation",generation)\n            check(picture.image != nil,"image preview")\n            perform("back");check(pdfCount==3 && !pdfBar.isHidden,"previous media")\n            let theme=year.appendingPathComponent("Familie")\n            let item=theme.appendingPathComponent("theme.png")\n            do {try FileManager.default.createDirectory(at:theme,withIntermediateDirectories:false);try FileManager.default.copyItem(at:day.appendingPathComponent("b.png"),to:item)} catch {print(error);exit(9)}\n            paths.append(item);index=paths.count-1;mode=0;show()\n            check(isThemeSelection && checkedMedia(item),"theme selection")\n            let ti=index;perform("switchState")\n            let rejected=theme.appendingPathComponent("aussortiert/theme.png")\n            check(paths[ti]==rejected && sightState(paths[ti])==2 && FileManager.default.fileExists(atPath:rejected.path),"theme reject")\n            perform("undo");check(paths[ti]==item && sightState(paths[ti])==1,"theme undo")\n            perform("redo");check(paths[ti]==rejected && sightState(paths[ti])==2,"theme redo")\n            index=ti;mode=0;show();perform("switchState")\n            check(paths[ti]==item && sightState(paths[ti])==1,"theme restore")\n            print("GUI_TEST_PASS");exit(0)\n        }\n        DispatchQueue.main.async { awaitPreview() }\n        }\n'
def main():
    import importlib.util
    spec=importlib.util.spec_from_file_location("fotosort_builder",ROOT/"Prototypes/Integration/build-dmg.py")
    builder=importlib.util.module_from_spec(spec);spec.loader.exec_module(builder)
    _,viewer_sources=builder.navigation_sources()
    with tempfile.TemporaryDirectory(prefix='FotoSort-GUI-', dir=STORE.parent.resolve()) as td:
        t=Path(td).resolve(); prefix='local.fotosort.guitest.'+uuid.uuid4().hex; domains=set()
        def isolated(s,lang):
            def suite(m):
                d=prefix+'.'+lang+'.'+m[1].split('.')[-1];domains.add(d);return 'UserDefaults(suiteName:"'+d+'")'
            s=re.sub(r'UserDefaults\(suiteName:"([^"]+)"\)',suite,s)
            d=prefix+'.'+lang+'.standard';domains.add(d);s=s.replace('UserDefaults.standard','UserDefaults(suiteName:"'+d+'")!')
            s=s.replace('appendingPathComponent("Library/Logs/FotoSort")','appendingPathComponent("'+str(t/'logs')+'")')
            s=s.replace('fsLanguagePrefs.string(forKey:"mode") ?? "en"','"'+lang+'"')
            return s
        try:
            for lang in ('en','de'):
                folder=t/lang;folder.mkdir();app=folder/'ViewerTest.app/Contents';mac=app/'MacOS';res=app/'Resources';mac.mkdir(parents=True);res.mkdir()
                target=folder/'target';source=folder/'source';year=target/'2026';day=year/'01-01';day.mkdir(parents=True);source.mkdir()
                pdf=day/'a.pdf';shutil.copyfile(STORE/'pages.pdf',pdf);img=day/'b.png';shutil.copyfile(STORE/'reference.png',img)
                before={x:hashlib.sha256(x.read_bytes()).hexdigest() for x in (pdf,img)}
                for name,value in [('paths',[str(pdf),str(img)]),('day',str(year)),('target',str(target)),('source',str(source))]: (res/(name+'.json')).write_text(json.dumps(value))
                for language in ('de','en'):shutil.copyfile(ROOT/'docs'/('HELP_'+language+'.html'),res/('HELP_'+language+'.html'))
                (app/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':'Viewer','CFBundleIdentifier':prefix+'.'+lang,'CFBundlePackageType':'APPL'}))
                files=[]
                for path in viewer_sources:
                    s=isolated(path.read_text(),lang)
                    if path.name=='viewer.swift':
                        error_anchor='func operationError(_ message:String) {'
                        need(s.count(error_anchor)==1,'operationError anchor')
                        s=s.replace(error_anchor,error_anchor+'print("GUI_OPERATION_ERROR",message);exit(11);',1)
                        anchor='logSight("0069 Viewer: sichtbar='; pos=s.index('\n',s.index(anchor));s=s[:pos]+"\n"+HOOK+s[pos:]
                    out=folder/path.name;out.write_text(s);files.append(out)
                run('xcrun','swiftc','-target','arm64-apple-macos27.0','-swift-version','5',*files,'-o',mac/'Viewer')
                result=run(mac/'Viewer',timeout=45,env=dict(os.environ,FOTOSORT_GUI_LANGUAGE=lang));need('GUI_TEST_PASS' in result,'GUI marker missing')
                need(all(hashlib.sha256(x.read_bytes()).hexdigest()==v for x,v in before.items()),'Fixture content changed')
                print('GUI PASS',lang)
        finally:
            for d in domains:subprocess.run(['/usr/bin/defaults','delete',d],capture_output=True)
if __name__=='__main__':main()
