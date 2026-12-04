import XCTest

/// Where the UI tests save their pictures: `build/ios-pictures/app` in the project folder on the Mac
/// that runs the simulator. `build/` is ignored by git; CI uploads the folder so the pictures can be seen.
@MainActor
enum Pictures {
    static let folder: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/ios-pictures/app", isDirectory: true)

    /// "iphone" or "ipad", so both devices' pictures can sit in one folder.
    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }

    /// Saves what is on the simulator's screen right now.
    static func save(_ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: folder.appendingPathComponent("\(device)-\(name).png"))
    }
}
