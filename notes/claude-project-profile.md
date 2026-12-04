# Project profile (bootstrap interview, 2026-12-04)

| Question | Answer |
|---|---|
| Q-focus | Full-stack app: native iOS (Swift package + iOS app target + CLI) |
| Q-maturity | Established codebase with tests |
| Q-docs | PRD and Research in repo; README and docs/ |
| Q-risk / Q-autonomy | Run phases end to end; stop at phase ends and before pushing, merging, public changes, or data-removing device installs |
| Q-git | Feature branch + PR into `main`; public GitHub repo (Fiavaion/Fis) |
| Q-tests | Adopt the existing suites (package, asset, UI); no new harness |
| Q-llm | None — no LLM in the product (no evals harness) |
| Notes visibility | Tracked in the public repo, public-safe only |

## Q-done (verbatim)
"all 3, also on an iphone, I would like a set of default models that users can test place
objects and build functionality systems like treasure hunts, art install with digital media,
and the like"

The three were: author → save → export → replay on a second device in under 10 minutes; the
studio demo plays from printed markers; a class can make and share pieces in one session.
All on iPad and iPhone. Written into CLAUDE.md `# Success Metric`.

## Grill resolutions
- Default models and starter templates (treasure hunt, art installation with digital media,
  and similar): **next phase**, after this phase's device install, Test 3, merge and
  TestFlight. Rationale: the foundation is seen working on devices first.
- Models bundled with a public, open-source app need redistributable licences (CC0 or
  similar); personal-use test models are never shipped. To confirm with the owner when the
  next phase is planned.
- PRD lists a game-logic layer as post-MVP; collectables, found count and completion
  message already exist (`PlayerProgress`). Clues/ordering and unlock rules are part of the
  hunt template work next phase.

## Scope freeze (this phase)
Device install + Test 3 fixes · merge to `main` · TestFlight. Student pilot deferred.
