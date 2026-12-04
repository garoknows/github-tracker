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

    /// True when what is on the simulator's screen right now is mostly dark (a dark background),
    /// read from the pixels of a screenshot.
    static func screenIsDark() throws -> Bool {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let w = 32, h = 32
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = 0
        for i in stride(from: 0, to: pixels.count, by: 4) { sum += Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2]) }
        return Double(sum) / Double(w * h * 3) < 110
    }

    /// Saves a picture under the usual name.
    static func write(_ png: Data, name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent("\(device)-\(name).png"))
    }

    /// How many of a picture's sample points are clearly green, and how many are dark.
    static func colorCounts(_ image: UIImage) throws -> (green: Int, dark: Int, total: Int) {
        guard let cg = image.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let w = 48, h = 48
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var green = 0, dark = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            if g > 80, g > r + 30, g > b + 30 { green += 1 }
            if r + g + b < 150 { dark += 1 }
        }
        return (green, dark, w * h)
    }

    /// Saves what is on the simulator's screen right now.
    static func save(_ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: folder.appendingPathComponent("\(device)-\(name).png"))
    }
}
