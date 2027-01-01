# FotoSort – organize, select and edit photos for your photo book

**English** · [Deutsch](README.de.md)

Photo books are worth making. Sorting through a year of photos first takes time. FotoSort copies media into a separate working folder, sorts them by capture date and helps you review them with a few keys. It then exports your selection as ordinary folders for a photo book application such as CEWE. The original archive stays untouched.

FotoSort is a native macOS app written in Swift for Apple silicon. The interface and offline help are available in English and German. English is the default. Choose German or the system language in Settings and restart to apply the change.

## Download and installation

[Download the latest released DMG](https://github.com/vfi64/FotoSort/releases/latest) · [Changelog](CHANGELOG.md) · [English website and help](https://vfi64.github.io/FotoSort/) · [Deutsche Hilfe und Webseite](https://vfi64.github.io/FotoSort/de.html)

FotoSort requires Apple silicon and macOS 27.0 or later. Open the DMG and drag FotoSort to Applications. The app is ad hoc signed. Verify the download source if macOS asks you to approve it. The maintainer uses FotoSort successfully on two Macs and with CEWE.

## Import and review

The control app lets you choose the source, working destination and photo year, then review the import analysis before copying files.

![FotoSort control app showing the source, working destination and import analysis](docs/readme-assets/controller-en.jpg)

The viewer brings the file tree, preview, metadata and editing tools together. Press Up or Down to browse in file-tree order. Each single press marks the unreviewed item you leave as reviewed. Hold the key to skip ahead without marking further items. Space rejects or restores the selection.

![FotoSort viewer showing the file tree, photo preview, metadata and toolbar](docs/help-assets/viewer-en.jpg)

Choose **Calendar year** for a yearbook. Choose **Date range** for a project that covers part of a year or spans several years. Each year has its own day folders. Inside a year you can group whole days into a period folder or file individual media in a special folder. The export preserves the folder structure and adds date prefixes to populated period folder names. See the [English help](docs/HELP_en.html#import) or [German help](docs/HELP_de.html#import) for examples.

## New in 1.5.5 (Build 69)

- The photo library adds real projects and remembers a source after a successful check or import.
- The photo library shows previews, media counts and source status on each project card.
- “Get new photos …” shows scan progress and the number of new files. You can cancel both checking and copying. Repeat scans reuse saved checksums for unchanged files.
- File tree tooltips explain which folders stay open as you browse.

- The start window lists your photo years and date ranges with actions for review, repeat import and export. For a new photo year, choose your photo folder first. FotoSort suggests the year and destination.
- The full destination path is shown before importing. The source and year folders can sit next to each other. Completed imports remain recorded when a photo year is moved.

## New in 1.5.4 (Build 65)

- Capture times are preserved when files and theme folders are renamed. Sending files to the Trash preserves the chronological order of the remaining files.
- When leaving an empty Live Photo video filter, FotoSort restores the previous working position if it is available in the selected filter.
- In Manual file tree mode, expanded folders stay expanded when the Live Photo video filter temporarily hides them.

## New in 1.5.3 (Build 64)

- In the viewer, choose “View → Filter target format → Live Photo videos only (iPhone)”. Click the file tree, press ⌘A and then Space to reject the videos together. Press ⌘Z once to restore them. The associated photos stay in place.

## New in 1.5.2 (Build 63)

- MP4 conversion retains readable audio tracks when an additional track has no decoder. FotoSort reports the omitted track.

## New in 1.5.1 (Build 61)

- Video rotation and its undo and redo work in directly opened folders.

## Build 60

- Directly opened folders use the same image editing and selected-file replacement rules as destination projects.

## Build 59

- Rotate and flip HEIC images in the viewer when macOS cannot embed the orientation losslessly.

## Build 58

- Split comparison in Light and Color, Image Filters, and Sharpen. Upscale a single photo with Lanczos or bicubic interpolation and save a new copy.

## New in 1.5.0 (Build 57)

- Animated GIF previews, stitching for overlapping photos, and direct folder editing with new-file saves.

## New in 1.4.0 (Build 53)

Refined import workflow and a single-row viewer toolbar by default.

## New in 1.3.12 (Build 51)

- R rotates photos, videos and the displayed PDF page 90° counterclockwise. Shift-R rotates clockwise. Undo and redo retain the direction of each rotation.
- The help uses command tables generated from the current shortcuts. Release checks verify the version and contents of both About screenshots.

## New in 1.3.11 (Build 50)

- Place and edit multiple pasted selections in one photo. Use the Paint Bucket or Select Subject, undo individual edits and save them together.
- Save a JPEG or HEIC still even at the end of a short MOV. Create a day folder with ⇧⌘N or duplicate one with ⌘D.
- Find the bilingual command reference in Help and on the website, with a printable A4 PDF.

## New in 1.3.10 (Build 46)

- Select a rectangle in a photo, then copy it at original resolution or crop to it. Paste from the clipboard into the same or another photo. Move, resize or rotate the pasted image before saving.
- For a JPEG or HEIC destination photo, choose JPEG or HEIC for the copy. Other formats produce PNG. Each save creates one copy.
- The preview follows the moving end of a Shift selection. Use Back and Forward in the View menu to revisit recent working positions.
- New special folders use the `SD-` prefix on disk and in exports. Older folders can be migrated per year. Exports place the date range before period folder names so they sort chronologically in CEWE. Any free letter can serve as an Option shortcut for a special folder.

## New in 1.3.9

- A light bar shows the working position in the file tree. Shift selects a range, Command-click toggles rows and Escape returns to the working position.
- Command-Backspace moves files to the Trash. Command-Z restores them. Rename files and folders directly in the tree.
- The video editor preserves HLG and PQ as 10-bit HEVC and copies audio without re-encoding. Its preview supports trimming and cropping.

## New in 1.3.8

- R rotates a photo clockwise, X flips it horizontally and Y flips it vertically. All three update the preview immediately and support Undo and Redo.
- Single-image JPEG, PNG, TIFF and HEIC files save the orientation losslessly in the working file. For RAW, GIF, BMP and other formats without suitable metadata, U applies the preview orientation to a converted copy.

## Additional fixes from Build 37

- Repeat imports skip content already recorded as a completed import, even after you delete, move, rotate or edit the working file.
- Space rejects or restores the selection and moves the cursor in file-tree order. When there is no eligible file, the day folder stays selected and the filter stays active.
- Theme-folder shortcuts and their context menu actions use the same cursor rules. The file tree selection and image preview stay in sync.

## New in 1.3.6

- Image edits offer Cancel, Create copy and Replace working file. Replacement is available for supported formats after confirmation. RAW images can be saved as copies.
- Editing keys act on a single selected file when the file tree has focus. In the picture area they act on the displayed media.
- Z opens the video editor. Adjust the time range and crop separately and export with audio. HDR video export remains pending.
- The bilingual offline help covers the new workflows with Build 36 screenshots.

## New in 1.3.5

- The blue selection stays visible as folders open and close. Browsing includes special folders and Andere-Jahre. Locked folders are skipped. The filter icon hides them without changing any locks.
- Double-click a day, date range or special folder to rename it in place. Return confirms and Escape cancels.
- Photo book export includes eligible media outside `aussortiert`. The preview counts unreviewed items.
- Media are sorted by capture time within each folder. Open **Compare two photos** to browse neighboring photos with synchronized zoom and pan. The comparison can stop at folder boundaries.
- Folder settings and the last position travel with the working year. FotoSort also backs up review decisions in the year’s project file.

## New in 1.3.2

- The file tree distinguishes day, period and special folders. You can label day folders and organize them within a year by mouse, menu or keyboard.
- Pasting files into the year row files them by capture date and creates missing day folders. FotoSort clears empty unlocked day folders and leaves empty period folders available.
- Arrow-key navigation in Current mode opens the next relevant day folder. The first rejection reveals the rejected folder in views that include rejected media.
- Light and Color adds adjustable automatic enhancement and separate shadows, midtones and highlights controls. Suitable exposure brackets can be merged locally into HDR and photo book copies.

## Optional photo editing

Use **O** for local object removal and **W** for manual smudging. Check the preview and save the result as a separate full-resolution PNG. Fine patterns and large obstructed areas benefit from a close inspection. **B** opens the photo filters. **D**, **M**, **I** and **?** switch the layouts or visibility of the file tree, metadata, tools and keyboard help.

The app includes a verified LaMa Core ML model. Photos are processed locally. The optional precise object selection may require a one-time download of Apple model assets. The brush and eraser remain available.

## Build from source

Build with Python 3.12 or later and Xcode using the build script in `scripts/build.py` and a new output directory under `Download/`. The builder verifies the pinned model and license files. An existing verified model cache can be selected with `FOTOSORT_MODEL_CACHE`. The built app has no Python runtime dependency.

## Project documentation

- [Generated project facts](docs/GENERATED_PROJECT_FACTS.md)
- [Documentation automation](docs/DOCUMENTATION_AUTOMATION.md)
- [Specification](docs/SPECIFICATION.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Development plan](docs/DEVELOPMENT_PLAN.md)
- [Test plan](docs/TEST_PLAN.md)
- [Performance](docs/PERFORMANCE.md)
- [Decisions](docs/DECISIONS.md)
- [Development rules](AGENTS.md)
- [Security](SECURITY.md)

## License

FotoSort's source code is under the [Apache License 2.0](LICENSE). Third-party components retain their own licenses. The distribution includes FFmpeg source and license notices and the LaMa Core ML and Sparkle license notices.
