import AVFoundation
import RealityKit
import XCTest
@testable import FisAR
@testable import FisCore
@testable import FisUI

/// The element's own media (PRD A8, A9), image shrinking at export (S2) and
/// the report link (C9).
@MainActor
final class PlaybackAndExportTests: XCTestCase {
    override func setUp() async throws {
        Support.installLoader()
        EntityFactory.registerComponents()
    }

    /// A runtime holding one built element, in a scene with no camera feed.
    private func runtime(for element: Element, in bundle: inout ExperienceBundle) async throws -> (SceneRuntime, ARView) {
        bundle.experience.elements = [element]
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        let rt = SceneRuntime(bundle: bundle, scene: view.scene)
        rt.register(try await EntityFactory.build(element, bundle: bundle), for: element.id)
        return (rt, view)
    }

    func testVideoAutoplaysOnlyWhenAskedAndWhileShowing() async throws {
        var bundle = try Support.newBundle()
        let r = try await ImportPipeline.importAsset(try Support.media("video-1-h264-720p-10s-with-sound.mp4"), into: bundle)
        var e = Element(id: "v", name: "Clip", kind: .video, asset: r.path)
        e.playback = Playback(loop: false, muted: true)
        let (rt, view) = try await runtime(for: e, in: &bundle)
        _ = view
        let player = try XCTUnwrap(rt.built["v"]?.videoPlayer)

        rt.setInitialVisibility("v", visible: true)
        XCTAssertEqual(player.rate, 0, "no autoplay flag: behaviours start it, as before")
        XCTAssertTrue(player.isMuted)

        e.playback?.autoplay = true
        e.playback?.muted = false
        e.playback?.loop = true
        bundle.experience.elements = [e]
        rt.update(experience: bundle.experience)
        rt.syncPlayback("v")
        XCTAssertNotEqual(player.timeControlStatus, .paused, "autoplay should start the video")
        XCTAssertFalse(player.isMuted, "the Muted switch reaches a built player")
        XCTAssertEqual(rt.built["v"]?.videoLoop?.loop, true, "so does Loop")

        rt.apply([.visibility(elementId: "v", visible: false, fadeS: 0)])
        XCTAssertEqual(player.timeControlStatus, .paused, "hidden elements fall silent")
        rt.apply([.visibility(elementId: "v", visible: true, fadeS: 0)])
        XCTAssertNotEqual(player.timeControlStatus, .paused)

        // While editing, video and sound wait for Preview as player.
        rt.stopAll()
        rt.playsMedia = false
        rt.setInitialVisibility("v", visible: true)
        XCTAssertEqual(player.timeControlStatus, .paused)
        XCTAssertNil(rt.ownPlayback["v"])
    }

    func testAnimatedModelAutoplaysEvenWhileEditing() async throws {
        let src = Support.mediaDir.deletingLastPathComponent().appendingPathComponent("Test models/anim-cesium-man.glb")
        guard FileManager.default.fileExists(atPath: src.path) else { throw XCTSkip("anim-cesium-man.glb not found") }
        var bundle = try Support.newBundle()
        let r = try await ImportPipeline.importAsset(src, into: bundle)
        var e = Element(id: "m", name: "Man", kind: .model, asset: r.path)
        e.playback = Playback(loop: true, speed: 2, autoplay: true)
        let (rt, view) = try await runtime(for: e, in: &bundle)
        // An animation only runs on an entity that is in a scene.
        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(try XCTUnwrap(rt.container("m")))
        view.scene.addAnchor(anchor)
        rt.playsMedia = false
        rt.setInitialVisibility("m", visible: true)
        XCTAssertEqual(rt.ownPlayback["m"]?.speed, 2)
        XCTAssertEqual(rt.ownAnimation["m"]?.isPlaying, true, "a clip is really running, not just wanted")
        e.playback?.autoplay = false
        bundle.experience.elements = [e]
        rt.update(experience: bundle.experience)
        rt.syncPlayback("m")
        XCTAssertNil(rt.ownPlayback["m"])
        XCTAssertNil(rt.ownAnimation["m"])
    }

    func testShrinkImagesReducesLargeImagesInPlace() async throws {
        var bundle = try Support.newBundle()
        let big = try await ImportPipeline.importAsset(try Support.media("image-2-large-4032px-jpeg-with-gps.jpg"), into: bundle)
        let small = try await ImportPipeline.importAsset(try Support.media("image-1-transparent-png.png"), into: bundle)
        bundle.experience.elements = [Element(id: "a", name: "Big", kind: .image, asset: big.path),
                                      Element(id: "b", name: "Small", kind: .image, asset: small.path)]
        XCTAssertEqual(ImportPipeline.oversizedImages(in: bundle, maxDimension: 1024), [big.path])
        let smallBefore = try Data(contentsOf: bundle.url(for: small.path))

        let saved = try ImportPipeline.shrinkImages(in: bundle, maxDimension: 1024)
        XCTAssertGreaterThan(saved, 0)
        let size = try XCTUnwrap(ImportPipeline.pixelSize(try bundle.url(for: big.path)))
        XCTAssertEqual(max(size.width, size.height), 1024)
        XCTAssertEqual(try Data(contentsOf: bundle.url(for: small.path)), smallBefore, "small images are left alone")
        XCTAssertTrue(ImportPipeline.oversizedImages(in: bundle, maxDimension: 1024).isEmpty)
        // Still a usable image element.
        _ = try await EntityFactory.build(bundle.experience.elements[0], bundle: bundle)
    }

    func testReportLinkExistsOnlyWithAnAddress() {
        let x = Experience(title: "Courtyard & Co", author: "A")
        XCTAssertNil(ReportLink.url(for: x, address: nil))
        XCTAssertNil(ReportLink.url(for: x, address: ""))
        let url = ReportLink.url(for: x, address: "report@example.org")
        XCTAssertEqual(url?.scheme, "mailto")
        XCTAssertTrue(url?.absoluteString.contains("report@example.org") == true)
        XCTAssertTrue(url?.absoluteString.contains("Courtyard%20%26%20Co") == true, url?.absoluteString ?? "")
    }
}
