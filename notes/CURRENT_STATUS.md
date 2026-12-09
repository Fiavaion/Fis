# Current Status

**Last updated:** 2026-12-09: identifiers moved to Fiavaion (`com.fiavaion.fis`, ADR-003); PR #1 open, Linux CI green
**Phase / focus:** Merge to `main` and TestFlight. Device checks are owed (owner chose Simulator-only testing for now).
**Build:** ✅ package and iOS app build; Simulator suites green
**Last gate:** `swift test` + `xcodebuild … test` (iOS Simulator, asset + UI) | tree of the share-path UI test commit | 76/76 package, 31/31 asset, 9/9 UI, 0 skipped

## What works right now
- [x] Package (FisCore, CLI) builds and passes on macOS and in Linux CI (CI had been red since 2026-10-20 on an unguarded `import os`; fixed 2026-12-09).
- [x] App builds for Simulator and device as Fís (`com.fiavaion.fis`); asset and UI tests pass in the Simulator.
- [x] Starter models: 13 CC0/CC-BY models import without warnings at their real size and render offscreen; the fox keeps its animation.
- [x] Templates: treasure hunt, art installation, product at true scale validate clean, open as new experiences, and every element builds; the hunt plays to completion in the behaviour engine.
- [ ] Nothing since the December build has been **seen on a device**: AR placement, markers and playback cannot run in the Simulator.

## What's broken
- Import review preview draws black in the Simulator (pre-existing December feature). Offscreen renders of the same models are fine; check on a device before calling it a bug.

## Next 3 tasks (in order)
1. Owner: merge PR #1; create the App Store Connect app (`com.fiavaion.fis` is registered, with its App Store profile), answer "no data collected", add an internal TestFlight group with automatic distribution.
2. Upload the signed build waiting in `.scratch/export/Fis.ipa` (0.1.0 (1), made from 500c428): `xcodebuild -exportArchive` with `destination` upload, or re-archive from `main` after the merge (same content).
3. Install on the iPhone and iPad over Wi-Fi, run the asset and UI tests on them, then the owner runs Test 3 (N1–N28).

## Blockers
- TestFlight needs the App Store Connect app record (owner action; Apple has no API to create it).
- Device installs need the devices unlocked on the Mac's Wi-Fi; on 2026-12-09 the iPhone answered over Wi-Fi but the developer disk image would not mount (probably locked; else one cable connection). The iPad Pro was unreachable.

## Reference links
- Success metric / scope: @CLAUDE.md
- Tasks: @notes/TODOs.md · Lessons: @notes/lessons.md · Debt: @TECHNICAL_DEBT.md
- Decisions: `docs/adr/` (ADR-002: bundled starter content; ADR-003: Fiavaion identifiers) · Session logs: `docs/sessions/`
- Known gaps: `docs/architecture.md`
