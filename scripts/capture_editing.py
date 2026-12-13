"""Capture real correction/retouch views using synthetic fixtures, without desktop capture."""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import os
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    parser.add_argument("--model",type=Path,required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists():
        parser.error("Output already exists; choose a fresh evidence directory")
    output.mkdir(parents=True)
    spec = importlib.util.spec_from_file_location("builder",ROOT/"Prototypes/Integration/build-dmg.py")
    builder = importlib.util.module_from_spec(spec); spec.loader.exec_module(builder)
    _, sources = builder.navigation_sources()
    files = []; original_hashes = {}
    for path in sources:
        if path == ROOT/"Prototypes/Integration/Viewer/main.swift":
            continue
        original_hashes[str(path.relative_to(ROOT))] = hashlib.sha256(path.read_bytes()).hexdigest()
        if path.name == "Corrections.swift":
            text = path.read_text(); anchor = "    let initial=canvas.correction\n"
            assert text.count(anchor) == 1
            # The fixture simulates four manual corner selections, not automatic building detection.
            text = text.replace(anchor, '    if perspective && u.lastPathComponent=="perspective-synthetic.png" {canvas.correction.points=[CGPoint(x:0.205,y:0.909),CGPoint(x:0.799,y:0.906),CGPoint(x:0.917,y:0.055),CGPoint(x:0.085,y:0.055)]}\n'+anchor)
            temporary = output/"Corrections-documentation.swift"; temporary.write_text(text); files.append(temporary)
        else:
            files.append(path)
    files.append(ROOT/"Prototypes/Integration/RetouchSnapshots.swift")
    binary = output/"editing-snapshots"
    compile_result = subprocess.run(["xcrun","swiftc","-target",builder.TARGET,"-swift-version","5","-O",*map(str,files),"-o",str(binary)],capture_output=True,text=True)
    (output/"compile.log").write_text(compile_result.stdout+compile_result.stderr)
    compile_result.check_returncode()
    manifest = {"scope":"Native production views, synthetic inputs; no desktop or external-app capture",
                "perspective_scope":"Four manually annotated fixture corners seeded in a temporary source copy",
                "source_sha256":original_hashes,"instrumented_corrections_sha256":hashlib.sha256(temporary.read_bytes()).hexdigest(),
                "fixture_sha256":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (ROOT/"Tests/Fixtures").glob("*.png")},"languages":{}}
    for language in ["de","en"]:
        folder = output/language; folder.mkdir()
        environment = dict(os.environ,FOTOSORT_SNAPSHOT_DIR=str(folder),FOTOSORT_SNAPSHOT_LANGUAGE=language)
        result = subprocess.run([str(binary),"--documentation-snapshots","--fixtures",str(ROOT/"Tests/Fixtures"),"--model",str(args.model.resolve())],env=environment,capture_output=True,text=True,timeout=90)
        (folder/"test.log").write_text(result.stdout+result.stderr)
        result.check_returncode()
        assert "EDITING_SNAPSHOTS_PASS "+language in result.stdout
        for name in ["redeye","perspective","retouch","smudge"]:
            destination = folder/(name+"-"+language+".jpg")
            subprocess.run(["/usr/bin/sips","-s","format","jpeg","-s","formatOptions","85",str(folder/(name+".png")),"--out",str(destination)],check=True,capture_output=True)
        manifest["languages"][language] = "PASS"
    (output/"capture-report.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("NATIVE_EDITING_SNAPSHOTS_PASS de en")


if __name__ == "__main__":
    main()
