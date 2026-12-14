# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.1
- macOS minimum: 27.0
- Lizenz / License: [Apache License 2.0](../LICENSE)
- Lizenz-Prüfsumme / License SHA-256: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`
- [Spezifikation / Specification](SPECIFICATION.md)
- [Architektur / Architecture](ARCHITECTURE.md)
- [Änderungen / Changes](../CHANGELOG.md)

```mermaid
flowchart TD
    build["Prototypes/Integration/build-dmg.py"] --> generator["generate_docs.py"]
    license["LICENSE"] --> generator["generate_docs.py"]
    generator["generate_docs.py"] --> facts["docs/GENERATED_PROJECT_FACTS.md"]
    facts["docs/GENERATED_PROJECT_FACTS.md"] --> check["generate_docs.py --check"]
```

## Viewer compilation units

```mermaid
flowchart TD
    ui[viewer.swift] --> executable[Viewer executable]
    unit0["Localization.swift"] --> executable
    unit1["Orientation.swift"] --> executable
    unit2["Themes.swift"] --> executable
    unit3["FileSafety.swift"] --> executable
    unit4["Navigation.swift"] --> executable
    unit5["FolderLocks.swift"] --> executable
    unit6["FileTreePresentation.swift"] --> executable
    unit7["MediaConversion.swift"] --> executable
    unit8["Corrections.swift"] --> executable
    unit9["Retouching.swift"] --> executable
    unit10["RetouchSelection.swift"] --> executable
    unit11["RetouchCanvas.swift"] --> executable
    unit12["RetouchWindow.swift"] --> executable
    unit13["SmudgeEngine.swift"] --> executable
    unit14["SmudgeWindow.swift"] --> executable
    unit15["main.swift"] --> executable
```
