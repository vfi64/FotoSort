# FotoSort
Native deutsch- und englischsprachige macOS-App zur jährlichen Fotosichtung für CEWE-Fotobücher. Swift, Apple Silicon, offline. Das Originalarchiv soll unverändert bleiben.

Version 1.3.1 (Build 11); siehe [CHANGELOG](CHANGELOG.md). Englisch ist die initiale Sprache; Deutsch und Systemmodus sind in den Einstellungen wählbar und werden nach Neustart wirksam. Die Offline-Hilfe öffnet im Standardbrowser. Reales Fotojahr, CEWE und weitere Macs bleiben separat abzunehmen.

## Installation und Build

[Release 1.3.2 und DMG](https://github.com/vfi64/FotoSort/releases/tag/v1.3.2) · [Deutsche Hilfe und Webseite](https://vfi64.github.io/FotoSort/de.html) · [English](https://vfi64.github.io/FotoSort/)

Apple Silicon, macOS 27.0+, ad-hoc-signiert, nicht notarisiert. Build mit Python 3.12+ und Xcode: `python3 scripts/build.py Download/<neues-build-verzeichnis>`. DMG öffnen und App nach Applications ziehen. Keine globale Sicherheitsabschaltung. CEWE-Kompatibilität und weitere Macs sind noch nicht vollständig geprüft.

## Projektarten im Teststand 1.3.2

Für ein Jahrbuch wählen Sie **Kalenderjahr**. Für ein Projekt über mehrere Kalenderjahre oder einen kürzeren Zeitraum wie den Sommerurlaub wählen Sie **Zeitraum**. Sie können einen Projektordner mit eigenem Namen anlegen oder einen bestehenden öffnen. Darin liegen die Jahresordner gleichrangig, jeweils mit ihren Tagesordnern. Die [deutsche Hilfe](docs/HELP_de.html#import) und die [englische Hilfe](docs/HELP_en.html#import) zeigen alle drei Fälle.

## Lokale Objektretusche
Mit O oder unter „Bildbearbeitung“/im Kontextmenü „Objekte entfernen“ wählen. Objekte
anklicken oder mit dem Pinsel markieren, Schatten ergänzen und rechts die Vorschau
prüfen. Gespeichert wird eine neue PNG-Kopie in voller Auflösung. Das geprüfte
Ergebnis wird übernommen; die Quelldatei bleibt unverändert. Feine Muster und
große verdeckte Flächen können sichtbar abweichen und müssen geprüft werden.

Das App-Paket enthält das verifizierte LaMa-Core-ML-Modell (rund 217 MB Quelldaten,
Apache-2.0). Bilder werden lokal verarbeitet. Für die zusätzliche präzise
Objektauswahl kann macOS einmalig Apple-Modellassets laden; Pinsel und Radierer
bleiben verfügbar. Der Build lädt die gepinnten Modell- und Lizenzdateien und
kompiliert sie nativ. Optional verwendet `FOTOSORT_MODEL_CACHE` einen bestehenden,
ebenfalls vollständig geprüften Buildcache. Es gibt keine Python-Laufzeit in der App.

Nacharbeiten: die erzeugte PNG-Kopie auswählen und mit W „Manuelle Retusche – Wischfinger“
öffnen (auch Umschalt+W). Größe und Stärke einstellen, in einem der beiden Bilder mit linker Maustaste retuschieren,
dann die volle Vorschau prüfen und eine weitere PNG-Kopie speichern.
D/M/I/? passen nach dem Umschalten das Bildfenster erneut an den freien Platz an.

Die B-Menü-Filter speichern neue PNG-Kopien, auch aus bereits bearbeiteten Bildern.
Die Hilfe zeigt synthetische Vorher-/Nachher-Beispiele für rote Augen, Perspektive
und Horizont. Breite Screenshots werden vollständig und proportional eingepasst.
Ein Klick auf das Bild zeigt die vergrößerte Ansicht. Esc schließt sie. Unter „Sichtung“ zeigt die Viewer-Gesamtansicht Bild, Dateibaum, Metadaten, Tastaturhilfe und Symbolleiste zugleich.

## Dokumentation
- [Generierte Projektinformationen](docs/GENERATED_PROJECT_FACTS.md)
- [Dokumentationsautomatisierung](docs/DOCUMENTATION_AUTOMATION.md)
- [Spezifikation](docs/SPECIFICATION.md)
- [Architektur](docs/ARCHITECTURE.md)
- [Entwicklungsplan](docs/DEVELOPMENT_PLAN.md)
- [Testplan](docs/TEST_PLAN.md)
- [Leistung](docs/PERFORMANCE.md)
- [Entscheidungen](docs/DECISIONS.md)
- [Änderungen](CHANGELOG.md)
- [Entwicklungsregeln](AGENTS.md)
- [Sicherheit](SECURITY.md)

## Neu in 1.3.1

Ordner im Viewer per Schloss aus der Sichtung ausnehmen und pro Fotojahr wieder öffnen. Der Dateibaum lässt sich nach Namen und Sperrstatus sortieren. „Nur offene Ordner“ filtert diese Ansicht unabhängig vom Medienstatus. Im FotoSort-Menü nach signierten GitHub-Updates suchen oder die Deinstallation starten. Der Deinstaller bleibt auch im DMG verfügbar.

## Lizenz
Eigener FotoSort-Quellcode: [Apache License 2.0](LICENSE). Drittkomponenten, insbesondere FFmpeg, behalten ihre eigenen Lizenzbedingungen. FFmpeg-Quellarchiv und Lizenztexte sind im geprüften DMG enthalten; das App-Paket enthält die LaMa-CoreML-Lizenz (Apache 2.0) und die vollständigen mitgelieferten Sparkle-Lizenzhinweise (MIT und weitere Bestandteile). Die vollständige Lizenzkonformität einer öffentlichen Distribution ist vor deren Freigabe gesondert zu prüfen.
