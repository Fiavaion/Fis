# Lessons

Captured as they happen. Inline tag at the point of insight: `LESSON-{ARCH|BUG|PERF|API|UI|TEST|BUILD}-NNN: summary`; `/end` folds tags into this ledger. Numbers are never reused.

#### LESSON-BUILD-001: Stale app-build modules break the test build
**Problem:** After an app-only `xcodebuild build`, the test build fails with bogus "has no member" / "is inaccessible" errors on package types.
**Root cause:** Stale `FisCore`/`FisAR`/`FisUI` `.swiftmodule`s in `Build/Products/Debug-iphonesimulator` shadow the package modules the test build uses.
**Fix:** Delete `Build/Products/Debug-iphonesimulator` and `Build/Intermediates.noindex/Fis.build/Debug-iphonesimulator` under the project's DerivedData folder, then rebuild.
**Prevention:** When the errors make no sense against the source, clear those two folders before reading code.
**Impact:** med

#### LESSON-BUILD-002: Xcode rewrites the strings catalogue
**Problem:** Any Xcode build reformats `App/Fis/Localizable.xcstrings`, producing a huge diff.
**Root cause:** Xcode writes the catalogue in its own `"key" : value` style. That style was committed with the rename (96a43a5), so later diffs should be small.
**Prevention:** If the file shows a large diff and no strings were added on purpose, `git checkout` it before committing.
**Impact:** low

#### LESSON-UI-001: Package UI strings are never extracted automatically
**Problem:** New `Text("…")` strings in `Sources/FisUI` never appear in the strings catalogue, so they ship untranslated.
**Root cause:** Swift package targets emit no `.stringsdata`, so Xcode never adds their keys to `App/Fis/Localizable.xcstrings`.
**Fix / Prevention:** Add each new key (with Irish, state `needs_review`) to the catalogue by hand in the same change.
**Impact:** med

#### LESSON-BUILD-003: Homebrew's ffmpeg cannot draw text
**Problem:** `Samples/make_demo.py` fails with "No such filter: 'drawtext'".
**Root cause:** The script takes the first `ffmpeg` on `PATH`; Homebrew's build lacks libfreetype/drawtext.
**Fix:** Use an ffmpeg built with libx264, libfreetype and hevc_videotoolbox (the script also looks in `~/.local/bin/ffmpeg`).
**Impact:** low

#### LESSON-TEST-001: Asset tests skip silently without media
**Problem:** Asset tests report "passed" when the media folder is missing, because they skip.
**Prevention:** After moving or renaming `~/Desktop/Fis Demo` (or setting `FIS_TEST_MEDIA`), confirm the run shows 0 skipped.
**Impact:** med

#### LESSON-UI-002: `.primary`/`.secondary` turn blue inside a list button
**Problem:** Template and starter-model rows showed their titles and summaries in the accent colour, with light-blue secondary text that fails contrast.
**Root cause:** Inside a `Button` in a `List`, hierarchical styles resolve against the button's tint, not the label colour.
**Fix / Prevention:** In button rows, use `Color(.label)` and `Color(.secondaryLabel)`. Check a screenshot, not just the code.
**Impact:** low

#### LESSON-TEST-002: Look at the screen, not just the assertions
**Problem:** UI tests for the import review passed while its model preview was black.
**Prevention:** For new UI, keep an `XCTAttachment` screenshot (`.keepAlways`) in the UI test and look at it (`xcrun xcresulttool export attachments`). For models, `SNAPSHOT_DIR` (passed to xcodebuild as `TEST_RUNNER_SNAPSHOT_DIR`) makes the asset tests write offscreen renders.
**Impact:** med

#### LESSON-BUILD-004: Generated archives need fixed timestamps
**Problem:** Rebuilding the starter templates changed every `.arhunt` byte for byte, though nothing in them had changed.
**Root cause:** `zipfile.write` stores each file's modification time.
**Fix:** Write entries with `ZipInfo(name, date_time=fixed)`; check two builds give the same SHA-1.
**Impact:** low

#### LESSON-IMPORT-001: GLB vertex bounds ignore node transforms
**Problem:** A GLB with a scaling root node (the starter Fox) measured 155 m, so placing it rescaled it again to millimetres.
**Root cause:** `GLBInspector` reads accessor min/max, which are in mesh space, not scene space.
**Fix:** Converted GLBs are measured with RealityKit after conversion. Treat the inspector's `boundingSize` as approximate for static GLBs with node transforms.
**Impact:** med

#### LESSON-TEST-003: Wait for a sheet to go, not for it to exist
**Problem:** A UI test "passed" its check that a sheet had closed while the sheet was still on screen, and swipe-to-dismiss failed some runs.
**Root cause:** `XCTAssertFalse(x.waitForExistence(...))` returns at once while the element still exists. A swipe that lands while the share sheet is still animating away is ignored.
**Fix:** Use `waitForNonExistence(timeout:)`; dismiss by dragging from the sheet's bar to the bottom of the screen, again if the first drag was ignored. Run a new UI test three times before trusting it.
**Impact:** med

#### LESSON-IMPORT-002: Two apps declaring one extension grey out files in the picker
**Problem:** After the bundle ID change, the new app's "Open a file" picker showed the exported `.arhunt` greyed out in a Simulator that still had the old build.
**Root cause:** The old build exported `.arhunt` under `ie.ncad.arhunt`; the system gave the extension that type, which the picker's `com.fiavaion.arhunt` filter did not match.
**Fix:** The picker also accepts `UTType(filenameExtension: "arhunt")`. Delete old builds from devices after moving experiences across (ADR-003).
**Impact:** high (would have hit the owner's own devices)
