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
1. Owner merges PR #1 (Fiavaion/Fis, starter content + CI fix) into `main`.
2. TestFlight: App Store Connect record for `com.fiavaion.fis`, privacy answers, upload a build.
3. When devices are to hand: install, run Test 3, then the starter content and template checks in notes/TODOs.md ("Owed on devices").

## Blockers
- TestFlight needs App Store Connect access and an app record for `com.fiavaion.fis` (owner action).
- Device checks need the iPhone and iPad connected and unlocked (owner action).

## Reference links
- Success metric / scope: @CLAUDE.md
- Tasks: @notes/TODOs.md · Lessons: @notes/lessons.md · Debt: @TECHNICAL_DEBT.md
- Decisions: `docs/adr/` (ADR-002: bundled starter content; ADR-003: Fiavaion identifiers) · Session logs: `docs/sessions/`
- Known gaps: `docs/architecture.md`
