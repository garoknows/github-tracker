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
        "panelTitle": 20, "panelMonth": 14, "panelSummary": 16, "panelRow": 15, "panelCount": 14, "panelNote": 13,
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

/// How an iPad's wide screen is shared between the card and the "Recent Activity" panel.
public enum PadLayout {
    public struct Metrics: Equatable, Sendable {
        /// How large the card is drawn (1 is its 488 pt design).
        public let scale: CGFloat
        public let cardWidth: CGFloat
        public let panelWidth: CGFloat
        /// True when the panel sits beside the card (landscape); false when it sits under it.
        public let panelBeside: Bool
    }

    /// The card's own width at scale 1: the Mac popover's 520 pt less its 16 pt margins.
    public static let designWidth: CGFloat = PopoverSize.referenceWidth - 32
    /// From this width the panel sits beside the card.
    /// (A 13-inch iPad upright is 1,032 pt wide and keeps the panel under the card; an 11-inch on its side is 1,194.)
    public static let besideMinWidth: CGFloat = 1100
    /// Space between the card and the panel.
    public static let gap: CGFloat = 24
    /// The card is never drawn larger than this.
    public static let maxScale: CGFloat = 1.8
    /// The card's share of the width when the panel is beside it.
    public static let cardShare: CGFloat = 0.62

    /// The sizes for a screen this wide, or nil when it is too narrow for the iPad layout (an iPad
    /// app in a narrow split view gets the iPhone layout).
    public static func metrics(width: CGFloat) -> Metrics? {
        guard width >= PhoneLayout.cardLayoutMinWidth else { return nil }
        let room = width - 2 * PhoneLayout.padding
        let beside = width >= besideMinWidth
        let cardRoom = beside ? (room - gap) * cardShare : room
        let scale = min(maxScale, max(1, cardRoom / designWidth))
        let cardWidth = designWidth * scale
        // Beside the card the panel takes what is left; under it, the card's own width.
        return Metrics(scale: scale, cardWidth: cardWidth, panelWidth: beside ? room - gap - cardWidth : cardWidth, panelBeside: beside)
    }
}
