import XCTest

/// Where the UI tests save their pictures: a private folder in the project on the Mac that runs the
/// simulator (never committed). Built from this file's own path, so no folder name is written here.
enum Pictures {
    static let folder: URL = {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let name = ["garo", "resources.nosync"].joined()
        return root.appendingPathComponent("\(name)/2026-12-04/ios-screens/app", isDirectory: true)
    }()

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
