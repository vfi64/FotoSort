"""Pinned pure-data LaMa assets; build-time compilation, offline app inference."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import uuid

REVISION = "5ed76e3799ab4cad31381750d29880c267477e18"
REPOSITORY = "mlboydaisuke/LaMa-CoreML"
FILES = {
    "LaMa.mlpackage/Data/com.apple.CoreML/model.mlmodel": "06a100ef99e0fd16326a3a8c4a687d13f7b26f544ea906a75338932d8554f953",
    "LaMa.mlpackage/Data/com.apple.CoreML/weights/weight.bin": "d0541f6044a94cd4982bfdac074fc1ccfe11d8f1f590c299d6b5071b501fc184",
    "LaMa.mlpackage/Manifest.json": "c814fff3cedf827c044094545ef80b0280b6cb8dd0e5c0bcf69fd31921191e58",
    "README.md": "2be5f58cc1dcca57b945aa348cf5b4ac78b35c6faea218abb063db73c66da9c8",
}
LICENSE_COMMIT = "552cd55c94c9a143080aa855e7a8bdb2998d55bb"
LICENSE_URL = f"https://raw.githubusercontent.com/advimman/lama/{LICENSE_COMMIT}/LICENSE"
LICENSE_SHA256 = "4ceeeac5a802e86c413c22b16cce8e9a22027b0250c97e6f8ac97c14cf0542c0"


def sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verified_asset(path: Path, expected: str, url: str) -> Path:
    if path.is_symlink():
        raise RuntimeError(f"Model asset is a symlink: {path.name}")
    if path.exists():
        if not path.is_file() or sha256(path) != expected:
            raise RuntimeError(f"Model cache integrity mismatch: {path.name}; evidence retained")
        return path
    path.parent.mkdir(parents=True, exist_ok=True)
    partial = path.with_name(path.name + ".download-" + uuid.uuid4().hex)
    subprocess.run(["/usr/bin/curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
                    "--max-time", "600", "--output", str(partial), url], check=True)
    if sha256(partial) != expected:
        raise RuntimeError(f"Downloaded model asset hash mismatch: {path.name}; evidence retained at {partial}")
    if path.exists():
        raise RuntimeError("Model cache changed during download")
    partial.rename(path)
    return path


def prepare_model(resources: Path, licenses: Path, *, target: str) -> Path:
    root = Path(__file__).resolve().parents[1]
    cache = Path(os.environ.get("FOTOSORT_MODEL_CACHE", root / "Download" / "model-cache" / REVISION))
    records = []
    for relative, expected in FILES.items():
        path = verified_asset(cache / relative, expected, f"https://huggingface.co/{REPOSITORY}/resolve/{REVISION}/{relative}")
        records.append({"path": relative, "sha256": expected, "size": path.stat().st_size})
    license_path = verified_asset(cache / "LaMa-LICENSE.txt", LICENSE_SHA256, LICENSE_URL)
    output = resources / "LaMa.mlmodelc"
    if output.exists():
        raise RuntimeError("Compiled model destination already exists")
    with tempfile.TemporaryDirectory(prefix="FotoSort-CoreML-") as temporary:
        folder = Path(temporary)
        source = folder / "main.swift"
        source.write_text('''import Foundation
import CoreML
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let compiled = try MLModel.compileModel(at: input)
try FileManager.default.copyItem(at: compiled, to: output)
let configuration = MLModelConfiguration(); configuration.computeUnits = .all
let model = try MLModel(contentsOf: output, configuration: configuration)
for key in ["image", "mask"] {
    guard let constraint = model.modelDescription.inputDescriptionsByName[key]?.imageConstraint,
          constraint.pixelsWide == 800, constraint.pixelsHigh == 800 else { fatalError("Invalid LaMa interface") }
}
guard model.modelDescription.outputDescriptionsByName["output"]?.imageConstraint != nil else { fatalError("Missing image output") }
print("RETOUCH_MODEL_PACKAGE_PASS")
''')
        compiler = folder / "compile-model"
        subprocess.run(["xcrun", "swiftc", "-target", target, "-swift-version", "5", "-O", str(source), "-o", str(compiler)], check=True)
        subprocess.run([str(compiler), str(cache / "LaMa.mlpackage"), str(output)], check=True, timeout=300)
    licenses.mkdir(parents=True, exist_ok=True)
    shutil.copy2(license_path, licenses / "LaMa-Apache-2.0.txt")
    shutil.copy2(cache / "README.md", licenses / "LaMa-MODEL-CARD.md")
    (licenses / "LaMa-NOTICE.txt").write_text(
        "LaMa: Resolution-robust Large Mask Inpainting with Fourier Convolutions.\n"
        "Upstream authors: advimman/lama (https://github.com/advimman/lama).\n"
        "Core ML conversion: john-rocky (Daisuke Majima); distributed by mlboydaisuke/LaMa-CoreML.\n"
        "Model and conversion declared Apache-2.0. See LaMa-Apache-2.0.txt and the original model card.\n"
        "FotoSort compiles the pinned model package for local Core ML inference; no retraining.\n")
    (licenses / "LaMa-provenance.json").write_text(json.dumps({
        "repository": REPOSITORY, "revision": REVISION, "source_files": records,
        "license_url": LICENSE_URL, "license_sha256": LICENSE_SHA256,
        "processing": "on-device Core ML; no photo upload", "build_target": target,
    }, indent=2) + "\n")
    return output
