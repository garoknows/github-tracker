import XCTest

/// The test-only launch switches (-sampleData, -sampleEmpty, -sampleKeychain, -diagnostics) exist in
/// Debug builds only. This test is built both ways:
/// - in the usual Debug test run it proves the switches work (so the Release check below can't pass
///   just because the switches are broken or misspelled here);
/// - in the Release test run (scheme TrackerForGitHubiOSRelease) it proves the very same launches
///   are ignored and the real app starts.
///
/// What a Release run can and can't tell apart on screen: `-diagnostics` and `-sampleData` show
/// something the real app never shows, so ignoring them is proved outright. `-sampleEmpty` shows
/// Welcome, which the real app also shows when nothing is saved, and `-sampleKeychain` only changes
/// where a test token would go; for those two the Release run proves only that the app starts.
/// All four are read by one piece of code that a Release build does not contain (`LaunchMode`).
@MainActor
final class ReleaseSwitchTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// The real app's first screen: Welcome when there are no favorites, otherwise the cards with their top bar.
    private func realAppIsShowing(_ app: XCUIApplication) -> Bool {
        let welcome = app.staticTexts["Welcome to Tracker for GitHub"]
        let bar = app.buttons["toolbar-settings"]
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            if welcome.exists || bar.exists { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    func testTheDiagnosticsSwitch() throws {
        let app = launch(["-diagnostics"])
        #if DEBUG
        XCTAssertTrue(app.staticTexts["diag-0"].waitForExistence(timeout: 30), "a Debug build should show the self-check screen")
        #else
        XCTAssertTrue(realAppIsShowing(app), "a Release build should start the real app")
        XCTAssertFalse(app.staticTexts["diag-0"].exists, "a Release build showed the test-only self-check screen")
        #endif
    }

    func testTheSampleSwitches() throws {
        for arguments in [["-sampleData"], ["-sampleData", "-sampleKeychain"]] {
            let app = launch(arguments)
            let madeUp = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "@mira-builds")).firstMatch
            #if DEBUG
            XCTAssertTrue(madeUp.waitForExistence(timeout: 30), "a Debug build should show the made-up people for \(arguments)")
            #else
            XCTAssertTrue(realAppIsShowing(app), "a Release build should start the real app for \(arguments)")
            XCTAssertFalse(madeUp.exists, "a Release build showed the made-up people for \(arguments)")
            #endif
            app.terminate()
        }
    }

    /// -sampleEmpty shows Welcome in Debug whatever is saved. A Release build ignores it; what it then
    /// shows depends on the saved favorites, so there only "the real app started" is checked.
    func testTheEmptySwitch() throws {
        let app = launch(["-sampleEmpty"])
        #if DEBUG
        XCTAssertTrue(app.staticTexts["Welcome to Tracker for GitHub"].waitForExistence(timeout: 30))
        #else
        XCTAssertTrue(realAppIsShowing(app))
        #endif
    }

    /// The app on the home screen is called "Tracker", carries the icon (the dark tile with green
    /// squares, not the blank placeholder) and has the app's bundle ID. Built and run both ways, so
    /// it holds for a Release build, which is what the App Store gets, exactly as for Debug.
    func testTheHomeScreenShowsTrackerWithItsIconAndBundleID() throws {
        let app = launch([])
        XCTAssertTrue(realAppIsShowing(app))
        // The app under test is the one with this bundle ID, in this build.
        XCTAssertEqual(XCUIApplication(bundleIdentifier: "io.github.garoknows.tracker").state, .runningForeground,
                       "the app under test does not have the bundle ID io.github.garoknows.tracker")
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Everything on the home screen that is named "Tracker": the app's icon, and also any Tracker
        // widget somebody added (widgets carry the app's name; with three widgets on the simulator
        // the first match was a widget on another page, with no frame: Dec 9, 2026). The app's icon
        // is the one that is on screen and icon-sized.
        let named = home.icons.matching(identifier: "Tracker")
        func appIcon() -> XCUIElement? {
            (0..<named.count).map { named.element(boundBy: $0) }.first {
                $0.exists && $0.isHittable && $0.frame.width > 20 && $0.frame.width < 140 && $0.frame.height < 160
            }
        }
        func seen() -> String {
            (0..<named.count).map { named.element(boundBy: $0) }
                .map { "\(Int($0.frame.width))x\(Int($0.frame.height))\($0.isHittable ? " on screen" : "")" }.joined(separator: ", ")
        }
        // Let the home screen settle, then look on each page in turn (never as far as the App Library,
        // whose small icons can't be pictured one by one).
        Thread.sleep(forTimeInterval: 1.5)
        var looked = ["start: \(seen())"]
        for page in 1...3 where appIcon() == nil {
            home.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
            looked.append("after swipe \(page): \(seen())")
        }
        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try (looked.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("home-screen-tracker-items-\(Pictures.device).txt"), atomically: true, encoding: .utf8)
        let icon = try XCTUnwrap(appIcon(), "no app icon named Tracker on a home screen page. Things named Tracker, page by page: \(looked)")
        try Pictures.save("30-home-screen")
        let picture = icon.screenshot()
        try Pictures.write(picture.pngRepresentation, name: "31-home-screen-icon")
        let counts = try Pictures.colorCounts(picture.image)
        XCTAssertGreaterThan(counts.green, counts.total / 20, "the icon has no green squares: \(counts)")
        XCTAssertGreaterThan(counts.dark, counts.total / 5, "the icon has no dark tile: \(counts)")
    }

    /// Which way this test bundle was built, written next to the pictures so a log can show both ran.
    func testWhichBuildThisIs() throws {
        #if DEBUG
        let kind = "Debug"
        #else
        let kind = "Release"
        #endif
        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "The switch tests ran against a \(kind) build.\n".write(to: folder.appendingPathComponent("switch-tests-\(kind).txt"), atomically: true, encoding: .utf8)
    }
}
