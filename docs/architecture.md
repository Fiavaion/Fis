# Architecture

Fís follows the PRD's three-layer plan. Everything that can be tested without a camera lives in a Foundation-only package; the Apple-framework layers are thin and replaceable.

```
App (iOS target, XcodeGen)      FisApp.swift · Info.plist · privacy manifest · strings · icon
        │
FisUI (SwiftUI)            Library · Author mode · Player mode · panels · briefs
        │
FisAR (ARKit, RealityKit)  ARSceneController · EntityFactory · SceneRuntime · WorldMapStore
        │                       ImportPipeline · MarkerRenderer · LocationService · WalkingMonitor
        │                       DocumentationCapture
FisCore (Foundation only)  Model · Bundle (zip, validator) · BehaviourEngine · AnchorResolver
                                Geo · Assets (GLB inspector) · Player progress · DeepLink · Studio
fis (CLI)                  uses FisCore only
```

## Key decisions

**Pure, time-injected engines.** `BehaviourEngine` and `AnchorResolver` are value types that take time, taps, distances and anchor events as input and return events. They never touch ARKit. The same engine runs in player mode, in author mode's "Preview as player" and "Simulate", and in the tests.

**One container entity per element.** `EntityFactory` wraps each element's content in a `ModelEntity` carrying collision, an `ElementTag`, opacity and an optional billboard. Gestures, hit tests and fades work the same for models, images, video, sound and text, and swapping a variant replaces only the child.

**`ARView`, not `RealityView`.** Author and player modes need the `ARSession` directly, for world-map capture, initial world maps, geotracking, detection images and `getGeoLocation(forPoint:)`. All of this is contained in `FisAR`, so moving to `RealityView` later is a local change.

**Geo and world-map sessions are exclusive.** ARKit runs either `ARGeoTrackingConfiguration` or `ARWorldTrackingConfiguration` with an initial world map, not both. `AnchorResolver.preferredMode(player:)` chooses geotracking when the nearest unresolved element has a usable geo anchor, and otherwise the world map closest to the player (with no position, the one most elements use). A map that has not matched after 30 seconds gives way to the next, so a player standing in a second scanned space is found without location. Once a map matches, the session stays on it: moving to another scanned space means reopening the experience there. Image markers work in both. Author mode's "Pin to location" saves, switches to a geo session, takes the pin, and returns to the saved map.

**Transforms.** In memory, an element's `transform` is its container's transform relative to its anchor entity. On save, every placed element gets a world-map anchor at its current position and rotation, and `transform` is reduced to scale. Image anchors store the element's pose relative to the marker in the anchor's own `transform`, captured the first time the camera sees the printed marker with the element in place.

**Zip without dependencies.** `ZipWriter` streams stored entries; `ZipReader` memory-maps the archive and reads stored and deflated entries (pure-Swift inflate, with Apple's Compression framework used where available). Unpacking rejects absolute and `..` paths (zip slip), caps total size and file count (zip bombs), verifies CRCs, skips `__MACOSX`/`.DS_Store`, and accepts archives wrapped in one top-level folder, as Finder produces.

**Forward compatibility (PRD S6).** Every manifest type keeps unknown keys in `extra` and writes them back. Enumerations (`kind`, `tier`, `trigger`, `action.type`) are open: unknown values survive a round trip, the engine skips them, and the validator explains what will not play. A manifest with a newer `schemaVersion` opens read-only.

**Animated GLB becomes USDZ at import.** GLTFKit2's RealityKit loader shows a GLB but creates no animation and no skinning. An animated GLB therefore goes through GLTFKit2's SceneKit scene and SceneKit's USDZ export (`App/Fis/GLBSupport.swift`), and the bundle stores the USDZ, which RealityKit animates natively and any USD tool can read. Three things make the export usable: joint properties a clip does not animate are pinned at their rest values (otherwise the exported skeleton reads them as zero and the model crumples); the export is measured and repeated retimed, because SceneKit writes keyframes on a slower timeline than the source; and since USD has one timeline, a file with several clips keeps one, chosen in the import review. Static GLBs stay GLB. If conversion fails the GLB is kept and the author is warned that it will not move.

**Media plays from the element or from behaviours.** `playback.autoplay` starts an element's own clip, video or sound whenever it is showing; `SceneRuntime.syncPlayback` is the one place that decides, and it is safe to call after any edit. Newly imported video and animated models get the flag; bundles without it behave as before, so "tap to play" behaviours are not pre-empted. While editing, only animations play; video and sound wait for the player or "Preview as player".

**Film mode (ADR-004).** For the how-to videos only, a Simulator build given `-DFIS_FILM` and launched with `-FisFilmRoom <name>` swaps the camera for a virtual room (`FisAR/FilmMode.swift`). It covers tracking, placement, markers, scans and a camera a driver moves through a control file. Author and player modes see Fís's own `SessionAnchor`, `SavedScan` and `MarkerImage` types rather than ARKit's, so ARKit and film mode feed the same path. No build this repository makes contains it.

**Concurrency.** FisCore is strict Swift 6. The ARKit/SwiftUI targets are `@MainActor`, compiled in Swift 5 mode with complete concurrency checking reported as warnings, because ARKit's delegate API is not fully `Sendable`-annotated. Switch them to `.v6` once the first device build is clean.

## Diagnostics

The AR and UI layers write to Apple's unified log (`Log` in `FisAR/Diagnostics.swift`), subsystem `com.fiavaion.fis`, with categories `import`, `ar-session`, `anchors`, `behaviours`, `library` and `capture`. They record state changes and failures, not frames: import measurements and warnings, tracking state and reason, world mapping and geotracking state, relocalisation, markers detected, tracked and lost, the resolver's session choice and events, world-map loads and saves, entity build failures, routing of files sent to the app, and capture errors.

To read it, filter the Xcode console by `subsystem:com.fiavaion.fis` while running from Xcode, or open Console.app with the iPhone connected and search for the subsystem (turn on Action > Include Info Messages; debug lines appear only with Include Debug Messages). After the fact, a sysdiagnose from the device holds the log archive.

The log stays on the device; the app collects and sends nothing. Coordinates and file contents are never logged. Element and anchor ids and world-map file names are logged; file names and error texts that can contain them are marked `.private`, so they show in full only while the app runs attached to Xcode's debugger and appear as `<private>` elsewhere.

## Testing

`swift test` runs 76 XCTest cases on macOS or Linux:

- **Model:** the PRD's example manifest decodes; unknown keys and enum values round-trip byte-stably; Euler/quaternion conversion; time windows.
- **Bundles:** pack/unpack round trip; deflated, Finder-wrapped zips made by Python's `zipfile`; zip slip; size limits; corruption detection; CRC-32; manifest error messages; read-only newer schemas.
- **Behaviour engine:** every trigger, all three re-trigger modes, sequential and parallel steps, delays within one frame, cancellation, hidden elements, unlocks, variants, saved state, simulate.
- **Anchor resolver:** priority walk and silent upgrade, fallback when an anchor is lost, map choice, map switching, the 30-second relocalisation hint, GPS plane fallback, session-mode choice.
- **Geo, assets, validator, Studio:** distances and bearings; GLB inspection; import warnings; validation codes; catalogue HTML escaping; licence restrictions; marker patterns; briefs.
- **Sample:** `Samples/courtyard-hunt.arhunt` validates, and its marker PNGs (drawn by the Python port of `MarkerPattern`) decode to exactly the Swift pattern.
- **Starter content:** every bundled model is CC0 or CC-BY 4.0 with a creator and source link, and is a GLB the importer takes without warnings; each template starts a new experience (fresh id, nothing overwritten) that validates clean; the treasure hunt plays to completion through the behaviour engine.

The iOS layers can only be compiled with the iOS SDK. On Linux their sources are syntax-checked: inactive `#if` blocks are still parsed.

`xcodebuild test` on an iOS Simulator runs two more suites, neither of which needs a camera:

- **Asset tests (31, app-hosted):** real files through `ImportPipeline` and `EntityFactory`: every media type, EXIF stripping, downscaling, blocked formats, both sample bundles, animated GLB conversion (clip length within 6 % of the source, same triangles and bounds, choosing another clip), autoplay and its switches, image shrinking at export, the report link. They read personal test media from `~/Desktop/Fis Demo` and skip what is absent. The starter content tests read only what ships in the app, so they never skip: each starter model imports without warnings and comes out at its stated real size (the fox keeps its animation), and every element and variant of every template builds.
- **Film mode tests (in a build with `-DFIS_FILM` only):** 3 UI tests in the `test` room, covering placing a starter model at the crosshair, the scan going from weak to good as the camera moves, saving and reopening, a template's marker found in author mode, and a player's found count rising at a marker. There is also an asset test that a film scan is never read as a world map.
- **UI tests (9):** library, creating, deleting with confirmation, remixing, the scene list with its spaces, the export panel, starting from a template, adding a starter model up to its import review, and the share path: a template exported as a `.arhunt`, saved to Files, and opened from Files in the player with all its elements (with screenshots kept in the test results).

## PRD traceability

✅ done · 🟡 partial · ⏳ later (per PRD) · ❌ not yet

| ID | Status | Where / notes |
| --- | --- | --- |
| A1 | ✅ | Files and Photos pickers (`AuthorView`). USDZ, Reality, GLB/glTF, images, video and sound sent by AirDrop or "Open in…" (document types in `Info.plist`) ask which experience to add to, then run the same import review in author mode (`RootView.openMedia`). |
| A2 | ✅ | `GLBInspector` warnings; review sheet with a rendered preview you can turn (`ImportPreview`), animation playing. Animated GLBs are converted to USDZ (see above). |
| A3, A5 | ⏳ | Blocked at import with a "convert on a Mac" message. |
| A4 | ✅ | Images, video (HEVC alpha via `VideoMaterial`), audio. Chroma key is ⏳. |
| A6 | 🟡 | Place at the crosshair rather than by tapping a surface; drag, rotate, pinch; height slider; "Drop onto surface" is a button, not a toggle. |
| A7 | ✅ | Numeric position, rotation (yaw/pitch/roll), scale, face viewer. |
| A8, A9 | ✅ | Clip, loop, speed, play automatically; video loop and mute, all live on a placed element. Chroma ⏳. |
| A10 | ✅ | Full Aero set plus dwell and time-window triggers and variant actions; Simulate. |
| A11 | ⏳ | |
| A12 | ✅ | Elements panel: Quick Look thumbnails, visibility switch, rename, duplicate, delete. GLB files show a symbol, as Quick Look can't draw them. |
| A13 | 🟡 | Save, debounced autosave, save on background. Version history ⏳. |
| A14 | 🟡 | Images downscaled above 2048 px, warning above 100k triangles, sizes shown. Textures inside USDZ and GLB models are not downscaled. |
| A15 | ✅ | `UndoStack` snapshots, coalesced drags. |
| A16 | ✅ | Preview as player. |
| L1–L4, L6–L9, L11 | ✅ | `AuthorModel` anchors, `AnchorsPanel`, `MarkerRenderer`, `Experience.refreshSiteHint`. L4 generates markers; photographing an existing flat image as a marker is not built. L7: Save asks before keeping a weak scan. L8: Elements > Spaces starts or returns to a scan; the player tries each scan in turn until one matches. |
| L5, L10 | ⏳ | |
| P1–P10, P12 | ✅ | `PlayerModel`, `PlayerView`, `LibraryView` (QR via VisionKit). Object anchors ⏳. A GPS-fallback element waits for a surface instead of being dropped. |
| P11 | 🟡 | Large targets, VoiceOver labels and announcements, Reduce Motion. Needs an audit on device. |
| S1–S6 | ✅ | `ExportPanel`, `DeepLink`, Info.plist. S2: size, 50 MB warning, and "Make images smaller" (1024 px) for image elements; model textures are not touched. |
| S7–S9 | ⏳ | |
| C1–C6, C8, C10 | ✅ | No network except user downloads; EXIF/location stripped at import; privacy manifest; walking banner; data-protection note. C3: authors are asked for location only at "Pin to this location", players only when the experience uses places. Road warnings (C8) are ⏳. |
| C7 | ✅ | README "Who it is for"; App Store copy guidance in `docs/data-protection.md`. |
| C9 | ✅ | `ReportLink`: a mail link in the library, only on a build made with `FIS_REPORT_EMAIL`. |

## Known gaps

- **Starter models and templates on a device.** Imported, rendered offscreen and measured in the Simulator; placing them, the template markers and the hunt in AR have not been seen on a device.
- **Import preview in the Simulator.** The turning preview in the import review shows black in the Simulator, although the same models render offscreen through the same loader. In film mode it shows its light background, but still no model, not even a plain test box: a second RealityKit view draws only its background while the room view is live. Check it on a device before treating it as a bug.
- **Anchor and scan types refactored before the device pass.** The UI layer moved from ARKit's anchor, world-map and reference-image types to Fís's own (ADR-004). Behaviour on a device should be unchanged; Test 3 confirms it.
- **Template text** (titles, summaries, clues, statements) is English only: it is data in `catalogue.json` and the templates, not string-catalogue keys.
- **Converted GLBs on a device.** Conversion is tested in the Simulator, including a rendered frame of each test model mid-animation. SceneKit's exporter can differ between OS versions, so the first animated GLB imported on each new iOS release is worth a look. Materials come through SceneKit's conversion and can differ slightly from the static GLB loader's.
- **Irish.** Every string in the catalogue has an Irish translation, all marked "needs review": they were machine-drafted and want a fluent reader. Import warnings, validator messages and marker-sheet text come from `FisCore` and are English only.
- **Accessibility (P11).** Labels, announcements, large targets and Reduce Motion are in; a VoiceOver walk-through on a device has not been done.
- **Still worth watching.** `AudioFileResource.load` (deprecated in favour of async initialisers) and strict-concurrency warnings in the ARKit layers.
- **Field testing (PRD M0).** Relocalisation rates, geo availability at NCAD and the GPS fallback timing (30 s) are design values until the spike measures them.
- **World maps in the sample.** `Samples/courtyard-hunt.arhunt` has markers and GPS but no scans, which can only be captured on a device. Its 3D assets are placeholder geometry.
