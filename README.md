# FotoSort
Native deutschsprachige macOS-App zur jährlichen Fotosichtung für CEWE-Fotobücher. Swift, Apple Silicon, offline. Originalarchiv bleibt unverändert.

- [Spezifikation](docs/SPECIFICATION.md)
- [Architektur](docs/ARCHITECTURE.md)
- [Entwicklungsplan](docs/DEVELOPMENT_PLAN.md)
- [Testplan](docs/TEST_PLAN.md)
- [Leistung](docs/PERFORMANCE.md)
- [Entscheidungen](docs/DECISIONS.md)

Aktuell privat freigegeben: FotoSort 1.0.1. Version 1.1.0 ist geplant, nicht freigegeben. Entwicklungssteuerung durch Agentic Project Kit 1.4.1; lokale Aufträge über next, Download/ bleibt lokal.

## Release 1.0.0

FotoSort 1.0.0 – privat erprobter Stand 0069, Abschlussprüfung 0070 PASS.

- Jahresimport mit SHA-256, Duplikaterkennung, Dateizeitstempeln und Wiederaufnahme nach simulierten Abbrüchen.
- Native Sichtung, Dateibaum, EXIF, Hilfe, Werkzeugleiste, konfigurierbare Themenordner, Rücksortierung, Bild- und Videorotation.
- Rotation wird als Dateiattribut gespeichert; externe Programme beachten dieses nicht zwingend. Konvertierung kann die Orientierung übernehmen. Videokonvertierung benötigt ffmpeg.
- Papierkorb mit Bestätigung; kein FotoSort-Undo für Papierkorb.
- 37 Navigationstests, Rotationsgeometrie, Eingabevalidierung, Import-, Kollisions- und Wiederaufnahmetests bestanden. Keine vollständige Sicherheitsgarantie.
- Offen: CEWE-Kompatibilität, alle Medienvarianten, Mehrjahres-Konfiguration, Datenträgerwechsel und weitere Macs. Ad-hoc-signierter, nicht notarisierter Build für die Architektur des Build-Macs.

Build: `bash Prototypes/Integration/build-release.sh /tmp/FotoSort.app` (Ziel darf noch nicht existieren).

## Release 1.0.1

FotoSort 1.0.1: Apple Silicon, macOS 27.0+, integriertes FFmpeg (VideoToolbox), GIF-Einzelbildexport, HEIC-Konvertierung. Ad-hoc-signiert, nicht notarisiert. Anwender bestätigt Bild-/Videorotation und Konvertierung auf einem Mac. Weitere Macs und CEWE-Kompatibilität offen. FFmpeg-Quellarchiv und Lizenztexte im DMG; Herausgebersignatur nicht unabhängig geprüft. Build: `python3 scripts/build.py Download/<neues-build-verzeichnis>` (Apple Silicon, Python 3.12+, Xcode).
