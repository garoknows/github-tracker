// Draws the iPhone and iPad app icon from the same 3×3 squares as the Mac icon (tools/make-icon.swift),
// in the three versions iOS asks for: the usual one, dark, and tinted. One 1024 px picture each.
// Usage: swiftc tools/make-ios-icon.swift -o <somewhere>/make-ios-icon && <somewhere>/make-ios-icon iOS/App/Resources/Assets.xcassets/AppIcon.appiconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}
func gray(_ white: CGFloat) -> CGColor { CGColor(srgbRed: white, green: white, blue: white, alpha: 1) }

/// The Mac icon's colors and pattern.
let greens: [UInt32] = [0x21262d, 0x033a16, 0x196c2e, 0x2ea043, 0x56d364]
/// The dark version sits on the system's own dark background, so its darkest green is lifted a little.
let darkGreens: [UInt32] = [0x2b323b, 0x0e4a22, 0x196c2e, 0x2ea043, 0x56d364]
/// The tinted version is gray only; iOS colors it. Brighter means more contributions.
let grays: [CGFloat] = [0.16, 0.36, 0.56, 0.78, 1.0]
let pattern = [1, 3, 2, 4, 2, 0, 3, 1, 4]

enum Version: String, CaseIterable { case light, dark, tinted }

func render(_ version: Version) -> Data {
    let px = 1024
    let s = CGFloat(px)
    // The usual icon has no see-through pixels (iOS rounds the corners itself). Dark and tinted have
    // a see-through background: iOS puts its own dark background behind them.
    let opaque = version == .light
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    if opaque {
        ctx.setFillColor(color(0x0d1117))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
    }
    // The same proportions as the Mac icon's tile: 18% around the squares, 5% between them.
    let pad = s * 0.18, gap = s * 0.05
    let cell = (s - 2 * pad - 2 * gap) / 3
    for (i, level) in pattern.enumerated() {
        let r = i / 3, c = i % 3
        let rect = CGRect(x: pad + CGFloat(c) * (cell + gap), y: s - pad - cell - CGFloat(r) * (cell + gap), width: cell, height: cell)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: cell * 0.18, cornerHeight: cell * 0.18, transform: nil))
        switch version {
        case .light: ctx.setFillColor(color(greens[level]))
        case .dark: ctx.setFillColor(color(darkGreens[level]))
        case .tinted: ctx.setFillColor(gray(grays[level]))
        }
        ctx.fillPath()
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: Any]] = []
for version in Version.allCases {
    let name = "icon-\(version.rawValue)-1024.png"
    try render(version).write(to: out.appendingPathComponent(name))
    var entry: [String: Any] = ["filename": name, "idiom": "universal", "platform": "ios", "size": "1024x1024"]
    if version != .light {
        entry["appearances"] = [["appearance": "luminosity", "value": version.rawValue]]
    }
    images.append(entry)
}
let json = try JSONSerialization.data(withJSONObject: ["images": images, "info": ["version": 1, "author": "xcode"]],
                                      options: [.prettyPrinted, .sortedKeys])
try json.write(to: out.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icons to \(out.path)")
