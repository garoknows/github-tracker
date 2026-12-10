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

/// How the iPhone card fits the screen it is on. The card is given the height the screen really has
/// for it (`room`); the chart at the bottom takes what is left after everything above it, so the
/// whole card, chart labels included, is on the first screen without scrolling. When even the
/// smallest chart would not fit (a long note, very large text), the card keeps its full-size chart
/// and scrolls, as it did before.
public enum PhoneCardFit {
    public struct Style: Equatable, Sendable {
        /// Tiles to a row: two, or three on the shortest screens.
        public let tileColumns: Int
        /// How large the tiles are drawn (1 is the Mac card's design; text stays at 11 pt or more).
        public let tileScale: CGFloat
        /// Space between the card's parts.
        public let spacing: CGFloat
        /// "Updated …" on the @username's line instead of its own.
        public let compactHeader: Bool
        public let avatar: CGFloat
        /// How large the year buttons are drawn.
        public let yearScale: CGFloat
        /// The tapped day is shown in the heading's place instead of on a line of its own.
        public let dayInHeading: Bool
    }

    /// Below this much room the card uses its tightest arrangement (an iPhone SE has about 540 pt).
    public static let smallRoom: CGFloat = 640
    /// The chart is never drawn smaller than this, and never larger than on the roomy card.
    public static let chartMin: CGFloat = 112
    public static var chartMax: CGFloat { PopoverSize.overviewHeight * PhoneLayout.ui }
    /// The note shown in place of a chart needs at least this much.
    public static let noteMin: CGFloat = 112
    /// The chart's own scale on iPhone: puts its smallest label at 11 pt.
    public static let chartUI: CGFloat = 11.0 / 9.0

    public static func style(room: CGFloat?) -> Style {
        guard let room else {
            return Style(tileColumns: PhoneLayout.tileColumns, tileScale: PhoneLayout.ui, spacing: 14, compactHeader: false, avatar: 46,
                         yearScale: PhoneLayout.yearButtonScale, dayInHeading: false)
        }
        // Measured in the simulator: with these, an iPhone 17 (664 pt of room) keeps its two-by-three
        // tiles and a chart of about 140 pt; an iPhone SE (533 pt) needs three tiles to a row and
        // the tapped day in the heading's place to have room for the smallest chart.
        return room < smallRoom
            ? Style(tileColumns: 3, tileScale: 1.05, spacing: 8, compactHeader: true, avatar: 40, yearScale: 1.25, dayInHeading: true)
            : Style(tileColumns: PhoneLayout.tileColumns, tileScale: 1.05, spacing: 10, compactHeader: true, avatar: 44,
                    yearScale: PhoneLayout.yearButtonScale, dayInHeading: false)
    }

    /// The chart's height: what is left of `room` under everything above it (`above`, gaps included),
    /// between `minimum` and the roomy card's size. When not even `minimum` is left, the full size:
    /// the card is then taller than the screen and scrolls.
    public static func chartHeight(room: CGFloat?, above: CGFloat, minimum: CGFloat) -> CGFloat {
        guard let room, room - above >= minimum else { return chartMax }
        return min(chartMax, room - above)
    }

    /// How long the chart's arms may be, as a share of its height, so that the two lines of label
    /// above and below them still fit inside it. 0.3 (the roomy card's) when there is room.
    public static func radiusScale(chartHeight: CGFloat) -> CGFloat {
        guard chartHeight > 0 else { return 0.3 }
        let font = max(9 * chartUI, chartHeight * 0.06)
        let labels = 4 + 2 * (font * 1.25)
        return min(0.3, max(0.05, (chartHeight / 2 - labels) / chartHeight))
    }
}

extension PhoneLayout {
    /// How much larger the iPhone and iPad screens draw their text for the text size chosen in iOS
    /// Settings. The default size and the smaller ones keep the design (nothing goes under 11 pt);
    /// each larger step adds a tenth, up to 140%. Beyond that the card's fixed pieces (graph squares,
    /// tiles two to a row) would no longer fit an iPhone's width.
    public static func textScale(_ size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall, .small, .medium, .large: 1
        case .xLarge: 1.1
        case .xxLarge: 1.2
        case .xxxLarge: 1.3
        default: largestTextScale
        }
    }

    /// The largest factor `textScale` gives.
    public static let largestTextScale: CGFloat = 1.4
}

/// One of the iPhone layout's named fonts, enlarged with the text size chosen in iOS Settings.
struct PhoneFont: ViewModifier {
    let name: String
    let weight: Font.Weight
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content.font(.system(size: (PhoneLayout.fonts[name] ?? 15) * PhoneLayout.textScale(size), weight: weight))
    }
}

extension View {
    func phoneFont(_ name: String, weight: Font.Weight = .regular) -> some View {
        modifier(PhoneFont(name: name, weight: weight))
    }
}
