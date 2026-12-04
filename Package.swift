// swift-tools-version: 6.0
//
// Fís — open-source AR authoring and exploration for iPhone and iPad.
//
// FisCore is Foundation-only and builds on macOS, iOS and Linux, so the
// bundle format, behaviour engine and anchor resolver are tested anywhere.
// FisAR and FisUI compile only where ARKit / RealityKit / SwiftUI
// exist; on other platforms their sources are compiled out with `#if`.
// The iOS app target itself lives in App/ and is generated with XcodeGen.

import PackageDescription

// The ARKit/SwiftUI layers use Swift 5 mode with complete concurrency
// checking reported as warnings: ARKit's delegate-heavy API surface is not
// fully Sendable-annotated. FisCore is strict Swift 6.
let appleUI: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("StrictConcurrency"),
]

let package = Package(
    name: "Fis",
    platforms: [
        .iOS("26.0"),
        .macOS("15.0"),
    ],
    products: [
        .library(name: "FisCore", targets: ["FisCore"]),
        .library(name: "FisAR", targets: ["FisAR"]),
        .library(name: "FisUI", targets: ["FisUI"]),
        .executable(name: "fis", targets: ["fis"]),
    ],
    targets: [
        .target(name: "FisCore"),
        .target(name: "FisAR", dependencies: ["FisCore"], swiftSettings: appleUI),
        .target(name: "FisUI", dependencies: ["FisCore", "FisAR"], swiftSettings: appleUI),
        .executableTarget(name: "fis", dependencies: ["FisCore"]),
        .testTarget(name: "FisCoreTests", dependencies: ["FisCore"]),
    ],
    swiftLanguageModes: [.v6]
)
