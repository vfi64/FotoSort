"""Verify proportional screenshot fitting in the generated offline help and website."""
from pathlib import Path
import json
import shutil
import tempfile
import re
import unittest
import generate_docs
import command_reference

ROOT = Path(__file__).resolve().parents[1]

class HelpImageTests(unittest.TestCase):
    def test_browsing_and_localization(self):
        import plistlib
        app = ROOT / "Prototypes/Integration"
        info = plistlib.loads((app / "Info.plist").read_bytes())
        self.assertEqual(set(info.get("CFBundleLocalizations", [])), {"de", "en"})
        self.assertIn("CFBundleLocalizations", (app / "main.swift").read_text())
        pages = generate_docs.help_outputs(ROOT)
        for lang, words in (("de", ["↑ oder ↓", "Alle Ordner entriegeln", "Verriegelte Ordner ausblenden"]),
                            ("en", ["Up or Down", "Hide locked folders"])):
            for word in words:
                self.assertIn(word, pages[Path(f"docs/HELP_{lang}.html")].decode())

    def test_help_and_website_use_the_packaged_version_and_build(self):
        facts = generate_docs.build_facts(ROOT)
        builder = (ROOT / generate_docs.BUILD).read_text()
        build = re.search(r'^APP_BUILD = "([0-9]+)"$', builder, re.MULTILINE).group(1)
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for page in pages.values():
            label = f'{facts["APP_VERSION"]} (Build {build})'
            self.assertTrue(label in page.decode(), f"Missing version label: {label}")

    def test_release_docs_require_current_about_images_and_both_readmes(self):
        facts = generate_docs.build_facts(ROOT)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            assets = root / "docs/help-assets"
            assets.mkdir(parents=True)
            for name in ("about-de.jpg", "about-en.jpg", "versioned.json"):
                shutil.copyfile(ROOT / "docs/help-assets" / name, assets / name)
            for name in ("README.md", "README.de.md"):
                shutil.copyfile(ROOT / name, root / name)
            generate_docs.validate_release_docs(root, facts)
            with self.assertRaisesRegex(ValueError, "About screenshots do not match"):
                generate_docs.validate_release_docs(root, {**facts, "APP_BUILD": "0"})
            picture = assets / "about-en.jpg"
            original = picture.read_bytes()
            picture.write_bytes(original + b"unexpected edit")
            with self.assertRaisesRegex(ValueError, "About screenshots do not match"):
                generate_docs.validate_release_docs(root, facts)
            picture.write_bytes(original)
            (root / "README.de.md").write_text("Missing current version.", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, r"README\.de\.md must mention"):
                generate_docs.validate_release_docs(root, facts)

    def test_command_reference_is_linked_in_both_languages(self):
        help_pages = generate_docs.help_outputs(ROOT)
        websites = generate_docs.website_outputs(ROOT, help_pages)
        facts = generate_docs.build_facts(ROOT)
        references = command_reference.outputs(ROOT, facts["APP_VERSION"])
        for lang, website, title in (("de", "de.html", "Befehlsübersicht"),
                                     ("en", "index.html", "Command reference")):
            with self.subTest(language=lang):
                stem = command_reference.STEMS[lang]
                offline = help_pages[Path(f"docs/HELP_{lang}.html")].decode()
                online = websites[Path(f"docs/{website}")].decode()
                self.assertIn(f'href="{stem}.html">{title}</a>', offline)
                hero = online.split("</header>", 1)[0]
                self.assertIn(f'class="release-button" href="{stem}.pdf"', hero)
                self.assertIn(f'href="{stem}.html">', hero)
                for page in (offline, online):
                    if (ROOT / "docs" / f"{stem}.pdf").is_file():
                        self.assertIn(f'href="{stem}.pdf"', page)
                reference = references[Path(f"docs/{stem}.html")].decode()
                self.assertIn(f'<html lang="{lang}">', reference)
                self.assertIn('<kbd class="video">V</kbd>', reference)
                self.assertIn('Tagesordner' if lang == 'de' else 'day folder', reference)

    def test_release_help_explains_retry_and_separates_bookmarks_from_status(self):
        pages = generate_docs.help_outputs(ROOT)
        german = pages[Path("docs/HELP_de.html")].decode()
        english = pages[Path("docs/HELP_en.html")].decode()
        self.assertIn("grüner Punkt = gesichtet", german)
        self.assertIn("green dot = reviewed", english)
        self.assertNotIn("Green dot = selected for the photo book", english)
        self.assertIn("bis auf 60 Sekunden", german)
        self.assertIn("up to 60 seconds", english)

    def test_offline_help_and_website_use_the_fotosort_tab_icon(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        icon = ROOT / "docs/help-assets/fotosort-icon.png"
        self.assertTrue(all('rel="icon" type="image/png" href="help-assets/fotosort-icon.png"' in page.decode()
                            for page in pages.values()))
        self.assertEqual(icon.read_bytes(), (ROOT / "Prototypes/Integration/Logo.png").read_bytes())

    def test_folder_display_and_export_use_the_current_language(self):
        pages = generate_docs.help_outputs(ROOT)
        german = pages[Path("docs/HELP_de.html")].decode()
        english = pages[Path("docs/HELP_en.html")].decode()
        self.assertIn("07-02-bis-07-06-Sommerferien", german)
        self.assertIn("Bei deutscher Sprache verwenden Dateibaum und Export denselben Zeitraum", german)
        self.assertIn("07-02-until-07-06-Summer trip", english)
        self.assertIn("The file tree and export use names like 07-02-until-07-06-Summer trip", english)

    def test_workspace_captures_use_the_compact_default_layout(self):
        for language in ("de", "en"):
            assets = ROOT / "docs/help-assets"
            def size(name):
                return generate_docs.jpeg_dimensions((assets / f"{name}-{language}.jpg").read_bytes())

            width, height = size("tools")
            self.assertGreater(width, 12 * height, "toolbar capture must fit in one row")
            width, height = size("metadata")
            self.assertLess(height, 1.25 * width, "metadata capture should end near the shown content")
            width, height = size("tree")
            self.assertLess(height, 2.3 * width, "file-tree capture should omit empty rows below the example")

    def test_native_width_is_capped_by_available_space(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            page = content.decode()
            with self.subTest(page=str(path)):
                self.assertTrue('figure img{width:var(--shot-width);max-width:100%;height:auto}' in page, 'screenshots must fit their container')
                self.assertTrue('width:var(--shot-width)' in page, 'missing native width')
                self.assertTrue('main{min-width:0}' in page, 'page must shrink without overflowing')
                figures = re.findall(r'<figure class="shot-([a-z-]+)"[^>]*style="--shot-width:([0-9.]+)px"', page)
                language = "de" if path.name in ("HELP_de.html", "de.html") else "en"
                assets = ROOT / "docs/help-assets"
                names = {p.name[:-7] for p in assets.glob(f"*-{language}.jpg")}
                self.assertEqual({name for name, _ in figures}, names)
                self.assertEqual(len(figures), len(names))
                for name, width in figures:
                    file = f"{name}-{language}.jpg"
                    self.assertIn(f'src="help-assets/{file}"', page)
                    self.assertEqual(float(width), generate_docs.jpeg_dimensions((assets / file).read_bytes())[0] / 2)
                self.assertNotIn("data:image/jpeg", page)
                self.assertIn("e.key==='Escape'", page)
                self.assertTrue('loading="lazy" tabindex="0"' in page)
                self.assertFalse('figure.shot-themes img{width:52%' in page)
                self.assertFalse('overflow-x:auto' in page)
                self.assertFalse('class="shot-frame"' in page)
                self.assertTrue('.holdzoom img{width:100%;height:100%;object-fit:contain;' in page)

    def test_example_tree_and_editing_are_documented_in_both_languages(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            with self.subTest(page=str(path)):
                page = content.decode()
                example = page.split('<section id="folder-types">', 1)[1].split('</section>', 1)[0]
                self.assertIn('<pre ', example)
                self.assertIn('07-02/', example)
                self.assertIn('07-06/', example)
                self.assertIn('aussortiert/', example)
                for phrase in ('Andere-Jahre', 'Datum_unbekannt'):
                    self.assertIn(phrase, example)
                german = path.name in ('HELP_de.html', 'de.html')
                self.assertIn('Sobald ein Tagesordner' if german else 'when moving or trashing the last file', example)
                self.assertIn('auf die Jahreszeile' if german else 'onto the year row', example)
                tree = example.split('<code>', 1)[1].split('</code>', 1)[0]
                names_in_order = (
                    'Familie/', 'Natur/', '────', 'Herbstreise/' if german else 'Autumn trip/',
                    'Andere-Jahre/', '05-29-', '06-02/', '07-02-bis-' if german else '07-02-until-',
                    '09-01/', 'Datum_unbekannt/',
                )
                positions = [tree.index(name) for name in names_in_order]
                self.assertEqual(positions, sorted(positions))
                self.assertIn('Beim Öffnen des Viewers' if german else 'When the Viewer opens', example)
                self.assertIn('.DS_Store', example)
                self.assertIn('vollständig eingeklapptem Dateibaum' if german else 'the entire file tree is collapsed', example)
                viewer = page.split('<section id="viewer">', 1)[1].split('</section>', 1)[0]
                self.assertIn('„← Zurück“, „Weiter →“' if german else '“← Previous”, “Next →”', viewer)
                self.assertIn('rückt das rechte nach links' if german else 'shifts the right photo to the left', viewer)
                self.assertEqual(len(re.findall(r'<th scope="row">', example)), 6)
                editing = page.split('<section id="edit-copies">', 1)[1].split('</section>', 1)[0]
                names = ('Tiefen', 'Mitteltöne', 'Lichter') if path.name in ('HELP_de.html', 'de.html') else ('Shadows', 'Midtones', 'Highlights')
                for name in (*names, 'HDR'):
                    self.assertIn(name, editing)
                self.assertIn('<a href="#folder-types">', page)

    def test_import_history_and_cursor_rules_are_documented(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            with self.subTest(page=str(path)):
                page = content.decode()
                german = path.name in ("HELP_de.html", "de.html")
                imports = page.split('<section id="import">', 1)[1].split("</section>", 1)[0]
                shortcuts = page.split('<section id="keyboard">', 1)[1].split("</section>", 1)[0]
                for phrase in (("Importjournal", "Löschen, Verschieben, Drehen oder Bearbeiten",
                                "neu, bereits vorhanden und früher importiert") if german else
                               ("completed import in its journal", "delete, move, rotate or edit",
                                "new, already present and previously imported")):
                    self.assertIn(phrase, imports)
                organizer = page.split('<section id="organize">', 1)[1].split("</section>", 1)[0]
                for phrase in (("passenden Datei darunter", "passende Datei darüber", "Filter bleibt aktiv",
                                "überspringt es bereits aussortierte Dateien", "dieselbe Cursorregel") if german else
                               ("next eligible file below", "eligible file above", "current filter stays active",
                                "skips already rejected files", "follow the same cursor rules")):
                    self.assertIn(phrase, shortcuts + organizer)

    def test_import_examples_cover_the_three_project_types(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            with self.subTest(page=str(path)):
                german = path.name in ("HELP_de.html", "de.html")
                section = content.decode().split('<section id="import">', 1)[1].split('</section>', 1)[0]
                table = re.findall(r'<table>(.*?)</table>', section, re.DOTALL)
                self.assertEqual(len(table), 1)
                rows = re.findall(r'<tr>(.*?)</tr>', table[0], re.DOTALL)[1:]
                self.assertEqual(len(rows), 3)
                for row, name, folders in zip(
                    rows,
                    ("Jahrbuch", "Lenas erstes Lebensjahr", "Sommerurlaub") if german
                    else ("yearbook", "Lena’s first year", "Summer vacation"),
                    (("2026/07-04/",), ("2025/10-15/", "2026/10-14/"), ("2026/07-04/", "2026/07-18/")),
                    strict=True,
                ):
                    self.assertIn(name, row)
                    for folder in folders:
                        self.assertIn(folder, row)

    def test_every_help_image_follows_the_introduction_to_its_subject(self):
        help_pages = generate_docs.help_outputs(ROOT)
        catalog = json.loads((ROOT / "docs/help-content.json").read_text())
        for lang, page in catalog.items():
            html = help_pages[Path(f"docs/HELP_{lang}.html")].decode()
            count = 0
            for section in page["sections"]:
                for subject in section.get("subsections", []):
                    if "image" not in subject:
                        continue
                    rendered = html.split(f'<article id="{subject["id"]}">', 1)[1].split("</article>", 1)[0]
                    self.assertLess(rendered.index('class="sub-intro"'), rendered.index("<figure "))
                    names = subject["image"] if isinstance(subject["image"], list) else [subject["image"]]
                    for name in names:
                        self.assertIn(f'src="help-assets/{name}-{lang}.jpg"', rendered)
                    count += len(names)
            self.assertEqual(html.count('<figure class='), count)

    def test_keyboard_tables_show_each_command_once(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        catalog = command_reference.data(ROOT)
        expected = [entry["id"] for group in catalog["groups"]
                    for entry in catalog["commands"] if entry["group"] == group["id"]]
        for path, content in pages.items():
            with self.subTest(page=str(path)):
                section = content.decode().split('<section id="keyboard">', 1)[1].split("</section>", 1)[0]
                self.assertNotIn("<details", section)
                self.assertIn("<kbd", section)
                self.assertEqual(re.findall(r'<tr id="command-([^"]+)">', section), expected)

    def test_help_validates_language_structure_and_screenshot_limits(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "docs").mkdir()
            (root / "Prototypes").symlink_to(ROOT / "Prototypes", target_is_directory=True)
            for name in ("help-assets", "commands.json"):
                (root / "docs" / name).symlink_to(ROOT / "docs" / name)
            content = root / "docs/help-content.json"
            original = (ROOT / "docs/help-content.json").read_text()
            for break_kind, message in (("duplicate", "duplicate screenshot"),
                                       ("oversized", "needs subsections"),
                                       ("translation", "Inconsistent section IDs"),
                                       ("missing_intro", "Invalid help keys"),
                                       ("too_many_images", "at most two screenshots"),
                                       ("formal", "formal German address")):
                with self.subTest(break_kind=break_kind):
                    catalog = json.loads(original)
                    sections = {section["id"]: section for section in catalog["en"]["sections"]}
                    subjects = sections["viewer"]["subsections"]
                    if break_kind == "duplicate":
                        subjects[0]["image"] = subjects[1]["image"]
                    elif break_kind == "oversized":
                        sections["installation"]["paragraphs"] *= 3
                    elif break_kind == "translation":
                        subjects[0]["id"] = "english-only-id"
                    elif break_kind == "missing_intro":
                        del subjects[0]["intro"]
                    elif break_kind == "too_many_images":
                        subjects[0]["image"] = ["first", "second", "third"]
                    else:
                        catalog["de"]["intro"] = "Sichten Sie Ihre Fotos."
                    content.write_text(json.dumps(catalog))
                    with self.assertRaisesRegex(ValueError, message):
                        generate_docs.help_outputs(root)

    def test_viewer_formats_have_separate_tables(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            with self.subTest(page=str(path)):
                section = content.decode().split('<article id="review-videos-pdf">', 1)[1].split('</article>', 1)[0]
                tables = re.findall(r'<table>(.*?)</table>', section, re.DOTALL)
                self.assertEqual(len(tables), 3)
                for table in tables:
                    self.assertIn('<caption>', table)
                    self.assertIn('<th scope="col">', table)
                self.assertIn('HEIC', tables[0])
                self.assertIn('DNG', tables[1])
                self.assertIn('WebM', tables[2])

if __name__ == '__main__':
    unittest.main()
