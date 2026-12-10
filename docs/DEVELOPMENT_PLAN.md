# Entwicklungsplan
1. Repository und Werkzeuge eingerichtet (Auftrag 0001).
2. Anforderungen akzeptiert; Dokumentation erstellen und prüfen (0002).
3. Dokumentation committen und ins private Remote übertragen.
4. Qualitätsreview der Spezifikation: Akzeptanzkriterien, Risiken, Bedienabläufe, Testfreigaben und Messverfahren (0004).
5. Swift-Prototyp: Metadaten, HEIC/JPEG/ARW/MOV/MP4/PNG, Vorschau und Messung mit lokalen Testmedien.
6. Sicherer Import, Zielstruktur, Duplikate, Journal und Wiederaufnahme.
7. Dateibrowser, Bild-/Videovorschau, Tastaturhilfe, Zustände, Undo/Redo.
8. Live Photos, Begleitdateien, RAW-JPEG, vorhandene Ordner, manuelle Zuordnung und Filter.
9. Vergleich, Fotobuch-Vormerkung, Optimierung und Wiederherstellung.
10. Abnahmetests, App-Paket, Installation und Bedienungsanleitung.

Jede Phase mit konkretem Ergebnis und notwendiger Prüfung abschließen. Keine privaten Medien in Git. next-Aufträge ausschließlich in Download/. Keine Kit-/Cockpit-Abhängigkeit.

Nach dem Prototyp Messwerte und offene technische Entscheidungen dokumentieren, bevor der sichere Import implementiert wird. Phasenfreigaben gemäß TEST_PLAN.md.

## Geplante Version 1.1.0 (10.12.2026)

- Quelle rekursiv, unverändert; erneuter Import nur neuer Inhalte. Fremdjahre in `Andere-Jahre` innerhalb des Fotojahrs, neben Tages- und Themenordnern; unbekannte Daten separat; Duplikatprüfung und Viewer einschließen.
- Steuerfenster: automatische Analyse vor Import, getrennte dauerhaft sichtbare Analyse- und Importberichte, Fortschritt; Aufnahmejahre automatisch bei Quellwahl; nur Viewer starten im Sichtungsbereich; Logs ins Menü.
- Logoentwürfe A (Icon und Schriftzug), B (Fotostapel), C (Archiv zum Fotobuch) vor Integration zur Auswahl; Splash ohne künstliche Verzögerung; About mit Autor vfi64, tatsächlicher Lizenz, Version und privatem Repository, keine Mailadresse.
- Lokale verlinkte HTML-Hilfe mit WKWebView, Startseite, Zurück/Vorwärts und Suche; Steuerfenster und Viewer, Schnellstart, Sicherheit und Fehlerbehebung. Deutsch/Englisch vollständig, initial Deutsch, persistente Sprachwahl; keine Umbenennung bestehender Ordner.
- Geordneter gemeinsamer Abschluss mit Bestätigung und Schutz laufender Import-/Konvertierungsvorgänge. Ctrl+Cmd+F reparieren und in Zoom/Darstellung dokumentieren.
- Englische statische Webseite mit synthetischen Beispielen und neutralen Screenshots beider Fenster; kein Tracking, keine externen Ressourcen, keine persönlichen Daten; zunächst privat, öffentliche Freigabe separat.
- Tests: Fremdjahre, Wiederimport, Abbruch, Berichte, Sprachwechsel/Neustart, Hilfe, Vollbild, gemeinsamer Abschluss, Konvertierungen und DMG; Datenschutzprüfung vor Veröffentlichung.
- Reihenfolge: 1.0.1 sichern; dann Import/Steuerfenster/Viewer; dann Gestaltung/Hilfe/Lokalisierung/Webseite; abschließend Integration und 1.1.0. Auftragsnummern erst nach lokalem Status festlegen.


Release: versioniertes Buildskript und scripts/release.py; Vorpruefung vor --publish, Wiederaufnahme mit identischem Commit und DMG. Kit-Integration spaeter separat bewerten.
