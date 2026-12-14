# Änderungsverzeichnis

## 1.3.1 – Build 11

- Ordnersperren mit Wiederherstellung pro Fotojahr, Sortierung nach Name und Sperrstatus sowie „Nur offene Ordner“ als eigener Schalter.
- Manuelle Suche nach signierten GitHub-Updates und Deinstallation im FotoSort-Menü. Der eigenständige Deinstaller ist weiterhin im DMG enthalten.
- Hilfe und Webseiten teilen sich Dunkelmodus-Screenshots mit sichtbaren offenen, gesperrten und aussortierten Einträgen. Die Bilder passen proportional ins Fenster und schließen vergrößert auch mit Esc.
- Die zweisprachige Hilfe enthält eine Viewer-Gesamtansicht, drei Formattabellen und neue Beispiele für Wischfinger und Videovorschau.
- Nativer macOS-CI-Build mit fokussierten Tests für Navigation, Ordnersperren, Korrekturen und Deinstallation.
- Breite Screenshots werden in Hilfe und Website vollständig und proportional eingepasst. Aufnahmedatum, Druckqualität und Sonderverzeichnisse zeigen in der App und in neuen Hilfebildern das FotoSort-Logo.
- Die automatische Perspektivkorrektur bevorzugt das größte gültige Viereck. Bei kleinen Treffern bleibt das ganze Bild für die manuelle Eckenauswahl sichtbar.

## 1.3.0
- Build 7: richtige native Vorher-/Nachher-Beispiele für rote Augen, Perspektive und Horizont; einheitlicher Screenshot-Maßstab mit seitlich verschiebbaren breiten Ansichten in Hilfe und Website. Programmfunktionen unverändert gegenüber Build 6.
- Nachbesserung Build 6: Speichern aller B-Menü-Filter repariert; der Modus fehlte im gemeinsamen Exportpfad. Native Prüfungen für alle 13 Filter, zwei Intensitäten, PNG/JPEG und bearbeitete PNGs sowie Schwarz-Weiß → Sepia.
- Nachbesserung Build 5: Randretusche verwendet den örtlichen Hintergrund in unverändertem Maßstab; falsche Himmels-/Bildteile durch die Standardverkleinerung des Kachelfilters beseitigt. Zehn zusätzliche native Hintergrundtests für Pinsel und Bildmasken.
- Nachbesserung Build 4: Wischfinger-Mausbedienung in beiden Bildflächen; native Ereignisprüfungen statt ausschließlicher direkter Funktionsaufrufe; Vollbildlayout mit reservierten Zusatzfensterflächen und erneuter Maximierung nach dem Vollbildwechsel.
- Nachbesserung Build 3: O für Objektentfernung, W/Umschalt+W für Wischfinger; gespiegelter Bild-/Maskenkontext gegen Randreste; manueller Wischfinger mit voller Vorschau und sicherer PNG-Kopie; Bildfenster nutzt nach D/M/I/? wieder freien Platz.
- Lokale Objektretusche mit Original/Auswahl und Ergebnisvorschau, Objektauswahl über macOS Vision, Pinsel, Radierer, Rückgängig/Wiederholen und synchronisiertem Zoom.
- Verifiziertes LaMa-Core-ML-Modell im App-Paket; lokale Inferenz ohne Foto-Upload. Vorschau in voller Ausgabeauflösung, unveränderte Originale und Speichern als separate PNG-Kopie.
- Automatische Rote-Augen-Erkennung mit nativen Pupillenmarkierungen, korrigierter Bitmap-Zeilenrichtung und Schutz vor warmbraunen Fehlmarkierungen repariert.
- 20 direkte native Retusche-/Exportprüfungen, Rote-Augen-Regression und Integritätstests im Paketbau; synthetische Dokumentationsmotive für Gebäude, rote Augen und Objektretusche.
- Aktualisierte zweisprachige Hilfe/Webseiten und Modelllizenznachweise. Breites Refactoring erst in 1.3.1. Reales Fotojahr, CEWE und weitere Macs bleiben separat abzunehmen.

## 1.2.2
- Navigation regressions now call the production controller and viewer functions in the actual executables; replace the separately compiled function copies.
- Preserve T01–T37 (T06 has three explicit subcases), add configured/historical topic and rejected-topic coverage, and reject missing, duplicate, failed or incomplete native test results.
- Add a standalone native navigation runner with source/binary hashes, toolchain identity and an isolated negative control; share compilation inputs with packaging and GUI smoke tests.
- Correct current documentation, language/help instructions and screenshot zoom instructions; regenerate bilingual help and website while preserving screenshot widths.
- Local release candidate: full-year, CEWE and broader hardware acceptance remain open. No new editing feature or change to normal navigation behavior.

## 1.2.1
- Limit the display width of six screenshots in both languages of the integrated help and website; preserve image zoom and resolution.

## 1.2.0
- Native image editing: red-eye, perspective and horizon correction, sharpening, color and tonal adjustment, filters, and protected editing copies.
- Export with nine combinations of format and selection filters; preserves the folder structure.
- Viewer controls, navigation, media conversion, bilingual help and updated documentation screenshots.
- Standalone bilingual macOS uninstaller with optional preference removal and active-process protection.
- Local candidate accepted by owner; full-year, CEWE and broader hardware validation remain open. Ad-hoc signed, not notarized.

## 1.1.2
- Expanded image, RAW and video format support; conversion and rotation.
- Temporary playback conversion for non-native video formats.
- Multi-page PDF navigation, individual page rotation and image export.
- Format indicators, bilingual tooltips and updated media documentation.

## 1.1.1
- Persistente Bildvergrößerung mit Schließkreuz in Website und Hilfe.
- GPS-Kartenlink auf ausdrücklichen Klick.
- Gruppierte vollständige Metadaten.
- Releaseplan bis 1.2.0 aktualisiert.

## 1.1.0 – Veröffentlicht
- Deterministische Projektübersicht mit lokaler und CI-Aktualitätsprüfung.
- Natives About-Fenster mit Logo, Version, Lizenz und Repository-Link.
- Neues Logo und App-Icon, überarbeitetes Steuerfenster mit Statusanzeige, Kennzahlen, Darstellungseinstellungen und vier Hover-Hinweisen.
- Ctrl+Cmd+F repariert und Tastaturhilfe bereinigt. Gemeinsamer bestätigter Programmabschluss mit Schutz laufender Importe und Konvertierungen.
- Fremdjahresmedien werden in `Andere-Jahre` importiert und in die Viewer-Navigation einschließlich Sichtungszuständen aufgenommen. Reservierter Ordnername geschützt. Native Prüfungen 0109 bestanden.
- Anforderungen und Entwicklungsplanung dokumentiert.
- Akzeptanzkriterien, Bedienabläufe, Fehlerbehandlung, Testfreigaben und Messverfahren vor dem Swift-Prototyp präzisiert.
- Projektverwaltung vereinheitlicht; eigener Quellcode unter Apache-2.0.

## 1.0.1

FotoSort 1.0.1: Apple Silicon, macOS 27.0+, integriertes FFmpeg (VideoToolbox), GIF-Einzelbildexport, HEIC-Konvertierung. Ad-hoc-signiert, nicht notarisiert. Anwender bestätigt Bild-/Videorotation und Konvertierung auf einem Mac. Weitere Macs und CEWE-Kompatibilität offen. FFmpeg-Quellarchiv und Lizenztexte im DMG; Herausgebersignatur nicht unabhängig geprüft. Build: python3 Prototypes/Integration/build-dmg.py /tmp/FotoSort-build (Python 3.12+, Xcode).

## 1.0.0

FotoSort 1.0.0 – privat erprobter Stand 0069, Abschlussprüfung 0070 PASS.

- Jahresimport mit SHA-256, Duplikaterkennung, Dateizeitstempeln und Wiederaufnahme nach simulierten Abbrüchen.
- Native Sichtung, Dateibaum, EXIF, Hilfe, Werkzeugleiste, konfigurierbare Themenordner, Rücksortierung, Bild- und Videorotation.
- Rotation wird als Dateiattribut gespeichert; externe Programme beachten dieses nicht zwingend. Konvertierung kann die Orientierung übernehmen. Videokonvertierung benötigt ffmpeg.
- Papierkorb mit Bestätigung; kein FotoSort-Undo für Papierkorb.
- 37 Navigationstests, Rotationsgeometrie, Eingabevalidierung, Import-, Kollisions- und Wiederaufnahmetests bestanden. Keine vollständige Sicherheitsgarantie.
- Offen: CEWE-Kompatibilität, alle Medienvarianten, Mehrjahres-Konfiguration, Datenträgerwechsel und weitere Macs. Ad-hoc-signierter, nicht notarisierter Build für die Architektur des Build-Macs.
