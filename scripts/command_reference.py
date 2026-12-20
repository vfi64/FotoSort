"""Generate FotoSort's bilingual command reference from the shared command data."""
import argparse
import ast
import html
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
STEMS = {"de": "FotoSort-Befehlsuebersicht", "en": "FotoSort-Command-Reference"}
CATEGORIES = {"edit", "video", "view", "nav", "neutral"}
TEMPLATE = Path("docs/command-reference")
CAT_TAG = re.compile(r'<(/?)(kbd|span|b|i|u|small)(?: class="(edit|video|view|nav|neutral|chord)?")?>|<br>|<span class=\'dot [grw]\'>')
EXTRA_STYLE = """
@media screen and (max-width: 760px) {
  .page { width: 100%; height: auto; overflow: visible; padding: 1rem; }
  .hero { margin: -1rem -1rem 1rem; padding: 1rem; grid-template-columns: 1fr; flex-wrap: wrap; }
  .cols, .flow, .rules { grid-template-columns: 1fr; }
  .kbwrap { overflow: auto; }
  .kb { min-width: 640px; }
  .legend, .status { flex-wrap: wrap; }
  footer { position: static; margin-top: 1rem; }
}
"""


def data(root):
    catalog = json.loads((root / "docs/commands.json").read_text(encoding="utf-8"))
    group_ids = [group["id"] for group in catalog["groups"]]
    if len(group_ids) != len(set(group_ids)):
        raise ValueError("Duplicate command-reference group")
    seen = set()
    for command in catalog["commands"]:
        ident = command["id"]
        if ident in seen or command["group"] not in group_ids or command["category"] not in CATEGORIES:
            raise ValueError(f"Invalid command reference entry: {ident}")
        seen.add(ident)
        if any(not command[field].strip() or "<" in CAT_TAG.sub("", command[field])
               for field in ("de", "en", "keys_de", "keys_en")):
            raise ValueError(f"Missing translation or unsupported markup: {ident}")
    if set(group_ids) != {command["group"] for command in catalog["commands"]}:
        raise ValueError("Empty command-reference group")
    return catalog


def keyboard(catalog, lang):
    caps = {}
    for command in catalog["commands"]:
        for cap in command.get("caps", []):
            caps[cap["key"]] = (command["category"], cap[lang])
    local = ("Schnell", "Standard", "Detail", "Einpassen", "Tastenhilfe", "Leertaste",
             "Aussortieren / zurücklegen", "Zurück", "Weiter", "Tag")
    if lang == "en":
        local = ("Fast", "Standard", "Detail", "Fit", "Shortcuts", "Space",
                 "Reject / restore", "Back", "Next", "Day")
    for key, label in zip("1230?", local[:5]):
        caps[key] = ("view", label)

    def tile(key, cls=""):
        category, label = caps.get(key, ("free", ""))
        return f'<div class="key {category} {cls}"><b>{html.escape(key)}</b><span>{html.escape(label)}</span></div>'

    lines = ["<div class='kb'>", '<div class="kbrow num">']
    lines.extend(tile(key, "sm") for key in "1234567890?")
    lines.append("</div>")
    letters = ("QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNM") if lang == "de" else ("QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM")
    for number, (row, offset) in enumerate(zip(letters, (0, 0.35, 0.85))):
        lines.append(f'<div class="kbrow" style="padding-left:{offset * 54}px">')
        lines.extend(tile(key) for key in row)
        if number == 2:
            lines.append('<div class="key view"><b>+ −</b><span>Zoom</span></div>')
        lines.append("</div>")
    lines.append(f'<div class="kbrow bottom"><div class="key space"><b>{local[5]}</b><span>{local[6]}</span></div><div class="arrows">')
    for key, cls, label in (("↑", "up", local[7]), ("↓", "down", local[8]), ("←", "left", local[9]), ("→", "right", local[9])):
        lines.append(f'<div class="key nav a-{cls}"><b>{key}</b><span>{label}</span></div>')
    return "".join(lines) + "</div></div></div>"


def group_html(group, entries, lang):
    ident = group["id"]
    cls = "blk back" if ident == "BACK" else "blk"
    title = html.escape(group[lang])
    rows = [(e[f"keys_{lang}"], e[lang]) for e in entries]
    if ident == "EDIT":
        body = '<div class="edgrid">' + "".join(f'<div class="ed">{key}<span>{text}</span></div>' for key, text in rows) + "</div>"
    else:
        body = "<table>" + "".join(f'<tr><td class="k">{key}</td><td>{text}</td></tr>' for key, text in rows) + "</table>"
    return f'<section class="{cls}"><h3>{title}</h3>{body}</section>'


def outputs(root, version):
    catalog = data(root)
    style = (root / TEMPLATE / "reference.css").read_text(encoding="utf-8") + EXTRA_STYLE
    result = {}
    for lang, name in STEMS.items():
        template = (root / TEMPLATE / f"{lang}.html").read_text(encoding="utf-8")
        substitutions = {"VERSION": html.escape(version), "KEYBOARD": keyboard(catalog, lang)}
        for group in catalog["groups"]:
            ident = group["id"]
            substitutions[ident] = group_html(group, (entry for entry in catalog["commands"] if entry["group"] == ident), lang)
        page = re.sub(r"\{\{([A-Z]+)\}\}", lambda match: substitutions[match.group(1)], template)
        title = "Befehlsübersicht" if lang == "de" else "Command reference"
        result[Path(f"docs/{name}.html")] = (
            f'<!doctype html><html lang="{lang}"><head><meta charset="utf-8">'
            f'<meta name="viewport" content="width=device-width, initial-scale=1">'
            f'<title>FotoSort – {title}</title><style>{style}</style></head><body>{page}</body></html>\n'
        ).encode()
    return result


def print_pdfs(root, chrome):
    if not chrome:
        print("Chrome is unavailable. Use the HTML command reference for printing.")
        return
    pdfinfo = shutil.which("pdfinfo")
    if not pdfinfo:
        raise ValueError("pdfinfo is required to verify the two-page reference PDFs")
    with tempfile.TemporaryDirectory(prefix="FotoSort-reference-") as directory:
        for stem in STEMS.values():
            source = root / "docs" / (stem + ".html")
            candidate = Path(directory) / (stem + ".pdf")
            subprocess.run([chrome, "--headless", "--no-pdf-header-footer", "--disable-background-networking",
                            f"--user-data-dir={directory}/profile", f"--print-to-pdf={candidate}", source.as_uri()],
                           check=True, capture_output=True, timeout=60)
            info = subprocess.check_output([pdfinfo, candidate], text=True)
            if not re.search(r"^Pages:\s+2\s*$", info, re.M):
                raise ValueError(f"Expected two pages in {candidate.name}")
            shutil.copyfile(candidate, source.with_suffix(".pdf"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--pdf", action="store_true", help="Render and verify both release reference PDFs")
    parser.add_argument("--chrome", help="Path to a local Chrome executable")
    args = parser.parse_args()
    version = next(ast.literal_eval(node.value) for node in ast.parse(
        (ROOT / "Prototypes/Integration/build-dmg.py").read_text()).body
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "APP_VERSION" for t in node.targets))
    for path, content in outputs(ROOT, version).items():
        target = ROOT / path
        if args.check:
            if not target.is_file() or target.read_bytes() != content:
                raise SystemExit(f"Out of date: {path}")
        else:
            target.write_bytes(content)
    if args.pdf:
        chrome = args.chrome or shutil.which("google-chrome") or shutil.which("chromium")
        if not chrome and Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome").is_file():
            chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        print_pdfs(ROOT, chrome)
    print("Command reference PASS")


if __name__ == "__main__":
    main()
