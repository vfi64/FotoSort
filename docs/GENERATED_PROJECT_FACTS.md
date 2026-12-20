# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.11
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
    unit4["PhotoPaste.swift"] --> executable
    unit5["PhotoRegionTests.swift"] --> executable
    unit6["PhotoOrientationTests.swift"] --> executable
    unit7["Build39Tests.swift"] --> executable
    unit8["Themes.swift"] --> executable
    unit9["ThemeFoldersUI.swift"] --> executable
    unit10["FileSafety.swift"] --> executable
    unit11["Navigation.swift"] --> executable
    unit12["ReviewUI.swift"] --> executable
    unit13["PhotoYearProjectUI.swift"] --> executable
    unit14["CaptureTimes.swift"] --> executable
    unit15["PhotoComparison.swift"] --> executable
    unit16["FolderLocks.swift"] --> executable
    unit17["FileTreePresentation.swift"] --> executable
    unit18["DayGroups.swift"] --> executable
    unit19["WorkingFolders.swift"] --> executable
    unit20["WorkingNames.swift"] --> executable
    unit21["WorkingTrash.swift"] --> executable
    unit22["WorkingPosition.swift"] --> executable
    unit23["TreeSelection.swift"] --> executable
    unit24["WorkingCommands.swift"] --> executable
    unit25["WorkingFileTransfer.swift"] --> executable
    unit26["FolderMove.swift"] --> executable
    unit27["FolderMoveUI.swift"] --> executable
    unit28["FolderTreeUI.swift"] --> executable
    unit29["YearFilePlacement.swift"] --> executable
    unit30["FolderMoveTests.swift"] --> executable
    unit31["HDRMerge.swift"] --> executable
    unit32["HDRMergeUI.swift"] --> executable
    unit33["HDRMergeTests.swift"] --> executable
    unit34["MediaConversion.swift"] --> executable
    unit35["EditOutput.swift"] --> executable
    unit36["EditorWindowFrame.swift"] --> executable
    unit37["ViewportInput.swift"] --> executable
    unit38["VideoEditing.swift"] --> executable
    unit39["VideoStill.swift"] --> executable
    unit40["VideoHDRTests.swift"] --> executable
    unit41["VideoEditor.swift"] --> executable
    unit42["EditWorkflowUI.swift"] --> executable
    unit43["EditWorkflowTests.swift"] --> executable
    unit44["Corrections.swift"] --> executable
    unit45["LightOptimization.swift"] --> executable
    unit46["Retouching.swift"] --> executable
    unit47["RetouchSelection.swift"] --> executable
    unit48["RetouchCanvas.swift"] --> executable
    unit49["RetouchWindow.swift"] --> executable
    unit50["SmudgeEngine.swift"] --> executable
    unit51["SmudgeWindow.swift"] --> executable
    unit52["main.swift"] --> executable
```
