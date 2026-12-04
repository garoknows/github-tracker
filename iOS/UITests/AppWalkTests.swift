import XCTest

/// Walks the real app in the simulator, filled with made-up people and no network (the app's
/// `-sampleEmpty` and `-sampleData` launch arguments), and saves a picture of each step.
@MainActor
final class AppWalkTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.appearance = .light
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.appearance = .light
    }

    private func launch(_ argument: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [argument]
        app.launch()
        return app
    }

    /// Text that contains these words, wherever it is on screen.
    private func text(_ app: XCUIApplication, containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// Swipes sideways across the lower part of the screen, below the year graph (which scrolls sideways itself).
    private func swipe(_ app: XCUIApplication, toNext: Bool) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: toNext ? 0.85 : 0.15, dy: 0.72))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: toNext ? 0.15 : 0.85, dy: 0.72))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    func testWelcomeAddCardSwipeSettings() throws {
        let app = launch("-sampleEmpty")

        // 1. Welcome.
        XCTAssertTrue(app.staticTexts["Welcome to Tracker for GitHub"].waitForExistence(timeout: 30))
        try Pictures.save("01-welcome")

        // 2. A name nobody has: the Mac app's words under the field.
        let field = app.textFields["add-field"]
        field.tap()
        field.typeText("not a name!")
        app.buttons["add-button"].tap()
        XCTAssertTrue(text(app, containing: "isn't a valid GitHub username").waitForExistence(timeout: 10))
        try Pictures.save("02-welcome-error")

        // 3. Add the first person: the card appears.
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "not a name!".count) + "mira-builds")
        app.buttons["add-button"].tap()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "contributions in the last year").waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "@mira-builds").exists)
        try Pictures.save("03-card")

        // 4. Add a second person from the top bar.
        app.buttons["toolbar-add"].tap()
        let sheetField = app.textFields["add-field"]
        XCTAssertTrue(sheetField.waitForExistence(timeout: 10))
        sheetField.tap()
        sheetField.typeText("nightshift-dev")
        try Pictures.save("04-add-sheet")
        app.buttons["add-button"].tap()
        XCTAssertTrue(text(app, containing: "@nightshift-dev").waitForExistence(timeout: 10))
        try Pictures.save("05-second-card")

        // 5. Swipe back to the first person, and forward again.
        swipe(app, toNext: false)
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 10))
        try Pictures.save("06-swiped-back")
        swipe(app, toNext: true)
        XCTAssertTrue(text(app, containing: "@nightshift-dev").waitForExistence(timeout: 10))

        // 6. Settings.
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "GitHub Token (Optional)").exists)
        try Pictures.save("07-settings")
        app.swipeUp()
        XCTAssertTrue(text(app, containing: "Not affiliated with or endorsed by GitHub, Inc.").waitForExistence(timeout: 10))
        try Pictures.save("08-settings-about")
        app.buttons["settings-done"].tap()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 10))
    }

    /// Settings, Appearance: picks System, Light or Dark and closes Settings again.
    private func choose(appearance name: String, in app: XCUIApplication) {
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        let choice = app.segmentedControls.buttons[name]
        for _ in 0..<4 where !choice.isHittable { app.swipeUp() }
        XCTAssertTrue(choice.waitForExistence(timeout: 10), "no \(name) choice under Appearance")
        choice.tap()
        app.buttons["settings-done"].tap()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 10))
        // The switch between light and dark takes a moment.
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// A new install is dark even on a device set to light, and Settings still offers the other two.
    func testANewInstallIsDarkAndSettingsChangesIt() throws {
        XCUIDevice.shared.appearance = .light
        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(try Pictures.screenIsDark(), "a new install should start in Dark")
        try Pictures.save("20-new-install-dark")

        choose(appearance: "Light", in: app)
        XCTAssertFalse(try Pictures.screenIsDark(), "Light was chosen in Settings")
        try Pictures.save("21-chosen-light")

        // System follows the device: light now, dark when the device turns dark.
        choose(appearance: "System", in: app)
        XCTAssertFalse(try Pictures.screenIsDark(), "System on a light device")
        XCUIDevice.shared.appearance = .dark
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(try Pictures.screenIsDark(), "System on a dark device")

        choose(appearance: "Dark", in: app)
        XCUIDevice.shared.appearance = .light
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(try Pictures.screenIsDark(), "Dark was chosen in Settings")
    }

    /// The app's icon on the home screen: there is one, and it is the dark tile with green squares,
    /// not the blank placeholder a build without an icon set gets.
    func testTheHomeScreenShowsTheAppIcon() throws {
        let app = launch("-sampleData")
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 30))
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = home.icons["Tracker"].firstMatch
        // Let the home screen settle, then look on each page in turn (never as far as the App Library,
        // whose small icons can't be pictured one by one).
        Thread.sleep(forTimeInterval: 1.5)
        var where_ = ["start: exists \(icon.exists) frame \(icon.exists ? icon.frame : .zero)"]
        for page in 1...3 where !(icon.exists && !icon.frame.isEmpty && icon.isHittable) {
            home.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
            where_.append("after swipe \(page): exists \(icon.exists) frame \(icon.exists ? icon.frame : .zero)")
        }
        XCTAssertTrue(icon.exists && !icon.frame.isEmpty, "no Tracker icon found on a home screen page: \(where_)")
        try Pictures.save("30-home-screen")
        let picture = icon.screenshot()
        try Pictures.write(picture.pngRepresentation, name: "31-home-screen-icon")
        let counts = try Pictures.colorCounts(picture.image)
        XCTAssertGreaterThan(counts.green, counts.total / 20, "the icon has no green squares: \(counts)")
        XCTAssertGreaterThan(counts.dark, counts.total / 5, "the icon has no dark tile: \(counts)")
    }

    /// The card with three favorites: light, dark, scrolled down, and on its side.
    func testCardsInLightDarkAndLandscape() throws {
        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        // The app starts in Dark; "System" lets the device's own setting decide for these pictures.
        choose(appearance: "System", in: app)
        try Pictures.save("10-card-light")

        app.swipeUp()
        try Pictures.save("11-card-scrolled-light")
        app.swipeDown()

        XCUIDevice.shared.appearance = .dark
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 10))
        try Pictures.save("12-card-dark")
        app.swipeUp()
        try Pictures.save("13-card-scrolled-dark")
        app.swipeDown()

        swipe(app, toNext: true)
        XCTAssertTrue(text(app, containing: "@nightshift-dev").waitForExistence(timeout: 10))
        try Pictures.save("14-second-card-dark")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(text(app, containing: "@nightshift-dev").waitForExistence(timeout: 10))
        try Pictures.save("15-landscape-dark")
        XCUIDevice.shared.appearance = .light
        // The switch from dark takes a moment; an earlier picture here still showed dark.
        Thread.sleep(forTimeInterval: 1.5)
        try Pictures.save("16-landscape-light")
    }
}
