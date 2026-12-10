#!/usr/bin/env python3
"""Deterministic project facts; no network or third-party dependencies."""
import argparse
import ast
import hashlib
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
TARGET = Path("docs/GENERATED_PROJECT_FACTS.md")
BUILD = Path("Prototypes/Integration/build-dmg.py")

def render(root):
    tree = ast.parse((root / BUILD).read_text(encoding="utf-8"))
    values = [ast.literal_eval(node.value) for node in tree.body
              if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "APP_VERSION" for t in node.targets)]
    if len(values) != 1 or not isinstance(values[0], str):
        raise ValueError("APP_VERSION must be one literal string")
    license_bytes = (root / "LICENSE").read_bytes()
    if b"Apache License" not in license_bytes or b"Version 2.0" not in license_bytes:
        raise ValueError("License requires review")
    edges = [("build", "generator"), ("license", "generator"), ("generator", "facts"), ("facts", "check")]
    labels = {"build": str(BUILD), "license": "LICENSE", "generator": "generate_docs.py", "facts": str(TARGET), "check": "generate_docs.py --check"}
    diagram = "\n```mermaid\nflowchart TD\n" + "".join(f'    {a}["{labels[a]}"] --> {b}["{labels[b]}"]\n' for a, b in edges) + "```\n"
    return ("# Generierte Projektinformationen / Generated project facts\n\n"
            "Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.\n\n"
            f"- Build-Version / Build version: {values[0]}\n"
            "- Lizenz / License: [Apache License 2.0](../LICENSE)\n"
            f"- Lizenz-Prüfsumme / License SHA-256: `{hashlib.sha256(license_bytes).hexdigest()}`\n"
            "- [Spezifikation / Specification](SPECIFICATION.md)\n"
            "- [Architektur / Architecture](ARCHITECTURE.md)\n"
            "- [Änderungen / Changes](../CHANGELOG.md)\n" + diagram).encode("utf-8")


import html
import json
CONTENT = Path("docs/help-content.json")

def help_outputs(root):
    data = json.loads((root / CONTENT).read_text(encoding="utf-8"))
    if set(data) != {"de", "en"}:
        raise ValueError("Expected German and English content")
    ids = [[s["id"] for s in data[lang]["sections"]] for lang in ("de", "en")]
    if ids[0] != ids[1] or len(set(ids[0])) != len(ids[0]):
        raise ValueError("Inconsistent section IDs")
    e = html.escape
    outputs = {}
    for lang in ("de", "en"):
        d = data[lang]
        if not all(isinstance(v, str) and v.strip() for v in [d["title"], d["intro"], *[s[k] for s in d["sections"] for k in ("id", "title", "text")]]):
            raise ValueError("Empty content")
        sections = "".join(f'<section id="{e(s["id"])}"><h2>{e(s["title"])}</h2><p>{e(s["text"])}</p></section>\n' for s in d["sections"])
        other = "en" if lang == "de" else "de"
        page = f'<!doctype html>\n<html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>{e(d["title"])}</title><style>body{{font:17px system-ui;max-width:48rem;margin:3rem auto;padding:0 1rem;line-height:1.6}}@media(prefers-color-scheme:dark){{body{{background:#202124;color:#eee}}a{{color:#9cf}}}}</style></head><body><!-- Generated; do not edit. --><nav><a href="HELP_{other}.html">{"English" if lang == "de" else "Deutsch"}</a></nav><h1>{e(d["title"])}</h1><p>{e(d["intro"])}</p>{sections}</body></html>\n'
        outputs[Path(f"docs/HELP_{lang}.html")] = page.encode("utf-8")
    return outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs = {TARGET: render(ROOT), **help_outputs(ROOT)}
    for path, expected in outputs.items():
        target = ROOT / path
        if target.is_symlink():
            raise ValueError("Symlink target refused")
        if args.check:
            if not target.is_file() or target.read_bytes() != expected:
                print("STALE: regenerate with python3 scripts/generate_docs.py", file=sys.stderr)
                return 1
        else:
            target.write_bytes(expected)
    print("Documentation projection PASS")
    return 0

if __name__ == "__main__":
    sys.exit(main())
