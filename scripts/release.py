#!/usr/bin/env python3
"""Öffentliches FotoSort-Release: Vorprüfung, Build, Veröffentlichung, Verifikation.
Aufruf: python3 scripts/release.py VERSION DMG --publish
Ohne --publish nur Vorprüfung. Wiederaufnahme mit denselben Argumenten.
"""
import argparse, hashlib, json, pathlib, re, subprocess, sys, tempfile
if sys.version_info < (3, 11):
    sys.exit("ABBRUCH: Der Release-Lauf benötigt Python 3.11 oder neuer.")
ROOT=pathlib.Path(__file__).resolve().parents[1]
from sparkle_package import signed_appcast
from command_reference import STEMS
from generate_docs import build_facts
from test_tree_operations import run_tree_operations
REPO='vfi64/FotoSort'
def req(ok,msg):
    if not ok: raise RuntimeError(msg)
def run(*a):
    p=subprocess.run(list(map(str,a)),cwd=ROOT,capture_output=True,text=True)
    print(a[0],a[1], 'rc=',p.returncode,flush=True)
    if p.returncode:
        for line in p.stderr.splitlines():
            line=re.sub(r'/Users/[^/\s]+/', '~/ ',line).replace('~/ ','~/')
            line=re.sub(r'github_pat_[A-Za-z0-9_]+|gh[pousr]_[A-Za-z0-9_]+|[\w.%+-]+@[\w.-]+\.[A-Za-z]{2,}', '[REDACTED]',line)
            print(line[:500],file=sys.stderr)
    req(p.returncode==0,'Befehl fehlgeschlagen: '+str(a[:2]))
    return p.stdout.strip()
def sha(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def public_repository():
    j=json.loads(run('gh','repo','view',REPO,'--json','nameWithOwner,isPrivate,viewerPermission')); req(not j['isPrivate'] and j['nameWithOwner']==REPO and j['viewerPermission'] in ('ADMIN','MAINTAIN','WRITE'),'Repository/Berechtigung')
RULES={'local-home':r'/Users/[^/\s]+/','nas':r'/Volumes/photo/','token':r'github_pat_[A-Za-z0-9_]+|ghp_[A-Za-z0-9]{20,}','key':r'-----BEGIN [A-Z ]*PRIVATE KEY-----','email':r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'}
def scan(paths):
    findings=[]
    for name in paths:
        p=ROOT/name
        if p.is_symlink(): findings.append((name,0,'symlink')); continue
        if not p.is_file(): continue
        if p.suffix.lower() not in ('.md','.swift','.py','.sh','.plist','.txt','.json','.html','.css','.yml','.yaml'): continue
        for i,line in enumerate(p.read_text(errors='strict').splitlines(),1):
            for rule,pat in RULES.items():
                for match in re.finditer(pat,line):
                    if rule=='local-home' and name=='docs/DECISIONS.md' and match.group()=='/Users/hof/': continue
                    if rule=='email' and match.group()=='git@github.com': continue
                    findings.append((name,i,rule))
    for f in findings: print('Datenschutz:',*f)
    req(not findings,'Datenschutzbefunde prüfen')
def verify_packaged_help(resources, docs):
    expected = [docs / f"HELP_{language}.html" for language in ("de", "en")]
    expected.extend(path for path in (docs / "help-assets").rglob("*") if path.is_file())
    if (docs / "commands.json").is_file():
        expected.append(docs / "commands.json")
        for stem in STEMS.values():
            expected.append(docs / (stem + ".html"))
            pdf = docs / (stem + ".pdf")
            if pdf.is_file():
                expected.append(pdf)
    for source in expected:
        name = source.relative_to(docs)
        packaged = resources / name
        req(packaged.is_file() and sha(packaged) == sha(source),
            f"Offline-Hilfe im DMG fehlt oder weicht ab: {name}")


def verify_review_batching(viewer):
    result = run_tree_operations(viewer)
    for check in (
        "twenty fast decisions defer all project-file rewrites",
        "one debounced project replacement persists the twenty decisions",
        "viewer close commits pending review changes before another year or export",
        "graceful termination saves pending review changes",
        "a busy project blocks closing and retains pending review changes",
        "continuous decisions respect the five-second ceiling with a simulated clock",
        "native timer saves during continuous decisions with scheduling tolerance",
        "failed-write backoff doubles and caps at sixty seconds",
        "a new write failure starts a fresh backoff",
        "the second automatic retry backs off to four seconds",
        "new decisions keep the two-second retry delay after a failed write",
        "explicit close without backup discards pending project changes and preserves file attributes",
        "explicit quit without backup discards pending project changes and preserves file attributes",
    ):
        req(f"TREE OPERATIONS PASS {check}" in result.splitlines(),
            f"Releaseprüfung zur Projektsicherung fehlt: {check}")

def main():
    ap=argparse.ArgumentParser(); ap.add_argument('version'); ap.add_argument('image',type=pathlib.Path); ap.add_argument('--publish',action='store_true'); ap.add_argument('--notes-file',type=pathlib.Path); a=ap.parse_args(); req(re.fullmatch(r'\d+\.\d+\.\d+',a.version),'Version'); tag='v'+a.version; image=a.image.resolve(); checksum=image.with_name(image.name+'.sha256'); req(image.name==f'FotoSort-{a.version}-macOS-arm64.dmg','Dateiname'); req(checksum.read_text().split()[0]==sha(image),'Prüfsumme'); public_repository(); req(run('git','branch','--show-current')=='main','Branch'); req(not run('git','ls-files','--','Download','TestData'),'Private Pfade versioniert'); run('git','check-ignore','--no-index','Download/test'); req(run('git','remote','get-url','origin') in ('https://github.com/vfi64/FotoSort.git','https://github.com/vfi64/FotoSort','git@github.com:vfi64/FotoSort.git'),'Remote'); req(not run('git','status','--porcelain'),'Worktree nicht sauber'); head=run('git','rev-parse','HEAD'); remote=run('git','ls-remote','origin','refs/heads/main').split()[0]; req(remote==head,'Remote abweichend'); scan([n for n in run('git','ls-files').splitlines() if n!='scripts/release.py']); run('hdiutil','verify',image)
    facts = build_facts(ROOT)
    req(a.version == facts["APP_VERSION"], "Release-Version weicht vom Quellstand ab")
    print(run(sys.executable, ROOT / "scripts/generate_docs.py", "--check"), flush=True)
    with tempfile.TemporaryDirectory() as td:
        mount=pathlib.Path(td)/'mount'; mount.mkdir(); run('hdiutil','attach','-readonly','-nobrowse','-mountpoint',mount,image)
        try:
            import plistlib
            app=mount/'FotoSort.app'; run('codesign','--verify','--deep','--strict',app); metadata=plistlib.loads((app/'Contents/Info.plist').read_bytes()); req(metadata['CFBundleShortVersionString']==a.version,'App-Version')
            req(metadata["CFBundleVersion"] == facts["APP_BUILD"], "DMG-Build weicht vom Quellstand ab")
            if tuple(map(int, a.version.split("."))) >= (1, 3, 4):
                verify_packaged_help(app / "Contents" / "Resources", ROOT / "docs")
            if tuple(map(int, a.version.split("."))) >= (1, 3, 3):
                verify_review_batching(app / "Contents" / "Resources" / "viewer")
        finally: run('hdiutil','detach',mount)
    if not a.publish: print('PASS: Vorprüfung'); return
    with tempfile.TemporaryDirectory(prefix='FotoSort-release-') as scratch:
        publish(a.version,tag,image,checksum,head,metadata,pathlib.Path(scratch),
                notes_file=a.notes_file, extra_files=tuple(ROOT / "docs" / (stem + ".pdf") for stem in STEMS.values()))

def publish(version,tag,image,checksum,head,metadata,scratch,*,notes_file=None,extra_files=()):
    if notes_file is not None:
        notes_file = notes_file.resolve(strict=True)
        req(notes_file.is_file() and bool(notes_file.read_text(encoding="utf-8").strip()), "Release Notes fehlen")
    for asset in extra_files:
        req(asset.is_file(), f"Release-Datei fehlt: {asset.name}")
    updates = signed_appcast(image, version, scratch) if metadata.get("SUFeedURL") else ()
    files = [image, checksum, *updates, *extra_files]
    req(len({file.name for file in files}) == len(files), "Doppelte Release-Dateinamen")
    local=run('git','tag','-l',tag)
    if local: req(run('git','rev-list','-n','1',tag)==head,'Tag verweist auf anderen Commit')
    else: run('git','tag','-a',tag,'-m','FotoSort '+version)
    rt=run('git','ls-remote','origin','refs/tags/'+tag,'refs/tags/'+tag+'^{}')
    if rt: req(any(x.split()[0]==head for x in rt.splitlines()),'Remote-Tag abweichend')
    if not rt: run('git','push','origin','refs/tags/'+tag)
    public_repository()
    p=subprocess.run(['gh','release','view',tag,'--repo',REPO,'--json','tagName,assets'],cwd=ROOT,capture_output=True,text=True)
    if p.returncode:
        # Only create if the API confirms absence; other failures stop.
        req('not found' in p.stderr.lower(),'Release-Abfrage fehlgeschlagen')
        notes = ['--notes-file', notes_file] if notes_file else ['--notes', 'Apple Silicon. macOS 27.0 oder neuer. FFmpeg enthalten.']
        run('gh','release','create',tag,*files,'--repo',REPO,'--verify-tag','--title','FotoSort '+version,*notes)
    else:
        assets={x['name'] for x in json.loads(p.stdout)['assets']}; missing=[x for x in files if x.name not in assets]
        if missing: run('gh','release','upload',tag,*missing,'--repo',REPO)
    with tempfile.TemporaryDirectory() as td:
        run('gh','release','download',tag,'--repo',REPO,'--dir',td); req(all(sha(pathlib.Path(td)/file.name) == sha(file) for file in files),'Remote Assets abweichend')
    req(run('git','ls-remote','origin','refs/heads/main').split()[0]==head,'Remote Commit'); print('PASS: Öffentliches Release verifiziert')
if __name__=='__main__':
    try: main()
    except Exception as e: print('ABBRUCH:',e,file=sys.stderr); sys.exit(1)
