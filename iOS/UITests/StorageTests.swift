import XCTest

/// What the running app may store, measured in the simulator: the App Group it shares with its
/// widget, the Keychain, and that a saved token is found nowhere on disk outside the Keychain.
@MainActor
final class StorageTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.appearance = .light
    }

    /// A made-up token: it matches no real token format, and no service would accept it.
    static let madeUpToken = "zz-ui-test-7391-not-a-real-token"

    /// The simulator device's own `data` folder on the Mac. The test runner lives inside it, at
    /// `data/Containers/Data/Application/<id>`, so it is found by walking up from the runner's home.
    static var deviceData: URL {
        var url = URL(fileURLWithPath: NSHomeDirectory())
        while url.pathComponents.count > 1, url.lastPathComponent != "data" { url.deleteLastPathComponent() }
        return url
    }

    /// Every file under these folders that holds the bytes, as paths relative to the device's data folder.
    /// Covers every app's own data container, every App Group folder, and the device's settings,
    /// caches and logs. Not the installed programs themselves (`Containers/Bundle`): this test's own program
    /// file holds the made-up token as text, and programs are not where an app saves anything.
    static func files(containing needle: String) -> [String] {
        let data = deviceData
        let bytes = Data(needle.utf8)
        // The same text as UTF-16, which some settings files use.
        let wide = needle.data(using: .utf16LittleEndian) ?? Data()
        var hits: [String] = []
        var scanned = 0
        for folder in ["Containers/Data", "Containers/Shared", "Library/Preferences", "Library/Caches", "Library/Logs", "Library/Application Support", "tmp"] {
            let root = data.appendingPathComponent(folder)
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { continue }
            for case let file as URL in walker {
                guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), values.isRegularFile == true,
                      (values.fileSize ?? 0) < 30_000_000, let content = try? Data(contentsOf: file, options: .mappedIfSafe) else { continue }
                scanned += 1
                if content.range(of: bytes) != nil || (!wide.isEmpty && content.range(of: wide) != nil) {
                    hits.append(String(file.path.dropFirst(data.path.count)))
                }
            }
        }
        lastScanCount = scanned
        return hits
    }
    static var lastScanCount = 0

    /// Removes the per-launch settings files that earlier builds' sample mode left in app containers.
    /// Only files with that exact naming; returns how many.
    static func removeLeftoverSampleSettings() -> Int {
        let apps = deviceData.appendingPathComponent("Containers/Data/Application")
        var removed = 0
        for app in (try? FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)) ?? [] {
            let prefs = app.appendingPathComponent("Library/Preferences")
            for file in (try? FileManager.default.contentsOfDirectory(at: prefs, includingPropertiesForKeys: nil)) ?? []
            where file.lastPathComponent.hasPrefix("TrackerSampleMode-") && file.pathExtension == "plist" {
                if (try? FileManager.default.removeItem(at: file)) != nil { removed += 1 }
            }
        }
        return removed
    }

    private func write(_ lines: [String], to name: String) throws {
        let folder = Pictures.folder.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try lines.joined(separator: "\n").appending("\n").write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    /// Reads the app's own diagnostics screen and saves its lines, so the handoff can say what the
    /// simulator really allowed. It only fails if the screen doesn't appear: the answers are a
    /// measurement, and a "refused" is a result, not a bug.
    func testWhatTheSimulatorLetsTheAppStore() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostics"]
        app.launch()
        XCTAssertTrue(app.staticTexts["diag-6"].waitForExistence(timeout: 30))
        var lines: [String] = []
        for i in 0...6 { lines.append(app.staticTexts["diag-\(i)"].label) }
        try write(lines, to: "diagnostics-\(Pictures.device).txt")
        try Pictures.save("20-diagnostics")
        XCTAssertTrue(lines[0].contains("group.io.github.garoknows.tracker"), "the App Group name didn't reach Info.plist")
    }

    /// Saves a made-up token through the real Settings screen into the real Keychain, then looks for
    /// its text in every file of the simulator device: the apps' containers, the App Group folders,
    /// the settings and the caches. It must be nowhere. Then removes it again.
    func testASavedTokenIsOnlyInTheKeychain() throws {
        let token = Self.madeUpToken

        // The search itself must be able to find things (a search that finds nothing proves nothing).
        let canary = "zz-canary-\(UUID().uuidString)"
        let canaryFile = FileManager.default.temporaryDirectory.appendingPathComponent("canary.txt")
        try canary.write(to: canaryFile, atomically: true, encoding: .utf8)
        XCTAssertEqual(Self.files(containing: canary).count, 1, "the file search can't find a planted text")
        XCTAssertGreaterThan(Self.lastScanCount, 20, "the file search looked at almost nothing")
        try FileManager.default.removeItem(at: canaryFile)

        // Earlier builds of the app left one throwaway settings file per test launch behind
        // ("TrackerSampleMode-<id>.plist"); one of them holds the token from a deliberately broken run.
        // Clear those leftovers, so the search only sees what this run writes.
        let cleared = Self.removeLeftoverSampleSettings()

        let app = XCUIApplication()
        app.launchArguments = ["-sampleData", "-sampleKeychain"]
        app.launch()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 30))
        app.buttons["toolbar-settings"].tap()

        let field = app.secureTextFields["token-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Start clean if an earlier run was interrupted.
        if app.buttons["token-remove"].exists { app.buttons["token-remove"].tap() }
        field.tap()
        field.typeText(token)
        app.buttons["token-save"].tap()

        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Saved in your Keychain")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 15), "the token was not saved")
        XCTAssertTrue(app.buttons["token-remove"].waitForExistence(timeout: 5))
        try Pictures.save("21-token-saved")

        // Settings files are written a moment later; give them time before searching.
        Thread.sleep(forTimeInterval: 4)
        let found = Self.files(containing: token)
        try write(["leftover settings files from earlier test builds removed first: \(cleared)",
                   "files searched: \(Self.lastScanCount)", "files holding the token text: \(found.count)"] + found,
                  to: "token-search-\(Pictures.device).txt")
        XCTAssertEqual(found, [], "the token's text is in files outside the Keychain")

        // The app still has it after a restart (so it really is in the Keychain, not only in memory).
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["toolbar-settings"].waitForExistence(timeout: 30))
        app.buttons["toolbar-settings"].tap()
        XCTAssertTrue(app.buttons["token-remove"].waitForExistence(timeout: 10), "after a restart the app no longer has the token")

        app.buttons["token-remove"].tap()
        let removed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Token removed from your Keychain")).firstMatch
        XCTAssertTrue(removed.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["token-remove"].exists)
        try Pictures.save("22-token-removed")
    }
}
