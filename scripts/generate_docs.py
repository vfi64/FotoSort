#!/usr/bin/env python3
"""Deterministic project facts; no network or third-party dependencies."""
import argparse
import re
import string
import ast
import hashlib
from pathlib import Path
import sys
from help_images import jpeg_dimensions, versioned_help_manifest
from command_reference import STEMS, data as command_data, outputs as command_outputs

ROOT = Path(__file__).resolve().parents[1]
TARGET = Path("docs/GENERATED_PROJECT_FACTS.md")
BUILD = Path("Prototypes/Integration/build-dmg.py")

def render(root):
    tree = ast.parse((root / BUILD).read_text(encoding="utf-8"))
    values = [ast.literal_eval(node.value) for node in tree.body
              if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "APP_VERSION" for t in node.targets)]
    if len(values) != 1 or not isinstance(values[0], str):
        raise ValueError("APP_VERSION must be one literal string")
    facts = build_facts(root)
    license_bytes = (root / "LICENSE").read_bytes()
    if b"Apache License" not in license_bytes or b"Version 2.0" not in license_bytes:
        raise ValueError("License requires review")
    edges = [("build", "generator"), ("license", "generator"), ("generator", "facts"), ("facts", "check")]
    labels = {"build": str(BUILD), "license": "LICENSE", "generator": "generate_docs.py", "facts": str(TARGET), "check": "generate_docs.py --check"}
    diagram = "\n```mermaid\nflowchart TD\n" + "".join(f'    {a}["{labels[a]}"] --> {b}["{labels[b]}"]\n' for a, b in edges) + "```\n"
    source_lists = [n for n in ast.walk(tree) if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "viewer_sources" for t in n.targets)]
    if source_lists:
        names = ast.literal_eval(source_lists[0].value.right.generators[0].iter)
        diagram += "\n## Viewer compilation units\n\n```mermaid\nflowchart TD\n    ui[viewer.swift] --> executable[Viewer executable]\n"
        for i, name in enumerate(names):
            if not (root / "Prototypes/Integration/Viewer" / name).is_file():
                raise ValueError("Missing viewer source: " + name)
            diagram += f'    unit{i}["{name}"] --> executable\n'
        diagram += "```\n"
    return ("# Generierte Projektinformationen / Generated project facts\n\n"
            "Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.\n\n"
            f"- Build-Version / Build version: {values[0]}\n"
            f"- macOS minimum: {facts['MIN_MACOS']}\n"
            "- Lizenz / License: [Apache License 2.0](../LICENSE)\n"
            f"- Lizenz-Prüfsumme / License SHA-256: `{hashlib.sha256(license_bytes).hexdigest()}`\n"
            "- [Spezifikation / Specification](SPECIFICATION.md)\n"
            "- [Architektur / Architecture](ARCHITECTURE.md)\n"
            "- [Änderungen / Changes](../CHANGELOG.md)\n" + diagram).encode("utf-8")


import html
import json
CONTENT = Path("docs/help-content.json")
FORMAL_GERMAN_ADDRESS = re.compile(r"\b(?:Sie|Ihnen|Ihr(?:e|en|em|er|es)?)\b")


def build_facts(root):
    tree = ast.parse((root / BUILD).read_text(encoding="utf-8"))
    result = {}
    for key, pattern in (("APP_VERSION", r"[0-9]+(?:\.[0-9]+)+"),
                         ("MIN_MACOS", r"[0-9]+(?:\.[0-9]+)+"),
                         ("APP_BUILD", r"[0-9]+")):
        nodes = [n for n in tree.body if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == key for t in n.targets)]
        if len(nodes) != 1:
            raise ValueError(f"Expected one {key}")
        value = ast.literal_eval(nodes[0].value)
        if not isinstance(value, str) or not re.fullmatch(pattern, value):
            raise ValueError(f"Invalid {key}")
        result[key] = value
    return result


def validate_app_language(root):
    formal = re.compile(r"\b(?:Sie|Ihr|Ihre|Ihnen)\b")
    first_arg = re.compile(r'fsText\(\s*"((?:[^"\\]|\\.)*)"')
    for path in (root / "Prototypes/Integration").rglob("*.swift"):
        for match in first_arg.finditer(path.read_text(encoding="utf-8")):
            if formal.search(match.group(1)):
                raise ValueError(f"{path.relative_to(root)}: Deutsche App-Texte verwenden die Du-Anrede")


def validate_release_docs(root, facts):
    version, build = facts["APP_VERSION"], facts["APP_BUILD"]
    assets = root / "docs/help-assets"
    expected = versioned_help_manifest(assets, version, build)
    if json.loads((assets / "versioned.json").read_text(encoding="utf-8")) != expected:
        raise ValueError(f"About screenshots do not match {version} ({build}); recapture from the current app")
    for name in ("README.md", "README.de.md"):
        if f"{version} (Build {build})" not in (root / name).read_text(encoding="utf-8"):
            raise ValueError(f"{name} must mention {version} (Build {build})")

HELP_CSS = '*{box-sizing:border-box} :root{color-scheme:light dark;--bg:#f4f6fb;--card:#fff;--ink:#17243a;--muted:#52647a;--line:#dce4ef;--accent:#245bd7} @media(prefers-color-scheme:dark){:root{--bg:#101622;--card:#1b2433;--ink:#eef3ff;--muted:#b4c2d8;--line:#34435b;--accent:#8db6ff}} body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.65 system-ui,sans-serif} a{color:var(--accent)} header{background:linear-gradient(125deg,#142c64,#2857ba 65%,#6346c7);color:white;padding:2rem max(1.5rem,calc((100vw - 1200px)/2));} .top{display:flex;justify-content:space-between;align-items:center;gap:1rem;flex-wrap:wrap}.brand{font-weight:800;letter-spacing:-.03em;font-size:1.35rem}.languages{display:flex;gap:.5rem}.languages a{color:white;text-decoration:none;border:1px solid #ffffff80;border-radius:999px;padding:.35rem .8rem}.languages a[aria-current]{background:white;color:#183d85} h1{font-size:clamp(2rem,5vw,3.4rem);line-height:1.12;margin:2rem 0 .6rem} header p{max-width:65ch;color:#e5edff}.layout{max-width:1240px;margin:2rem auto;display:grid;grid-template-columns:235px minmax(0,1fr);gap:2rem;padding:0 1.5rem} aside{position:sticky;top:1rem;align-self:start;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:1rem} aside ul{list-style:none;padding:0;margin:0} aside a{display:block;padding:.55rem .65rem;text-decoration:none;border-radius:8px} aside a:hover,aside a:focus-visible{background:var(--bg)} section{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:clamp(1rem,3vw,2rem);margin-bottom:1.2rem;scroll-margin-top:1rem} h2{margin:0 0 .8rem;font-size:1.55rem;letter-spacing:-.025em} figure{margin:1.4rem 0 0} figure img{display:block;width:100%;height:auto;border-radius:12px;border:1px solid var(--line)} figcaption{font-size:.88rem;color:var(--muted);margin-top:.6rem} footer{text-align:center;color:var(--muted);padding:1.5rem} @media(max-width:760px){.layout{grid-template-columns:1fr;gap:1rem} aside{position:static}} @media print{aside,.languages{display:none}.layout{display:block}section{break-inside:avoid}header{background:none;color:black}header p{color:black}}\n aside{max-height:calc(100vh - 2rem);overflow:auto;scrollbar-width:thin} .navgroup h3{font-size:.72rem;text-transform:uppercase;letter-spacing:.08em;color:var(--muted);margin:1rem .65rem .25rem} aside a{font-size:.94rem;line-height:1.35;padding:.65rem} .chapterlinks{display:flex;flex-wrap:wrap;gap:.75rem;margin-top:1.5rem;padding-top:1rem;border-top:1px solid var(--line)} .chapterlinks a{flex:1 1 12rem;padding:.7rem 1rem;border:1px solid var(--line);border-radius:10px;text-decoration:none;font-weight:600} .chapterlinks small{display:block;color:var(--muted);font-weight:400} .chapterlinks a:hover,.backtop:hover{background:var(--bg)} .backtop{display:inline-block;margin-top:.7rem;padding:.5rem .7rem} section:target{outline:2px solid var(--accent);outline-offset:3px} a:focus-visible{outline:3px solid var(--accent);outline-offset:3px} .skip{position:absolute;left:1rem;top:-10rem;background:var(--card);padding:1rem;z-index:5} .skip:focus{top:1rem} @media(max-width:760px){aside{max-height:none;overflow:visible}.navgroup ul{display:grid;grid-template-columns:repeat(auto-fit,minmax(135px,1fr))}} @media print{.chapterlinks,.backtop,.skip{display:none}section:target{outline:none}}'

TABLE_CSS = (
    'table{width:100%;margin:1rem 0 1.5rem;border-collapse:collapse;table-layout:fixed}'
    'caption{text-align:left;font-weight:700;margin-bottom:.45rem}'
    'th,td{text-align:left;vertical-align:top;padding:.55rem .65rem;border:1px solid var(--line);overflow-wrap:anywhere}'
    'th:first-child{width:38%}thead{background:var(--bg)}'
)


def help_outputs(root):
    data = json.loads((root / CONTENT).read_text(encoding="utf-8"))
    facts = build_facts(root)
    fields = {"version": facts["APP_VERSION"], "build": facts["APP_BUILD"], "min_macos": facts["MIN_MACOS"]}
    commands = command_data(root)
    caps = {cap["key"]: command["category"] for command in commands["commands"] for cap in command.get("caps", [])}
    caps.update({key: "nav" for key in ("↑", "↓", "←", "→", "Space", "Leertaste")})
    keyboard_style = (
        'kbd{display:inline-block;padding:0 .35em;border:1px solid var(--line);border-radius:.3em;font:600 .92em system-ui;white-space:nowrap}'
        'kbd.edit{background:#0f766e;color:white}kbd.nav{background:#334155;color:white}'
        'kbd.view{background:#1d4ed8;color:white}kbd.video{background:#c2410c;color:white}'
        'article{scroll-margin-top:1rem;margin-block:1.55rem}article h3{margin-bottom:.35rem}'
        '.chapter-intro{font-size:1.05rem}.reference-group caption{font-size:1.12rem}'
        '.reference-group .chord{display:inline-flex;white-space:nowrap;gap:.12em}'
        '.reference-group .reference-EDIT kbd{background:#0f766e;color:white}'
        'aside ul ul{padding-left:.6rem}aside ul ul a{padding:.32rem .55rem;font-size:.81rem}'
        '@media(max-width:760px){.navgroup ul ul{display:block}}'
    )
    def keys(obj, required, optional=()):
        if not isinstance(obj, dict) or not set(required) <= set(obj) or set(obj) - set(required) - set(optional):
            raise ValueError(f"Invalid help keys; expected {required}, optional {optional}")
    def check_address(value):
        if lang == "de" and (match := FORMAL_GERMAN_ADDRESS.search(value)):
            raise ValueError(f"Use informal German address in the help, found formal German address {match[0]!r}: {value}")

    def text(value):
        if not isinstance(value, str) or not value.strip():
            raise ValueError("Empty or invalid help text")
        check_address(value)
        for _, name, spec, conv in string.Formatter().parse(value):
            if name is not None and (name not in fields or spec or conv):
                raise ValueError(f"Unknown or invalid placeholder: {name}")
        escaped = html.escape(value.format_map(fields))

        def keycap(match):
            label = match.group(1)
            key = label.lstrip("⌘⌥⇧⌃") or label
            category = caps.get(key, "neutral")
            if label.startswith("⌘") and key in ("C", "X", "V", "S", "Z"):
                category = "neutral"
            return f'<kbd class="{category}">{label}</kbd>'

        return re.sub(r"\[\[([^\[\]]+)\]\]", keycap, escaped)
    def texts(values):
        if not isinstance(values, list) or not values:
            raise ValueError("Expected nonempty help text list")
        return [text(v) for v in values]
    def format_tables(tables):
        if not isinstance(tables, list) or not tables:
            raise ValueError("Expected format tables")
        rendered = []
        for table in tables:
            keys(table, ("caption", "columns", "rows"))
            columns = texts(table["columns"])
            if not isinstance(table["rows"], list) or not table["rows"]:
                raise ValueError("Expected format table rows")
            rows = []
            for row in table["rows"]:
                cells = texts(row)
                if len(cells) != len(columns):
                    raise ValueError("Format table row must match its columns")
                values = "".join(f"<td>{cell}</td>" for cell in cells[1:])
                rows.append(f'<tr><th scope="row">{cells[0]}</th>{values}</tr>')
            headers = "".join(f'<th scope="col">{column}</th>' for column in columns)
            rendered.append(f'<table><caption>{text(table["caption"])}</caption><thead><tr>{headers}</tr></thead><tbody>{"".join(rows)}</tbody></table>')
        return "".join(rendered)

    def image_html(value, lang, used, captions):
        if isinstance(value, str):
            value = [value]
        if not isinstance(value, list) or not value:
            raise ValueError("Expected screenshot asset names")
        figures = []
        for asset in value:
            if not isinstance(asset, str) or not re.fullmatch(r"[a-z][a-z0-9-]*", asset) or asset in used:
                raise ValueError(f"Invalid or duplicate screenshot: {asset}")
            used.add(asset)
            caption = text(captions[asset])
            filename = f"{asset}-{lang}.jpg"
            image = (root / "docs/help-assets" / filename).read_bytes()
            width, height = jpeg_dimensions(image)
            figures.append(f'<figure class="shot-{asset}" style="--shot-width:{width/2:g}px"><img width="{width}" height="{height}" src="help-assets/{filename}" alt="{caption}" loading="lazy" tabindex="0" draggable="false"><figcaption>{caption}</figcaption></figure>')
        return "".join(figures)

    def list_html(tag, values):
        return f"<{tag}>" + "".join(f"<li>{value}</li>" for value in texts(values)) + f"</{tag}>"

    def reference_tables():
        blocks = []
        for group in commands["groups"]:
            rows = []
            for entry in commands["commands"]:
                if entry["group"] == group["id"]:
                    ident = html.escape(entry["id"], quote=True)
                    description = entry[lang]
                    check_address(description)
                    rows.append(f'<tr id="command-{ident}"><th scope="row">{entry[f"keys_{lang}"]}</th><td>{description}</td></tr>')
            group_id = html.escape(group["id"], quote=True)
            blocks.append(f'<div class="reference-group"><table class="reference-{group_id}">'
                          f'<caption>{text(group[lang])}</caption><tbody>{"".join(rows)}</tbody></table></div>')
        return "".join(blocks)

    keys(data, ("de", "en"))
    outputs, ids = {}, []
    for lang in ("de", "en"):
        d = data[lang]
        keys(d, ("title", "intro", "sections"), ("captions",))
        if not isinstance(d["sections"], list) or not d["sections"]:
            raise ValueError("Expected help sections")
        current, sections, subsection_titles = [], [], {}
        used = set()
        captions = d.get("captions", {})
        def check_id(value):
            if not isinstance(value, str) or not re.fullmatch(r"[a-z][a-z0-9-]*", value) or value in current:
                raise ValueError(f"Invalid or duplicate help ID: {value}")
            current.append(value)

        for s in d["sections"]:
            keys(s, ("id", "title"), ("intro", "paragraphs", "items", "tables", "tree", "image", "subsections"))
            sid = s["id"]
            check_id(sid)
            title = text(s["title"])
            subsections = s.get("subsections", [])
            paragraphs = s.get("paragraphs", [])
            if len(paragraphs) > 8 and not subsections:
                raise ValueError(f"Long help section needs subsections: {sid}")
            if not paragraphs and "intro" not in s:
                raise ValueError(f"Missing section introduction: {sid}")
            body = f'<p class="chapter-intro">{text(s["intro"])}</p>' if "intro" in s else ""
            if paragraphs: body += "".join(f"<p>{value}</p>" for value in texts(paragraphs))
            if sid == "keyboard":
                label = "Befehlsübersicht" if lang == "de" else "Command reference"
                print_label = "A4-PDF" if lang == "de" else "A4 PDF"
                stem = STEMS[lang]
                link = f'<p><strong><a href="{stem}.html">{label}</a></strong>'
                if (root / "docs" / f"{stem}.pdf").is_file():
                    link += f' · <a href="{stem}.pdf">{print_label}</a>'
                body += link + "</p>"
            if "items" in s: body += list_html("ul", s["items"])
            if "tree" in s:
                example = "\n".join(texts(s["tree"]))
                body += f'<pre style="white-space:pre-wrap;overflow-wrap:anywhere"><code>{example}</code></pre>'
            if "tables" in s: body += format_tables(s["tables"])
            if "image" in s: body += image_html(s["image"], lang, used, captions)
            subsection_titles[sid] = []
            if not isinstance(subsections, list):
                raise ValueError(f"Expected subsections: {sid}")
            for sub in subsections:
                keys(sub, ("id", "title", "intro"), ("tables", "steps", "image", "notes"))
                check_id(sub["id"])
                sub_title = text(sub["title"])
                subsection_titles[sid].append((sub["id"], sub_title))
                body += f'<article id="{sub["id"]}"><h3>{sub_title}</h3><p class="sub-intro">{text(sub["intro"])}</p>'
                if "tables" in sub: body += format_tables(sub["tables"])
                if "steps" in sub: body += list_html("ol", sub["steps"])
                if "image" in sub:
                    images = sub["image"]
                    if isinstance(images, list) and len(images) > 2:
                        raise ValueError(f"Help subsection must have at most two screenshots: {sub['id']}")
                    body += image_html(images, lang, used, captions)
                if "notes" in sub: body += "".join(f"<p>{value}</p>" for value in texts(sub["notes"]))
                body += "</article>"
            if sid == "keyboard": body += reference_tables()
            sections.append(f'<section id="{sid}"><h2>{title}</h2>{body}</section>')
        assets = {path.name[:-7] for path in (root / "docs/help-assets").glob(f"*-{lang}.jpg")}
        if "captions" in d and (used != assets or used != set(captions)):
            raise ValueError(f"Screenshot inventory differs in {lang}: unused {sorted(assets - used)}, missing {sorted(used - assets)}")
        ids.append(current)
        other = "en" if lang == "de" else "de"
        label = "English" if lang == "de" else "Deutsch"
        languages = "".join(f'<a href="HELP_{code}.html" lang="{code}"' + (' aria-current="page"' if code == lang else '') + f'>{flag} {name}</a>' for code, flag, name in (("de", "🇩🇪", "Deutsch"), ("en", "🇬🇧", "English")))
        toc = "Inhalt" if lang == "de" else "Contents"
        groups = (("Einstieg", "Getting started", ("purpose", "installation")), ("Arbeiten mit FotoSort", "Working with FotoSort", ("import", "viewer", "organize", "folder-types", "storage", "edit-copies", "keyboard")), ("Service", "Support", ("settings", "troubleshooting", "about")))
        titles = {s["id"]: text(s["title"]) for s in d["sections"]}
        order = [s["id"] for s in d["sections"]]
        if "organize" not in titles:
            groups = tuple((de, en, tuple(section for section in ids if section != "organize")) for de, en, ids in groups)
        if set(order) != {sid for _, _, ids in groups for sid in ids}:
            raise ValueError("Navigation groups do not match help sections")
        def toc_entry(sid):
            children = subsection_titles[sid]
            nested = "".join(f'<li><a href="#{child}">{label}</a></li>' for child, label in children)
            return f'<li><a href="#{sid}">{titles[sid]}</a>' + (f"<ul>{nested}</ul>" if nested else "") + "</li>"

        grouped = "".join(f'<div class="navgroup"><h3>{de if lang == "de" else en}</h3><ul>'
                          + "".join(toc_entry(sid) for sid in ids) + '</ul></div>' for de, en, ids in groups)
        top_label = "Zum Anfang" if lang == "de" else "Back to top"
        skip_label = "Zum Inhalt" if lang == "de" else "Skip to content"
        prev_label = "Zurück" if lang == "de" else "Previous"
        next_label = "Weiter" if lang == "de" else "Next"
        for i, sid in enumerate(order):
            links = []
            for j, label in ((i-1, prev_label), (i+1, next_label)):
                if 0 <= j < len(order):
                    target = order[j]
                    links.append(f'<a href="#{target}"><small>{label}</small>{titles[target]}</a>')
            sections[i] = sections[i].replace('</section>', '<div class="chapterlinks">' + ''.join(links) + '</div></section>')
        import base64
        logo_data = base64.b64encode((root / "Prototypes/Integration/Logo.png").read_bytes()).decode("ascii")
        repo_label = "GitHub-Repository" if lang == "de" else "GitHub repository"
        image_zoom_script = "<script>(()=>{let overlay=null,previous=null,overflow='';function close(){if(!overlay)return;overlay.remove();overlay=null;document.body.style.overflow=overflow;previous.focus();}function show(img){if(overlay)return;previous=img;overflow=document.body.style.overflow;overlay=document.createElement('div');overlay.className='holdzoom';overlay.setAttribute('role','dialog');overlay.setAttribute('aria-modal','true');overlay.setAttribute('aria-label',img.alt||'FotoSort');let copy=img.cloneNode();copy.removeAttribute('tabindex');let button=document.createElement('button');button.type='button';button.textContent='×';button.setAttribute('aria-label',document.documentElement.lang==='de'?'Schließen':'Close');button.addEventListener('click',close);overlay.append(copy,button);document.body.append(overlay);document.body.style.overflow='hidden';button.focus();}document.querySelectorAll('figure img').forEach(img=>{img.setAttribute('role','button');img.addEventListener('click',()=>show(img));img.addEventListener('keydown',e=>{if(e.code==='Space'||e.code==='Enter'){e.preventDefault();show(img);}});});document.addEventListener('keydown',e=>{if(!overlay)return;if(e.key==='Escape')close();if(e.key==='Tab'){e.preventDefault();overlay.querySelector('button').focus();}});})();</script>"
        page = f'<!doctype html>\n<html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>{text(d["title"])}</title><link rel="icon" type="image/png" href="help-assets/fotosort-icon.png"><link rel="apple-touch-icon" href="help-assets/fotosort-icon.png"><style>{HELP_CSS}{TABLE_CSS}{keyboard_style}figure img{{cursor:zoom-in;touch-action:manipulation;user-select:none}}figure img:focus-visible{{outline:3px solid var(--accent)}}main{{min-width:0}} figure{{min-width:0;max-width:100%}} figure img{{width:var(--shot-width);max-width:100%;height:auto}}.holdzoom{{position:fixed;inset:0;z-index:9999;background:rgba(0,0,0,.88);display:flex;align-items:center;justify-content:center;padding:3rem 1rem 1rem;box-sizing:border-box}}.holdzoom img{{width:100%;height:100%;object-fit:contain;max-width:none;max-height:none;user-select:none}}.holdzoom button{{position:absolute;top:.5rem;right:.75rem;min-width:44px;min-height:44px;font-size:2rem;cursor:pointer;background:white;color:black;border-radius:8px}}</style></head><body><!-- Generated; do not edit. --><a class="skip" href="#content">{skip_label}</a><header id="top"><div class="top"><span class="brand" style="display:inline-flex;align-items:center;gap:.65rem"><img src="data:image/png;base64,{logo_data}" alt="" style="width:44px;height:44px;object-fit:contain">FotoSort</span><nav class="languages" aria-label="Language">{languages}</nav></div><h1>{text(d["title"])}</h1><p>{text(d["intro"])}</p></header><div class="layout"><aside><nav aria-label="{toc}"><strong>{toc}</strong>{grouped}<a class="backtop" href="#top">↑ {top_label}</a></nav></aside><main id="content" tabindex="-1">{"".join(sections)}<a class="backtop" href="#top">↑ {top_label}</a></main></div><footer>FotoSort · {fields["version"]} · <a href="https://github.com/vfi64/FotoSort">{repo_label}</a></footer>{image_zoom_script}</body></html>\n'
        outputs[Path(f"docs/HELP_{lang}.html")] = page.encode("utf-8")
    if ids[0] != ids[1]:
        raise ValueError("Inconsistent section IDs")
    return outputs

def website_outputs(root, help_pages):
    # The website is a projection of the same validated bilingual content.
    outputs = {}
    for lang, filename, other in (("en", "index.html", "de.html"), ("de", "de.html", "index.html")):
        page = help_pages[Path(f"docs/HELP_{lang}.html")].decode("utf-8")
        page, count = re.subn(r"<title>[^<]*</title>", "<title>FotoSort</title>", page, count=1)
        if count != 1:
            raise ValueError("Missing website title anchor")
        page, count = re.subn(r"<h1>[^<]*</h1>", "<h1>FotoSort</h1>", page, count=1)
        if count != 1:
            raise ValueError("Missing website heading anchor")
        # Only the navigation links are rewritten; offline help stays unchanged.
        for code, target in (("en", "index.html"), ("de", "de.html")):
            page = page.replace(f'href="HELP_{code}.html"', f'href="{target}"')
        label = "Downloads and releases" if lang == "en" else "Downloads und Versionen"
        note = "Apple Silicon · macOS · Apache License 2.0" if lang == "en" else "Apple Silicon · macOS · Apache-Lizenz 2.0"
        info = "Download the published DMG from the release assets." if lang == "en" else "Die veröffentlichte DMG-Datei findest Du in den Release-Dateien."
        stem = STEMS[lang]
        reference = "Befehlsübersicht · A4-PDF" if lang == "de" else "Command reference · A4 PDF"
        online = "auch als Webseite" if lang == "de" else "also as a web page"
        actions = (
            '<div class="release-actions"><div>'
            f'<a class="release-button release-primary" href="https://github.com/vfi64/FotoSort/releases/latest">{label}</a>'
            f'</div><div><a class="release-button" href="{stem}.pdf">{reference}</a>'
            f'<small><a href="{stem}.html">{online}</a></small></div></div>'
        )
        page = page.replace("</style>", """
.release-actions{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:.75rem;max-width:36rem}
.release-actions .release-button{display:flex;align-items:center;justify-content:center;text-align:center;box-sizing:border-box;height:100%;min-height:3rem;padding:.65rem .85rem;border:2px solid white;border-radius:10px;font-weight:700;color:white;text-decoration:none}
.release-actions .release-primary{background:white;color:#183d85}
.release-actions small{display:block;text-align:center;padding-top:.25rem}.release-actions small a{color:white;text-underline-offset:.2em}
.release-actions>div{display:grid;grid-template-rows:minmax(3rem,1fr) 1.5rem}
@media(max-width:600px){.release-actions{grid-template-columns:1fr;max-width:none}.release-actions>div{grid-template-rows:auto}}
</style>""", 1)
        banner = f'<p>{note}</p>{actions}<p>{info}</p>'
        ffmpeg_label = "FFmpeg source (LGPL 2.1 or later)" if lang == "en" else "FFmpeg-Quellcode (LGPL 2.1 oder neuer)"
        banner += f'<p><a href="https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz">{ffmpeg_label}</a></p>'
        if page.count("</header>") != 1:
            raise ValueError("Missing website header anchor")
        page = page.replace("</header>", banner + "</header>")
        outputs[Path("docs") / filename] = page.encode("utf-8")
    return outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        facts = build_facts(ROOT)
        validate_app_language(ROOT)
        validate_release_docs(ROOT, facts)
        help_pages = help_outputs(ROOT)
        tab_icon = ROOT / "Prototypes/Integration/Logo.png"
        outputs = {TARGET: render(ROOT), Path("docs/help-assets/fotosort-icon.png"): tab_icon.read_bytes(),
                   **help_pages, **website_outputs(ROOT, help_pages),
                   **command_outputs(ROOT, facts["APP_VERSION"])}
        stale = []
        for path, expected in outputs.items():
            target = ROOT / path
            if target.is_symlink():
                raise ValueError(f"Symlink target refused: {path}")
            if args.check:
                if not target.is_file() or target.read_bytes() != expected:
                    stale.append(str(path))
            else:
                target.write_bytes(expected)
        if stale:
            print("STALE: " + ", ".join(stale), file=sys.stderr)
            return 1
    except (ValueError, KeyError, TypeError, OSError) as exc:
        print(f"Documentation error: {exc}", file=sys.stderr)
        return 1
    print("Documentation projection PASS")
    return 0

if __name__ == "__main__":
    sys.exit(main())
