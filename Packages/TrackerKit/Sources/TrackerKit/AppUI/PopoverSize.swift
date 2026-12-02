import AppKit
import CoreGraphics

/// How big the card popover is, and what the card shows at that size.
/// Dragging the bottom-right grip changes it; Reset brings back the default.
public enum PopoverSize {
    public static let defaultWidth: CGFloat = 520
    public static let minWidth: CGFloat = 360
    public static let maxWidth: CGFloat = 760
    /// Below this popover width the five stat tiles become a two-column grid.
    public static let compactStatsBelow: CGFloat = 460
    /// How far up (or back down) the grip must move to hide (or show) the Activity overview:
    /// half of its height, so it disappears once half of it would be cut off.
    public static var overviewToggleDistance: CGFloat { overviewHeight / 2 }
    /// Height of the card's Activity overview area (the chart, or the note in its place).
    public static let overviewHeight: CGFloat = 186

    /// A width the popover can really have: within the limits, and the default for a broken value.
    public static func clamped(_ width: CGFloat) -> CGFloat {
        guard width.isFinite else { return defaultWidth }
        return min(maxWidth, max(minWidth, width))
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

    /// Whether the overview shows while dragging, from where it started. `dragDown` is positive downward.
    public static func showsOverview(start: Bool, dragDown: CGFloat) -> Bool {
        start ? dragDown >= -overviewToggleDistance : dragDown > overviewToggleDistance
    }
}

/// What the card shows at a given popover width.
public struct CardLayout: Equatable, Sendable {
    /// Stat tiles in a two-column grid instead of one row.
    public let compactStats: Bool
    /// How many week columns of the graph fit without making the squares smaller than at the default size.
    public let weeks: Int
    public let showsOverview: Bool

    public static let standard = CardLayout(compactStats: false, weeks: 53, showsOverview: true)

    public init(compactStats: Bool, weeks: Int, showsOverview: Bool) {
        self.compactStats = compactStats
        self.weeks = weeks
        self.showsOverview = showsOverview
    }

    public init(popoverWidth: CGFloat, showsOverview: Bool) {
        let width = PopoverSize.clamped(popoverWidth)
        // At the default size the 53 weeks fill the 488 pt between the margins. A narrower popover
        // keeps that square size and shows fewer, more recent weeks; a wider one shows the year bigger.
        let content = width - 32
        let defaultScale = (PopoverSize.defaultWidth - 32) / 712 // the graph's nominal width with labels
        let fitting = Int(((content / defaultScale) - 23) / 13 + 0.001)
        self.init(compactStats: width < PopoverSize.compactStatsBelow,
                  weeks: min(53, max(8, fitting)),
                  showsOverview: showsOverview)
    }
}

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
