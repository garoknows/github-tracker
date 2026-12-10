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
        // Settings is several screens long (it grew by the Tip Jar): scroll until the last line shows.
        // (One swipe used to be enough; on Dec 9, 2026 this step failed on the iPad for that reason.)
        let about = text(app, containing: "Not affiliated with or endorsed by GitHub, Inc.")
        for _ in 0..<8 where !(about.exists && about.isHittable) { app.swipeUp() }
        XCTAssertTrue(about.waitForExistence(timeout: 10))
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

    /// Waits up to 10 seconds for the screen to turn dark (or light): a device's own switch takes
    /// longer on some simulators than on others (1.5 s was enough on an iPhone, not on an iPad).
    private func screenBecomes(dark: Bool) throws -> Bool {
        for _ in 0..<20 {
            if try Pictures.screenIsDark() == dark { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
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
        XCTAssertTrue(try screenBecomes(dark: false), "Light was chosen in Settings")
        try Pictures.save("21-chosen-light")

        choose(appearance: "Dark", in: app)
        // The device is light all along; give a wrong switch time to show, then check the app stayed dark.
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(try Pictures.screenIsDark(), "Dark was chosen in Settings")
    }

    /// Whether this simulator passes its own light or dark switch on to apps at all, asked of a
    /// known-good app (Apple's Settings) instead of ours. The reason for asking: on GitHub's runners
    /// (iOS 26.5 simulator) this app's pictures taken with the device set to dark were byte for byte
    /// the light ones, already before the app had an Appearance default of its own. This tells a
    /// simulator that doesn't switch from an app that doesn't follow.
    private func deviceSwitchReachesApps() throws -> Bool {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        XCUIDevice.shared.appearance = .light
        guard try screenBecomes(dark: false) else { settings.terminate(); return false }
        XCUIDevice.shared.appearance = .dark
        let reached = try screenBecomes(dark: true)
        XCUIDevice.shared.appearance = .light
        _ = try screenBecomes(dark: false)
        settings.terminate()
        return reached
    }

    /// "System" follows the device: light on a light device, dark when the device turns dark, also
    /// after Light had been chosen before. Skipped, by name, where the simulator itself doesn't pass
    /// its switch on to any app.
    func testSystemFollowsTheDevice() throws {
        let works = try deviceSwitchReachesApps()
        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "Does this simulator pass its light or dark switch on to apps (asked of the Settings app)? \(works ? "yes" : "no")\n"
            .write(to: folder.appendingPathComponent("device-appearance-switch-\(Pictures.device).txt"), atomically: true, encoding: .utf8)
        try XCTSkipUnless(works, "This simulator does not pass its light or dark switch on to apps (Apple's Settings app stayed light), so System can't be checked here.")

        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        choose(appearance: "Light", in: app)
        XCTAssertTrue(try screenBecomes(dark: false), "Light was chosen in Settings")
        choose(appearance: "System", in: app)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(try screenBecomes(dark: false), "System on a light device")
        XCUIDevice.shared.appearance = .dark
        XCTAssertTrue(try screenBecomes(dark: true), "System on a dark device")
        try Pictures.save("22-system-on-a-dark-device")
        XCUIDevice.shared.appearance = .light
        XCTAssertTrue(try screenBecomes(dark: false), "System back on a light device")
    }

    /// iPhone: the whole card is on the first screen without scrolling, down to the chart and its
    /// labels (they were cut off at the page dots). Measured on the running app: the chart's bottom
    /// edge against the bottom of the card's own area. An iPad has room to spare and its own layout.
    func testTheWholeCardFitsTheFirstScreenOnIPhone() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        let page = app.descendants(matching: .any).matching(identifier: "card-mira-builds").firstMatch
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Activity overview:")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10) && chart.waitForExistence(timeout: 10), "the card or its chart was not found")
        let (pageFrame, chartFrame) = (page.frame, chart.frame)
        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "screen \(app.frame.width) x \(app.frame.height); the card's area: top \(pageFrame.minY), height \(pageFrame.height); the chart: top \(chartFrame.minY), bottom \(chartFrame.maxY), height \(chartFrame.height)\n"
            .write(to: folder.appendingPathComponent("card-fit-\(Pictures.device).txt"), atomically: true, encoding: .utf8)
        try Pictures.save("50-card-first-screen")
        XCTAssertGreaterThan(pageFrame.height, 400)
        XCTAssertGreaterThanOrEqual(chartFrame.height, 110, "the chart is squeezed to \(chartFrame.height) pt")
        XCTAssertLessThanOrEqual(chartFrame.maxY, pageFrame.maxY + 1,
                                 "the chart ends at \(chartFrame.maxY) pt but the card's area ends at \(pageFrame.maxY) pt: it is cut off")
        // The second person's chart is a note in a box ("turned off on this profile"): that fits too.
        swipe(app, toNext: true)
        XCTAssertTrue(text(app, containing: "@nightshift-dev").waitForExistence(timeout: 10))
        let note = text(app, containing: "Activity overview is turned off")
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        let second = app.descendants(matching: .any).matching(identifier: "card-nightshift-dev").firstMatch
        XCTAssertLessThanOrEqual(note.frame.maxY, second.frame.maxY + 1, "the note under the tiles is cut off")
        try Pictures.save("51-second-card-first-screen")
    }

    /// Larger text from iOS Settings, on the running app: started with one of the accessibility text
    /// sizes, the card's text is really larger than at the default size, and the screen still works.
    func testLargerTextFromSettingsEnlargesTheCard() throws {
        // iPhone only: the iPad's card is drawn at 120% to 180% of its design already and does not
        // follow the text size setting (said so in the handoff).
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The iPad's card does not follow the text size setting.")
        func hintHeight(_ arguments: [String]) throws -> CGFloat {
            let app = XCUIApplication()
            app.launchArguments = arguments
            app.launch()
            XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
            let heading = text(app, containing: "contributions in the last year")
            XCTAssertTrue(heading.waitForExistence(timeout: 10))
            let height = heading.frame.height
            if arguments.count > 1 { try Pictures.save("60-larger-text-card") }
            app.terminate()
            return height
        }
        let usual = try hintHeight(["-sampleData"])
        let larger = try hintHeight(["-sampleData", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertGreaterThan(usual, 10)
        XCTAssertGreaterThan(larger, usual * 1.25, "the heading is \(larger) pt tall at a large text size and \(usual) pt at the default: it did not grow")

        // And the app is usable at that size: Settings opens, its rows are there.
        let app = XCUIApplication()
        app.launchArguments = ["-sampleData", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 30))
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        try Pictures.save("61-larger-text-settings")
        XCTAssertTrue(app.buttons["settings-done"].isHittable)
        app.buttons["settings-done"].tap()
    }

    /// VoiceOver: Apple's own accessibility audit on the three main screens. It looks for things a
    /// VoiceOver user can't use: elements without a description, things that look like buttons but
    /// aren't reachable, wrong traits, and targets too small to hit. Every finding is written to a
    /// file next to the pictures, by screen.
    func testVoiceOverAuditOfTheMainScreens() throws {
        var findings: [String] = []
        var daySquares = 0
        func audit(_ app: XCUIApplication, _ screen: String) throws {
            // Not asked for: "element detection", which reports text that is drawn but is no element of
            // its own. Here that is the graph's month and weekday names and the chart's four names (7
            // findings when it was on): they are drawn on purpose, and VoiceOver gets them another
            // way (each square reads its date and count; the chart reads its four percentages).
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion]) { issue in
                let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' id '\($0.identifier)'" } ?? "no element"
                // One known exception, counted and written down: on the iPad's card each day of the
                // graph is its own VoiceOver element ("Dec 11, 7 contributions"), and a day's square is
                // smaller than a finger. That is what a contribution graph is; VoiceOver users move
                // through the days by swiping, not by hitting a square.
                if issue.auditType == .hitRegion, let label = issue.element?.label,
                   label.range(of: #"^[A-Z][a-z]{2} \d{1,2}, (no contributions|[\d,]+ contributions?)"#, options: .regularExpression) != nil {
                    daySquares += 1
                    return true
                }
                findings.append("\(screen): \(issue.compactDescription) [\(element)]")
                return true // collected here; judged together below
            }
        }
        let empty = launch("-sampleEmpty")
        XCTAssertTrue(empty.staticTexts["Welcome to Tracker for GitHub"].waitForExistence(timeout: 30))
        try audit(empty, "Welcome")
        empty.terminate()

        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        try audit(app, "Card")
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        try audit(app, "Settings")
        app.buttons["settings-done"].tap()
        app.buttons["toolbar-add"].tap()
        XCTAssertTrue(app.textFields["add-field"].waitForExistence(timeout: 10))
        try audit(app, "Add a Person")

        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try (["VoiceOver audit, \(Pictures.device): \(findings.count) findings; \(daySquares) day squares smaller than a finger (expected on the iPad's card, not counted)"] + findings).joined(separator: "\n").appending("\n")
            .write(to: folder.appendingPathComponent("voiceover-audit-\(Pictures.device).txt"), atomically: true, encoding: .utf8)
        XCTAssertEqual(findings, [], "the accessibility audit found problems")

        // The page dots are one control for VoiceOver, of a finger's size, and it says who is shown.
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        let dots = app.descendants(matching: .any).matching(identifier: "page-dots").firstMatch
        XCTAssertTrue(dots.waitForExistence(timeout: 10))
        XCTAssertEqual(dots.label, "Favorite 1 of 3")
        // Its size is judged by the audit above ("hit area too small"), which is the system's own
        // measure. A height check of mine here failed on iOS 26 while the audit passed: it had found
        // the hidden dots, not the element VoiceOver uses.
        // (A VoiceOver swipe up or down on it moves between people. A UI test can't make that gesture:
        // its "adjust" works on sliders only, tried Dec 9, 2026. So the gesture itself is not tested.)
    }

    /// iPad: the "Recent Activity" panel is on screen, under the card upright and beside it on its
    /// side. An iPhone has no panel.
    func testRecentActivityPanelOnIPadOnly() throws {
        let app = launch("-sampleData")
        XCTAssertTrue(text(app, containing: "@mira-builds").waitForExistence(timeout: 30))
        let title = app.staticTexts["Recent Activity"]
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            XCTAssertFalse(title.exists, "the iPhone layout should have no Recent Activity panel")
            return
        }
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "Created 37 commits in 3 repositories").exists)
        // The month before arrives a moment later (in the real app, from one more download).
        XCTAssertTrue(text(app, containing: "Created 58 commits in 2 repositories").waitForExistence(timeout: 10))
        try Pictures.save("40-recent-activity-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        // The turn is animated; the picture waits for it, the checks above do not depend on it.
        Thread.sleep(forTimeInterval: 2)
        try Pictures.save("41-recent-activity-landscape")
        XCUIDevice.shared.appearance = .light
        choose(appearance: "Light", in: app)
        try Pictures.save("42-recent-activity-landscape-light")
        // The third made-up person has a quiet month.
        swipe(app, toNext: true)
        swipe(app, toNext: true)
        XCTAssertTrue(text(app, containing: "No public activity in").waitForExistence(timeout: 10))
        try Pictures.save("43-recent-activity-quiet-month")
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
