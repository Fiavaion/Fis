# 2026-12-09: PR #1, Fiavaion identifiers, the share-path test

## What happened
- Pushed the branch and opened PR #1 into `main` (starter content). Rebased first onto a
  `.gitignore` commit already on `main`.
- Linux CI had been red since 2026-10-20, on `main` too: `FisAR/Diagnostics.swift` imported
  `os` without the `os(iOS)` guard the other iOS files have. Guarded it; CI green.
- The owner said Fís is a Fiavaion project, not NCAD's. Identifiers moved to
  `com.fiavaion.fis` / `com.fiavaion.arhunt` before the first upload fixes them (ADR-003).
  Publishing stays on the owner's individual developer account for now.
- Archived and exported a signed App Store build (0.1.0 (1)). The export registered the
  explicit App ID and its App Store profile; no keychain prompt.
- Made A4 marker PDFs for the three templates and the studio demo (headless Chrome from the
  CLI's SVG sheets) in the owner's demo folder, `Markers/`.
- New UI test `testExportedFileReopensFromFiles`: template → export → save to Files → open
  from Files → the player has all 7 elements. It found a real bug (below).
- Device test procedure doc: install steps now over Wi-Fi and warn about old builds; Test 3
  gained rows N22–N28 for the starter models and templates.
- The iPhone is paired over Wi-Fi and answered, but the developer disk image would not
  mount, so nothing was installed on a device.

## Decisions
- ADR-003: Fiavaion identifiers; the old file type is not declared alongside the new one.
- Upload waits for the owner to create the App Store Connect record (no API for it).

## Root causes found
- Greyed-out `.arhunt` in the file picker: an installed older build exported the extension
  as `ie.ncad.arhunt`, and the picker only accepted `com.fiavaion.arhunt`. The picker now
  also accepts the extension's own type (LESSON-IMPORT-002).
- The new UI test was flaky until it waited for the sheet to disappear rather than for it to
  exist, and dragged it closed again if the first drag was ignored (LESSON-TEST-003).

## State at end
- Gate: `swift test` 76/76; Simulator asset 31/31, UI 9/9, 0 skipped, at 500c428. Linux CI
  green on the PR.
- Owner's steps parked until 2026-12-10: merge, App Store Connect record, unlock devices on
  Wi-Fi, print markers, Test 3 N1–N28.
