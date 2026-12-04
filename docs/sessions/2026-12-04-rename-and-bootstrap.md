# 2026-12-04 — Rename to Fís, repo rename, bootstrap

## What happened
- Finished the Cuardach → Fís rename (ADR-001) and committed it with the uncommitted December
  work it overlapped: animated GLB import converted to USDZ, import previews, the optional
  report link, and asset tests for GLB conversion, playback and export (96a43a5).
- Regenerated the studio demo cover with the new name. The local demo media folder was
  renamed to `~/Desktop/Fis Demo`; asset tests now default to it.
- Renamed the GitHub repository AlikaR → Fis (still public); updated the README title and the
  schema `$id` (f83d790).
- Bootstrapped the project: CLAUDE.md, notes/, TECHNICAL_DEBT.md, docs/adr/, this log.

## Key decisions
- Success Metric: author → save → export → replay on a second device in under 10 minutes,
  the studio demo playing from markers, and a class session — all seen on iPad and iPhone.
- Scope freeze: device install + Test 3, merge to `main`, TestFlight. Default models and
  starter templates (hunt, art installation, product at scale) are the next phase.
- Notes are tracked in the public repo and hold no private detail.

## Root causes found
- Homebrew's ffmpeg lacks drawtext (LESSON-BUILD-003).

## State at end
- Gate: 72/72 package tests, 27/27 asset tests (0 skipped) at 96a43a5.
- Branch pushed; nothing installed on devices yet.

## Next steps
1. Connect and unlock iPhone 14 and iPad Pro; install the build; run Test 3 (N1–N21).
2. XCUITest for the non-AR Success Metric path.
3. PR into `main`, then TestFlight setup.
