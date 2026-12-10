# Automatisierte Dokumentation

Die bestehenden Kit-Register bleiben maßgeblich für Governance. Der Generator `scripts/generate_docs.py` ist projektspezifisch und keine DPA-Projektion. Kit 1.4.1 verwendet für externe Workspaces einen eigenen work-check-Pfad; ein produktiver externer DPA-Renderer oder ein blockierender Erweiterungspunkt ist bisher nicht nachgewiesen. Keine DPA-Registereinträge vortäuschen.

## Quellen und Ausgaben

Build-Version: APP_VERSION in build-dmg.py. Lizenz: LICENSE. Fachliche Aussagen: Spezifikation, Architektur und Entscheidungen. Historie: CHANGELOG. Die generierte Projektübersicht enthält nur nachweisbare Fakten. Die Build-Version ist nicht automatisch die veröffentlichte Version. Hilfe und Website sollen später dieselbe fachliche Inhaltsbasis und Sprachressourcen nutzen; die Website soll aus dem veröffentlichten Stand entstehen. Diagramme werden erst aus überprüften strukturierten Beziehungen generiert.

## Arbeitsablauf

Bei Änderungen an Quellen Generator ausführen (`python3 scripts/generate_docs.py`), dann `python3 scripts/generate_docs.py --check` und `agentic-kit work check --profile code`. Vor work finish müssen beide erfolgreich sein. Der separate CI-Job prüft die generierten Bytes auch bei Pull Requests; er ersetzt keine Kit-Prüfung. Ob der Job als erforderlicher Branch-Schutz eingerichtet ist, muss separat verifiziert werden. Keine manuelle Änderung generierter Dateien. Fachliche Aktualität nicht ableitbarer Texte bleibt Review-Aufgabe. Keine API-Aufrufe.

## Offene Kit-Integration

Der CI-Job generated-docs ist in gates.required_checks deklariert. Die Kit-Funktion declared_required_checks muss diesen Namen liefern. Die tatsächliche Bindung im komplexen work finish und ein negativer PR-Test bleiben nachzuweisen. Das generierte Mermaid-Diagramm beschreibt die aktuelle Dokumentationspipeline. Ein lokaler gates.extra-Ausführungshook ist nicht nachgewiesen. Keine Änderung am Kit, keine parallele DPA-Verwaltung. Falls kein geeigneter Hook existiert, konkreten Bedarf für das Kit festhalten. Die hier eingeführte Byte-Prüfung deckt nur die registrierte Projektübersicht ab, nicht sämtliche Dokumente.

PR #14: generated-docs und agentic-gate erfolgreich; kein negativer PR-Test und kein Branch-Schutz nachgewiesen. help-content.json ist die gemeinsame zweisprachige Inhaltsbasis. HTML-Projektionen sind offline und werden durch denselben CI-Befehl geprüft. Fachliche Vollständigkeit und App-Integration folgen.
