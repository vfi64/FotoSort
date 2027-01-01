import os, sys, subprocess, hashlib, json, plistlib, re, shutil, tempfile
from pathlib import Path
APP_VERSION = "1.5.5"
APP_BUILD = "68"
MIN_MACOS = "27.0"
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"scripts"))
from command_reference import STEMS
from navigation_test_contract import verify_navigation_result
from retouch_model import prepare_model
from sparkle_package import verified_distribution
from test_edit_workflow import run_edit_workflow
from test_tree_operations import run_build39_scenarios, run_review_cursor_scenarios, run_tree_operations
out=Path(sys.argv[1]).resolve() if len(sys.argv)==2 else ROOT/'Download'/'build-dmg'
TARGET=f'arm64-apple-macos{MIN_MACOS}'
def require(ok,msg):
    if not ok: raise RuntimeError(msg)
def sha(p):
    with open(p,'rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def run(*args,cwd=ROOT,env=None,timeout=3600):
    args=list(map(str,args)); p=subprocess.run(args,cwd=cwd,env=env,capture_output=True,text=True,timeout=timeout)
    print(f'{Path(args[0]).name} {args[1] if len(args)>1 else ""}: rc={p.returncode}',flush=True)
    if p.returncode: print(p.stdout[-12000:],p.stderr[-12000:],flush=True); raise RuntimeError('Befehl fehlgeschlagen: '+args[0])
    return p.stdout.strip()
def binary(p, extra_dependencies=()):
    require(run('/usr/bin/lipo','-archs',p)=='arm64',f'Architektur: {p.name}')
    raw=run('xcrun','vtool','-show-build',p); versions=re.findall(r'\bminos\s+([0-9.]+)',raw)
    require(versions and all(tuple((list(map(int,v.split('.')))+[0,0])[:3]) <= tuple(map(int,(MIN_MACOS+'.0').split('.'))) for v in versions),f'Mindestversion: {p.name}: {versions}')
    deps=run('/usr/bin/otool','-L',p).splitlines()[1:]
    require(all(x.strip().startswith(('/usr/lib/','/System/Library/',*extra_dependencies)) for x in deps),f'Externe Bibliothek: {p.name}: {deps}')
    print(p.name,versions,flush=True)
def navigation_sources():
    integ=ROOT/"Prototypes/Integration"
    viewer_sources = [integ/"viewer.swift",integ/"NavigationTests.swift",integ/"DialogKeyboard.swift"] + [integ/"Viewer"/name for name in ["Localization.swift", "Orientation.swift", "GIFPlayback.swift", "PhotoStitch.swift", "PhotoOrientationEdit.swift", "PhotoRegion.swift", "PhotoMask.swift", "PhotoEditSession.swift", "PhotoSessionUI.swift", "PhotoSessionSnapshots.swift", "CommandReference.swift", "PhotoPaste.swift", "PhotoRegionTests.swift", "PhotoOrientationTests.swift", "Build39Tests.swift", "Themes.swift", "ThemeFoldersUI.swift", "FileSafety.swift", "Navigation.swift", "ReviewUI.swift", "PhotoYearProjectUI.swift", "CaptureTimes.swift", "LiveVideos.swift", "PhotoComparison.swift", "FolderLocks.swift", "FileTreePresentation.swift", "DayGroups.swift", "WorkingFolders.swift", "WorkingNames.swift", "WorkingTrash.swift", "WorkingPosition.swift", "TreeSelection.swift", "WorkingCommands.swift", "WorkingFileTransfer.swift", "FolderMove.swift", "FolderMoveUI.swift", "FolderTreeUI.swift", "YearFilePlacement.swift", "FolderMoveTests.swift", "HDRMerge.swift", "HDRMergeUI.swift", "HDRMergeTests.swift", "MediaConversion.swift", "EditOutput.swift", "EditorWindowFrame.swift", "ViewportInput.swift", "VideoEditing.swift", "VideoStill.swift", "VideoHDRTests.swift", "VideoEditor.swift", "EditWorkflowUI.swift", "EditWorkflowTests.swift", "Corrections.swift", "ComparisonSplit.swift", "ImageUpscale.swift", "ImageUpscaleWindow.swift", "LightOptimization.swift", "Retouching.swift", "RetouchSelection.swift", "RetouchCanvas.swift", "RetouchWindow.swift", "SmudgeEngine.swift", "SmudgeWindow.swift", "main.swift"]]
    shared = [ROOT / "Prototypes/Shared" / name for name in ("CapturePeriod.swift", "MediaReview.swift", "PhotoYearProject.swift")]
    return [integ/"main.swift",integ/"DialogKeyboard.swift",integ/"Export.swift",integ/"AppMaintenance.swift",integ/"Viewer/WorkingFolders.swift",integ/"ControllerNavigationTests.swift",integ/"CapturePeriodUI.swift",integ/"ProjectStartUI.swift",integ/"ImportOperationUI.swift"] + shared, viewer_sources + shared


def importer_sources():
    return [ROOT / "Prototypes/Import/main.swift", ROOT / "Prototypes/Import/ImportFingerprintCache.swift", ROOT / "Prototypes/Import/ImportLedger.swift", ROOT / "Prototypes/Shared/CapturePeriod.swift",
            ROOT / "Prototypes/Shared/PhotoYearProject.swift", ROOT / "Prototypes/Shared/MediaReview.swift",
            ROOT / "Prototypes/Integration/Viewer/WorkingFolders.swift"]


def red_eye_regression(viewer_sources, temporary, env=None):
    entry = ROOT/'Prototypes/Integration/RedEyeTests.swift'
    sources = [source for source in viewer_sources if source != ROOT/'Prototypes/Integration/Viewer/main.swift']
    executable = temporary/'RedEyeRegression'
    run('xcrun','swiftc','-target',TARGET,'-swift-version','5','-O',*sources,entry,'-o',executable,env=env)
    result = run(executable,ROOT/'Tests/Fixtures/redeye-synthetic.png',env=env,timeout=60)
    require(result.splitlines().count('RED_EYE_REGRESSION_PASS') == 1 and 'FAIL' not in result, 'Rote-Augen-Regression fehlgeschlagen')
    return result


def retouch_regression(viewer_sources, temporary, model, env=None):
    entry = ROOT/'Prototypes/Integration/RetouchTests.swift'
    sources = [source for source in viewer_sources if source != ROOT/'Prototypes/Integration/Viewer/main.swift']
    executable = temporary/'RetouchRegression'
    run('xcrun','swiftc','-target',TARGET,'-swift-version','5','-O',*sources,entry,'-o',executable,env=env)
    result = run(executable,model,temporary,env=env,timeout=180)
    ids = re.findall(r'^PASS: (RT[0-9]+) ',result,re.MULTILINE)
    expected = {f'RT{number:02}' for number in range(1,36)}
    require(len(ids)==len(set(ids))==35 and set(ids)==expected and
            result.splitlines()[-1]=='RETOUCH_REGRESSION_PASS' and 'FAIL' not in result, 'Retusche-Regression unvollständig oder fehlgeschlagen')
    return result

def main():
    commit = run("git", "rev-parse", "HEAD").strip()
    changes = run("git", "status", "--porcelain").strip()
    print(f"Quellstand: {commit} · Arbeitsbaum: {'unsauber' if changes else 'sauber'}")
    if changes:
        print(changes)
    pdfinfo = shutil.which("pdfinfo")
    require(pdfinfo, "Paketlauf benötigt pdfinfo im PATH (Poppler), um beide Befehls-PDFs zu prüfen.")
    for stem in STEMS.values():
        reference = ROOT / "docs" / (stem + ".pdf")
        require(reference.is_file(), f"Befehls-PDF fehlt: {reference.name}")
        info = run(pdfinfo, reference)
        require(re.search(r"^Pages:\s+2\s*$", info, re.M), f"Befehls-PDF muss zwei Seiten haben: {reference.name}")
    run(sys.executable,ROOT/'scripts/generate_docs.py','--check')
    require(not out.exists(),'Ausgabe existiert bereits'); out.mkdir(parents=True)
    icon=ROOT/'Prototypes/Integration/AppIcon.icns'
    env=dict(os.environ); env['MACOSX_DEPLOYMENT_TARGET']=MIN_MACOS; env['PATH']='/usr/bin:/bin:/usr/sbin:/sbin'; env.pop('PKG_CONFIG_PATH',None)
    for k in list(env):
        if k.startswith('DYLD_'): env.pop(k)
    with tempfile.TemporaryDirectory(prefix='FotoSort-build-') as td:
        t=Path(td).resolve(); stage=t/'image'; stage.mkdir(); app=stage/'FotoSort.app'; res=app/'Contents/Resources'; mac=app/'Contents/MacOS'; res.mkdir(parents=True); mac.mkdir()
        archive=out/'ffmpeg-7.1.1.tar.xz'; url='https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz'
        previous=ROOT/'Download/0076_packaging'/archive.name
        expected='733984395e0dbbe5c046abda2dc49a5544e7e0e1e2366bba849222ae9e3a03b1'
        if previous.is_file():
            require(sha(previous)==expected,'Vorhandenes Archiv stimmt nicht mit 0073 überein'); shutil.copy2(previous,archive)
        else: run('/usr/bin/curl','--fail','--location','--proto','=https','--proto-redir','=https','--output',archive,url,timeout=600)
        require(sha(archive)==expected,'Archiv stimmt nicht mit 0073 überein')
        print('FFmpeg Quellarchiv SHA256 (lokal ermittelt, keine unabhängige Signaturprüfung):',sha(archive))
        # tar extraction with traversal and link checks, Python 3.12+ data filter.
        import tarfile
        with tarfile.open(archive) as tf: tf.extractall(t,filter='data')
        src=t/'ffmpeg-7.1.1'; require((src/'configure').is_file(),'FFmpeg Quellcode fehlt')
        sdk=run('xcrun','--sdk','macosx','--show-sdk-path'); clang=run('xcrun','--find','clang')
        for key in ('CC','CXX','CFLAGS','CPPFLAGS','LDFLAGS','SDKROOT','CPATH','LIBRARY_PATH','C_INCLUDE_PATH','CPLUS_INCLUDE_PATH','PKG_CONFIG','PKG_CONFIG_LIBDIR','ARCHFLAGS'): env.pop(key,None)
        env['SDKROOT']=sdk
        probe=t/'c11.c'; probe.write_text('#include <stdatomic.h>\n#include <stdint.h>\nint main(void){_Atomic int n=0; _Static_assert(sizeof(uint32_t)==4, "C11"); return atomic_load(&n);}\n')
        run(clang,'-std=c11','-arch','arm64','-isysroot',sdk,f'-mmacosx-version-min={MIN_MACOS}',probe,'-o',t/'c11',env=env); run(t/'c11',env=env)
        flags=['--disable-autodetect','--disable-shared','--enable-static','--disable-doc','--disable-debug','--disable-ffplay','--disable-ffprobe','--disable-network','--enable-videotoolbox','--enable-audiotoolbox','--enable-ffmpeg','--arch=arm64','--target-os=darwin',f'--cc={clang}',f'--host-cc={clang}',f'--host-cflags=-std=c11 -isysroot {sdk} -mmacosx-version-min={MIN_MACOS}',f'--host-ldflags=-isysroot {sdk} -mmacosx-version-min={MIN_MACOS}',f'--sysroot={sdk}',f'--extra-cflags=-mmacosx-version-min={MIN_MACOS}',f'--extra-ldflags=-mmacosx-version-min={MIN_MACOS}']
        try:
            run('/bin/sh','./configure',*flags,cwd=src,env=env)
        finally:
            config=src/'ffbuild/config.log'
            if config.is_file():
                shutil.copy2(config,out/'ffmpeg-config.log')
                print('Konfigurationslog gesichert:',out/'ffmpeg-config.log',flush=True)

        run('/usr/bin/make','-j'+str(min(os.cpu_count() or 2,8)),'ffmpeg',cwd=src,env=env)
        ff=res/'ffmpeg'; shutil.copy2(src/'ffmpeg',ff); binary(ff)
        enc=run(ff,'-hide_banner','-encoders',env=env); require('h264_videotoolbox' in enc and re.search(r'\baac\b',enc),'Encoder fehlt')
        license_text=run(ff,'-hide_banner','-L',env=env); require('Lesser General Public License' in license_text,'Unerwartete Lizenz')
        licenses=stage/'Lizenzhinweise'; licenses.mkdir(); shutil.copy2(archive,licenses/archive.name)
        for p in src.glob('COPYING*'): shutil.copy2(p,licenses/p.name)
        (licenses/'FFmpeg-Build.txt').write_text(url+'\nSHA256: '+sha(archive)+'\n'+license_text+'\n./configure '+' '.join(flags)+'\nmake ffmpeg\n')
        for lang in ('de','en'): shutil.copy2(ROOT/'docs'/f'HELP_{lang}.html',res/f'HELP_{lang}.html')
        reference_resources = [ROOT / 'docs' / 'commands.json']
        reference_resources.extend(ROOT / 'docs' / (stem + '.html') for stem in STEMS.values())
        reference_resources.extend(path for stem in STEMS.values()
                                   if (path := ROOT / 'docs' / (stem + '.pdf')).is_file())
        for resource in reference_resources:
            shutil.copy2(resource, res / resource.name)
        shutil.copytree(ROOT/'docs/help-assets', res/'help-assets')
        bundled_licenses=res/'Lizenzhinweise'; bundled_licenses.mkdir()
        for p in licenses.iterdir():
            if p.name.startswith('COPYING') or p.name=='FFmpeg-Build.txt': shutil.copy2(p,bundled_licenses/p.name)
        shutil.copy2(ROOT/'LICENSE',res/'LICENSE')
        retouch_model = prepare_model(res, bundled_licenses, target=TARGET)
        integ=ROOT/'Prototypes/Integration'; main_patch=integ/'main.swift'; patch=integ/'viewer.swift'
        sparkle = verified_distribution(t/'sparkle')
        frameworks = app/'Contents/Frameworks'
        frameworks.mkdir()
        framework = frameworks/'Sparkle.framework'
        shutil.copytree(sparkle/'Sparkle.framework', framework, symlinks=True)
        shutil.copy2(sparkle/'LICENSE', bundled_licenses/'Sparkle-LICENSE.txt')
        sparkle_version = framework/'Versions/B'
        for helper in (sparkle_version/'Autoupdate', sparkle_version/'Updater.app', *sorted((sparkle_version/'XPCServices').glob('*.xpc')), framework):
            run('/usr/bin/codesign','--force','--sign','-',helper)
        run('/usr/bin/codesign','--verify','--deep','--strict',framework)
        controller_sources, viewer_sources = navigation_sources()
        for sources,dest in [(controller_sources,mac/'FotoSort'),(viewer_sources,res/'viewer'),(importer_sources(),res/'importer')]:
            is_controller = dest == mac/'FotoSort'
            link = ['-F', frameworks, '-Xlinker', '-rpath', '-Xlinker', '@executable_path/../Frameworks'] if is_controller else []
            run('xcrun','swiftc','-target',TARGET,'-swift-version','5','-O',*link,*sources,'-o',dest,env=env)
            sparkle_dependency = ('@rpath/Sparkle.framework/Versions/B/Sparkle ',) if is_controller else ()
            binary(dest, sparkle_dependency)
        print(run(mac/'FotoSort','--export-selftest'))
        tree_result = run(res/'viewer','--folder-locks-selftest')
        require(tree_result.splitlines() == ['FOLDER LOCKS PASS', 'FILE TREE PRESENTATION PASS'], 'Ordnersperren und Dateibaum-Anzeige')
        print(tree_result)
        print(run(res/'viewer', '--working-position-selftest'))
        print(run_review_cursor_scenarios(res/'viewer'))
        print(run_tree_operations(res/"viewer"))
        print(run_tree_operations(res/"viewer", "--command-reference-selftest"))
        print(run(res/'viewer','--edit-workflow-selftest'))
        print(run_tree_operations(res/'viewer', '--photo-orientation-selftest'))
        print(run_tree_operations(res/'viewer', '--photo-region-selftest'))
        print(run_build39_scenarios(res/'viewer'))
        print(run_edit_workflow(res/'viewer',ff))
        print(run(res/'viewer','--correction-selftest'))
        print(run(res/'viewer','--upscale-selftest'))
        print(run(res/'viewer','--hdr-selftest'))
        print(red_eye_regression(viewer_sources,t,env))
        print(retouch_regression(viewer_sources,t,retouch_model,env))
        for name,extra in [("followup-tests",[]),("smudge-tests",["--smudge"]),("fullscreen-tests",["--fullscreen"])]:
            print(run(sys.executable,ROOT/'scripts/test_editing_followup.py',out/name,retouch_model,*extra,env=env,timeout=300))
        info=plistlib.loads((integ/'Info.plist').read_bytes()); info.update(CFBundleShortVersionString=APP_VERSION,CFBundleVersion=APP_BUILD,CFBundleIconFile='AppIcon.icns',LSMinimumSystemVersion=MIN_MACOS+'.0'); (app/'Contents/Info.plist').write_bytes(plistlib.dumps(info)); shutil.copy2(icon,res/'AppIcon.icns'); shutil.copy2(integ/'ViewerIcon.icns',res/'ViewerIcon.icns'); shutil.copy2(integ/'Logo.png',res/'Logo.png')
        for suite,exe in [("controller",mac/"FotoSort"),("viewer",res/"viewer")]:
            result=run(exe,"--navigation-selftest",timeout=60); verify_navigation_result(suite,result); print(result)
        source=t/'source'; dest=t/'target'; source.mkdir(); dest.mkdir(); f=source/'20200102.jpg'; f.write_bytes(b'FotoSort date test'); os.utime(f,(1578000000,1578000000)); plan=t/'plan.json'; imp=res/'importer'
        run(imp,'analyze',source,dest,'2020',plan); run(imp,'execute',plan); copies=list(dest.rglob('*.jpg')); require(len(copies)==1 and sha(copies[0])==sha(f),'Importtest'); require(abs(copies[0].stat().st_mtime-f.stat().st_mtime)<.001 and abs(copies[0].stat().st_birthtime-f.stat().st_birthtime)<.001,'Zeitstempel')
        foreign=source/'20190103.jpg'; foreign.write_bytes(b'foreign year synthetic')
        run(imp,'analyze',source,dest,'2020',plan)
        obj=json.loads(plan.read_text()); require(obj['outside']==1 and len(obj['entries'])==2,'Fremdjahr Analyse')
        run(imp,'execute',plan); other=dest/'2020/Andere-Jahre/20190103.jpg'
        require(other.is_file() and sha(other)==sha(foreign),'Fremdjahr Import')
        run(imp,'execute',plan); require(len(list(dest.rglob('*.jpg')))==2,'Wiederimport')
        require(sha(foreign)==sha(other),'Originalschutz')
        print(run(sys.executable, ROOT/'scripts/test_period_import.py', imp, mac/'FotoSort', env=env, timeout=60))
        print(run(sys.executable, ROOT/'scripts/test_import_ledger.py', imp, env=env, timeout=60))
        # Realer Encoder- und Rotationstest mit synthetischem Video und Audio.
        sample=t/'sample.mov'; converted=t/'converted.mp4'
        run(ff,'-nostdin','-f','lavfi','-i','testsrc2=size=320x240:rate=25','-f','lavfi','-i','sine=frequency=440','-t','1','-c:v','mpeg4','-c:a','aac',sample,env=env)
        run(ff,'-nostdin','-n','-i',sample,'-map','0:v:0','-map','0:a?','-vf','transpose=clock','-c:v','h264_videotoolbox','-q:v','65','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-movflags','+faststart',converted,env=env)
        run(ff,'-v','error','-i',converted,'-map','0:v:0','-map','0:a:0','-f','null','-',env=env); require(converted.stat().st_size>0,'Konvertierung leer')
        # Actual viewer executable, same temporary bundle layout as main.openDay.
        testapp=t/'Viewer Test.app'; tm=testapp/'Contents/MacOS'; tm.mkdir(parents=True)
        shutil.copy2(res/'viewer',tm/'Viewer');shutil.copy2(ff,tm/'ffmpeg')
        (testapp/'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':'Viewer','CFBundleIdentifier':'local.fotosort.integration.viewer','CFBundlePackageType':'APPL'}))
        gif=t/'sample.gif';run(ff,'-nostdin','-f','lavfi','-i','testsrc2=size=64x48:rate=5','-t','1',gif,env=env)
        for input,extension in [(sample,'.mp4'),(gif,'.png')]:
            before=sha(input); output=t/('viewer-output-'+input.suffix[1:]);output.mkdir()
            print(run(tm/'Viewer','--conversion-selftest',input,output,env=env))
            files=list(output.glob('*'+extension));require(len(files)==1 and files[0].stat().st_size>0 and sha(input)==before,'Viewer-Konvertierung oder Originalschutz fehlgeschlagen')
            if extension=='.png':
                require(files[0].read_bytes()[:8]==b'\x89PNG\r\n\x1a\n','PNG-Signatur falsch')
                checked=t/'decoded-gif-frame.png'
                run('/usr/bin/sips','-s','format','png',files[0],'--out',checked,env=env)
                require(checked.is_file() and checked.stat().st_size>8 and checked.read_bytes()[:8]==b'\x89PNG\r\n\x1a\n','Native PNG-Dekodierung fehlgeschlagen')
                print('PASS: PNG unabhängig mit macOS sips dekodiert')
            else:
                run(ff,'-v','error','-i',files[0],'-map','0:v:0','-map','0:a:0','-f','null','-',env=env)
        # Synthetic two-page PDF, no user files.
        pdf=t/'20200104.pdf'; pdfgen=t/'pdfgen.swift'; pdfgen.write_text("""import AppKit
import PDFKit
let doc=PDFDocument()
for i in 0..<2 { let im=NSImage(size:NSSize(width:72,height:144)); im.lockFocus(); NSColor.white.setFill(); NSBezierPath(rect:NSRect(x:0,y:0,width:72,height:144)).fill(); im.unlockFocus(); doc.insert(PDFPage(image:im)!,at:i) }
precondition(doc.write(to:URL(fileURLWithPath:CommandLine.arguments[1])))
"""); run('xcrun','swift',pdfgen,pdf,env=env)
        before=sha(pdf); output=t/'pdf-output';output.mkdir();run(tm/'Viewer','--conversion-selftest',pdf,output,env=env);require(len(list(output.glob('*.png')))==2 and sha(pdf)==before,'PDF Export/Originalschutz')
        shutil.copy2(pdf,source/pdf.name);run(imp,'analyze',source,dest,'2020',plan);run(imp,'execute',plan);require(any(sha(p)==before for p in dest.rglob('*.pdf')),'PDF Import')
        for suffix in ('bmp','tiff'):
            image=t/('sample.'+suffix);run('/usr/bin/sips','-s','format',suffix,next((t/'viewer-output-gif').glob('*.png')),'--out',image,env=env);output=t/('output-'+suffix);output.mkdir();before=sha(image);run(tm/'Viewer','--conversion-selftest',image,output,env=env);require(len(list(output.glob('*.png')))==1 and sha(image)==before,'Bildformat '+suffix)
        print('PASS: tatsächlicher Viewer im temporären App-Bundle: MOV und animiertes GIF, Originale unverändert')
        (stage/'Applications').symlink_to('/Applications'); (stage/'Installationshinweise.txt').write_text(f'FotoSort {APP_VERSION} (Build {APP_BUILD}) – Apple Silicon, macOS {MIN_MACOS} oder neuer.\nFotoSort.app auf Applications ziehen.\nAd-hoc-signiert, nicht notarisiert. Bei Gatekeeper-Hinweis nur nach eigener Prüfung über Systemeinstellungen > Datenschutz & Sicherheit freigeben. Keine globale Sicherheitsabschaltung.\nFFmpeg ist enthalten; Videokonvertierung verwendet Apple VideoToolbox.\n')
        uninstaller=stage/'FotoSort Uninstall.app'; um=uninstaller/'Contents/MacOS'; um.mkdir(parents=True)
        uninstall_resources = uninstaller/'Contents/Resources'
        uninstall_resources.mkdir()
        shutil.copy2(icon, uninstall_resources/'AppIcon.icns')
        (uninstaller/'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier':'local.fotosort.uninstaller','CFBundleExecutable':'Uninstall','CFBundleName':'FotoSort Uninstall','CFBundleIconFile':'AppIcon.icns','CFBundlePackageType':'APPL','CFBundleShortVersionString':APP_VERSION,'CFBundleVersion':'1'}))
        run('xcrun','swiftc','-target',TARGET,'-swift-version','5','-O',integ/'Uninstall.swift',integ/'DialogKeyboard.swift','-o',um/'Uninstall',env=env)
        run('/usr/bin/codesign','--force','--sign','-',uninstaller); run('/usr/bin/codesign','--verify','--deep','--strict',uninstaller)
        require(run(um/'Uninstall','--selftest') == 'PASS native uninstall: preserve/reset, active process, foreign identity, media', 'Deinstallation')
        shutil.copytree(uninstaller, res/uninstaller.name, symlinks=True)
        for exe in (ff,res/'viewer',res/'importer',app): run('/usr/bin/codesign','--force','--sign','-',exe)
        run('/usr/bin/codesign','--verify','--deep','--strict',app)
        with (stage/'Installationshinweise.txt').open('a') as notes: notes.write('\nDeinstallation: FotoSort schließen, FotoSort Uninstall.app aus diesem DMG öffnen. Einstellungen optional zurücksetzen.\n')
        image=out/f'FotoSort-{APP_VERSION}-macOS-arm64.dmg'; pending=out/'candidate.dmg'; run('/usr/bin/hdiutil','create','-volname',f'FotoSort {APP_VERSION}','-srcfolder',stage,'-format','UDZO',pending); run('/usr/bin/hdiutil','verify',pending)
        mount=t/'mounted'; mount.mkdir(); run('/usr/bin/hdiutil','attach','-readonly','-nobrowse','-mountpoint',mount,pending)
        try:
            mounted=mount/'FotoSort.app'; run('/usr/bin/codesign','--verify','--deep','--strict',mounted); binary(mounted/'Contents/Resources/ffmpeg'); run(mounted/'Contents/Resources/ffmpeg','-version',env=env); require((mount/'Applications').is_symlink() and os.readlink(mount/'Applications')=='/Applications','Programme-Link fehlt')
            mr=mounted/'Contents/Resources'
            for resource in reference_resources:
                require(sha(mr / resource.name) == sha(resource), f'Befehlsübersicht abweichend: {resource.name}')
            for lang in ('de','en'): require((mr/f'HELP_{lang}.html').read_bytes()==(ROOT/'docs'/f'HELP_{lang}.html').read_bytes(),'Hilfe-Ressource abweichend')
            for asset in (ROOT/'docs/help-assets').glob('*.jpg'):
                require(sha(mr/'help-assets'/asset.name) == sha(asset), f'Hilfe-Bild abweichend: {asset.name}')
            require((mr/'FotoSort Uninstall.app/Contents/MacOS/Uninstall').read_bytes() == (mount/'FotoSort Uninstall.app/Contents/MacOS/Uninstall').read_bytes(), 'Deinstaller abweichend')
            require((mr/'LICENSE').read_bytes()==(ROOT/'LICENSE').read_bytes(),'Lizenz abweichend')
            for p in bundled_licenses.iterdir(): require((mr/'Lizenzhinweise'/p.name).read_bytes()==p.read_bytes(),'FFmpeg-Lizenz abweichend')
            require(plistlib.loads((mounted/'Contents/Info.plist').read_bytes())['CFBundleShortVersionString']==APP_VERSION,'Bundle-Version abweichend')
        finally: run('/usr/bin/hdiutil','detach',mount)
        pending.rename(image); (out/(image.name+'.sha256')).write_text(sha(image)+'  '+image.name+'\n'); print('PASS: DMG',image,'SHA256',sha(image)); print('Offen: tatsächlicher GUI-Start nach Installation und Test auf macOS 27.0; keine Veröffentlichung.')
if __name__=='__main__':
    try: main()
    except Exception as e: print('ABBRUCH:',e,file=sys.stderr); sys.exit(1)
