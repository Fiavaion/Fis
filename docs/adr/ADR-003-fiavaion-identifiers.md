# ADR-003: Use Fiavaion identifiers instead of NCAD ones

**Date:** 2026-12-09
**Status:** Accepted
**Deciders:** project owner

## Context
Fís is a Fiavaion project. NCAD is the first audience, not the owner. The identifiers still
carried NCAD's reverse domain from the PRD's proposal: bundle ID `ie.ncad.fis`, file type
`ie.ncad.arhunt` with MIME type `application/vnd.ncad.arhunt+zip`, and log subsystem
`ie.ncad.fis`. A bundle ID is fixed for an App Store app once its first build is uploaded,
and no build has been uploaded yet. Nothing has been released, so this is the cheapest time
to change them.

## Decision
- Bundle ID `com.fiavaion.fis` (test targets `com.fiavaion.fis.uitests`,
  `com.fiavaion.fis.assettests`). The URL scheme stays `fis://`.
- The `.arhunt` file type is `com.fiavaion.arhunt`, MIME type
  `application/vnd.fiavaion.arhunt+zip`. The extension stays `.arhunt`.
- The log subsystem is `com.fiavaion.fis`.
- The old file type is not declared alongside the new one: nothing shipped with it, and
  iOS matches `.arhunt` files by their extension, so files made by test builds still open.
- The app is published from the owner's individual developer account for now. After the
  first App Store release it can be transferred to a Fiavaion organisation account; the
  bundle ID moves with it.
- This replaces the bundle ID and UTI lines of ADR-001. The PRD and the research document
  keep the original `ie.ncad.arhunt` proposal as written.

## Consequences
- ✅ Nothing ships under another organisation's name, and no identifier will need to change
  if NCAD and Fiavaion part ways.
- ❌ Test builds already on devices are a separate app from the new one. Experiences in them
  have to be exported as `.arhunt` files and opened in the new app, and the old app then
  deleted. While an old build is installed it can own the `.arhunt` extension, so "Open in"
  from Files may go to it, and the new app's file picker greyed the files out. The picker
  therefore also accepts whatever type the system gives the extension (found by the UI test
  that reopens an exported file, 2026-12-09).
- ❌ Log searches use `subsystem:com.fiavaion.fis`.

## Alternatives considered
1. Keep `ie.ncad.fis` — rejected: it names an organisation that does not own the app, and it
   could not be changed after the first upload.
2. Also declare `ie.ncad.arhunt` as an imported type — rejected: no released file carries it,
   and two declarations for one extension invite iOS to pick the wrong one.
