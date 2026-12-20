"""Run AppKit file-tree actions with an isolated viewer and synthetic media."""
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path


def run_tree_operations(viewer: Path, *arguments: str) -> str:
    with tempfile.TemporaryDirectory(prefix="FotoSort-tree-test-") as directory:
        root = Path(directory).resolve()
        source = root / "archive"
        target = root / "work"
        year = target / "2025"
        resources = root / "TreeTest.app" / "Contents" / "Resources"
        executable = resources.parent / "MacOS" / "Viewer"
        for path in (source, year, resources, executable.parent):
            path.mkdir(parents=True, exist_ok=True)
        for key, path in (("source", source), ("target", target), ("day", year)):
            (resources / f"{key}.json").write_text(json.dumps(str(path)))
        (resources.parent / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": "Viewer",
            "CFBundleIdentifier": f"local.fotosort.tree-test.{uuid.uuid4()}",
            "CFBundlePackageType": "APPL",
        }))
        shutil.copy2(viewer, executable)
        catalog = Path(__file__).resolve().parents[1] / "docs" / "commands.json"
        if catalog.is_file():
            shutil.copy2(catalog, resources / catalog.name)
        if "--photo-region-selftest" in arguments:
            fixture = Path(__file__).resolve().parents[1] / "Tests/Fixtures/redeye-synthetic.png"
            shutil.copy2(fixture, resources / fixture.name)
        command = arguments or ("--tree-operations-selftest",)
        result = subprocess.run([executable, *command], text=True,
                                capture_output=True, timeout=60, check=False)
        if result.returncode:
            raise RuntimeError(result.stdout + result.stderr)
        return result.stdout


def run_review_cursor_scenarios(viewer: Path) -> str:
    cases = (
        "filter-hidden-anchor", "selection-rules", "folder-range-selection", "day-duplicate", "empty-folder-confirmation",
        "trash-filtered", "trash-context", "trash-menu", "trash-kept", "trash-outside", "trash-last", "trash-rejected",
        "position-history", "theme-migration",
        "space-successor", "space-next-day", "space-last", "space-restore",
        "space-filter", "space-filter-picture", "space-multiple", "space-picture",
        "space-folder-undo", "space-folder-click", "space-sparse-with-anchor", "space-sparse-without-anchor",
        "menu-reject-sparse", "toolbar-reject-sparse",
        "option-single", "option-selection", "option-picture", "option-return", "option-return-multiple",
        "menu-theme-single", "menu-theme-multiple",
        "menu-return-single", "menu-return-multiple",
    )
    return "".join(
        run_tree_operations(viewer, "--tree-scenario-selftest", case, mode)
        for mode in ("0", "1")
        for case in cases
    )


if __name__ == "__main__":
    print(run_tree_operations(Path(sys.argv[1]), *sys.argv[2:]))


def run_build39_scenarios(viewer: Path) -> str:
    cases = (
        "folder-orientation", "orientation-folder", "external-replacement",
        "trash", "trash-folder-history", "trash-batch", "trash-collision", "trash-missing", "trash-permanent",
        "trash-mixed-key", "trash-mixed-menu", "trash-mixed-context",
        "rename-menu", "rename-backup", "editor-geometry", "viewport-shortcuts",
    )
    return "".join(run_tree_operations(viewer, "--build39-selftest", case) for case in cases)
