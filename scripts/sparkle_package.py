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


def signed_appcast(image: Path, version: str, scratch: Path) -> Path:
    """Prepare and verify the appcast for the exact release DMG."""
    import shutil
    import xml.etree.ElementTree as ET

    if not version or any(not part.isdecimal() for part in version.split(".")):
        raise ValueError("Invalid update version")
    sparkle = verified_distribution(scratch / "sparkle")
    updates = scratch / "updates"
    updates.mkdir()
    appcast = updates / "appcast.xml"
    saved = image.with_name("appcast.xml")
    prefix = f"https://github.com/vfi64/FotoSort/releases/download/v{version}/"
    if saved.is_file():
        shutil.copyfile(saved, appcast)
    else:
        shutil.copy2(image, updates / image.name)
        subprocess.run([str(sparkle / "bin/generate_appcast"), "--account", SIGNING_ACCOUNT,
                        "--maximum-deltas", "0", "--download-url-prefix", prefix, str(updates)], check=True)
    verifier = [str(sparkle / "bin/sign_update"), "--account", SIGNING_ACCOUNT, "--verify"]
    subprocess.run([*verifier, str(appcast)], check=True)
    items = ET.parse(appcast).findall("./channel/item")
    if len(items) != 1:
        raise ValueError("Expected one release in the signed appcast")
    enclosure = items[0].find("enclosure")
    namespace = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
    if enclosure is None or enclosure.get("url") != prefix + image.name or enclosure.get("length") != str(image.stat().st_size):
        raise ValueError("Signed appcast does not match the release DMG")
    signature = enclosure.get(namespace + "edSignature")
    if not signature:
        raise ValueError("Signed DMG has no EdDSA signature in the appcast")
    subprocess.run([*verifier, str(image), signature], check=True)
    if not saved.exists():
        with saved.open("xb") as stream:
            stream.write(appcast.read_bytes())
    return appcast
