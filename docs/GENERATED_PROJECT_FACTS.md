# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.2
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
    unit3["ThemeFoldersUI.swift"] --> executable
    unit4["FileSafety.swift"] --> executable
    unit5["Navigation.swift"] --> executable
    unit6["FolderLocks.swift"] --> executable
    unit7["FileTreePresentation.swift"] --> executable
    unit8["DayGroups.swift"] --> executable
    unit9["WorkingFolders.swift"] --> executable
    unit10["FolderMove.swift"] --> executable
    unit11["FolderMoveUI.swift"] --> executable
    unit12["FolderTreeUI.swift"] --> executable
    unit13["YearFilePlacement.swift"] --> executable
    unit14["FolderMoveTests.swift"] --> executable
    unit15["HDRMerge.swift"] --> executable
    unit16["HDRMergeUI.swift"] --> executable
    unit17["HDRMergeTests.swift"] --> executable
    unit18["MediaConversion.swift"] --> executable
    unit19["Corrections.swift"] --> executable
    unit20["LightOptimization.swift"] --> executable
    unit21["Retouching.swift"] --> executable
    unit22["RetouchSelection.swift"] --> executable
    unit23["RetouchCanvas.swift"] --> executable
    unit24["RetouchWindow.swift"] --> executable
    unit25["SmudgeEngine.swift"] --> executable
    unit26["SmudgeWindow.swift"] --> executable
    unit27["main.swift"] --> executable
```
