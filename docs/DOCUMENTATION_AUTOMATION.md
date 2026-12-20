# Automatisierte Dokumentation

APP_VERSION in build-dmg.py bezeichnet auf main die nächste vorgesehene Produktversion. Veröffentlichung wird am Release-Tag nachgewiesen. MIN_MACOS ist die zentrale Mindestversion; der Build setzt die Bundle-Werte. CHANGELOG dokumentiert die Historie.

`help-content.json` enthält redaktionelle DE/EN-Hilfetexte. `commands.json`
enthält Befehle, Tasten, Geltungsbereiche und Übersetzungen. Der Viewer liest
die Befehlsdatei aus dem App-Bundle und ergänzt die konfigurierten Sonderordner.
`scripts/generate_docs.py` erzeugt Projektfakten, die beiden Offline-Hilfen,
beide Webseiten und beide HTML-Befehlsübersichten. Der Release-Tag bestimmt
die veröffentlichte Website. Änderungen an den Projektionen erfolgen über die Quellen.

Vor work check und work finish: Generator ausführen und --check prüfen. generated-docs ist im Kit-CI-Vertrag deklariert; Branch-Schutz ist nicht nachgewiesen. Bytegleichheit belegt keine fachliche Richtigkeit. Bei Nutzerfunktionsänderungen betroffene Hilfe-Kapitel-IDs oder keine im Review nennen. Kein Semantik-Gate, kein eigener DPA-Renderer.

App-Integration: HTML-Hilfe passend zur Programmsprache im Standardbrowser offline öffnen; Sprachwechsel per Link. Englisch ist die initiale Programmsprache. Unter „Hilfe“ öffnen Steuerprogramm und Viewer die Befehlsübersicht und die mitgelieferte A4-PDF-Fassung. Der Builder kopiert Übersichten, Hilfen und FFmpeg-Lizenztexte vor dem Signieren in das App-Bundle. Vollständiger Build und grundlegende GUI-Abnahme erfolgt; fehlende Ressource und Translocation separat nachweisen. Hilfe-Kapitel: installation, import, storage, viewer, settings, troubleshooting, about.


Abschnitte in `help-content.json` dürfen eine Einleitung und Unterabschnitte
mit Tabellen, nummerierten Schritten, Bildern und ergänzenden Hinweisen
enthalten. Die Bilddateien sind ihrem Unterabschnitt zugeordnet. Die Prüfung
verlangt identische Abschnitts-IDs in DE und EN, eine Einleitung pro
Unterabschnitt und genau eine Verwendung je Bildschirmaufnahme und Sprache.
Die Hilfeseiten übernehmen die Tastentabellen aus der Befehlsdatei.

Die Hilfe und die Webseiten referenzieren dieselben JPEG-Dateien aus `docs/help-assets/`. Das DMG und das temporäre Viewer-Bundle enthalten den Satz für die Offline-Hilfe. Screenshots werden im Dunkelmodus aus synthetischen Beispielen aufgenommen. Dateibaumbilder zeigen offene und verriegelte Ordner sowie sichtbare aussortierte Dateien.

Für Änderungen an der Bildsitzung kann `scripts/capture_photo_session.py`
mit einem nativen Viewer-Binary und einem Ausgabeordner die vier neuen
Ansichten auf Deutsch und Englisch aufnehmen. Er verwendet ein synthetisches
Porträt in einer isolierten Arbeitskopie.

Das Viewer-Gesamtbild für Hilfe und Website zeigt die vollständige Iconleiste in genau einer Zeile. Die Aufnahme erweitert dafür das Fenster auf die Breite der Werkzeuggruppen. Sie bricht ab, wenn eine Gruppe teilweise aus dem sichtbaren Bereich ragt oder auf eine zweite Zeile rutscht. Beide Sprachfassungen vor dem Paketbau kontrollieren.

Die Pages-Bereitstellung enthält `index.html`, `de.html`, beide Sprachfassungen
der Befehlsübersicht und die gemeinsamen Screenshots. Der Download-Link führt
zum jeweils veröffentlichten Release.

Pages deployment uses the FotoSort Pages workflow: manual dispatch from main or publication of a non-prerelease. Private repositories are excluded. Enable GitHub Actions as the Pages source after owner approval.

Screenshot-Maßstab: Die vorhandenen nativen Retina-Aufnahmen verwenden zwei
Bildpixel je AppKit-Punkt. Der Generator setzt daher die CSS-Breite auf die halbe
JPEG-Breite und begrenzt sie auf die Breite der Inhaltsspalte. Breite Aufnahmen
werden proportional eingepasst. Kleinere Aufnahmen behalten ihren nativen
Maßstab. Die Lightbox passt das vollständige Bild in das Browserfenster ein. `test_help_images.py` bindet diesen Vertrag für DE/EN.
Rote Augen: Beispiel mit automatisch gesetzten Pupillen und manuell auf 0,025/1,0
angepasster Größe/Stärke; Perspektive: vier manuell gesetzte Gebäudeecken.
Horizont: synthetische Küste mit zwei manuell gewählten Punkten und 8° Drehung;
die Aufnahme zeigt echte native Korrektur und Beschnitt, keine automatische Erkennung.

## Befehlsübersicht pflegen

1. Geänderte Kürzel, sichtbare Tasten und Abläufe in `commands.json` in beiden
   Sprachen nachführen. Die A4-Vorlage unter `command-reference/` enthält die
   Seitengestaltung und die ergänzenden Einführungstexte.
2. `python3 scripts/generate_docs.py` ausführen. `generate_docs.py --check`
   und `command_reference.py --check` prüfen die erzeugten HTML-Dateien.
   Der native Paketlauf vergleicht die Befehlsdatei mit dem aufgebauten
   Viewer-Menü und den Belegungstabellen.
3. Bei der Release-Vorbereitung erzeugt `python3 scripts/command_reference.py --pdf`
   die beiden A4-PDFs mit Chrome und prüft je zwei Seiten mit `pdfinfo`.
   Bei fehlendem Chrome gibt das Skript einen Hinweis auf die druckbare HTML-Fassung.
   Die Druckdateien anschließend visuell prüfen und mit den HTML-Projektionen
   in den Release-Kandidaten aufnehmen. Normale Builds prüfen HTML und verwenden
   die vorhandenen PDFs.

## Versionsbilder aktualisieren

Nach einer Änderung von App-Version oder Build die beiden Info-Dialoge mit
`scripts/capture_workspace.py --about-only` aus dem nativen App-Bundle oder
DMG des neuen Stands erfassen. Der Aufruf erhält das Paket und
`docs/help-assets` als Argumente. Er schreibt neben den JPEGs automatisch
Version, Build und SHA-256 nach `versioned.json`. Für die Aufnahme vor dem
Paketlauf genügt das native Steuerprogramm im Bundle mit den neuen Versionsdaten.
Der Dokumentationscheck prüft die Bilder samt Prüfsummen und den Versionshinweis
in beiden README-Dateien. Der Paketlauf und die Release-Vorprüfung führen
diesen Check aus.

## Native Releaseveröffentlichung

FotoSort verwendet `scripts/release.py` für die App-Veröffentlichung: sauberer
mit Remote identischer main-Stand, Datenschutzscan, DMG-Hash und Signaturprüfung,
Tag-/Asset-Identität und erneuter Download. Kit-Arbeitsabschnitte verwenden
weiterhin `work start`, `work check` und `work finish`. Die generischen Release-
Orchestratoren des installierten Kits 1.4.1 sind hier nicht durchgängig nutzbar:
die Vorprüfung verlangt trotz App-Versionsanker eine nicht vorhandene
`pyproject.toml` und meldet eine fehlende Kit-Kommandoreferenz. Es wird dafür
kein fiktives Python-Projekt angelegt. Der native Publisher ergänzt die im
Testplan dokumentierten nativen, Paket-, Browser- und Kit-Code-Prüfungen.
