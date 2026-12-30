# ADR-004: Film mode for the how-to series

**Date:** 2026-12-12
**Status:** Accepted
**Deciders:** project owner (approved 2026-12-12 as FiavaionTuts fix request T-001)

## Context
FiavaionTuts makes Fís's how-to videos by driving the app in the iOS Simulator and recording the screen. ARKit doesn't run in the Simulator, so the author screen and the player are black there, with "Unsupported configuration" in the status line. That leaves 16 of the 19 planned videos unfilmable. Real iPhone recordings can't be scripted or repeated.

Author and player modes were written against ARKit's own types: `ARAnchor` and `ARImageAnchor` in the anchor callback, `ARWorldMap` for scans, and `ARReferenceImage` for markers. None of these can be made without a running session.

## Decision
- **A film mode, compiled only for the films.** All film code sits inside `#if FIS_FILM && targetEnvironment(simulator)`. Nothing in this repo sets `FIS_FILM`: not `project.yml`, not `Package.swift`, not a scheme.
- **How FiavaionTuts builds it.** Its stage build passes `OTHER_SWIFT_FLAGS='$(inherited) -DFIS_FILM'` on the `xcodebuild` line. That reaches the Swift package's targets (checked: the film build's `FisAR` holds the film symbols, and the film tests compile).
- **How it is turned on.** Even in a film build, it is on only when the app is launched with `-FisFilmRoom <name>`. A film build launched without it passes the whole test suite.
- **One seam: `ARSceneController`.** The UI layer now deals in Fís's own types, which ARKit and film mode both feed:
  - `SessionAnchor`: a marker, a geo anchor, or an element's anchor restored from a scan.
  - `SavedScan`: an `ARWorldMap` on a device.
  - `MarkerImage`: a marker's picture, printed width and file.

  On a device these wrap the same ARKit objects as before, so behaviour is unchanged. "Drop onto surface" moved into the controller as `surfaceHeight(below:)`, so the UI no longer raycasts the session itself. Two dictionaries that were written but never read went in the same change.
- **The room.** In film mode the controller's `ARView` uses `cameraMode: .nonAR` with a `PerspectiveCamera`, and no `ARSession` ever runs, so there is no camera prompt.
  - `-FisFilmRoom test` is built in code: a floor, a table and two walls in flat colours.
  - Any other name is read from the folder in `FIS_FILM_ROOM_DIR`. FiavaionTuts keeps these files; none are in this repo.
    - `room.usdz` gets collision from its meshes.
    - `environment.exr` (a CC0 HDRI) becomes the sky and the light.
    - `room.json` holds the layout, below.

  ```json
  { "camera": {"position": [x,y,z], "look_at": [x,y,z]},
    "poses": {"<name>": {"position": [...], "look_at": [...]}},
    "marker_spots": [{"name": "...", "position": [...], "normal": [...], "up": [...]}],
    "scan_seconds": 3 }
  ```

  Units are metres, with y up. `up` (the printed image's top) defaults to -z on a table and +y on a wall. A spot's frame follows ARKit's image-anchor convention, so relative poses from a device mean the same thing.
- **What behaves as on a device:**
  - **Tracking** turns normal 0.5 s after a session starts.
  - **Placement.** Crosshair placement and "Drop onto surface" raycast the room's collision only, never elements. A placed model faces the camera.
  - **Markers.** Printed markers lie on the room's spots at their printed size, one spot per marker image, in file-name order. Anchors that share an image are found together. A marker is found when three things hold:
    - its centre is on screen;
    - it is within 15 times its width of the camera (at least 0.5 m; 2.7 m for an 18 cm marker);
    - it faces the camera within 60°.

    Finding or losing it sends the same anchor event a device's image anchor does.
  - **Scans.** The status reads "not started", then "weak" once tracking starts, "building" after half the room's scan time of camera movement, and "good" after all of it. Saving before then shows the weak-scan question. Only camera moves count as movement, not the hand-held sway.
  - **Saving a scan** writes a small JSON file (`fisFilmScan: 1`) with the anchors' transforms in the room, at the map's usual path. That keeps the bundle valid. A device's unarchiver refuses the file, so it is never taken for a world map: that device simply has no scan for it. Reopened in film mode, it restores its placements. A film build can also read a real `ARWorldMap` and restores its anchors into the room.
  - **Location.** Pins use the Simulator's location (`simctl location`). Geo tracking stays unsupported, so "Pin to this location" makes a GPS anchor. "How players will find it" then shows the GPS precision, as on an iPhone where Location Anchors aren't available.
  - **Player mode and documentation photos** use the same room.
- **The driver's control file** is the file named by `FIS_FILM_CONTROL`, one JSON object per line, run once each, in order:
  - `{"camera": {"to": [...], "look_at": [...], "seconds": s}}`
  - `{"camera": {"spot": "<pose or marker spot>", "seconds": s}}`
  - `{"hold": true|false}`, a few millimetres of hand-held sway.

  A camera move is eased and finishes before the next line starts. When a line has run, `<control>.done` holds `{"line", "ran", "time"}`, and `"error"` if the line was refused.

## Changes from the request
- **Markers are found per image, not per anchor.** The Treasure Hunt template has seven marker anchors on three printed images.
- **The scan reads "weak" before "building".** The request said "not started, building, good", but a weak state is what the weak-scan question needs. It is reached by saving before the time is up, as the request wanted.
- **The import preview isn't drawn.** With film mode on, its turning preview is no longer black: it shows its light background. But the model still doesn't draw: a second RealityKit view shows only its background in the Simulator, even with a plain box in it. This is left as a known gap, to check on a device.

## Consequences
- ✅ The author screen and the player can be filmed in the Simulator, repeatably. The film tests drive placing, scanning, markers, saving and reopening, and a player's found count.
- ✅ A build without `FIS_FILM` has no film code: a Release build has no film symbols. Every other test passes unchanged, with and without the flag.
- ✅ The UI layer no longer touches ARKit's anchor and map types directly, which is a cleaner seam for any later move to `RealityView`.
- ⚠️ The anchor and scan code was refactored before the device test pass (Test 3). Device behaviour should be identical, but it is checked there, not here.
- ⚠️ Film mode is a second path through the controller. It is kept small: every branch is an `#if` at a controller method, with the rest in `FisAR/FilmMode.swift`.
- ⚠️ Films show a virtual room, not a camera feed. FiavaionTuts labels those shots as simulated.

## Alternatives considered
- **Real iPhone screen recordings only.** These can't be scripted, repeated or re-filmed at a pinned commit. They stay an option for replacing individual shots.
- **Faking `ARImageAnchor`s or subclassing `ARAnchor`.** Image anchors can't be constructed, and anchors outside a session don't drive `AnchorEntity`.
- **Keeping film scans outside the bundle.** The validator would then report a missing map in the export panel, which the "Share and export" video shows.
