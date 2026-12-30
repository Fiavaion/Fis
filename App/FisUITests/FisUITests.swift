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

    /// The Success Metric's share path without AR: make an experience, export the
    /// .arhunt, save it to Files, and open that file in the player, as a second
    /// device would. A template stands in for placing elements by hand.
    func testExportedFileReopensFromFiles() {
        launch()
        let template = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Treasure Hunt'")).firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: 5), "no template list in the library")
        template.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 20), "author screen did not open")
        app.buttons["Share and export"].tap()
        app.buttons["Prepare the experience file"].tap()
        let share = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share' AND label ENDSWITH '.arhunt'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30), "the experience file was not made")
        share.tap()

        let saveToFiles = app.cells["Save to Files"]
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 10), "no share sheet")
        saveToFiles.tap()
        // The author screen has a Save button of its own; this is the Files sheet's.
        let save = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "no Files save sheet")
        snapshot("Saving the experience file to Files")
        save.tap()
        // A file left by an earlier run is replaced.
        let replace = app.buttons["Replace"]
        if replace.waitForExistence(timeout: 3) { replace.tap() }

        // Close the export sheet and go back to the library, then open the saved
        // file as a player would.
        let exportPanel = app.navigationBars["Share"]
        XCTAssertTrue(exportPanel.waitForExistence(timeout: 10))
        // A swipe can land while the share sheet is still closing; drag again if so.
        for _ in 0..<2 where exportPanel.exists {
            exportPanel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
            _ = exportPanel.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(exportPanel.exists, "the export sheet did not close")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Fís"].waitForExistence(timeout: 10))
        app.buttons["Open a file"].tap()
        // The picker opens on Recents; the file was saved at the top of On My iPhone.
        // Tap the Browse tab, not a Back button of the same name.
        let browse = app.buttons.matching(NSPredicate(format: "label == 'Browse' AND identifier != 'BackButton'")).firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout: 10), "no file picker")
        browse.tap()
        // Browse remembers the last folder; step back to On My iPhone (or iPad) from there.
        let onDevice = "label BEGINSWITH 'On My'"
        let back = app.buttons.matching(identifier: "BackButton").matching(NSPredicate(format: onDevice)).firstMatch
        let location = app.cells.matching(NSPredicate(format: onDevice)).firstMatch
        if back.waitForExistence(timeout: 3) { back.tap() } else if location.exists { location.tap() }
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'treasure-hunt'")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 15), "the saved file is not in Files")
        snapshot("Opening the saved file")
        file.tap()

        XCTAssertTrue(app.buttons["About this experience"].waitForExistence(timeout: 20), "the player did not open")
        snapshot("Player with the reopened file")
        // The hunt's four objects and three clues all came through the file.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '0 of 7'")).firstMatch.exists,
                      "the reopened file lost elements")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Treasure Hunt'")).count >= 3,
                      "the reopened file is not listed under Opened")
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
