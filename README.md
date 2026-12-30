# Fís

**Fís** (Irish, "vision") is a free, open-source iPhone and iPad app for making and exploring augmented-reality work without writing code. Students place 3D models, video, images, sound and text in the real world, pin them to places, give them simple behaviours, and share the result as a single file that anyone with the app can open, offline, with no account and no server.

It replaces Adobe Aero (discontinued December 2025) for NCAD's Fine Art Media, Product Design and Communication Design departments, and extends it with location anchoring, so an experience can be a hunt across a courtyard, a campus or a town. The product brief is in [AR Authoring Platform — PRD.md](AR%20Authoring%20Platform%20—%20PRD.md) and the background in [AR Authoring Platform — Research.md](AR%20Authoring%20Platform%20—%20Research.md).

## What's here

| Part | What it is | Status |
| --- | --- | --- |
| `Sources/FisCore` | The whole non-UI app: manifest model, `.arhunt` bundle reader/writer, validator, behaviour engine, tiered anchor resolver, geo maths, asset inspection, Studio features | Builds on macOS, iOS and Linux; 76 unit tests |
| `Sources/fis` | Command-line companion: validate, inspect, pack, unpack, catalogue, marker sheets, QR links | Builds and runs on macOS and Linux |
| `Sources/FisAR` | ARKit/RealityKit layer: sessions, world maps, geo and image anchors, entity loading, import and GLB conversion, behaviour runtime, markers, documentation capture | iOS only; builds and runs on device; 31 app-hosted tests in the Simulator |
| `Sources/FisUI` | SwiftUI screens: library, author mode, player mode, panels, briefs | iOS only; builds and runs on device; 9 UI tests |
| `App/` | Thin iOS app target (XcodeGen), Info.plist, privacy manifest, English/Irish strings, icon, starter models and templates (`App/Fis/Starter`), tests | Generate with XcodeGen |
| `Samples/` | `courtyard-hunt.arhunt` and `studio-demo.arhunt`, demo bundles using every feature, and the scripts that build them and the starter content | Validate clean |
| `docs/` | Architecture, bundle format and JSON Schema, Studio features and teaching notes, studio briefs, data protection | |

## Beyond Aero: the Studio features

On top of the PRD's MVP, Fís adds features aimed at how art and design students make, present, credit and critique work. All of them are optional manifest keys, so they never break the core format. See [docs/studio.md](docs/studio.md).

- **Wall labels and statements**: title, maker, year, medium, dimensions, statement and a VoiceOver description for every work.
- **Credits and licences**: creator, source and licence for every asset, with warnings for NC/ND/all-rights-reserved material.
- **True scale**: real dimensions in millimetres, locked at 1:1, so a product sits in the room at its actual size.
- **Variants**: alternative colours, materials, finishes or iterations of one piece, compared in place by tapping.
- **Spatial crit**: lecturers and peers leave notes floating where they stood; the student resolves them and replies.
- **Dwell and time-window triggers**: work that rewards slow looking, or exists only after dark.
- **Documentation capture**: clean photos and screen recordings of the work in situ, for portfolios.
- **Exhibition catalogue**: a self-contained HTML page with statement, labels, interactions and credits.
- **Remix**: copy someone's shared experience into your own library to take it apart.
- **Studio briefs**: nine project prompts tied to the features, with reflection questions and references ([docs/briefs.md](docs/briefs.md)).

## Starter models and templates

The app comes with things to try before you have files of your own (see [ADR-002](docs/adr/ADR-002-bundled-starter-content.md)):

- **Starter models** (author mode, Add > Starter models): 13 models for hunts, art, products at real size, and an animated fox. All are CC0 or CC-BY 4.0, from [Poly Haven](https://polyhaven.com) and the [Khronos glTF samples](https://github.com/KhronosGroup/glTF-Sample-Assets). A placed model carries its maker's credit. Full list: [App/Fis/Starter/CREDITS.md](App/Fis/Starter/CREDITS.md).
- **Templates** (library, Start from a template): a three-marker treasure hunt with clues that lead on, an art installation with sculpture, video, image, sound and a statement for slow lookers, and a chair and camera locked at their real size with two iterations to compare. Each opens as your own copy to change; print its markers from Share and export.

`python3 -I Samples/make_starter_content.py` rebuilds them from the sources, checking every model against a pinned SHA-256.

## Build and test

### Core and command line (any Mac or Linux machine with Swift 6)

```sh
swift build
swift test                                  # 76 tests
swift run fis validate Samples/courtyard-hunt.arhunt
swift run fis inspect Samples/courtyard-hunt.arhunt
swift run fis catalogue Samples/courtyard-hunt.arhunt -o catalogue.html
swift run fis pack Samples/courtyard-hunt.arhunt -o courtyard.arhunt
```

### iOS app (Mac with Xcode 26.6 or later)

```sh
brew install xcodegen
cd App && xcodegen generate && open Fis.xcodeproj
```

Set your signing team, then run on an iPhone or iPad with an A12 chip or later. AR does not work in the Simulator. Open `Samples/courtyard-hunt.arhunt` on the device (AirDrop it, or use Files) to try player mode, then print its markers with `swift run fis marker Samples/courtyard-hunt.arhunt heron`.

The Simulator runs the tests that need no camera: the UI tests, and the asset tests, which put real files through the app's importer and renderer.

```sh
cd App && xcodebuild -project Fis.xcodeproj -scheme Fis \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

The asset tests read sample media from `~/Desktop/Fis Demo` (set `FIS_TEST_MEDIA` to move it) and skip what they don't find, because that media is licensed for personal testing and is not in this repository.

What is still unmeasured is listed under "Known gaps" in [docs/architecture.md](docs/architecture.md).

### The college's build

A build can show a "Report this experience" mail link in the library, for a college that distributes the app and takes responsibility for what it shares. It is off unless the build names an address:

```sh
xcodebuild ... FIS_REPORT_EMAIL=someone@example.org
```

The link appears only in the library's long-press menu for an opened experience, never in the player.

### Film mode

Fís has a film mode for its how-to video series: a virtual room in place of the camera, so the AR screens can be filmed in the Simulator. It is off in every build this repository makes and is compiled only into the video pipeline's own Simulator build ([ADR-004](docs/adr/ADR-004-film-mode.md)).

## Who it is for

Fís is a general creative tool, rated 4+, for students, lecturers and anyone opening their work. Children can play experiences, and the player is built for that (big targets, no reading-heavy screens, no accounts, no links out), but it is meant to be used with a teacher or parent alongside: in a classroom, on a class trip, or as a family. It is not a children's app and is not listed in the App Store Kids Category. Details are in [docs/data-protection.md](docs/data-protection.md).

## Principles (from the PRD)

- **The file is the product.** An experience is a zip with a readable `manifest.json`. It survives the author's account, the college and the vendor. See [docs/bundle-format.md](docs/bundle-format.md).
- **Honest precision.** Every element shows how precisely players will find it: street-, site- or marker-precise, or approximate.
- **Collect nothing.** No accounts, analytics, ads or third-party SDKs (GLTFKit2 excepted). Location stays on the device. See [docs/data-protection.md](docs/data-protection.md).
- **Aero's vocabulary.** Triggers (start, tap, proximity) and actions (animate, show/hide, move, sound) work as they did, so existing teaching material transfers.

## Licence

MIT (proposed in the PRD; see [LICENSE](LICENSE)). The starter models keep their own licences, CC0 or CC-BY 4.0, listed with their credits in [App/Fis/Starter/CREDITS.md](App/Fis/Starter/CREDITS.md). Fís is a Fiavaion project (bundle identifier `com.fiavaion.fis`, see [ADR-003](docs/adr/ADR-003-fiavaion-identifiers.md)); it was called Cuardach until December 2026.
