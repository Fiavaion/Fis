# TODOs

Single source of truth for tasks. Inline tag: `TODO[cl]:`. `/end` syncs this file.

## Backlog

### This phase (scope freeze)
- [x] XCUITest for the non-AR Success Metric path (2026-12-09, `testExportedFileReopensFromFiles`): a template stands in for placing by hand (placing needs AR); export → save to Files → open from Files → the player has all 7 elements.
- [x] Open a PR from the feature branch into `main` (PR #1, 2026-12-09; user merges).
- [ ] TestFlight: App Store Connect record for `com.fiavaion.fis`, privacy answers, upload a build.
- [ ] Irish: a fluent reader to check "do Fís" vs "do Fhís", and the `needs_review` strings generally (10 more added 2026-12-08 for the starter content).

### Owed on devices (owner chose Simulator-only testing on 2026-12-08)
- [ ] Install on iPhone 14 and iPad Pro (over Wi-Fi works; devices must be unlocked); run Test 3 (N1–N28) from the device test procedure and fix what it finds.
- [ ] On a device: starter models and templates, Test 3 rows N22–N28. Marker PDFs for the templates and the studio demo are in the owner's demo folder (`Markers/`).
- [ ] On a device: does the import review's model preview draw? It is black in the Simulator (docs/architecture.md, Known gaps). Running the UI tests on the device answers it (screenshot).
- [ ] Confirm animated GLB → USDZ conversion and Spaces on a device (Simulator-only so far).
- [ ] iPhone parity check for authoring (the Success Metric covers iPhone as well as iPad).

### Deferred (not this phase or next)
- [ ] Observed student pilot against the 10-minute authoring metric.

## In Progress
- (none)

## Ready for Review
- (none)

## Done (recent, rolling)
- [x] 2026-12-08 Starter content: 13 CC0/CC-BY models (Add > Starter models) and three templates (Start from a template), built by `Samples/make_starter_content.py`; ADR-002. Simulator-verified.
- [x] 2026-12-08 README and architecture test counts corrected (76 package / 31 asset / 8 UI).
- [x] 2026-12-04 Rename Cuardach → Fís across code, strings, docs, samples (96a43a5).
- [x] 2026-12-04 GitHub repo renamed AlikaR → Fis; README title and schema `$id` updated (f83d790).
- [x] 2026-12-04 Project bootstrapped: CLAUDE.md, notes/, TECHNICAL_DEBT.md, ADR-001, session log.
