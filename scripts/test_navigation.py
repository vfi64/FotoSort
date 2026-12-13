#!/usr/bin/env python3
"""Compile and test the actual controller/viewer without building FFmpeg or a DMG."""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from navigation_test_contract import verify_navigation_result

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New output directory below Download/")
    parser.add_argument("--negative-control", action="store_true", help="Test a broken navigation function in a temporary copy")
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ROOT / "Download") or output.exists():
        parser.error("Output must be a new directory below Download/")
    output.mkdir(parents=True)
    report = {"status": "FAIL", "scope": "native-navigation-only", "commands": [], "suites": {},
              "limitations": ["No DMG, GUI, real-year or CEWE acceptance; fixture directory removal is not a GUI removal test."]}

    def run(argv, label, timeout=300):
        try:
            p = subprocess.run(list(map(str, argv)), cwd=ROOT, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            report["commands"].append({"argv": list(map(str, argv)), "timeout": timeout})
            raise RuntimeError(label + " timed out")
        (output / (label + ".stdout.log")).write_text(p.stdout)
        (output / (label + ".stderr.log")).write_text(p.stderr)
        report["commands"].append({"argv": list(map(str, argv)), "returncode": p.returncode,
                                   "stdout": label + ".stdout.log", "stderr": label + ".stderr.log"})
        return p

    try:
        spec = importlib.util.spec_from_file_location("fotosort_builder", ROOT / "Prototypes/Integration/build-dmg.py")
        builder = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(builder)
        controller, viewer = builder.navigation_sources()
        sources = {"controller": controller, "viewer": viewer}
        paths = set(controller + viewer) | {ROOT / "scripts/navigation_test_contract.py", Path(__file__),
                                           ROOT / "Prototypes/Integration/build-dmg.py"}
        hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(paths)}
        report["source_hashes"] = hashes
        report["source_digest"] = hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest()
        report["head"] = run(["git", "rev-parse", "HEAD"], "head").stdout.strip()
        report["worktree"] = run(["git", "status", "--porcelain"], "worktree").stdout
        for key, command in [("swift", ["xcrun", "swiftc", "--version"]),
                             ("sdk", ["xcrun", "--sdk", "macosx", "--show-sdk-version"])]:
            p = run(command, key)
            if p.returncode: raise RuntimeError(key + " unavailable")
            report[key] = p.stdout.strip()
        target = "arm64-apple-macos" + builder.MIN_MACOS
        report["target"] = target
        for suite, inputs in sources.items():
            exe = output / suite
            command = ["xcrun", "swiftc", "-target", target, "-swift-version", "5", "-O",
                       "-module-cache-path", output / "module-cache", *inputs, "-o", exe]
            if run(command, suite + "-compile").returncode:
                raise RuntimeError(suite + " compilation failed; inspect compiler log")
            p = run([exe, "--navigation-selftest"], suite + "-run", timeout=60)
            checks = verify_navigation_result(suite, p.stdout, p.returncode)
            report["suites"][suite] = {"status": "PASS", "checks": checks,
                "sources": [str(p.relative_to(ROOT)) for p in inputs],
                "binary_sha256": hashlib.sha256(exe.read_bytes()).hexdigest()}
            print(f"{suite}: PASS ({len(checks)} checks)", flush=True)
        if args.negative_control:
            with tempfile.TemporaryDirectory(prefix="FotoSort-negative-") as temp:
                copies = []
                for i, original in enumerate(viewer):
                    folder = Path(temp) / str(i)
                    folder.mkdir()
                    copy = folder / original.name
                    shutil.copy2(original, copy)
                    copies.append(copy)
                    if original == ROOT / "Prototypes/Integration/Viewer/Navigation.swift":
                        text = copy.read_text()
                        old = 'case 126:return ctrl ? "back10":cmd ? "first":sh ? "up":"back"'
                        if text.count(old) != 1: raise RuntimeError("Negative control mutation anchor changed")
                        copy.write_text(text.replace(old, old[:-6] + '"next"'))
                mutant = Path(temp) / "viewer"
                p = run(["xcrun", "swiftc", "-target", target, "-swift-version", "5", "-O",
                         "-module-cache-path", output / "module-cache", *copies, "-o", mutant], "negative-compile")
                if p.returncode: raise RuntimeError("Negative control must compile")
                p = run([mutant, "--navigation-selftest"], "negative-run", timeout=60)
                if p.returncode != 1 or "T06a up arrow" not in p.stderr:
                    raise RuntimeError("Negative control did not fail the intended production check")
                try:
                    verify_navigation_result("viewer", p.stdout, p.returncode)
                except RuntimeError:
                    report["negative_control"] = {"status": "PASS", "detected_check": "T06a", "mutant_returncode": p.returncode}
                else:
                    raise RuntimeError("Build contract accepted negative control")
                print("negative control: PASS (T06a and build contract reject mutant)", flush=True)
        final = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(paths)}
        if final != hashes: raise RuntimeError("Source inputs changed during tests")
        report["status"] = "PASS"
        return 0
    except Exception as error:
        report["error"] = str(error)
        print("FAIL: " + str(error), file=sys.stderr)
        return 1
    finally:
        (output / "navigation-report.json").write_text(json.dumps(report, indent=2) + "\n")
        print("REPORT=" + str(output / "navigation-report.json"), flush=True)


if __name__ == "__main__":
    sys.exit(main())
