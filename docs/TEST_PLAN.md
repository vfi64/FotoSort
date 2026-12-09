# Testplan
Gezielte Tests für Risiken, keine unnötige Testbürokratie.
- Datum: Schalttag, Jahresgrenze, Mitternacht/Zeitzone, fehlende oder widersprüchliche Metadaten, Internetdateien.
- Import: identische Inhalte mit verschiedenen Namen, gleiche Namen mit verschiedenen Inhalten, bereits aussortierte Dateien, bestehende Ordner, Quellen unverändert (Prüfsummen), Symlinks, überlappende Pfade, Speicherknappheit, NAS-/Plattenabbruch, Wiederaufnahme und erneuter Import.
- Verschieben: Einzel-/Mehrfachauswahl, Gruppen, Undo/Redo, Konflikte, Absturz zwischen Dateioperation und Journal, keine Überschreibung, zweite Instanz.
- Medien: reale lokale iPhone-/Sony-/Internet-Beispiele, Orientierung, Farbprofil, RAW, HDR, Video, Live Photo, Begleitdateien; Fehler sichtbar statt stillschweigend ignoriert.
- UI: Tastaturhilfe, Navigation über Tagesgrenzen, Filter, Vormerkung, Vergleich, Wiederaufnahme, externe Änderungen und Datenbanksicherung.
- Leistung gemäß PERFORMANCE.md; tatsächliche Zielhardware und Datenträger dokumentieren.
- Vor Freigabe Build und App-Start auf unterstützten Macs prüfen. Private Testmedien bleiben außerhalb des Repositorys.

## Priorisierte Prüfungen und Phasenfreigaben
- Kritisch, automatisierte Integrationstests mit künstlichen Beständen: AK-01 bis AK-08; Quell-/Zielüberschneidung, Namenskonflikte, Quelländerung während Kopie, voller Datenträger, Verbindungsabbruch, Prozessabbruch an Journalgrenzen, zweite Instanz, Gruppenoperationen. Fehler gezielt injizieren; Quellen und vorhandene Ziele vor/nach Test vergleichen.
- Hoch, gezielte Unit-Tests: Datumspriorität, Zeitzonen, Schalttag, Gruppierung einschließlich falsch positiver Paare, Zustandsübergänge und Namensbildung.
- Hoch, Integration: Schema-Migration mit Sicherung und Fehlerfall, unbekannte neuere Version, Cacheverlust, externe Änderungen, Wiederaufnahme AK-12.
- Hoch, Systemtests: reale lokale Medien, schnelle Navigation ohne falsche Vorschau/Dateiaktion, RAM-Grenzen, Video, Tastaturhilfe, Filter und Vergleich; Leistung AK-09 bis AK-11 sowie weitere Ziele aus PERFORMANCE.md.
- Abnahme: Nutzer führt alle sechs Bedienabläufe aus; Build und App-Start auf unterstützten Macs. Keine willkürliche Abdeckungsquote.
- Vor Import-Implementierung: Prototyp-Ergebnisse und sicherheitsrelevante technische Entscheidungen dokumentieren. Vor Freigabe des Imports: kritische Importtests grün. Vor Freigabe der Sichtung: Verschiebe-, Undo-, Wiederaufnahme- und Vorschauidentitätstests grün. Vor Release: alle anwendbaren AK, Medien- und Bedienprüfungen bestanden; offene Abweichungen ausdrücklich dokumentieren und vom Nutzer entscheiden lassen.
