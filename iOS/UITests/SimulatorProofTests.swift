import XCTest

/// Where the UI tests save their pictures: `build/ios-pictures/app` in the project folder on the Mac
/// that runs the simulator. `build/` is ignored by git; CI uploads the folder so the pictures can be seen.
enum Pictures {
    static let folder: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/ios-pictures/app", isDirectory: true)

    @MainActor
    static func save(_ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: folder.appendingPathComponent("\(name).png"))
    }
}

@MainActor
final class SimulatorProofTests: XCTestCase {
    func testTheAppLaunchesAndAPictureReachesTheMac() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["proof-label"].waitForExistence(timeout: 20))
        try Pictures.save("proof-\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")")
    }
}
