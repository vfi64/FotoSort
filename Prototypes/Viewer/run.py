#!/usr/bin/env python3
import json, os, plistlib, subprocess, sys, tempfile, hashlib
from pathlib import Path
if len(sys.argv)!=2: raise SystemExit("Aufruf: run.py TESTMEDIENVERZEICHNIS")
root=Path(sys.argv[1]).resolve(strict=True)
if not root.is_dir(): raise SystemExit("Kein Verzeichnis")
exts={".jpg",".jpeg",".heic",".nef",".dng",".png",".gif",".webp",".psd",".mov",".mp4",".m4v",".mpg"}
paths=[]
for base,dirs,files in os.walk(root,followlinks=False):
    dirs[:]=sorted(d for d in dirs if not d.startswith(".") and not (Path(base)/d).is_symlink())
    paths.extend(str(p) for n in sorted(files) if not n.startswith(".") and (p:=Path(base)/n).suffix.lower() in exts and not p.is_symlink() and p.is_file())
if not paths: raise SystemExit("Keine Testmedien")
app=Path(tempfile.mkdtemp(prefix="FotoSort-Viewer-"))/"FotoSort.app"; c=app/"Contents"; m=c/"MacOS"; r=c/"Resources"; m.mkdir(parents=True); r.mkdir()
manifest=json.dumps(paths); (r/"paths.json").write_text(manifest)
# Isolate index-based states by manifest. Disable legacy migration in this test launcher.
src=Path(__file__).with_name("main.swift").read_text().replace("local.fotosort.preview.v26", "local.fotosort.preview.no-migration")
(r/"main.swift").write_text(src)
(c/"Info.plist").write_bytes(plistlib.dumps(dict(CFBundleExecutable="FotoSortPreview",CFBundleIdentifier="local.fotosort.prototype."+hashlib.sha256(manifest.encode()).hexdigest()[:24],CFBundleName="FotoSort Vorschau",CFBundlePackageType="APPL",CFBundleVersion="1",NSHighResolutionCapable=True)))
subprocess.run(["xcrun","swiftc","-swift-version","5","-O",str(r/"main.swift"),"-o",str(m/"FotoSortPreview")],check=True)
subprocess.run(["/usr/bin/open",str(app)],check=True)
