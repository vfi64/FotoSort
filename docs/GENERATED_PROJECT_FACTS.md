# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.10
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
    unit3["PhotoRegion.swift"] --> executable
    unit4["PhotoRegionTests.swift"] --> executable
    unit5["PhotoOrientationTests.swift"] --> executable
    unit6["Build39Tests.swift"] --> executable
    unit7["Themes.swift"] --> executable
    unit8["ThemeFoldersUI.swift"] --> executable
    unit9["FileSafety.swift"] --> executable
    unit10["Navigation.swift"] --> executable
    unit11["ReviewUI.swift"] --> executable
    unit12["PhotoYearProjectUI.swift"] --> executable
    unit13["CaptureTimes.swift"] --> executable
    unit14["PhotoComparison.swift"] --> executable
    unit15["FolderLocks.swift"] --> executable
    unit16["FileTreePresentation.swift"] --> executable
    unit17["DayGroups.swift"] --> executable
    unit18["WorkingFolders.swift"] --> executable
    unit19["WorkingNames.swift"] --> executable
    unit20["WorkingTrash.swift"] --> executable
    unit21["WorkingPosition.swift"] --> executable
    unit22["TreeSelection.swift"] --> executable
    unit23["WorkingCommands.swift"] --> executable
    unit24["WorkingFileTransfer.swift"] --> executable
    unit25["FolderMove.swift"] --> executable
    unit26["FolderMoveUI.swift"] --> executable
    unit27["FolderTreeUI.swift"] --> executable
    unit28["YearFilePlacement.swift"] --> executable
    unit29["FolderMoveTests.swift"] --> executable
    unit30["HDRMerge.swift"] --> executable
    unit31["HDRMergeUI.swift"] --> executable
    unit32["HDRMergeTests.swift"] --> executable
    unit33["MediaConversion.swift"] --> executable
    unit34["EditOutput.swift"] --> executable
    unit35["EditorWindowFrame.swift"] --> executable
    unit36["ViewportInput.swift"] --> executable
    unit37["VideoEditing.swift"] --> executable
    unit38["VideoHDRTests.swift"] --> executable
    unit39["VideoEditor.swift"] --> executable
    unit40["EditWorkflowUI.swift"] --> executable
    unit41["EditWorkflowTests.swift"] --> executable
    unit42["Corrections.swift"] --> executable
    unit43["LightOptimization.swift"] --> executable
    unit44["Retouching.swift"] --> executable
    unit45["RetouchSelection.swift"] --> executable
    unit46["RetouchCanvas.swift"] --> executable
    unit47["RetouchWindow.swift"] --> executable
    unit48["SmudgeEngine.swift"] --> executable
    unit49["SmudgeWindow.swift"] --> executable
    unit50["main.swift"] --> executable
```
