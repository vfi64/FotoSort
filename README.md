# FotoSort
Native deutsch- und englischsprachige macOS-App zur jährlichen Fotosichtung für CEWE-Fotobücher. Swift, Apple Silicon, offline. Das Originalarchiv soll unverändert bleiben.

Entwicklungsstand: 1.2.2; siehe [CHANGELOG](CHANGELOG.md). Englisch ist die initiale Sprache; Deutsch und Systemmodus sind in den Einstellungen wählbar und werden nach Neustart wirksam. Die Offline-Hilfe öffnet im Standardbrowser. Reales Fotojahr, CEWE und weitere Macs bleiben separat abzunehmen.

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
