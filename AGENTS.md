# Entwicklungsregeln für FotoSort

- Aktuellen Git-Zustand, Kit-Version und Projektplanung prüfen; nicht aus Chat-Erinnerungen ableiten. Einstieg: README und verlinkte Projektdokumente.
- Agentic Project Kit steuert die Entwicklung. Bevorzugt dokumentierte komplexe Kommandos `work start`, `work check`, `work finish`, `work recover`, `transfer chat-switch-complete` verwenden; Parameter anhand der installierten Version prüfen.
- Lokale Zusammenarbeit ausschließlich über eigenständiges next: genau eine nummerierte ausführbare Python-Datei je Auftrag, Download/ nicht versionieren, Logs auswerten. Kit-Verträge bleiben eigenständig.
- Originalarchive schützen; destruktive Vorgänge nur entsprechend Spezifikation und bestätigter Freigabe. Keine echten Medien als automatische Testdaten.
- Korrektheit vor Geschwindigkeit, Einfachheit vor Umfang. Nur notwendige aussagekräftige Tests; native Builds und praktische GUI-Abnahme bei relevanten Produktänderungen.
- Bestehende abgenommene Funktionen bewahren. Dokumentation und Registry aktuell halten. Keine eigenmächtigen Releases oder Änderungen am Kit. Chatwechsel mit offiziellem Kit-Orchestrator vorbereiten.
