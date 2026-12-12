#!/usr/bin/env python3
"""FotoSort sicher in den Papierkorb legen; Einstellungen optional zurücksetzen."""
import argparse
import os
import plistlib
import subprocess
import tempfile
from pathlib import Path

BUNDLE_ID = 'local.fotosort.integration'
APP = Path('/Applications/FotoSort.app')
DOMAINS = ('local.fotosort.integration.viewer', 'local.fotosort.language', 'local.fotosort.themes')

def check_app(app, expected):
    if app.is_symlink() or app.resolve() != app or not app.is_dir():
        raise RuntimeError('App fehlt oder ist ein Alias.')
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    if info.get('CFBundleIdentifier') != expected:
        raise RuntimeError('Fremde Anwendung: Abbruch.')

def idle():
    processes = subprocess.check_output(['/bin/ps','-axo','comm='], text=True)
    if any('/FotoSort.app/Contents/' in line for line in processes.splitlines()):
        raise RuntimeError('FotoSort läuft. Bitte alle Arbeiten abschließen und FotoSort schließen.')

def trash(path):
    subprocess.run(['/usr/bin/osascript','-e', 'on run argv\n tell application "Finder" to delete (POSIX file (item 1 of argv))\nend run',str(path)],check=True)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apply',action='store_true',help='Nach Bestätigung ausführen')
    p.add_argument('--reset-settings',action='store_true',help='Auch eindeutig zugeordnete Einstellungen zurücksetzen')
    a=p.parse_args()
    check_app(APP, BUNDLE_ID)
    domains=tuple(dict.fromkeys((BUNDLE_ID,)+DOMAINS)) if a.reset_settings else ()
    print('Papierkorb:',APP)
    print('Einstellungen:', ', '.join(domains) if domains else 'bleiben erhalten')
    print('Fotos, Videos, Arbeitsverzeichnisse und Journale bleiben unverändert.')
    if not a.apply: return
    idle()
    if input('Zur Bestätigung ENTFERNEN eingeben: ') != 'ENTFERNEN': return
    idle(); check_app(APP,BUNDLE_ID)
    # Einstellungen vor jeder Änderung exportieren; Sicherung bleibt im Papierkorb.
    with tempfile.TemporaryDirectory(prefix='FotoSort-uninstall-') as tmp:
        backup=Path(tmp)/'FotoSort-Einstellungen'; backup.mkdir()
        existing=[]
        for domain in domains:
            probe=subprocess.run(['/usr/bin/defaults','read',domain],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            if probe.returncode==0:
                subprocess.run(['/usr/bin/defaults','export',domain,str(backup/(domain+'.plist'))],check=True,stdout=subprocess.DEVNULL)
                existing.append(domain)
        if existing: trash(backup)
        idle(); check_app(APP,BUNDLE_ID); trash(APP)
        if APP.exists(): raise RuntimeError('App wurde nicht entfernt; Einstellungen bleiben erhalten.')
        for domain in existing:
            subprocess.run(['/usr/bin/defaults','delete',domain],check=True,stdout=subprocess.DEVNULL)
            print('Einstellungen zurückgesetzt:',domain)
    print('FotoSort in den Papierkorb gelegt.')

if __name__=='__main__': main()
