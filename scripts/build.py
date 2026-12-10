#!/usr/bin/env python3
"""Native FotoSort build and regression tests (macOS arm64)."""
import argparse
from pathlib import Path
import subprocess
import sys

def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New output directory below Download/")
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(root / "Download") or output.exists():
        parser.error("Output must be a new directory below Download/")
    return subprocess.call([sys.executable, str(root / "Prototypes/Integration/build-dmg.py"), str(output)], cwd=root)

if __name__ == "__main__":
    sys.exit(main())
