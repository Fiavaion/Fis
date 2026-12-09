import GLTFKit2
import RealityKit
import SceneKit
import UIKit
import XCTest
@testable import FisAR
@testable import FisCore

/// Animated GLBs are converted to USDZ on import so RealityKit can play them
/// (PRD A2, A8). Uses the personal test models; skips when they are absent.
@MainActor
final class GLBConversionTests: XCTestCase {
    override func setUp() async throws {
        Support.installLoader()
        EntityFactory.registerComponents()
    }

    private func model(_ name: String) throws -> URL {
        let u = Support.mediaDir.deletingLastPathComponent().appendingPathComponent("Test models/\(name)")
        guard FileManager.default.fileExists(atPath: u.path) else { throw XCTSkip("\(name) not found") }
        return u
    }

    /// Clip lengths as the GLB itself states them.
    private func sourceDurations(_ url: URL) throws -> [Double] {
        GLTFSCNSceneSource(asset: try GLTFAsset(url: url, options: [:])).animations.map { $0.animationPlayer.animation.duration }
    }

    private func importedDuration(_ r: ImportPipeline.Result, in bundle: ExperienceBundle) async throws -> Double {
        let built = try await EntityFactory.build(Element(id: "m", name: "m", kind: r.kind, asset: r.path), bundle: bundle)
        defer { built.tearDown() }
        XCTAssertEqual(built.clips.count, 1, "the doubled USD clip should be listed once")
        return try XCTUnwrap(built.content.availableAnimations.first).definition.duration
    }

    func testAnimatedGLBsBecomeUSDZAtTheRightSpeedAndSize() async throws {
        for name in ["anim-fox-walk.glb", "anim-cesium-man.glb", "anim-brainstem-robot.glb"] {
            let src = try model(name)
            let bundle = try Support.newBundle()
            let r = try await ImportPipeline.importAsset(src, into: bundle)
            XCTAssertEqual((r.path as NSString).pathExtension, "usdz", name)
            XCTAssertTrue(r.metrics.convertedToUSDZ, name)
            XCTAssertFalse(r.warnings.contains { $0.severity != .info }, "\(name): \(r.warnings)")
            let expected = try sourceDurations(src)[0]
            let actual = try await importedDuration(r, in: bundle)
            XCTAssertEqual(actual, expected, accuracy: expected * 0.06, "\(name): animation plays at the wrong speed")

            // Same geometry as the GLB loader gives.
            let converted = try await Entity(contentsOf: bundle.url(for: r.path))
            let direct = try await GLTFRealityKitLoader.load(from: src)
            XCTAssertEqual(ImportPipeline.triangleCount(converted), ImportPipeline.triangleCount(direct), name)
            let a = converted.visualBounds(relativeTo: nil).extents, b = direct.visualBounds(relativeTo: nil).extents
            XCTAssertEqual(a.y, b.y, accuracy: max(b.y * 0.02, 0.001), name)
            ImportPipeline.finish(r, keepingAsset: false, in: bundle)
            XCTAssertFalse(bundle.fileExists(r.path))
        }
    }

    func testChoosingAnotherClipReplacesTheFile() async throws {
        let src = try model("anim-fox-walk.glb")
        let bundle = try Support.newBundle()
        let first = try await ImportPipeline.importAsset(src, into: bundle)
        XCTAssertEqual(first.sourceClips, ["Survey", "Walk", "Run"])
        XCTAssertTrue(first.canChooseClip)
        XCTAssertEqual(first.keptClip, 0)

        let walk = await ImportPipeline.choosingClip(1, for: first, in: bundle)
        XCTAssertEqual(walk.keptClip, 1)
        XCTAssertEqual(walk.path, first.path, "the chosen clip replaces the file in place")
        XCTAssertEqual(try bundle.files().filter { $0.path.hasPrefix("assets/") }.count, 1)
        let durations = try sourceDurations(src)
        let actual = try await importedDuration(walk, in: bundle)
        XCTAssertEqual(actual, durations[1], accuracy: durations[1] * 0.06)
        XCTAssertNotEqual(durations[0], durations[1], accuracy: 0.1)

        if let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try await Support.snapshot(bundle.url(for: walk.path), to: URL(fileURLWithPath: out).appendingPathComponent("fox-walk.png"))
            for name in ["anim-brainstem-robot.glb", "anim-cesium-man.glb"] {
                let r = try await ImportPipeline.importAsset(try model(name), into: bundle)
                try await Support.snapshot(bundle.url(for: r.path), to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
            }
        }
        ImportPipeline.finish(walk, keepingAsset: true, in: bundle)
        XCTAssertTrue(bundle.fileExists(walk.path))
    }

    func testStaticGLBStaysGLB() async throws {
        let bundle = try Support.newBundle()
        let r = try await ImportPipeline.importAsset(try model("static-avocado.glb"), into: bundle)
        XCTAssertEqual((r.path as NSString).pathExtension, "glb")
        XCTAssertFalse(r.metrics.convertedToUSDZ)
        XCTAssertFalse(r.canChooseClip)
    }

    func testPreviewModelFitsAUnitCube() async throws {
        let pivot = try await EntityFactory.previewModel(try model("anim-fox-walk.glb"))
        let b = pivot.visualBounds(relativeTo: nil)
        XCTAssertEqual(max(b.extents.x, b.extents.y, b.extents.z), 1, accuracy: 0.01)
        XCTAssertEqual(simd_length(b.center), 0, accuracy: 0.01)
    }
}
