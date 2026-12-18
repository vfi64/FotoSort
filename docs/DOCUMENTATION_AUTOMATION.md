# Automatisierte Dokumentation

APP_VERSION in build-dmg.py bezeichnet auf main die nächste vorgesehene Produktversion. Veröffentlichung wird am Release-Tag nachgewiesen. MIN_MACOS ist die zentrale Mindestversion; der Build setzt die Bundle-Werte. CHANGELOG dokumentiert die Historie.

help-content.json enthält redaktionelle DE/EN-Texte mit Absätzen und optionalen Listen. Der deterministische Generator erzeugt Projektfakten und beide HTML-Dateien; nur version und min_macos sind Platzhalter. Keine manuellen Änderungen der Projektionen. LICENSE bleibt Lizenzquelle. Die Website folgt später aus dem Release-Tag.

Vor work check und work finish: Generator ausführen und --check prüfen. generated-docs ist im Kit-CI-Vertrag deklariert; Branch-Schutz ist nicht nachgewiesen. Bytegleichheit belegt keine fachliche Richtigkeit. Bei Nutzerfunktionsänderungen betroffene Hilfe-Kapitel-IDs oder keine im Review nennen. Kein Semantik-Gate, kein eigener DPA-Renderer.

App-Integration: HTML-Hilfe passend zur Programmsprache im Standardbrowser offline öffnen; Sprachwechsel per Link. Englisch ist die initiale Programmsprache. Viewer-Tastaturhilfe bleibt dynamisch und unverändert. HTML und FFmpeg-Lizenztexte vor Signierung in Resources kopieren; Lizenztexte auch im DMG belassen. Vollständiger Build und grundlegende GUI-Abnahme erfolgt; fehlende Ressource und Translocation separat nachweisen. Hilfe-Kapitel: installation, import, storage, viewer, settings, troubleshooting, about.


Die Hilfe und die Webseiten referenzieren dieselben JPEG-Dateien aus `docs/help-assets/`. Das DMG und das temporäre Viewer-Bundle enthalten den Satz für die Offline-Hilfe. Screenshots werden im Dunkelmodus aus synthetischen Beispielen aufgenommen. Dateibaumbilder zeigen offene und verriegelte Ordner sowie sichtbare aussortierte Dateien.

Das Viewer-Gesamtbild für Hilfe und Website zeigt die vollständige Iconleiste in genau einer Zeile. Die Aufnahme erweitert dafür das Fenster auf die Breite der Werkzeuggruppen. Sie bricht ab, wenn eine Gruppe teilweise aus dem sichtbaren Bereich ragt oder auf eine zweite Zeile rutscht. Beide Sprachfassungen vor dem Paketbau kontrollieren.

Website: index.html (English) and de.html are generated from the same validated help content and assets. Only these two HTML files are intended for the Pages deployment artifact, not the entire docs directory. The latest published release link avoids pointing to an unpublished build. Direct versioned DMG link and Pages deployment follow release validation.

Pages deployment uses the FotoSort Pages workflow: manual dispatch from main or publication of a non-prerelease. Private repositories are excluded. The artifact contains the two generated HTML pages and the shared screenshot directory. Enable GitHub Actions as the Pages source after owner approval.

Screenshot-Maßstab: Die vorhandenen nativen Retina-Aufnahmen verwenden zwei
Bildpixel je AppKit-Punkt. Der Generator setzt daher die CSS-Breite auf die halbe
JPEG-Breite und begrenzt sie auf die Breite der Inhaltsspalte. Breite Aufnahmen
werden proportional eingepasst. Kleinere Aufnahmen behalten ihren nativen
Maßstab. Die Lightbox passt das vollständige Bild in das Browserfenster ein. `test_help_images.py` bindet diesen Vertrag für DE/EN.
Rote Augen: Beispiel mit automatisch gesetzten Pupillen und manuell auf 0,025/1,0
angepasster Größe/Stärke; Perspektive: vier manuell gesetzte Gebäudeecken.
Horizont: synthetische Küste mit zwei manuell gewählten Punkten und 8° Drehung;
die Aufnahme zeigt echte native Korrektur und Beschnitt, keine automatische Erkennung.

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
