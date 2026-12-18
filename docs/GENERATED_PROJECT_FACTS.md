# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.9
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
    unit4["Build39Tests.swift"] --> executable
    unit5["Themes.swift"] --> executable
    unit6["ThemeFoldersUI.swift"] --> executable
    unit7["FileSafety.swift"] --> executable
    unit8["Navigation.swift"] --> executable
    unit9["ReviewUI.swift"] --> executable
    unit10["PhotoYearProjectUI.swift"] --> executable
    unit11["CaptureTimes.swift"] --> executable
    unit12["PhotoComparison.swift"] --> executable
    unit13["FolderLocks.swift"] --> executable
    unit14["FileTreePresentation.swift"] --> executable
    unit15["DayGroups.swift"] --> executable
    unit16["WorkingFolders.swift"] --> executable
    unit17["WorkingNames.swift"] --> executable
    unit18["WorkingTrash.swift"] --> executable
    unit19["WorkingPosition.swift"] --> executable
    unit20["WorkingCommands.swift"] --> executable
    unit21["WorkingFileTransfer.swift"] --> executable
    unit22["FolderMove.swift"] --> executable
    unit23["FolderMoveUI.swift"] --> executable
    unit24["FolderTreeUI.swift"] --> executable
    unit25["YearFilePlacement.swift"] --> executable
    unit26["FolderMoveTests.swift"] --> executable
    unit27["HDRMerge.swift"] --> executable
    unit28["HDRMergeUI.swift"] --> executable
    unit29["HDRMergeTests.swift"] --> executable
    unit30["MediaConversion.swift"] --> executable
    unit31["EditOutput.swift"] --> executable
    unit32["EditorWindowFrame.swift"] --> executable
    unit33["ViewportInput.swift"] --> executable
    unit34["VideoEditing.swift"] --> executable
    unit35["VideoHDRTests.swift"] --> executable
    unit36["VideoEditor.swift"] --> executable
    unit37["EditWorkflowUI.swift"] --> executable
    unit38["EditWorkflowTests.swift"] --> executable
    unit39["Corrections.swift"] --> executable
    unit40["LightOptimization.swift"] --> executable
    unit41["Retouching.swift"] --> executable
    unit42["RetouchSelection.swift"] --> executable
    unit43["RetouchCanvas.swift"] --> executable
    unit44["RetouchWindow.swift"] --> executable
    unit45["SmudgeEngine.swift"] --> executable
    unit46["SmudgeWindow.swift"] --> executable
    unit47["main.swift"] --> executable
```
