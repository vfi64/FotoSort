# FotoSort
Native deutschsprachige macOS-App zur jährlichen Fotosichtung für CEWE-Fotobücher. Swift, Apple Silicon, offline. Originalarchiv bleibt unverändert.

- [Spezifikation](docs/SPECIFICATION.md)
- [Architektur](docs/ARCHITECTURE.md)
- [Entwicklungsplan](docs/DEVELOPMENT_PLAN.md)
- [Testplan](docs/TEST_PLAN.md)
- [Leistung](docs/PERFORMANCE.md)
- [Entscheidungen](docs/DECISIONS.md)

Entwicklung über next; Download/ bleibt lokal. Noch keine lauffähige App.

## Release 1.0.0

FotoSort 1.0.0 – privat erprobter Stand 0069, Abschlussprüfung 0070 PASS.

- Jahresimport mit SHA-256, Duplikaterkennung, Dateizeitstempeln und Wiederaufnahme nach simulierten Abbrüchen.
- Native Sichtung, Dateibaum, EXIF, Hilfe, Werkzeugleiste, konfigurierbare Themenordner, Rücksortierung, Bild- und Videorotation.
- Rotation wird als Dateiattribut gespeichert; externe Programme beachten dieses nicht zwingend. Konvertierung kann die Orientierung übernehmen. Videokonvertierung benötigt ffmpeg.
- Papierkorb mit Bestätigung; kein FotoSort-Undo für Papierkorb.
- 37 Navigationstests, Rotationsgeometrie, Eingabevalidierung, Import-, Kollisions- und Wiederaufnahmetests bestanden. Keine vollständige Sicherheitsgarantie.
- Offen: CEWE-Kompatibilität, alle Medienvarianten, Mehrjahres-Konfiguration, Datenträgerwechsel und weitere Macs. Ad-hoc-signierter, nicht notarisierter Build für die Architektur des Build-Macs.

Build: `bash Prototypes/Integration/build-release.sh /tmp/FotoSort.app` (Ziel darf noch nicht existieren).
