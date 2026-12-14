"""Pinned native Sparkle distribution for FotoSort builds and release signing."""
import hashlib
import os
from pathlib import Path
import subprocess
import tarfile

VERSION = "2.10.1"
SHA256 = "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27"
SOURCE = f"https://github.com/sparkle-project/Sparkle/releases/download/{VERSION}/Sparkle-{VERSION}.tar.xz"
SIGNING_ACCOUNT = "local.fotosort.integration"


def verified_distribution(destination: Path) -> Path:
    destination.mkdir()
    archive = Path(os.environ.get("FOTOSORT_SPARKLE_ARCHIVE", destination / "Sparkle.tar.xz"))
    if "FOTOSORT_SPARKLE_ARCHIVE" not in os.environ:
        subprocess.run(["/usr/bin/curl", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                        "--proto-redir", "=https", "--max-time", "120", "--output", str(archive), SOURCE], check=True)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != SHA256:
            raise ValueError("Sparkle archive does not match the pinned SHA-256")
    with tarfile.open(archive, "r:xz") as package:
        package.extractall(destination, filter="data")
    return destination


def _app_manifest(bundle: Path) -> dict:
    entries = {}
    for path in bundle.rglob("*"):
        name = path.relative_to(bundle)
        if path.is_symlink():
            entries[name] = ("link", os.readlink(path))
        elif path.is_file():
            with path.open("rb") as stream:
                entries[name] = ("file", hashlib.file_digest(stream, "sha256").hexdigest())
    return entries


def signed_appcast(image: Path, version: str, scratch: Path) -> tuple[Path, Path]:
    """Prepare a signed update archive containing the exact app in the tested DMG."""
    import shutil
    import xml.etree.ElementTree as ET

    if not version or any(not part.isdecimal() for part in version.split(".")):
        raise ValueError("Invalid update version")
    sparkle = verified_distribution(scratch / "sparkle")
    updates = scratch / "updates"
    updates.mkdir()
    archive = updates / (image.stem + "-update.zip")
    appcast = updates / "appcast.xml"
    saved_archive = image.with_name(archive.name)
    saved_appcast = image.with_name(appcast.name)
    mount = scratch / "mounted"
    mount.mkdir()
    prefix = f"https://github.com/vfi64/FotoSort/releases/download/v{version}/"

    def run(*args):
        subprocess.run(list(map(str, args)), check=True, timeout=180)

    run("/usr/bin/hdiutil", "attach", "-readonly", "-nobrowse", "-mountpoint", mount, image)
    try:
        app = mount / "FotoSort.app"
        run("/usr/bin/codesign", "--verify", "--deep", "--strict", app)
        expected = _app_manifest(app)
        cached = saved_archive.is_file() and saved_appcast.is_file()
        if cached:
            shutil.copyfile(saved_archive, archive)
            shutil.copyfile(saved_appcast, appcast)
        else:
            run("/usr/bin/ditto", "-c", "-k", "--keepParent", app, archive)
            run(sparkle / "bin/generate_appcast", "--account", SIGNING_ACCOUNT, "--maximum-deltas", "0",
                "--download-url-prefix", prefix, updates)
        verifier = [sparkle / "bin/sign_update", "--account", SIGNING_ACCOUNT, "--verify"]
        run(*verifier, appcast)
        items = ET.parse(appcast).findall("./channel/item")
        if len(items) != 1:
            raise ValueError("Expected one release in the signed appcast")
        enclosure = items[0].find("enclosure")
        namespace = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
        if enclosure is None or enclosure.get("url") != prefix + archive.name or enclosure.get("length") != str(archive.stat().st_size):
            raise ValueError("Signed appcast does not match the Sparkle update archive")
        signature = enclosure.get(namespace + "edSignature")
        if not signature:
            raise ValueError("Update archive has no EdDSA signature in the appcast")
        run(*verifier, archive, signature)
        unpacked = scratch / "unpacked"
        unpacked.mkdir()
        run("/usr/bin/ditto", "-x", "-k", archive, unpacked)
        restored_app = unpacked / app.name
        run("/usr/bin/codesign", "--verify", "--deep", "--strict", restored_app)
        if _app_manifest(restored_app) != expected or sorted(p.name for p in unpacked.glob("*.app")) != [app.name]:
            raise ValueError("Update archive and DMG app differ")
        if not cached:
            for source, target in [(archive, saved_archive), (appcast, saved_appcast)]:
                staging = target.with_name(target.name + ".pending")
                shutil.copyfile(source, staging)
                staging.replace(target)
    finally:
        run("/usr/bin/hdiutil", "detach", mount)
    return archive, appcast
