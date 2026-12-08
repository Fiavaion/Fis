# 2026-12-08: Starter models and templates

## What happened
- The owner brought the next phase forward: a default set of open models and starter
  templates, tested in the Simulator rather than on devices.
- Picked 13 models with redistributable licences: 12 from Poly Haven (CC0) and the Khronos
  Fox (CC0 model, CC-BY 4.0 rigging). Kenney's site refuses scripted downloads; Khronos
  models with logos (Cesium) or non-commercial and EULA terms (DamagedHelmet, BrainStem) were
  left out; Poly Haven's treasure chest is over the 100k-triangle warning, so a crate stands in.
- `Samples/make_starter_content.py` packs Poly Haven glTF into GLB (standard library only),
  scales the Fox to its real size, removes material extensions the loader ignores, pins each
  GLB by SHA-256, and builds three templates from the models and the demos' CC0 media.
- App: Add > Starter models in author mode (normal import review, credit and alt text
  filled in); Start from a template in the library (a new copy each time).
- Tests: 4 package, 4 asset and 2 UI tests. Offscreen renders of all 13 models and UI test
  screenshots were looked at, not only asserted.

## Decisions
- ADR-002: ship the starter content inside the app; CC0 or CC-BY 4.0 only; GLB kept.
- Device checks stay owed and are listed in notes/TODOs.md; the Success Metric is not met
  until they are done.

## Root causes found
- Light-blue row text: hierarchical styles in a list button resolve against the tint
  (LESSON-UI-002).
- Non-reproducible template archives: zip timestamps (LESSON-BUILD-004).
- The import review preview is black in the Simulator. A larger initial view frame made no
  difference; left for a device check rather than guessed at.

## Review
A fresh-context review found five things, all fixed before commit:
- The Fox would have been placed at about 3 mm: an animated GLB was measured from its raw
  vertices, ignoring the scale node, so the centimetre rescale fired. Converted GLBs are now
  measured after conversion (`ImportPipeline`), and the rule lives in
  `AssetMetrics.centimetreRescale` with a test on every starter model.
- A second import during a conversion could swap credits: the starter is now paired with the
  import after it lands, and Add is disabled while busy.
- The Fox's CC-BY credit now carries copyright notices, changes and licence links.
- Test-only API removed from FisCore; the creator line no longer truncates to one line.

## State at end
- Gate: 76/76 package, 31/31 asset, 8/8 UI, 0 skipped (uncommitted on d95bac9).
- Next: PR into `main`, then TestFlight; device checks when the devices are to hand.
