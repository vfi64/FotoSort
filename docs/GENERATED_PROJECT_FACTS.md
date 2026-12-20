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
    unit4["PhotoMask.swift"] --> executable
    unit5["PhotoEditSession.swift"] --> executable
    unit6["PhotoSessionUI.swift"] --> executable
    unit7["CommandReference.swift"] --> executable
    unit8["PhotoPaste.swift"] --> executable
    unit9["PhotoRegionTests.swift"] --> executable
    unit10["PhotoOrientationTests.swift"] --> executable
    unit11["Build39Tests.swift"] --> executable
    unit12["Themes.swift"] --> executable
    unit13["ThemeFoldersUI.swift"] --> executable
    unit14["FileSafety.swift"] --> executable
    unit15["Navigation.swift"] --> executable
    unit16["ReviewUI.swift"] --> executable
    unit17["PhotoYearProjectUI.swift"] --> executable
    unit18["CaptureTimes.swift"] --> executable
    unit19["PhotoComparison.swift"] --> executable
    unit20["FolderLocks.swift"] --> executable
    unit21["FileTreePresentation.swift"] --> executable
    unit22["DayGroups.swift"] --> executable
    unit23["WorkingFolders.swift"] --> executable
    unit24["WorkingNames.swift"] --> executable
    unit25["WorkingTrash.swift"] --> executable
    unit26["WorkingPosition.swift"] --> executable
    unit27["TreeSelection.swift"] --> executable
    unit28["WorkingCommands.swift"] --> executable
    unit29["WorkingFileTransfer.swift"] --> executable
    unit30["FolderMove.swift"] --> executable
    unit31["FolderMoveUI.swift"] --> executable
    unit32["FolderTreeUI.swift"] --> executable
    unit33["YearFilePlacement.swift"] --> executable
    unit34["FolderMoveTests.swift"] --> executable
    unit35["HDRMerge.swift"] --> executable
    unit36["HDRMergeUI.swift"] --> executable
    unit37["HDRMergeTests.swift"] --> executable
    unit38["MediaConversion.swift"] --> executable
    unit39["EditOutput.swift"] --> executable
    unit40["EditorWindowFrame.swift"] --> executable
    unit41["ViewportInput.swift"] --> executable
    unit42["VideoEditing.swift"] --> executable
    unit43["VideoStill.swift"] --> executable
    unit44["VideoHDRTests.swift"] --> executable
    unit45["VideoEditor.swift"] --> executable
    unit46["EditWorkflowUI.swift"] --> executable
    unit47["EditWorkflowTests.swift"] --> executable
    unit48["Corrections.swift"] --> executable
    unit49["LightOptimization.swift"] --> executable
    unit50["Retouching.swift"] --> executable
    unit51["RetouchSelection.swift"] --> executable
    unit52["RetouchCanvas.swift"] --> executable
    unit53["RetouchWindow.swift"] --> executable
    unit54["SmudgeEngine.swift"] --> executable
    unit55["SmudgeWindow.swift"] --> executable
    unit56["main.swift"] --> executable
```
