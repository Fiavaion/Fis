import RealityKit
import XCTest
@testable import FisAR
@testable import FisCore
@testable import FisUI

/// The starter models and templates as the app ships them: read from the app
/// bundle, put through the app's own importer and renderer. Nothing here
/// depends on personal test media, so none of it skips.
@MainActor
final class StarterContentTests: XCTestCase {
    override func setUp() async throws {
        Support.installLoader()
        EntityFactory.registerComponents()
    }

    private func catalogue() throws -> StarterCatalogue {
        try XCTUnwrap(StarterContent.catalogue, "App/Fis/Starter is not in the app bundle as a folder")
    }

    func testCatalogueAndEveryFileShipInsideTheApp() throws {
        let c = try catalogue()
        XCTAssertEqual(c.models.count, 13)
        XCTAssertEqual(c.templates.count, 3)
        let paths = c.models.flatMap { [$0.file, $0.thumbnail] } + c.templates.map(\.file)
        for p in paths {
            XCTAssertTrue(FileManager.default.fileExists(atPath: try StarterContent.url(p).path), p)
        }
    }

    /// Each model imports with no warnings, renders, and comes out at the size
    /// the catalogue states (true scale, not a guess). The animated one is
    /// converted to USDZ and keeps its animation.
    func testEveryStarterModelImportsCleanlyAtItsRealSize() async throws {
        for m in try catalogue().models {
            let bundle = try Support.newBundle()
            let r = try await ImportPipeline.importAsset(try StarterContent.url(m.file), into: bundle)
            XCTAssertEqual(r.warnings.filter { $0.severity >= .warning }, [], m.id)
            // Placing applies the same sizing rule; a real-size model must not be shrunk.
            XCTAssertNil(r.metrics.centimetreRescale, "\(m.id): measured \(String(describing: r.metrics.boundingSize))")
            XCTAssertFalse(r.path.isEmpty, "\(m.id) was not kept")
            let el = Element(id: m.id, name: m.name, kind: r.kind, asset: r.path)
            let built = try await EntityFactory.build(el, bundle: bundle)
            XCTAssertNotNil(Support.firstModel(built.content), "\(m.id): nothing to draw")
            XCTAssertGreaterThan(ImportPipeline.triangleCount(built.content), 0, m.id)
            let extents = built.content.visualBounds(relativeTo: nil).extents
            let longest = Double(max(extents.x, extents.y, extents.z))
            let stated = try XCTUnwrap(m.sizeM.max())
            XCTAssertEqual(longest, stated, accuracy: stated * 0.15, "\(m.id): \(extents) vs catalogue \(m.sizeM)")
            if m.animated {
                XCTAssertTrue(r.path.hasSuffix(".usdz"), "\(m.id): an animated GLB is stored as USDZ")
                XCTAssertEqual(built.clips.count, 1, "\(m.id): animation lost")
            }
            built.tearDown()
            if let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                try await Support.snapshot(try bundle.url(for: r.path), to: URL(fileURLWithPath: out).appendingPathComponent("\(m.id).png"))
            }
            ImportPipeline.finish(r, keepingAsset: true, in: bundle)
        }
    }

    /// Starting from each template makes an editable experience in My
    /// Experiences whose every element and variant builds.
    func testEveryTemplateStartsAnExperienceThatBuilds() async throws {
        let store = LibraryStore(root: try Support.temporaryParent())
        for t in try catalogue().templates {
            let b = try store.create(fromTemplate: t, author: "Student")
            XCTAssertTrue(store.authored.contains { $0.folder == b.folder }, "\(t.id) not in My experiences")
            XCTAssertEqual(b.experience.author, "Student")
            for e in b.experience.elements {
                let built = try await EntityFactory.build(e, bundle: b)
                XCTAssertEqual(built.container.components[ElementTag.self]?.elementId, e.id)
                if e.kind == .model || e.kind == .text {
                    XCTAssertNotNil(Support.firstModel(built.content), "\(t.id)/\(e.id): nothing to draw")
                }
                if e.kind == .video { XCTAssertNotNil(built.videoPlayer, "\(t.id)/\(e.id): video") }
                if e.kind == .audio { XCTAssertNotNil(built.audio, "\(t.id)/\(e.id): sound") }
                built.tearDown()
                for v in e.variants {
                    let variant = try await EntityFactory.build(e, bundle: b, assetOverride: v.asset)
                    XCTAssertNotNil(Support.firstModel(variant.content), "\(t.id)/\(e.id) variant \(v.id)")
                    variant.tearDown()
                }
            }
        }
        XCTAssertEqual(store.authored.count, 3)
    }

    /// The product template's models are locked at the size it states.
    func testProductTemplateIsAtTrueScale() async throws {
        let store = LibraryStore(root: try Support.temporaryParent())
        let t = try XCTUnwrap(try catalogue().templates.first { $0.id == "product-true-scale" })
        let b = try store.create(fromTemplate: t, author: "Student")
        for e in b.experience.elements where e.kind == .model {
            let size = try XCTUnwrap(e.designSize, e.id)
            XCTAssertTrue(size.lockScale, e.id)
            let built = try await EntityFactory.build(e, bundle: b)
            let ext = built.content.visualBounds(relativeTo: nil).extents
            let stated = max(size.widthM, size.heightM, size.depthM)
            XCTAssertEqual(Double(max(ext.x, ext.y, ext.z)), stated, accuracy: stated * 0.15, e.id)
            built.tearDown()
        }
    }
}
