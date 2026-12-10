import StoreKitTest
import XCTest

/// The tip jar in Settings, on the running app. Nothing here can charge anybody: one test uses the
/// app's made-up tips, the other Apple's local StoreKit test file (`iOS/StoreKit/Tips.storekit`),
/// which never talks to the App Store.
@MainActor
final class TipJarUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func openSettings(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 30))
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        return app
    }

    /// Scrolls Settings until this element can be tapped.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    func testThreeTipsAndAThankYou() throws {
        let app = openSettings(["-sampleData"])
        let small = app.buttons["tip-small"]
        reveal(small, in: app)
        XCTAssertTrue(small.waitForExistence(timeout: 10), "no Tip Jar in Settings")
        XCTAssertTrue(app.buttons["tip-medium"].exists && app.buttons["tip-large"].exists)
        XCTAssertTrue(small.label.contains("$1.93"), "the tip's price is not on its button: \(small.label)")
        XCTAssertFalse(app.staticTexts["tip-message"].exists)
        try Pictures.save("70-tip-jar")
        small.tap()
        let thanks = app.staticTexts["tip-message"]
        reveal(thanks, in: app)
        XCTAssertTrue(thanks.waitForExistence(timeout: 10))
        XCTAssertEqual(thanks.label, "Thank you! That means a lot.")
        try Pictures.save("71-tip-thanked")
        // Closed and opened again, Settings no longer shows the old thank-you.
        app.buttons["settings-done"].tap()
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        reveal(app.buttons["tip-small"], in: app)
        XCTAssertTrue(app.buttons["tip-small"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["tip-message"].exists, "an old thank-you is still shown")
    }

    /// The real purchase code (Apple's StoreKit) against the local test file: the three tips load
    /// with the file's names and prices, a purchase goes through, and the thank-you appears only then.
    func testARealStoreKitPurchaseAgainstTheLocalTestFile() throws {
        let session = try SKTestSession(configurationFileNamed: "Tips")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        let app = openSettings(["-sampleData", "-storeKitTips"])
        let medium = app.buttons["tip-medium"]
        reveal(medium, in: app)
        XCTAssertTrue(medium.waitForExistence(timeout: 20), "the tips from the local StoreKit file did not load")
        XCTAssertTrue(medium.label.contains("Generous Tip") && medium.label.contains("4.87"), "unexpected tip: \(medium.label)")
        XCTAssertTrue(app.buttons["tip-small"].exists && app.buttons["tip-large"].exists)
        XCTAssertEqual(session.allTransactions().count, 0)
        medium.tap()
        let thanks = app.staticTexts["tip-message"]
        reveal(thanks, in: app)
        XCTAssertTrue(thanks.waitForExistence(timeout: 20), "no thank-you after the test purchase")
        XCTAssertEqual(thanks.label, "Thank you! That means a lot.")
        let transactions = session.allTransactions()
        XCTAssertEqual(transactions.count, 1, "the local StoreKit session should hold exactly one purchase")
        XCTAssertEqual(transactions.first?.productIdentifier, "io.github.garoknows.tracker.tip.medium")
        try Pictures.save("72-tip-storekit-thanked")
        session.clearTransactions()
    }
}
