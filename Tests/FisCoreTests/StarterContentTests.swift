import XCTest
@testable import FisCore

/// Checks the starter content committed in App/Fis/Starter (built by
/// Samples/make_starter_content.py): licences, models, and the templates.
final class StarterContentTests: XCTestCase {
    let starter = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("App/Fis/Starter", isDirectory: true)

    /// Licences a bundled model may have: free to share and adapt (ADR-002).
    let redistributable: Set<String> = ["CC0-1.0", "CC-BY-4.0"]

    func catalogue() throws -> StarterCatalogue { try StarterCatalogue.load(from: starter) }

    func temporaryParent() throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("starter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: u) }
        return u
    }

    func testEveryModelIsRedistributableAndCredited() throws {
        let c = try catalogue()
        XCTAssertEqual(c.models.count, 13)
        XCTAssertEqual(Set(c.models.map(\.id)).count, c.models.count, "ids are unique")
        for category in StarterCatalogue.Category.allCases {
            XCTAssertFalse(c.models(in: category).isEmpty, "no models in \(category)")
        }
        for m in c.models {
            let licence = try XCTUnwrap(m.credit.licence, m.id)
            XCTAssertTrue(redistributable.contains(licence), "\(m.id): \(licence)")
            XCTAssertFalse(m.credit.creator?.isEmpty ?? true, "\(m.id): creator")
            XCTAssertTrue(m.credit.url?.hasPrefix("https://") ?? false, "\(m.id): source link")
            XCTAssertFalse(m.altText.isEmpty, "\(m.id): alt text")
            XCTAssertEqual(m.sizeM.count, 3, m.id)
            XCTAssertTrue(FileManager.default.fileExists(atPath: starter.appendingPathComponent(m.thumbnail).path), m.thumbnail)
        }
    }

    func testEveryModelIsAGLBTheImporterAcceptsWithoutWarnings() throws {
        for m in try catalogue().models {
            let data = try Data(contentsOf: starter.appendingPathComponent(m.file))
            var metrics = try GLBInspector.inspect(glb: data)
            // Animated GLBs are converted to USDZ at import, in the app; the
            // asset tests check that conversion.
            metrics.convertedToUSDZ = m.animated
            let warnings = metrics.warnings(format: .glb).filter { $0.severity >= .warning }
            XCTAssertEqual(warnings, [], m.id)
            XCTAssertLessThan(metrics.triangles ?? .max, AssetPolicy.triangleWarning, m.id)
            XCTAssertEqual(!metrics.animationClips.isEmpty, m.animated, "\(m.id): animated flag")
            XCTAssertLessThan(data.count, 5_000_000, "\(m.id): keep starter models small")
        }
    }

    func testTemplatesInstantiateAsNewExperiencesThatValidateClean() throws {
        let c = try catalogue()
        XCTAssertEqual(c.templates.map(\.id), ["treasure-hunt", "art-installation", "product-true-scale"])
        let parent = try temporaryParent()
        for t in c.templates {
            let archive = starter.appendingPathComponent(t.file)
            let a = try ExperienceBundle.instantiate(template: archive, into: parent, author: "Student")
            let b = try ExperienceBundle.instantiate(template: archive, into: parent, author: "Student")
            XCTAssertNotEqual(a.experience.id, b.experience.id, "a second copy must not replace the first")
            XCTAssertTrue(FileManager.default.fileExists(atPath: a.folder.path), "\(t.id): first copy kept")
            XCTAssertEqual(a.experience.author, "Student")
            XCTAssertEqual(a.experience.title, t.title)
            XCTAssertFalse(a.isReadOnly)
            XCTAssertEqual(try ExperienceBundle.open(folder: a.folder).experience.id, a.experience.id, "saved")
            let issues = BundleValidator(bundle: a).validate(a.experience)
            XCTAssertEqual(issues.filter { $0.severity != .note }, [], "\(t.id): \(issues)")
            let markers = a.experience.elements.flatMap(\.anchors).compactMap(\.imageFile)
            XCTAssertFalse(markers.isEmpty, "\(t.id): printed markers")
            for m in Set(markers) { XCTAssertTrue(a.fileExists(m), "\(t.id): \(m)") }
        }
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: parent.path).filter { $0.hasPrefix(".") }
        XCTAssertEqual(leftovers, [], "staging folders are removed")
    }

    /// Plays the treasure hunt through the behaviour engine: each find shows
    /// the next, and the last one completes the hunt.
    func testTreasureHuntPlaysToCompletion() throws {
        let t = try XCTUnwrap(catalogue().templates.first { $0.id == "treasure-hunt" })
        let b = try ExperienceBundle.instantiate(template: starter.appendingPathComponent(t.file),
                                                 into: try temporaryParent(), author: "Student")
        var engine = BehaviourEngine(experience: b.experience)
        var clock = 0.0
        func run(_ events: [EngineEvent]) {
            var pending = events
            while !pending.isEmpty {
                clock += 1
                var next: [EngineEvent] = []
                for case .perform(let i) in pending { next += engine.complete(invocation: i.id, at: clock) }
                next += engine.tick(at: clock)
                pending = next
            }
        }
        for e in b.experience.elements { run(engine.elementResolved(e.id, at: clock)) }
        XCTAssertFalse(engine.isVisible("duck"), "the duck waits for the watch")
        XCTAssertTrue(engine.tap("duck", at: clock).isEmpty, "a hidden element ignores taps")

        for id in ["watch", "duck", "apple", "crate"] {
            XCTAssertTrue(engine.isVisible(id), "\(id) should be showing by now")
            run(engine.tap(id, at: clock))
        }
        let collectable = Set(PlayerProgress.collectable(in: b.experience).map(\.id))
        XCTAssertEqual(engine.found, collectable, "everything counted is found")
        XCTAssertNotNil(b.experience.completionMessage)
    }
}
