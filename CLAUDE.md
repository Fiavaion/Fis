# Rule #0 — This file is the source of truth
Read this file first, every session. Hierarchy of truth (highest → lowest):
(1) this file, (2) the user's direct instructions, (3) other docs (README, PRD, docs/),
(4) config files, (5) conversation summaries. On any conflict the higher wins — config,
code, or a summary never overrides this file. If the user says you're wrong, re-read this
file before arguing. If genuinely unsure, ask — never guess, never assume.

# Success Metric
Fís is working when all three of these have been **seen working on a real iPad and a real
iPhone** (green tests alone never count):
1. A student with no code builds a marker-anchored scene in under 10 minutes on first use,
   saves it, exports the `.arhunt`, and it plays the same on a second device.
2. The four-station studio demo (`Samples/studio-demo.arhunt`) plays from printed markers,
   every media type working.
3. A class can each make and share a piece in one studio session without help.

The device checks are run from the device test procedure (Test 3, rows N1–N28; link in
`CLAUDE.local.md`). The automated part of the path is the round-trip and UI tests below.

## Scope freeze
- **Done (2026-12-08):** bundled starter models and templates (ADR-002), verified in the
  Simulator; brought forward from the next phase at the owner's request.
- **Now:** merge the feature branch into `main`, get a TestFlight build.
- **Owed on devices (owner's call, 2026-12-08: Simulator testing for now):** install on
  iPhone and iPad and run Test 3, including the starter models and templates. Until then the
  Success Metric is not met: the Simulator cannot run AR.
- **Deferred:** the observed student pilot, everything in the PRD's post-MVP roadmap not
  named above, Android/web/visionOS.

# Project Overview
Fís (Irish, "vision") is a free, open-source iPhone and iPad app for making AR work without
code: place models, video, images, sound and text, pin them to places, give them simple
behaviours, and share the result as one `.arhunt` file that opens offline with no account.
It replaces Adobe Aero for NCAD students. Swift 6, SwiftUI, ARKit/RealityKit; one
third-party dependency (GLTFKit2). Formerly called Cuardach (see docs/adr/ADR-001).
- Overview and module map: @README.md
- Product brief: `AR Authoring Platform — PRD.md` · background: `AR Authoring Platform — Research.md`
- Architecture and known gaps: @docs/architecture.md · bundle format: `docs/bundle-format.md`
  (+ `docs/manifest.schema.json`) · Studio features: `docs/studio.md` · privacy:
  `docs/data-protection.md`

# Build & Test
- Core and CLI: `swift build` · `swift test` (FisCoreTests) · `swift run fis validate <bundle>`
- iOS app: `cd App && xcodegen generate` (the `.xcodeproj` is generated, never committed), then
  `xcodebuild -project Fis.xcodeproj -scheme Fis -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test`
  for the asset and UI tests. Scope a run with `-only-testing:FisAssetTests` or
  `-only-testing:FisUITests`.
- Asset tests read personal test media from `~/Desktop/Fis Demo` (override with
  `FIS_TEST_MEDIA`) and **skip** what is missing: check the skipped count, not just "passed".
- AR does not run in the Simulator: anchoring, placement and playback are verified on devices.
- CI (`.github/workflows/ci.yml`) runs `swift test`, a sample round-trip, and checks
  `docs/briefs.md` matches `swift run fis briefs --markdown`.
- Demo bundles: `python3 -I Samples/make_sample.py`, `python3 -I Samples/make_demo.py`.
- Starter models and templates: `python3 -I Samples/make_starter_content.py` (network; writes
  `App/Fis/Starter/`, fails if an upstream model no longer matches its pinned SHA-256).

# Workflow Conventions
- Work on a feature branch; `main` changes only through a PR the user merges.
- Default posture: run phases end to end (build, test, commit on the branch) without asking;
  stop at phase ends and before pushing, merging, public changes, or device installs that
  would remove data.
- User-facing name is **Fís**; code identifiers use plain `Fis` (modules, target, CLI, paths).
- New UI strings in package targets must be added to `App/Fis/Localizable.xcstrings` by hand
  (with Irish, state `needs_review`) — see notes/lessons.md.

# Coding Guidelines (LLM-aware)
- Karpathy core (summary): Think before coding · Simplicity first · Surgical changes ·
  Goal-driven execution. Verification is the binding constraint — wire "done" to a runnable
  check, not a feeling.
- **Minimalism ladder — before writing code, walk it in order:** (1) does this need to exist? —
  if not, skip it (YAGNI); (2) does the stdlib do it? (3) a native platform feature? (4) an
  already-installed dependency? (5) can it be one line? (6) only then, the minimum that works.
  Never cut validation, error handling, security, or accessibility to be "minimal."
- **Reviewer mode** — after writing code, re-read your own diff as a senior reviewer who
  intends to reject it (bugs, over-engineering, scope creep, missing tests, AI-slop); fix
  what you find, *then* declare done. This is a distinct pass, not the same one that wrote it.
  For risky or fan-out changes, escalate to a **fresh-context verifier sub-agent** that grades
  the diff against the acceptance criteria — a separate context beats self-review.
- Logic belongs in `FisCore` (testable on any platform); `FisAR`/`FisUI`/`App` stay thin.
- No new third-party SDKs; the PRD allows GLTFKit2 only.

# Zero Technical Debt (non-negotiable)
- Delete old code; never comment it out. No dead code, no "just in case" branches, no
  parallel/duplicate code paths. Git is the backup.
- Fix debt the moment it appears; a deferred fix is still debt. An unresolved TODO in shipped
  code is debt. Red-flag phrases in core paths — "DEFERRED", "TODO Phase X", "TEMPORARY",
  "refactor later" — mean stop and fix, not build on top.
- Core/foundation work is never deferred (it compounds 4–7×). Any accepted deferral of a
  non-critical item is logged and costed in TECHNICAL_DEBT.md.
- Refactors leave the tree cleaner and remove the old path in the same change.
- If hitting a deadline would require taking on debt, say so and get a decision — never
  slip it in silently.

# Done means verified working
- A feature is done only when its real behaviour has been seen working (run it) or
  user-confirmed, not because tests are green. Tests can pass while the feature is broken.
- Verification = can you actually run and interact with the thing you built? For UI, drive
  it in the Simulator (XCUITest); for anything AR, it needs a device run.
- Never build on a foundation feature that hasn't been verified working. Don't optimise
  for "% complete" or task count over verified behaviour.
- **Acceptance criteria up front.** Before building anything non-trivial, write the *checkable*
  criteria that define done and fix them before, not after — so the loop has a real gate to
  pass and the verifier has something to grade.
- **Grounded progress.** Before reporting progress, audit each claim against a tool result from
  this session; if it isn't verified, say so — never report work you can't point to.

# Scope & Dependencies
- Build the in-scope must-haves first; everything else is explicitly deferred, not "maybe."
- Add a dependency only when it's needed right now for an in-scope feature.
- Anything user-facing: validate the UI (sketch/dummy data) before building the backend.

# Change Boundaries
- **Never edit without explicit approval:**
  - CI and release config: `.github/`.
  - Identifiers that shipped files and links depend on: bundle ID `com.fiavaion.fis`, the
    `.arhunt` UTI `com.fiavaion.arhunt` (ADR-003), the `fis://` URL scheme, the manifest `schemaVersion`
    and `docs/manifest.schema.json`, world-map anchor prefixes (`fis:`, legacy `cuardach:`).
    A change here strands existing experiences or links.
  - Signing: `DEVELOPMENT_TEAM` stays empty in `App/project.yml`; the team ID is passed on
    the command line and never committed.
  - `LICENSE`, and the licence/credit of any asset under `Samples/` or `App/Fis/Starter/`.
    Bundled models are CC0 or CC-BY 4.0 only (ADR-002).
- **Surgical scope:** edit only the code a change needs and its direct tests — do not touch
  shared code in `FisCore` unless a *failing test* proves you must.
- **Never commit** personal-use test media or models (the Apple Quick Look models, anything in
  `~/Desktop/Fis Demo`), secrets, or machine-specific paths.

# Architecture Decision Records
- Every hard-to-reverse decision (library, bundle format, identifier, architecture pivot) gets
  a short ADR in docs/adr/ written before implementation.

# Model Selection Policy
- Personal routing and delegation settings live in `CLAUDE.local.md` (untracked), not here.
- Project specialists: none.

# Dev & Bug-Fix Discipline
- **Build → test → commit, one change at a time.** One feature or fix per commit; no `wip`
  commits on main. Targeted tests while editing; the full suite (package + Simulator) once
  per phase gate. Full loop: Explore → Plan → Implement → reviewer mode → verify working →
  checkpoint.
- **Bug-fixing:** reproduce first; add logging or visual feedback *before* reading lots of
  code (the app has an on-device diagnostics log). If you can't diagnose it in ~5 minutes,
  change strategy. Test the fix, then remove the scaffolding logging — no debt left behind.
- **"Completely broken" = assume multiple root causes.** Audit the whole chain (data →
  logic → IDs → registration → render), count expected vs actual at each step, fix all of
  them before declaring success.
- **Test the user workflow, not just classes.** A smoke test walking the Success Metric path
  matters more than coverage %.
- **Refactors leave the tree cleaner**, with the old path deleted in the same change.
- **Isolate parallel/background agent work in a git worktree** (`.claude/worktrees/`) — the
  working branch stays clean and every change stays reversible.

# Token & Context Rules
- `@`-mention specific files/paths; scope prompts on big repos.
- `/context` to inspect · `/compact` (focused) after milestones · `/cost` before
  expensive phases.
- Don't paste big logs (xcodebuild output especially) — save to a file and grep it.
- Plan in plan mode, implement in small diffs, compact at each checkpoint.

# Scoped Rules
- `.claude/rules/accessibility.md` → `Sources/FisUI/**`, `App/Fis/**`: VoiceOver, Dynamic
  Type, contrast, target size, Reduce Motion (WCAG 2.2 AA). Local only: `.claude/` is ignored.

# Project Skills
- None.

# Slash Commands
- No project commands. Lifecycle commands are global (`/start`, `/end`, `/release`).

# Session continuity, TODOs & lessons
- Fixed layout: ./notes/CURRENT_STATUS.md · ./notes/TODOs.md · ./notes/lessons.md ·
  TECHNICAL_DEBT.md · docs/adr/ · docs/sessions/.
- Restart package: ./notes/CURRENT_STATUS.md (rewritten at every session end) is how the
  next session reloads context in one page — not the chat history. `/start` and `/end`.
- TODOs: single source of truth ./notes/TODOs.md. Tag inline `TODO[cl]:`. `/end` syncs.
- Lessons: tag insights inline as `LESSON-{CAT}-NNN:`; `/end` extracts them to
  ./notes/lessons.md. Capture as they happen, not retrospectively.
- **Fix the process, not the output:** when I make a mistake, write the correction into this
  file / a rule / a skill so it can't recur — never settle for a one-off fix.
