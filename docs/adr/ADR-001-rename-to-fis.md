# ADR-001: Rename the app from Cuardach to Fís

**Date:** 2026-12-04
**Status:** Accepted (recorded after implementation, in 96a43a5); bundle ID and UTI replaced by ADR-003
**Deciders:** project owner

## Context
The app's working name was Cuardach. The owner chose Fís (Irish, "vision") as the product
name. The name is baked into identifiers that are hard to change once builds are on devices
or in TestFlight: the bundle ID, the URL scheme, Swift module names, and the prefix of
world-map anchors stored inside saved scans.

## Decision
- User-facing text says **Fís**. Code identifiers use plain **Fis**, without the accent:
  modules `FisCore`, `FisAR`, `FisUI`; app target and scheme `Fis`; CLI `fis`.
- Bundle ID `ie.ncad.fis`; URL scheme `fis://`. The `.arhunt` extension and the
  `ie.ncad.arhunt` UTI are unchanged, so existing files still open.
- New world-map anchors are named `fis:<id>`; `cuardach:<id>` from older scans is still read
  (`ARSceneController.legacyAnchorPrefix`, covered by an asset test).
- The GitHub repository was renamed from AlikaR to Fis.

## Consequences
- ✅ One name everywhere; ASCII identifiers keep paths, modules and links safe.
- ✅ Old `.arhunt` files and old scans keep working.
- ❌ The new bundle ID installs Fís beside any old Cuardach build; that app's Documents do
  not move across automatically.
- ❌ Old `cuardach://` links and QR codes no longer open the app.

## Alternatives considered
1. Keep the old bundle ID and change only the display name — rejected: identifiers would
   carry a name the product no longer uses, before any public release made that necessary.
2. Use the accented `Fís` in identifiers — rejected: non-ASCII bundle IDs, schemes and paths
   cause tooling and URL-encoding problems.
