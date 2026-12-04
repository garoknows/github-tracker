import SwiftUI

/// The numbers the iPhone layout is built on. Tests read them, so the rules ("nothing under 11 pt",
/// "tiles in two columns") are checked against what the views really use.
public enum PhoneLayout {
    /// The shared pieces (tiles, legend, chart) are drawn at 120% of the Mac card's design size, which
    /// puts their smallest text (10.5 pt on the Mac) at 12.6 pt.
    public static let ui: CGFloat = 1.2
    /// The year graph's squares: 12 pt with 3.6 pt gaps, a little larger than the 10 pt design so a finger can hit one.
    public static let graphScale: CGFloat = 1.2
    /// The year buttons are drawn larger still, so they are easy to tap.
    public static let yearButtonScale: CGFloat = 1.4
    /// No text on the iPhone screens is smaller than this.
    public static let minimumFont: CGFloat = 11
    public static let tileColumns = 2
    /// Space around the card.
    public static let padding: CGFloat = 16
    /// At this width or wider the Mac card is shown instead (iPad); narrower gets the iPhone layout.
    public static let cardLayoutMinWidth: CGFloat = 600

    /// The fonts the iPhone layout sets itself (the shared pieces are covered by `ui`).
    public static let fonts: [String: CGFloat] = [
        "name": 18, "login": 15, "updated": 12, "note": 12, "heading": 16, "day": 13, "hint": 12,
        "welcomeTitle": 22, "welcomeBody": 15, "footnote": 12, "error": 13, "message": 15,
    ]

    public static func font(_ name: String) -> Font { .system(size: fonts[name] ?? 15) }
    public static func font(_ name: String, weight: Font.Weight) -> Font { .system(size: fonts[name] ?? 15, weight: weight) }

    /// The smallest text in the shared pieces at the iPhone scale: tile subtitles, 10.5 pt in the design.
    public static var smallestSharedFont: CGFloat { 10.5 * ui }

    /// The screen background: the Mac popover's panel colors.
    public static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x161b22) : Color.white
    }

    public static func errorColor(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0xff7b72 : 0xcf222e) }
    public static func noteColor(_ scheme: ColorScheme) -> Color { Color(hex: scheme == .dark ? 0xd29922 : 0x9a6700) }
}
