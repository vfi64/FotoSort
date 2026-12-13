"""Compile the canonical production sources and run the native retouch contract."""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--model", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists():
        parser.error("Output already exists; preserve the previous evidence and choose a new directory")
    output.mkdir(parents=True)
    spec = importlib.util.spec_from_file_location("fotosort_builder", ROOT/"Prototypes/Integration/build-dmg.py")
    builder = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(builder)
    _, sources = builder.navigation_sources()
    entry = ROOT/"Prototypes/Integration/RetouchTests.swift"
    sources = [source for source in sources if source != ROOT/"Prototypes/Integration/Viewer/main.swift"]+[entry]
    report = {"status": "FAIL", "target": builder.TARGET,
              "scope": "Actual production viewer, mask, Core ML renderer and PNG export; synthetic inputs",
              "source_sha256": {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources},
              "model_sha256": {str(path.relative_to(args.model)): hashlib.sha256(path.read_bytes()).hexdigest()
                               for path in sorted(args.model.rglob("*")) if path.is_file()}}
    report["compiler"] = subprocess.check_output(["xcrun","swiftc","--version"],text=True).strip()
    report["sdk"] = subprocess.check_output(["xcrun","--sdk","macosx","--show-sdk-version"],text=True).strip()
    try:
        result = builder.retouch_regression(builder.navigation_sources()[1],output,args.model.resolve())
        (output/"test.log").write_text(result+"\n")
        report.update(status="PASS", expected_cases=35, result=result,
                      binary_sha256=hashlib.sha256((output/"RetouchRegression").read_bytes()).hexdigest())
    except Exception as error:
        report["error"] = str(error)
        raise
    finally:
        (output/"retouch-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print(result)


if __name__ == "__main__":
    main()
