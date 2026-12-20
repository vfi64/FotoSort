"""Capture only the changed image-editing UI from isolated synthetic work folders."""
from pathlib import Path
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile

root = Path.cwd()
viewer = Path(sys.argv[1]).resolve()
assets = Path(sys.argv[2]).resolve()
shots = ("photo-selection", "photo-paste", "photo-fill", "photo-subject")
assets.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix="FotoSort-photo-docs-") as directory:
    work = Path(directory).resolve()
    for lang in ("de", "en"):
        base = work / lang
        resources = base / "FotoSortDocumentation.app/Contents/Resources"
        executable = resources.parent / "MacOS/Viewer"
        resources.mkdir(parents=True)
        executable.parent.mkdir()
        shutil.copy2(viewer, executable)
        shutil.copy2(root / "docs/commands.json", resources / "commands.json")
        for icon in ("Logo.png", "ViewerIcon.icns"):
            shutil.copy2(root / "Prototypes/Integration" / icon, resources / icon)
        (resources.parent / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": "Viewer", "CFBundleIconFile": "ViewerIcon.icns",
            "CFBundleIdentifier": f"local.fotosort.documentation.session.{lang}", "CFBundlePackageType": "APPL",
        }))
        archive = base / "Archive"
        project = base / "Photo project"
        year = project / "2025"
        day = year / "01-02"
        raw = base / "captures"
        archive.mkdir()
        day.mkdir(parents=True)
        raw.mkdir()
        file = day / ("Portraet.png" if lang == "de" else "Portrait.png")
        shutil.copy2(root / "Tests/Fixtures/redeye-synthetic.png", file)
        for key, value in {"paths":[str(file)], "day":str(year), "target":str(project), "source":str(archive)}.items():
            (resources / f"{key}.json").write_text(json.dumps(value))
        env = dict(os.environ, FOTOSORT_SNAPSHOT_DIR=str(raw), FOTOSORT_SNAPSHOT_LANGUAGE=lang)
        subprocess.run([executable, "--documentation-snapshots", "--photo-session-snapshots"], env=env, check=True, timeout=40)
        for shot in shots:
            subprocess.run(["/usr/bin/sips", "-s", "format", "jpeg", "-s", "formatOptions", "90",
                            raw / f"{shot}.png", "--out", assets / f"{shot}-{lang}.jpg"], check=True, capture_output=True)
