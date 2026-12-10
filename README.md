# FotoSort
Native deutschsprachige macOS-App zur jährlichen Fotosichtung für CEWE-Fotobücher. Swift, Apple Silicon, offline. Das Originalarchiv soll unverändert bleiben.

Privat freigegeben: 1.0.1. Entwicklung: 1.1.0 (unveröffentlicht).

## Installation und Build
Apple Silicon, macOS 27.0+, ad-hoc-signiert, nicht notarisiert. Build mit Python 3.12+ und Xcode: `python3 scripts/build.py Download/<neues-build-verzeichnis>`. DMG öffnen und App nach Applications ziehen. Keine globale Sicherheitsabschaltung. CEWE-Kompatibilität und weitere Macs sind noch nicht vollständig geprüft.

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

## Lizenz
Eigener FotoSort-Quellcode: [Apache License 2.0](LICENSE). Drittkomponenten, insbesondere FFmpeg, behalten ihre eigenen Lizenzbedingungen. FFmpeg-Quellarchiv und Lizenztexte sind laut bisheriger Release-Dokumentation im DMG enthalten. Die vollständige Lizenzkonformität einer öffentlichen Distribution ist vor deren Freigabe gesondert zu prüfen.
