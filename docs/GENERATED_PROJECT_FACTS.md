# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.3.12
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
    unit4["PhotoMask.swift"] --> executable
    unit5["PhotoEditSession.swift"] --> executable
    unit6["PhotoSessionUI.swift"] --> executable
    unit7["PhotoSessionSnapshots.swift"] --> executable
    unit8["CommandReference.swift"] --> executable
    unit9["PhotoPaste.swift"] --> executable
    unit10["PhotoRegionTests.swift"] --> executable
    unit11["PhotoOrientationTests.swift"] --> executable
    unit12["Build39Tests.swift"] --> executable
    unit13["Themes.swift"] --> executable
    unit14["ThemeFoldersUI.swift"] --> executable
    unit15["FileSafety.swift"] --> executable
    unit16["Navigation.swift"] --> executable
    unit17["ReviewUI.swift"] --> executable
    unit18["PhotoYearProjectUI.swift"] --> executable
    unit19["CaptureTimes.swift"] --> executable
    unit20["PhotoComparison.swift"] --> executable
    unit21["FolderLocks.swift"] --> executable
    unit22["FileTreePresentation.swift"] --> executable
    unit23["DayGroups.swift"] --> executable
    unit24["WorkingFolders.swift"] --> executable
    unit25["WorkingNames.swift"] --> executable
    unit26["WorkingTrash.swift"] --> executable
    unit27["WorkingPosition.swift"] --> executable
    unit28["TreeSelection.swift"] --> executable
    unit29["WorkingCommands.swift"] --> executable
    unit30["WorkingFileTransfer.swift"] --> executable
    unit31["FolderMove.swift"] --> executable
    unit32["FolderMoveUI.swift"] --> executable
    unit33["FolderTreeUI.swift"] --> executable
    unit34["YearFilePlacement.swift"] --> executable
    unit35["FolderMoveTests.swift"] --> executable
    unit36["HDRMerge.swift"] --> executable
    unit37["HDRMergeUI.swift"] --> executable
    unit38["HDRMergeTests.swift"] --> executable
    unit39["MediaConversion.swift"] --> executable
    unit40["EditOutput.swift"] --> executable
    unit41["EditorWindowFrame.swift"] --> executable
    unit42["ViewportInput.swift"] --> executable
    unit43["VideoEditing.swift"] --> executable
    unit44["VideoStill.swift"] --> executable
    unit45["VideoHDRTests.swift"] --> executable
    unit46["VideoEditor.swift"] --> executable
    unit47["EditWorkflowUI.swift"] --> executable
    unit48["EditWorkflowTests.swift"] --> executable
    unit49["Corrections.swift"] --> executable
    unit50["LightOptimization.swift"] --> executable
    unit51["Retouching.swift"] --> executable
    unit52["RetouchSelection.swift"] --> executable
    unit53["RetouchCanvas.swift"] --> executable
    unit54["RetouchWindow.swift"] --> executable
    unit55["SmudgeEngine.swift"] --> executable
    unit56["SmudgeWindow.swift"] --> executable
    unit57["main.swift"] --> executable
```
