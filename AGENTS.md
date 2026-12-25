<!-- command-manifest-entrypoint:start -->
MANDATORY FIRST READ: docs/reference/agentic-kit-commands.json (manifest_sha: d7b0524c4bde). Every reply containing commands MUST start with: COMMAND_MANIFEST_ACK d7b0524c4bde. Consult `agentic-kit command-for` before proposing commands and choose the most specific available Kit workflow command.
<!-- command-manifest-entrypoint:end -->

# Entwicklungsregeln für FotoSort

- Aktuellen Git-Zustand, Kit-Version und Projektplanung prüfen; nicht aus Chat-Erinnerungen ableiten. Einstieg: README und verlinkte Projektdokumente.
- Agentic Project Kit steuert die Entwicklung. Bevorzugt dokumentierte komplexe Kommandos `work start`, `work check`, `work finish`, `work recover`, `transfer chat-switch-complete` verwenden; Parameter anhand der installierten Version prüfen.
- Lokale Zusammenarbeit ausschließlich über eigenständiges next: genau eine nummerierte ausführbare Python-Datei je Auftrag, Download/ nicht versionieren, Logs auswerten. Kit-Verträge bleiben eigenständig.
- Originalarchive schützen; destruktive Vorgänge nur entsprechend Spezifikation und bestätigter Freigabe. Keine echten Medien als automatische Testdaten.
- Korrektheit vor Geschwindigkeit, Einfachheit vor Umfang. Nur notwendige aussagekräftige Tests; native Builds und praktische GUI-Abnahme bei relevanten Produktänderungen.
- Bestehende abgenommene Funktionen bewahren. Dokumentation und Registry aktuell halten. Keine eigenmächtigen Releases oder Änderungen am Kit. Chatwechsel mit offiziellem Kit-Orchestrator vorbereiten.

## Verbindliche Verwendung des Agentic Project Kits

Das Kit ist die Steuerungsinstanz für Entwicklungsabschnitte, Prüfungen, Abschluss und Übergabe. Vor der Arbeit die installierte Version, den tatsächlichen Repository-Zustand, die geltenden Kit-Verträge und die versionspassende Kommandoreferenz prüfen. Die Hilfe des installierten Kommandos (`--help`) zur Verifikation von Optionen verwenden. Keine Befehle oder Parameter aus anderen Versionen übernehmen, ohne sie zu prüfen.

Das umfassendste geeignete dokumentierte Orchestrator-Kommando verwenden. Vorhandene Orchestratoren nicht durch eigene Folgen von Git-, Shell- oder Python-Kommandos nachbilden. Ergänzende Werkzeuge sind zulässig, soweit der Kit-Vertrag dies erlaubt und sie für die fachliche Arbeit erforderlich sind.

| Situation | Bevorzugtes Kit-Kommando |
| --- | --- |
| Entwicklungsabschnitt beginnen | `work start` |
| Entwicklungsstand prüfen | `work check` |
| Entwicklungsabschnitt abschließen | `work finish` |
| Unterbrochene Arbeit wiederaufnehmen | `work recover` |
| Chatwechsel vorbereiten | `transfer chat-switch-complete` |
| Repository-Zustand ermitteln | `transfer repo-status` |
| Projektzustand diagnostizieren | `doctor` |
| Dokumentationsregistrierung prüfen | `doc-registry check-unregistered` |

Die Tabelle ist eine Orientierung, kein Ersatz für die installierte Kommandoreferenz. Bei Fehlern tatsächliche Ausgaben auswerten, Ursache beheben und gegebenenfalls den dokumentierten Recovery-Workflow verwenden. Gates nicht umgehen oder eigenmächtig abschwächen. Abschluss erst nach erforderlichen Prüfungen und Freigaben; bei vorgesehenem Dry-run dessen Ergebnis vor der Ausführung prüfen. Commit, Push, PR und Merge über den geeigneten Kit-Orchestrator steuern. Keine eigenmächtige Kit-Aktualisierung; Kit-Mängel getrennt dokumentieren.

Dokumentation und Registry mit den vorgesehenen Kit-Kommandos pflegen. Beim Chatwechsel den offiziellen Orchestrator verwenden, Übergabepaket validieren und den Ausführungsvertrag, Validierungsbericht, Projektkontext sowie ergänzende Startanweisungen im Nachfolgechat prüfen. Tatsächlichen Zustand vor Produktänderungen erneut verifizieren.

## Lokale Zusammenarbeit über next

next ist ein eigenständiger Starter und Protokollierer, kein Ersatz für Kit-Verträge. Pro lokalem Arbeitsschritt genau eine ausführbare Python-Datei `NNNN_FotoSort.py` in `Download/` bereitstellen. Auftragsnummer und Zustand anhand tatsächlicher Nachweise ermitteln. Die Datei beginnt mit einer verständlichen deutschen Auftragsbeschreibung im von next erkannten Format (Projekt, Nummer, Titel, Ziel, Änderungen, Risiken). Der Projektinhaber startet next und bestätigt die Ausführung. Logs und Rückgabecodes tatsächlich auswerten; keine Erfolge ohne Nachweis behaupten. Geheimnisse und private Medien nicht protokollieren. Download/ bleibt vollständig von Git ausgeschlossen. Projektspezifische Kit-Transfer- und Freigabeverträge bleiben eigenständig.

## Dokumentationsgenerierung
Vor work check und work finish: `python3 scripts/generate_docs.py` und `python3 scripts/generate_docs.py --check`. Beide Prüfungen sind erforderlich; keine manuellen Änderungen an generierten Dateien.
