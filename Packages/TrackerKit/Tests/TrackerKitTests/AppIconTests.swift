import CoreGraphics
import Foundation
import ImageIO
import Testing

/// The iPhone and iPad app icon: three 1024 px pictures, as iOS asks for them.
/// (Drawn by tools/make-ios-icon.swift from the Mac icon's squares.)
@Suite("iPhone app icon")
struct AppIconTests {
    static let iconSet = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("iOS/App/Resources/Assets.xcassets/AppIcon.appiconset")

    struct Pixels {
        let width: Int, height: Int
        let rgba: [UInt8]
        func at(_ x: Int, _ y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
            let i = (y * width + x) * 4
            return (rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3])
        }
    }

    static func pixels(_ name: String) throws -> Pixels {
        let url = iconSet.appendingPathComponent(name)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil), "no picture at \(name)")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
                                             bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Pixels(width: image.width, height: image.height, rgba: data)
    }

    @Test func theCatalogListsTheUsualDarkAndTintedPictures() throws {
        struct Catalog: Decodable {
            struct Image: Decodable {
                struct Look: Decodable { let appearance: String; let value: String }
                let filename: String, idiom: String, platform: String, size: String
                let appearances: [Look]?
            }
            let images: [Image]
        }
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: Self.iconSet.appendingPathComponent("Contents.json")))
        #expect(catalog.images.count == 3)
        #expect(catalog.images.allSatisfy { $0.idiom == "universal" && $0.platform == "ios" && $0.size == "1024x1024" })
        #expect(catalog.images.map { $0.appearances?.first?.value ?? "usual" }.sorted() == ["dark", "tinted", "usual"])
        for image in catalog.images {
            // No "@" in file names: the privacy scan reads it as an email (L92).
            #expect(!image.filename.contains("@"))
            #expect(FileManager.default.fileExists(atPath: Self.iconSet.appendingPathComponent(image.filename).path))
        }
    }

    @Test func eachPictureIs1024Square() throws {
        for name in ["icon-light-1024.png", "icon-dark-1024.png", "icon-tinted-1024.png"] {
            let p = try Self.pixels(name)
            #expect(p.width == 1024 && p.height == 1024, "\(name) is \(p.width) x \(p.height)")
        }
    }

    /// The usual icon has no see-through pixel anywhere (iOS refuses one that has), a dark background,
    /// and the green squares.
    @Test func theUsualIconIsOpaqueDarkWithGreenSquares() throws {
        let p = try Self.pixels("icon-light-1024.png")
        var seeThrough = 0, green = 0
        for y in stride(from: 0, to: 1024, by: 8) {
            for x in stride(from: 0, to: 1024, by: 8) {
                let c = p.at(x, y)
                if c.a < 255 { seeThrough += 1 }
                if c.g > 90, Int(c.g) > Int(c.r) + 40, Int(c.g) > Int(c.b) + 40 { green += 1 }
            }
        }
        #expect(seeThrough == 0)
        #expect(green > 1500, "only \(green) green sample points")
        let corner = p.at(4, 4)
        #expect(corner.r < 40 && corner.g < 40 && corner.b < 40, "the background reaches the corners and is dark")
    }

    /// Dark and tinted: a see-through background (iOS supplies its own), and the tinted one is gray only.
    @Test func darkAndTintedHaveASeeThroughBackgroundAndTintedIsGray() throws {
        for name in ["icon-dark-1024.png", "icon-tinted-1024.png"] {
            let p = try Self.pixels(name)
            #expect(p.at(4, 4).a == 0, "\(name) has a background")
            #expect(p.at(512, 512).a == 255, "\(name) has no middle square")
        }
        let tinted = try Self.pixels("icon-tinted-1024.png")
        var colored = 0, levels = Set<UInt8>()
        for y in stride(from: 0, to: 1024, by: 8) {
            for x in stride(from: 0, to: 1024, by: 8) {
                let c = tinted.at(x, y)
                guard c.a == 255 else { continue }
                if c.r != c.g || c.g != c.b { colored += 1 }
                levels.insert(c.r)
            }
        }
        #expect(colored == 0, "\(colored) sample points of the tinted icon have a color")
        #expect(levels.count >= 4, "the tinted icon should keep its lighter and darker squares")
        let dark = try Self.pixels("icon-dark-1024.png")
        let middle = dark.at(512, 512)
        #expect(Int(middle.g) > Int(middle.r) + 30, "the dark icon keeps its greens")
    }
}
