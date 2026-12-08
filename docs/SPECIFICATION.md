# Spezifikation FotoSort 1.0
Stand: 2026-12-08. Funktionale Anforderungen einschließlich der fünf abschließend akzeptierten Ergänzungen. Technische Detailentscheidungen siehe DECISIONS.md.

## Import
- Ein frei wählbares Quellverzeichnis rekursiv durchsuchen; ein frei wählbares Jahresziel YYYY an beliebiger Stelle, insbesondere auf Thunderbolt, und Kalenderjahr auswählen. Pfad eindeutig anzeigen.
- Nur benötigte MM-DD-Verzeichnisse einschließlich Schalttag und jeweils aussortiert anlegen. Bestehende Jahres- und Tagesordner auch ohne Import öffnen und übernehmen.
- Vor Import Analyse mit Anzahl, Speicherbedarf, Konflikten, Datumsproblemen; Fortschritt, Pause, Abbruch und Wiederaufnahme.
- Quellen ausschließlich lesen und kopieren; niemals dort umbenennen, verschieben, löschen oder Metadaten ändern. Im Ziel nur kontrollierte Verschiebungen; keine endgültige Löschung.
- Datum: EXIF-Aufnahmezeit, bei Videos QuickTime-/Videometadaten; danach plausibler Dateiname, gekennzeichnetes Dateisystem-Erstellungsdatum, manuelle Zuordnung. Herkunft und Unsicherheit anzeigen. Lokales Aufnahmedatum und Zeitzonen beachten; keine stillschweigende UTC-Tagesverschiebung. Unzuverlässige Daten in Datum_unbekannt; außerhalb des Jahres separat melden, nicht automatisch importieren. Manuelle Korrektur nur der Zielzuordnung.
- SHA-256 für Inhaltsidentität, auch über unterschiedliche Namen und aussortierte Dateien hinweg. Identische Dateien nicht erneut importieren; verschiedene Inhalte mit gleichem Namen kollisionsfrei umbenennen, Originalnamen möglichst erhalten. Keine Überschreibung. Ähnliche Bilder nicht automatisch entfernen.
- Freien Speicher, Zielidentität und Quell-/Zielüberschneidung prüfen. Systemdateien (.DS_Store, ._*, @eaDir) ignorieren, Symlinks nicht verfolgen. Kopien durch Größe und Prüfsumme verifizieren; unvollständige Kopien nicht als fertige Medien anzeigen. Unterbrechungen sicher behandeln.

## Medien
Priorität: HEIC/HEIF, JPG/JPEG, Sony ARW, MOV, MP4, PNG. Weiter: TIFF, DNG, WebP, GIF, BMP, AVI, MTS, M4V und weitere RAW-Formate soweit unterstützt. AAE/XMP als Begleitdateien. Live Photos gemeinsam behandeln; RAW-JPEG-Gruppierung optional; Zuordnung nur bei verlässlicher Evidenz, nicht allein anhand gleicher Namen aus verschiedenen Quellen. Gruppen gemeinsam verschieben und wiederherstellen. Nicht unterstützte Dateien melden. EXIF-Orientierung, Farbprofile, HDR soweit nativ unterstützt; Originale unverändert.

## Oberfläche
Deutsch, eigenständige macOS-App für Apple Silicon, ohne Konto, Cloud, KI, API oder Internetpflicht. Bereiche Import, Sichtung, Vergleich, Übersicht. Sichtung: Tagesbaum, chronologische Dateiliste, große Vorschau, Metadaten, Fortschritt; verstellbare gespeicherte Spaltenbreiten. Mehrfachauswahl. Finder-Anzeige und Öffnen in externen Programmen.
- Zustände: ungesichtet, behalten, aussortiert; zusätzliche unabhängige Fotobuch-Vormerkung ohne Verschiebung. Filter nach Zuständen und Vormerkung. Navigation allein markiert nicht als behalten.
- Auf/Ab: vorherige/nächste Aufnahme; Rechts/A/a: aussortieren und weiter; Links/B/b: behalten und weiter. Automatisch zum nächsten Tag wechseln. Aussortierte anzeigen und wiederherstellen. Mehrstufiges Undo, Redo; keine Überschreibung beim Rückgängigmachen.
- Vorschlag weitere Tasten: Leertaste Video Play/Pause bzw. Bildvollansicht, 1/2/3 Qualitätsstufen, +/- Zoom, 0 einpassen, C Vergleich, Cmd-Z Undo, Shift-Cmd-Z Redo, Cmd-F Vollbild, ? Hilfe ein/aus, Esc Sondermodus verlassen. Sichtbare ein-/ausblendbare Tastaturhilfe. Tastaturkonflikte mit Texteingaben vermeiden.
- Vergleich von zwei oder vier Bildern, synchroner Zoom und Bildausschnitt, einzelne Bilder aussortieren.
- Fortschritt, Auswahl, Fenster und Qualität speichern; Wiederaufnahme auch an anderem Mac mit derselben Platte sinnvoll. Externe Änderungen erkennen; Verwaltungsdaten sichern und rekonstruieren (verlorene Entscheidungen sind ohne Sicherung nicht rekonstruierbar). Gleichzeitige Schreibinstanzen verhindern.

## Vorschau
Miniatur ca. 160 px, schnell ca. 1024 px, bildschirmangepasst, Originalauflösung auf Anforderung. Sofortige schnelle Anzeige, bei Bedarf höhere Qualität. Video-Vorschaubild und Wiedergabe. Asynchrones Prefetching, richtungsabhängig, begrenzter RAM und SSD-Cache, Abbruch veralteter Arbeit. Eingebettete RAW-Vorschau nutzen, wenn geeignet. Leistungsziele siehe PERFORMANCE.md.

## Nichtziele
Keine vollständige Fotoverwaltung, keine automatische KI-Qualitätsbewertung, keine automatische Löschung, keine CEWE-spezifische Integration in 1.0. Normale Ordner bleiben ohne App nutzbar.
