#if FIS_FILM
import XCTest

/// Film mode (ADR-004) in its `test` room: the AR paths the Simulator can't
/// otherwise reach. Built only with `-DFIS_FILM`, like film mode itself.
final class FilmModeUITests: XCTestCase {
    private var app: XCUIApplication!
    private var control: URL!

    private var courtyard: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Samples/courtyard-hunt.arhunt")
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        control = FileManager.default.temporaryDirectory.appendingPathComponent("film-control-\(UUID().uuidString).jsonl")
        try Data().write(to: control)
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-FisFilmRoom", "test"]
        app.launchEnvironment["FIS_FILM_CONTROL"] = control.path
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: control)
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: control.path + ".done"))
    }

    private func launch(seeded: Bool = false) {
        if seeded { app.launchEnvironment["UITEST_SEED_OPENED"] = courtyard.path }
        app.launch()
        XCTAssertTrue(app.navigationBars["Fís"].waitForExistence(timeout: 15))
    }

    private func snapshot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private var lines = 0

    /// Appends a control line and waits for the app to report it ran.
    private func drive(_ json: String, timeout: TimeInterval = 15) throws {
        lines += 1
        let handle = try FileHandle(forWritingTo: control)
        handle.seekToEndOfFile()
        handle.write(Data((json + "\n").utf8))
        try handle.close()
        let done = URL(fileURLWithPath: control.path + ".done")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let data = try? Data(contentsOf: done),
               let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["line"] as? Int == lines {
                XCTAssertNil(o["error"], "control line \(lines): \(o["error"] ?? "")")
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("control line \(lines) never reported done: \(json)")
    }

    /// Closes a half-height sheet the way a person does: drag it down.
    private func closeSheet(showing marker: XCUIElement) {
        for _ in 0..<2 where marker.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
                .press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
            _ = marker.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(marker.exists, "the sheet did not close")
    }

    private func text(containing s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    /// No camera prompt: film mode never starts an ARSession.
    private func assertNoSystemAlert() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "a system alert appeared: \(springboard.alerts.firstMatch.label)")
    }

    func testPlaceAtTheCrosshairAndScan() throws {
        launch()
        app.buttons["New experience"].tap()
        let alert = app.alerts["New experience"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.textFields["Title"].tap()
        alert.textFields["Title"].typeText("Film")
        alert.buttons["Create"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        XCTAssertTrue(text(containing: "Scan: weak").waitForExistence(timeout: 5), "tracking did not start")
        assertNoSystemAlert()

        app.buttons["Add element"].tap()
        app.buttons["Starter models"].tap()
        let watch = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pocket watch'")).firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout: 5))
        watch.tap()
        let place = app.buttons["Place at the crosshair"]
        XCTAssertTrue(place.waitForExistence(timeout: 20), "import review did not open")
        place.tap()
        XCTAssertTrue(place.waitForNonExistence(timeout: 10), "the model was not placed")
        XCTAssertFalse(text(containing: "AR is still starting").exists)
        snapshot("Pocket watch placed on the table")

        app.buttons["Elements"].tap()
        XCTAssertTrue(text(containing: "In view this session").waitForExistence(timeout: 5), "the watch is not in the scene")
        closeSheet(showing: text(containing: "In view this session"))

        // Three seconds of camera movement make the scan good.
        try drive(#"{"camera": {"spot": "overview", "seconds": 1.6}}"#)
        try drive(#"{"hold": true}"#)
        try drive(#"{"camera": {"spot": "table", "seconds": 1.6}}"#)
        XCTAssertTrue(text(containing: "Scan: good").waitForExistence(timeout: 5), "the scan did not become good")
        snapshot("Scan good after the camera moved")
        assertNoSystemAlert()

        // Saved in film mode, the scan brings the watch back when reopened.
        app.buttons["Save"].tap()
        XCTAssertTrue(text(containing: "Not anchored").waitForNonExistence(timeout: 10), "saving did not anchor the watch")
        app.buttons["Done"].tap()
        let row = app.buttons["Film"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not reopen")
        app.buttons["Elements"].tap()
        XCTAssertTrue(text(containing: "In view this session").waitForExistence(timeout: 5), "the saved scan did not restore the watch")
        snapshot("Watch restored from the saved scan")
    }

    func testTemplateMarkerIsFoundInAuthorMode() throws {
        launch()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Treasure Hunt'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        app.buttons["Elements"].tap()
        XCTAssertTrue(text(containing: "Not placed in this session").waitForExistence(timeout: 5))
        XCTAssertFalse(text(containing: "In view this session").exists, "placed before its marker was seen")
        closeSheet(showing: text(containing: "Not placed in this session"))

        try drive(#"{"camera": {"spot": "table-left", "seconds": 1.2}}"#)
        snapshot("First treasure marker in view")
        app.buttons["Elements"].tap()
        XCTAssertTrue(text(containing: "In view this session").waitForExistence(timeout: 5), "the marker's elements did not appear")
    }

    func testPlayerFindsAnObjectOnAMarker() throws {
        launch(seeded: true)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Courtyard Hunt'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        // The courtyard hunt uses places, so the player asks for location.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(app.buttons["About this experience"].waitForExistence(timeout: 20), "the player did not open")
        XCTAssertTrue(text(containing: "0 of").waitForExistence(timeout: 5))

        // Walking up to the heron's marker finds it: the camera comes within the
        // player's found distance once the marker places it.
        try drive(#"{"camera": {"spot": "table-right", "seconds": 1.2}}"#)
        XCTAssertTrue(text(containing: "1 of").waitForExistence(timeout: 10), "the heron was not found at its marker")
        snapshot("Heron found at its marker")
    }
}
#endif
