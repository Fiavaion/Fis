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
