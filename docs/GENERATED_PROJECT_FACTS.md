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
    unit4["CommandReference.swift"] --> executable
    unit5["PhotoPaste.swift"] --> executable
    unit6["PhotoRegionTests.swift"] --> executable
    unit7["PhotoOrientationTests.swift"] --> executable
    unit8["Build39Tests.swift"] --> executable
    unit9["Themes.swift"] --> executable
    unit10["ThemeFoldersUI.swift"] --> executable
    unit11["FileSafety.swift"] --> executable
    unit12["Navigation.swift"] --> executable
    unit13["ReviewUI.swift"] --> executable
    unit14["PhotoYearProjectUI.swift"] --> executable
    unit15["CaptureTimes.swift"] --> executable
    unit16["PhotoComparison.swift"] --> executable
    unit17["FolderLocks.swift"] --> executable
    unit18["FileTreePresentation.swift"] --> executable
    unit19["DayGroups.swift"] --> executable
    unit20["WorkingFolders.swift"] --> executable
    unit21["WorkingNames.swift"] --> executable
    unit22["WorkingTrash.swift"] --> executable
    unit23["WorkingPosition.swift"] --> executable
    unit24["TreeSelection.swift"] --> executable
    unit25["WorkingCommands.swift"] --> executable
    unit26["WorkingFileTransfer.swift"] --> executable
    unit27["FolderMove.swift"] --> executable
    unit28["FolderMoveUI.swift"] --> executable
    unit29["FolderTreeUI.swift"] --> executable
    unit30["YearFilePlacement.swift"] --> executable
    unit31["FolderMoveTests.swift"] --> executable
    unit32["HDRMerge.swift"] --> executable
    unit33["HDRMergeUI.swift"] --> executable
    unit34["HDRMergeTests.swift"] --> executable
    unit35["MediaConversion.swift"] --> executable
    unit36["EditOutput.swift"] --> executable
    unit37["EditorWindowFrame.swift"] --> executable
    unit38["ViewportInput.swift"] --> executable
    unit39["VideoEditing.swift"] --> executable
    unit40["VideoStill.swift"] --> executable
    unit41["VideoHDRTests.swift"] --> executable
    unit42["VideoEditor.swift"] --> executable
    unit43["EditWorkflowUI.swift"] --> executable
    unit44["EditWorkflowTests.swift"] --> executable
    unit45["Corrections.swift"] --> executable
    unit46["LightOptimization.swift"] --> executable
    unit47["Retouching.swift"] --> executable
    unit48["RetouchSelection.swift"] --> executable
    unit49["RetouchCanvas.swift"] --> executable
    unit50["RetouchWindow.swift"] --> executable
    unit51["SmudgeEngine.swift"] --> executable
    unit52["SmudgeWindow.swift"] --> executable
    unit53["main.swift"] --> executable
```
