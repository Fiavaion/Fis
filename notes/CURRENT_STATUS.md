# Current Status

**Last updated:** 2026-12-04 — app renamed to Fís, repo renamed, project bootstrapped
**Phase / focus:** Device install + Test 3, then merge to `main` and TestFlight
**Build:** ✅ package and iOS app build; signed device build succeeded (not installed)
**Last gate:** `swift test` + `xcodebuild … -only-testing:FisAssetTests test` | 96a43a5 | 72/72 package, 27/27 asset (0 skipped). UI tests 6/6 on the pre-commit tree of the same change. Commits after 96a43a5 touch docs only.

## What works right now
- [x] Package (FisCore, CLI) builds and passes on macOS; CI runs it on Linux.
- [x] App builds for Simulator and device as Fís (`ie.ncad.fis`); asset and UI tests pass in the Simulator.
- [x] Sample bundles validate; studio demo regenerated with the Fís name.
- [ ] December build (GLB animation conversion, import previews, report link, rename) **not yet seen on a device**.
- [ ] Animated GLB → USDZ conversion verified in the Simulator only.

## What's broken
- Nothing known. Device behaviour of the December build is unverified, not known-broken.

## Next 3 tasks (in order)
1. Install the build on iPhone 14 and iPad Pro (needs both connected and unlocked; ~5 min), then run Test 3 (N1–N21) and fix findings.
2. Add an XCUITest for the non-AR part of the Success Metric path: create → add model → save → export → reopen.
3. Open a PR from the feature branch into `main`; after merge, prepare TestFlight (App Store Connect record, privacy answers, build upload).

## Blockers
- Devices must be connected to the Mac for install (user action).
- TestFlight needs App Store Connect access and an app record for `ie.ncad.fis` (user action).

## Reference links
- Success metric / scope: @CLAUDE.md
- Tasks: @notes/TODOs.md · Lessons: @notes/lessons.md · Debt: @TECHNICAL_DEBT.md
- Decisions: `docs/adr/` · Session log: `docs/sessions/2026-12-04-rename-and-bootstrap.md`
- Known gaps: `docs/architecture.md`
