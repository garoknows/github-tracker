#if os(macOS)
import AppKit
#endif
import CoreGraphics

/// How big the card popover is, and what the card shows at that size.
/// Dragging the bottom-right grip changes it; Reset brings back the default.
public enum PopoverSize {
    /// The width the card was designed at; everything is drawn at the popover's width divided by it.
    public static let referenceWidth: CGFloat = 520
    /// Opens at 80% of the design unless Settings says otherwise; the grip goes from 60% to 140%.
    public static let defaultScale: CGFloat = 0.8
    public static let minScale: CGFloat = 0.6
    /// The sizes offered in Settings as the size the popover opens at.
    public static let presets: [CGFloat] = [0.6, 0.8, 1.0]
    public static let maxScale: CGFloat = 1.4
    public static let defaultWidth: CGFloat = referenceWidth * defaultScale
    public static let minWidth: CGFloat = referenceWidth * minScale
    public static let maxWidth: CGFloat = referenceWidth * maxScale
    /// Height of the card's Activity overview area at the design size (the chart, or the note in its place).
    public static let overviewHeight: CGFloat = 186

    /// A width the popover can really have: within the limits, and the default for a broken value.
    public static func clamped(_ width: CGFloat) -> CGFloat {
        guard width.isFinite else { return defaultWidth }
        return min(maxWidth, max(minWidth, width))
    }

    /// The scale for a popover width (1 at the design width).
    public static func scale(forWidth width: CGFloat) -> CGFloat {
        clamped(width) / referenceWidth
    }

    /// Width while dragging. Centered under the menu bar icon, the popover's right edge moves half as far
    /// as the width changes, so twice the pointer's movement keeps the grip under it. Pushed against the
    /// screen's right edge, macOS slides the popover left instead: then the right edge stays put, the
    /// pointer can only move left, and one-for-one feels right.
    public static func width(start: CGFloat, dragX: CGFloat, atScreenEdge: Bool = false) -> CGFloat {
        clamped(start + (atScreenEdge ? 1 : 2) * dragX)
    }

    /// Whether the grip (where the pointer grabbed it) sits at the screen's right edge.
    static func isAtScreenEdge(pointerX: CGFloat, screenMaxX: CGFloat) -> Bool {
        screenMaxX - pointerX <= 30
    }

    /// Whether the overview shows while dragging, from where it started: dragging up past half of the
    /// chart (as drawn at this scale) hides it, back down past half shows it. `dragDown` is positive downward.
    public static func showsOverview(start: Bool, dragDown: CGFloat, scale: CGFloat) -> Bool {
        let half = overviewHeight * scale / 2
        return start ? dragDown >= -half : dragDown > half
    }
}

/// What the card shows at a given popover size: everything drawn at one scale, with or without the chart.
public struct CardLayout: Equatable, Sendable {
    /// How much bigger or smaller than the design everything is drawn.
    public let scale: CGFloat
    public let showsOverview: Bool

    public static let standard = CardLayout(scale: 1, showsOverview: true)

    public init(scale: CGFloat, showsOverview: Bool) {
        self.scale = scale
        self.showsOverview = showsOverview
    }

    public init(popoverWidth: CGFloat, showsOverview: Bool) {
        self.init(scale: PopoverSize.scale(forWidth: popoverWidth), showsOverview: showsOverview)
    }
}

#if os(macOS)
/// Which mouse clicks on the menu bar icon open the menu (Quit) instead of the popover.
public enum StatusItemClick {
    /// - Parameter onStatusItem: the event happened in the menu bar icon's own window. The app's last
    ///   event can be an older click elsewhere (a VoiceOver press isn't a mouse event at all).
    public static func opensMenu(_ type: NSEvent.EventType?, modifiers: NSEvent.ModifierFlags, onStatusItem: Bool) -> Bool {
        guard onStatusItem else { return false }
        return switch type {
        case .rightMouseUp?, .rightMouseDown?: true
        case .leftMouseUp?, .leftMouseDown?: modifiers.contains(.control)
        default: false
        }
    }
}
#endif
