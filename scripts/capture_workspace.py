"""Capture the native Viewer and editing windows from a built FotoSort disk image.

The Viewer fits vertical panel captures to their visible content to omit unused space.
"""
import argparse
import json
import os
import plistlib
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = {
    "viewer": "workspace",
    "tools": "toolbar",
    "tree": "tree",
    "metadata": "metadata",
    "keyboard": "help",
    "themes": "themes",
    "color": "color",
    "horizon": "horizon",
    "filter": "filter",
    "date": "date",
    "quality": "quality",
    "curve-red": "curve-red",
    "curve-green": "curve-green",
    "curve-blue": "curve-blue",
}


def run(*arguments, **kwargs):
    return subprocess.run(arguments, check=True, capture_output=True, text=True, **kwargs)


def capture(viewer, output, workspace, language):
    fixtures = ROOT / "Tests" / "Fixtures"
    contents = workspace / "FotoSortDocumentation.app" / "Contents"
    resources = contents / "Resources"
    executable = contents / "MacOS" / "Viewer"
    resources.mkdir(parents=True)
    executable.parent.mkdir()
    shutil.copy2(viewer, executable)
    shutil.copy2(viewer.parent / "ViewerIcon.icns", resources / "ViewerIcon.icns")
    (contents / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleExecutable": "Viewer",
        "CFBundleIconFile": "ViewerIcon.icns",
        "CFBundleIdentifier": f"local.fotosort.documentation.{language}",
        "CFBundlePackageType": "APPL",
    }))

    archive = workspace / "Originale"
    project = workspace / "Fotoprojekt"
    year = project / "2025"
    archive.mkdir()
    names = {
        "de": ("Sommerferien", "Herbstreise", "Kueste", "Himmelfahrt", "Platz"),
        "en": ("Summer trip", "Autumn trip", "Coast", "Ascension", "Square"),
    }
    summer, autumn, coast, ascension, square = names[language]
    photos = {
        f"{summer}/07-02/{coast}.jpg": "horizon-synthetic",
        f"{summer}/07-02/aussortiert/{coast}-02.jpg": "horizon-synthetic",
        f"{summer}/07-06/{square}.jpg": "perspective-synthetic",
        f"05-29-{ascension}/{square}.jpg": "perspective-synthetic",
        "06-02/01.jpg": "object-removal-synthetic",
        "09-01/01.jpg": "object-removal-synthetic",
        "Familie/Portraet.jpg": "redeye-synthetic",
        "Natur/Kueste.jpg": "horizon-synthetic",
        "Andere-Jahre/01.jpg": "perspective-synthetic",
        "Datum_unbekannt/01.jpg": "horizon-synthetic",
    }
    (year / autumn).mkdir(parents=True)
    for name, fixture in photos.items():
        dest = year / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        run("/usr/bin/sips", "-s", "format", "jpeg", fixtures / (fixture + ".png"), "--out", dest)
    for name, value in {
        "paths": [str(year / name) for name in photos],
        "day": str(year),
        "target": str(project),
        "source": str(archive),
    }.items():
        (resources / f"{name}.json").write_text(json.dumps(value))

    raw = workspace / "screenshots"
    raw.mkdir()
    environment = dict(os.environ, FOTOSORT_SNAPSHOT_DIR=str(raw), FOTOSORT_SNAPSHOT_LANGUAGE=language)
    result = run(executable, "--documentation-snapshots", env=environment, timeout=100)
    (output / f"capture-{language}.log").write_text(result.stdout + result.stderr)
    for name, image in ASSETS.items():
        run("/usr/bin/sips", "-s", "format", "jpeg", "-s", "formatOptions", "90",
            raw / f"{image}.png", "--out", output / f"{name}-{language}.jpg")


def capture_about(app, output, workspace, language):
    contents = app / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    for name in ("Logo.png", "AppIcon.icns"):
        if not (contents / "Resources" / name).is_file():
            raise ValueError(f"Missing FotoSort branding in the app bundle: {name}")

    raw = workspace / "about-capture"
    raw.mkdir()
    environment = dict(os.environ, FOTOSORT_SNAPSHOT_DIR=str(raw), FOTOSORT_SNAPSHOT_LANGUAGE=language)
    run(contents / "MacOS" / info["CFBundleExecutable"], "--documentation-snapshots", env=environment, timeout=30)
    run("/usr/bin/sips", "-s", "format", "jpeg", "-s", "formatOptions", "90",
        raw / "about.png", "--out", output / f"about-{language}.jpg")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir()
    with tempfile.TemporaryDirectory(prefix="FotoSort-docs-") as directory:
        workspace = Path(directory).resolve()
        mounted = workspace / "mounted"
        mounted.mkdir()
        run("/usr/bin/hdiutil", "attach", "-readonly", "-nobrowse", "-mountpoint", mounted, args.image.resolve())
        try:
            app = mounted / "FotoSort.app"
            viewer = app / "Contents" / "Resources" / "viewer"
            for language in ("de", "en"):
                language_workspace = workspace / language
                capture(viewer, args.output, language_workspace, language)
                capture_about(app, args.output, language_workspace, language)
        finally:
            run("/usr/bin/hdiutil", "detach", mounted)
    print("BILINGUAL WORKSPACE CAPTURE PASS")


if __name__ == "__main__":
    main()
