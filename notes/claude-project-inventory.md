# Document inventory (2026-12-04)

| File | Type | Informs | Key points |
|---|---|---|---|
| `AR Authoring Platform — PRD.md` | Requirements | Success metric, scope, boundaries | Goals (10-min first scene, file-as-product, honest precision, Aero vocabulary, open source); requirement IDs A/L/P/S/C; post-MVP game layer (hunt template, clues, unlocks); success metrics table; milestones; risks |
| `AR Authoring Platform — Research.md` | Research | Context | Aero replacement landscape, anchoring tiers, format choices |
| `README.md` | Overview | Build/test commands, module map | Module table, Studio features, build and test, report link, audience, principles |
| `docs/architecture.md` | Architecture | Design decisions, testing, PRD traceability, known gaps | Pure time-injected engines; ARView; exclusive geo/world-map sessions; zip without deps; GLB→USDZ at import; diagnostics log; traceability table; known gaps |
| `docs/bundle-format.md` + `docs/manifest.schema.json` | Format spec | Change boundaries | `.arhunt` layout, manifest schema, anchor naming (`fis:` / legacy `cuardach:`) |
| `docs/studio.md` | Feature doc | Context | Studio features and teaching notes |
| `docs/briefs.md` | Generated | CI check | Output of `fis briefs --markdown`; CI diffs it |
| `docs/data-protection.md` | Privacy | Change boundaries | Collect nothing; location stays on device; App Store guidance |
| `LICENSE` | Licence | Change boundaries | MIT |

Outside the repo: `AIProjects/Fis/` holds older copies of the PRD and Research (October);
the repo copies are canonical.
