# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.7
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
    unit6["ReviewUI.swift"] --> executable
    unit7["PhotoYearProjectUI.swift"] --> executable
    unit8["CaptureTimes.swift"] --> executable
    unit9["PhotoComparison.swift"] --> executable
    unit10["FolderLocks.swift"] --> executable
    unit11["FileTreePresentation.swift"] --> executable
    unit12["DayGroups.swift"] --> executable
    unit13["WorkingFolders.swift"] --> executable
    unit14["FolderMove.swift"] --> executable
    unit15["FolderMoveUI.swift"] --> executable
    unit16["FolderTreeUI.swift"] --> executable
    unit17["YearFilePlacement.swift"] --> executable
    unit18["FolderMoveTests.swift"] --> executable
    unit19["HDRMerge.swift"] --> executable
    unit20["HDRMergeUI.swift"] --> executable
    unit21["HDRMergeTests.swift"] --> executable
    unit22["MediaConversion.swift"] --> executable
    unit23["EditOutput.swift"] --> executable
    unit24["VideoEditing.swift"] --> executable
    unit25["VideoEditor.swift"] --> executable
    unit26["EditWorkflowUI.swift"] --> executable
    unit27["EditWorkflowTests.swift"] --> executable
    unit28["Corrections.swift"] --> executable
    unit29["LightOptimization.swift"] --> executable
    unit30["Retouching.swift"] --> executable
    unit31["RetouchSelection.swift"] --> executable
    unit32["RetouchCanvas.swift"] --> executable
    unit33["RetouchWindow.swift"] --> executable
    unit34["SmudgeEngine.swift"] --> executable
    unit35["SmudgeWindow.swift"] --> executable
    unit36["main.swift"] --> executable
```
