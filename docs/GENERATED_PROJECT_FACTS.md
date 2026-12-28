# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.5.1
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
    unit2["GIFPlayback.swift"] --> executable
    unit3["PhotoStitch.swift"] --> executable
    unit4["PhotoOrientationEdit.swift"] --> executable
    unit5["PhotoRegion.swift"] --> executable
    unit6["PhotoMask.swift"] --> executable
    unit7["PhotoEditSession.swift"] --> executable
    unit8["PhotoSessionUI.swift"] --> executable
    unit9["PhotoSessionSnapshots.swift"] --> executable
    unit10["CommandReference.swift"] --> executable
    unit11["PhotoPaste.swift"] --> executable
    unit12["PhotoRegionTests.swift"] --> executable
    unit13["PhotoOrientationTests.swift"] --> executable
    unit14["Build39Tests.swift"] --> executable
    unit15["Themes.swift"] --> executable
    unit16["ThemeFoldersUI.swift"] --> executable
    unit17["FileSafety.swift"] --> executable
    unit18["Navigation.swift"] --> executable
    unit19["ReviewUI.swift"] --> executable
    unit20["PhotoYearProjectUI.swift"] --> executable
    unit21["CaptureTimes.swift"] --> executable
    unit22["PhotoComparison.swift"] --> executable
    unit23["FolderLocks.swift"] --> executable
    unit24["FileTreePresentation.swift"] --> executable
    unit25["DayGroups.swift"] --> executable
    unit26["WorkingFolders.swift"] --> executable
    unit27["WorkingNames.swift"] --> executable
    unit28["WorkingTrash.swift"] --> executable
    unit29["WorkingPosition.swift"] --> executable
    unit30["TreeSelection.swift"] --> executable
    unit31["WorkingCommands.swift"] --> executable
    unit32["WorkingFileTransfer.swift"] --> executable
    unit33["FolderMove.swift"] --> executable
    unit34["FolderMoveUI.swift"] --> executable
    unit35["FolderTreeUI.swift"] --> executable
    unit36["YearFilePlacement.swift"] --> executable
    unit37["FolderMoveTests.swift"] --> executable
    unit38["HDRMerge.swift"] --> executable
    unit39["HDRMergeUI.swift"] --> executable
    unit40["HDRMergeTests.swift"] --> executable
    unit41["MediaConversion.swift"] --> executable
    unit42["EditOutput.swift"] --> executable
    unit43["EditorWindowFrame.swift"] --> executable
    unit44["ViewportInput.swift"] --> executable
    unit45["VideoEditing.swift"] --> executable
    unit46["VideoStill.swift"] --> executable
    unit47["VideoHDRTests.swift"] --> executable
    unit48["VideoEditor.swift"] --> executable
    unit49["EditWorkflowUI.swift"] --> executable
    unit50["EditWorkflowTests.swift"] --> executable
    unit51["Corrections.swift"] --> executable
    unit52["ComparisonSplit.swift"] --> executable
    unit53["ImageUpscale.swift"] --> executable
    unit54["ImageUpscaleWindow.swift"] --> executable
    unit55["LightOptimization.swift"] --> executable
    unit56["Retouching.swift"] --> executable
    unit57["RetouchSelection.swift"] --> executable
    unit58["RetouchCanvas.swift"] --> executable
    unit59["RetouchWindow.swift"] --> executable
    unit60["SmudgeEngine.swift"] --> executable
    unit61["SmudgeWindow.swift"] --> executable
    unit62["main.swift"] --> executable
```
