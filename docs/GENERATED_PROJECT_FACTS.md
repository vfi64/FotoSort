# Generierte Projektinformationen / Generated project facts

Automatisch erzeugt; nicht manuell bearbeiten. / Generated; do not edit.

- Build-Version / Build version: 1.5.3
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
    unit22["LiveVideos.swift"] --> executable
    unit23["PhotoComparison.swift"] --> executable
    unit24["FolderLocks.swift"] --> executable
    unit25["FileTreePresentation.swift"] --> executable
    unit26["DayGroups.swift"] --> executable
    unit27["WorkingFolders.swift"] --> executable
    unit28["WorkingNames.swift"] --> executable
    unit29["WorkingTrash.swift"] --> executable
    unit30["WorkingPosition.swift"] --> executable
    unit31["TreeSelection.swift"] --> executable
    unit32["WorkingCommands.swift"] --> executable
    unit33["WorkingFileTransfer.swift"] --> executable
    unit34["FolderMove.swift"] --> executable
    unit35["FolderMoveUI.swift"] --> executable
    unit36["FolderTreeUI.swift"] --> executable
    unit37["YearFilePlacement.swift"] --> executable
    unit38["FolderMoveTests.swift"] --> executable
    unit39["HDRMerge.swift"] --> executable
    unit40["HDRMergeUI.swift"] --> executable
    unit41["HDRMergeTests.swift"] --> executable
    unit42["MediaConversion.swift"] --> executable
    unit43["EditOutput.swift"] --> executable
    unit44["EditorWindowFrame.swift"] --> executable
    unit45["ViewportInput.swift"] --> executable
    unit46["VideoEditing.swift"] --> executable
    unit47["VideoStill.swift"] --> executable
    unit48["VideoHDRTests.swift"] --> executable
    unit49["VideoEditor.swift"] --> executable
    unit50["EditWorkflowUI.swift"] --> executable
    unit51["EditWorkflowTests.swift"] --> executable
    unit52["Corrections.swift"] --> executable
    unit53["ComparisonSplit.swift"] --> executable
    unit54["ImageUpscale.swift"] --> executable
    unit55["ImageUpscaleWindow.swift"] --> executable
    unit56["LightOptimization.swift"] --> executable
    unit57["Retouching.swift"] --> executable
    unit58["RetouchSelection.swift"] --> executable
    unit59["RetouchCanvas.swift"] --> executable
    unit60["RetouchWindow.swift"] --> executable
    unit61["SmudgeEngine.swift"] --> executable
    unit62["SmudgeWindow.swift"] --> executable
    unit63["main.swift"] --> executable
```
