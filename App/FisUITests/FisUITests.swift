import XCTest

final class FisUITests: XCTestCase {
    private var app: XCUIApplication!

    /// Unpacked sample bundle in the repo, read directly by the simulator app.
    private var sampleURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Samples/courtyard-hunt.arhunt")
    }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset"]
    }

    private func launch(seeded: Bool = false) {
        if seeded { app.launchEnvironment["UITEST_SEED_OPENED"] = sampleURL.path }
        app.launch()
        XCTAssertTrue(app.navigationBars["Fís"].waitForExistence(timeout: 15))
    }

    /// Kept with the test results, so a reviewer can see the screen.
    private func snapshot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func createExperience(titled title: String) {
        app.buttons["New experience"].tap()
        let alert = app.alerts["New experience"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let field = alert.textFields["Title"]
        field.tap()
        field.typeText(title)
        alert.buttons["Create"].tap()
    }

    func testLaunchShowsEmptyLibrary() {
        launch()
        XCTAssertTrue(app.buttons["Make your first experience"].exists)
        XCTAssertTrue(app.buttons["Studio briefs"].exists)
    }

    func testStudioBriefsListOpens() {
        launch()
        app.buttons["Studio briefs"].tap()
        XCTAssertTrue(app.navigationBars["Studio briefs"].waitForExistence(timeout: 5))
        // The discipline picker plus at least one brief.
        XCTAssertGreaterThan(app.cells.count, 1)
    }

    func testCreateAndDeleteExperience() {
        launch()
        createExperience(titled: "UITest Hunt")
        // Creating opens the author screen; come back to the library.
        let back = app.buttons["Done"]
        XCTAssertTrue(back.waitForExistence(timeout: 20), "author screen did not open")
        back.tap()
        let row = app.buttons["UITest Hunt"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Make your first experience"].exists)
        row.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        // Deleting asks first.
        let confirm = app.sheets.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "no delete confirmation")
        confirm.tap()
        XCTAssertTrue(app.buttons["Make your first experience"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
    }

    /// The author screen's panels open without AR (the simulator has none).
    func testSceneListShowsSpaces() {
        launch()
        createExperience(titled: "Panels")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        app.buttons["Elements"].tap()
        XCTAssertTrue(app.buttons["Scan another space"].waitForExistence(timeout: 5), "no Spaces section in the scene list")
        XCTAssertTrue(app.staticTexts["Space 1"].exists)
    }

    func testExportPanelOpens() {
        launch()
        createExperience(titled: "Export")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        app.buttons["Share and export"].tap()
        XCTAssertTrue(app.buttons["Prepare the experience file"].waitForExistence(timeout: 5))
    }

    func testStartFromTemplateMakesAnEditableCopy() {
        launch()
        let template = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Treasure Hunt'")).firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: 5), "no template list in the library")
        snapshot("Library with templates")
        template.tap()
        let back = app.buttons["Done"]
        XCTAssertTrue(back.waitForExistence(timeout: 20), "author screen did not open")
        back.tap()
        // The copy is in My experiences, and the template is still offered.
        XCTAssertTrue(app.navigationBars["Fís"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Make your first experience"].exists, "no copy in My experiences")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Treasure Hunt'")).count, 2)
    }

    /// The simulator has no AR, so the model can't be placed; reaching the
    /// review with its name filled in is the check, then it is discarded.
    func testStarterModelOpensImportReview() {
        launch()
        createExperience(titled: "Starter")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        app.buttons["Add element"].tap()
        let menuItem = app.buttons["Starter models"]
        XCTAssertTrue(menuItem.waitForExistence(timeout: 5))
        menuItem.tap()
        let watch = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pocket watch'")).firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout: 5), "starter model list did not open")
        snapshot("Starter models")
        watch.tap()
        XCTAssertTrue(app.buttons["Place at the crosshair"].waitForExistence(timeout: 20), "import review did not open")
        XCTAssertEqual(app.textFields["Name"].value as? String, "Pocket watch")
        snapshot("Import review of a starter model")
        XCTAssertFalse(app.staticTexts["Before you place it"].exists, "a starter model should import without warnings")
        app.buttons["Discard"].tap()
        XCTAssertFalse(app.buttons["Place at the crosshair"].waitForExistence(timeout: 3))
    }

    func testSeededBundleAppearsAndCanBeRemixed() {
        launch(seeded: true)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Courtyard Hunt'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Remix a copy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Delete"].exists)
        app.buttons["Remix a copy"].tap()
        let back = app.buttons["Done"]
        XCTAssertTrue(back.waitForExistence(timeout: 20), "author screen did not open")
        back.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Courtyard Hunt (remix)'")).firstMatch
            .waitForExistence(timeout: 5))
    }
}
