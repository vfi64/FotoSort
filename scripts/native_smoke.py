#!/usr/bin/env python3
"""Compile FotoSort's production executables and run headless macOS tests."""
import importlib.util
import shutil
import sys
import tempfile
from pathlib import Path
from sparkle_package import verified_distribution
from test_tree_operations import run_build39_scenarios, run_review_cursor_scenarios, run_tree_operations

ROOT = Path(__file__).resolve().parents[1]
INTEGRATION = ROOT / "Prototypes/Integration"


def main():
    spec = importlib.util.spec_from_file_location("package_builder", INTEGRATION / "build-dmg.py")
    builder = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(builder)
    with tempfile.TemporaryDirectory(prefix="FotoSort-native-ci-") as temporary:
        root = Path(temporary)
        sparkle = verified_distribution(root / "sparkle")
        frameworks = root / "Frameworks"
        frameworks.mkdir()
        shutil.copytree(sparkle / "Sparkle.framework", frameworks / "Sparkle.framework", symlinks=True)
        controller_sources, viewer_sources = builder.navigation_sources()
        binaries = [("controller", controller_sources, ["-F", frameworks, "-Xlinker", "-rpath", "-Xlinker", "@executable_path/Frameworks"]),
                    ("viewer", viewer_sources, []),
                    ("importer", builder.importer_sources(), []),
                    ("uninstaller", [INTEGRATION / "Uninstall.swift", INTEGRATION / "DialogKeyboard.swift"], [])]
        for name, sources, options in binaries:
            builder.run("xcrun", "swiftc", "-target", builder.TARGET, "-swift-version", "5", *options, *sources, "-o", root / name)
        for name in ("controller", "viewer"):
            result = builder.run(root / name, "--navigation-selftest", timeout=60)
            builder.verify_navigation_result(name, result)
            print(result)
        print(builder.run(root / "controller", "--export-selftest"))
        print(builder.run(root / "viewer", "--correction-selftest"))
        print(builder.run(root / "viewer", "--upscale-selftest"))
        print(builder.run(root / "viewer", "--edit-workflow-selftest"))
        print(builder.run(root / "viewer", "--folder-locks-selftest"))
        print(builder.run(root / "viewer", "--folder-move-selftest"))
        print(builder.run(root / "viewer", "--hdr-selftest"))
        print(builder.run(root / "uninstaller", "--selftest"))
        print(builder.run(sys.executable, ROOT / "scripts/test_period_import.py", root / "importer", root / "controller", timeout=60))
        print(builder.run(sys.executable, ROOT / "scripts/test_import_ledger.py", root / "importer", timeout=60))
        print(run_tree_operations(root / "viewer"))
        print(run_tree_operations(root / "viewer", "--command-reference-selftest"))
        print(run_tree_operations(root / "viewer", "--photo-orientation-selftest"))
        print(run_tree_operations(root / "viewer", "--photo-region-selftest"))
        print(run_build39_scenarios(root / "viewer"))
        print(run_review_cursor_scenarios(root / "viewer"))
        print("FOTOSORT NATIVE SMOKE PASS")


if __name__ == "__main__":
    main()
