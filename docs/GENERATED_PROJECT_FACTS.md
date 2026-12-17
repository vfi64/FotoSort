# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.8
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
    unit2["PhotoOrientationEdit.swift"] --> executable
    unit3["PhotoOrientationTests.swift"] --> executable
    unit4["Themes.swift"] --> executable
    unit5["ThemeFoldersUI.swift"] --> executable
    unit6["FileSafety.swift"] --> executable
    unit7["Navigation.swift"] --> executable
    unit8["ReviewUI.swift"] --> executable
    unit9["PhotoYearProjectUI.swift"] --> executable
    unit10["CaptureTimes.swift"] --> executable
    unit11["PhotoComparison.swift"] --> executable
    unit12["FolderLocks.swift"] --> executable
    unit13["FileTreePresentation.swift"] --> executable
    unit14["DayGroups.swift"] --> executable
    unit15["WorkingFolders.swift"] --> executable
    unit16["FolderMove.swift"] --> executable
    unit17["FolderMoveUI.swift"] --> executable
    unit18["FolderTreeUI.swift"] --> executable
    unit19["YearFilePlacement.swift"] --> executable
    unit20["FolderMoveTests.swift"] --> executable
    unit21["HDRMerge.swift"] --> executable
    unit22["HDRMergeUI.swift"] --> executable
    unit23["HDRMergeTests.swift"] --> executable
    unit24["MediaConversion.swift"] --> executable
    unit25["EditOutput.swift"] --> executable
    unit26["VideoEditing.swift"] --> executable
    unit27["VideoEditor.swift"] --> executable
    unit28["EditWorkflowUI.swift"] --> executable
    unit29["EditWorkflowTests.swift"] --> executable
    unit30["Corrections.swift"] --> executable
    unit31["LightOptimization.swift"] --> executable
    unit32["Retouching.swift"] --> executable
    unit33["RetouchSelection.swift"] --> executable
    unit34["RetouchCanvas.swift"] --> executable
    unit35["RetouchWindow.swift"] --> executable
    unit36["SmudgeEngine.swift"] --> executable
    unit37["SmudgeWindow.swift"] --> executable
    unit38["main.swift"] --> executable
```
