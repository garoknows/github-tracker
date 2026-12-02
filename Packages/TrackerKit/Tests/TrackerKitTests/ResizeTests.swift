import AppKit
import SwiftUI
import Testing
@testable import TrackerKit

/// The right-click menu on the menu bar icon, and the popover's drag-to-resize grip.
@MainActor
@Suite("Right-click and resize")
struct ResizeTests {
    // MARK: Right-click

    @Test func rightClickAndControlClickOpenTheMenu() {
        #expect(StatusItemClick.opensMenu(.rightMouseUp, modifiers: [], onStatusItem: true))
        #expect(StatusItemClick.opensMenu(.rightMouseDown, modifiers: [], onStatusItem: true))
        #expect(StatusItemClick.opensMenu(.leftMouseUp, modifiers: .control, onStatusItem: true))
        #expect(StatusItemClick.opensMenu(.leftMouseDown, modifiers: [.control, .shift], onStatusItem: true))
    }

    @Test func aPlainClickStillOpensThePopover() {
        #expect(!StatusItemClick.opensMenu(.leftMouseUp, modifiers: [], onStatusItem: true))
        #expect(!StatusItemClick.opensMenu(.leftMouseUp, modifiers: .option, onStatusItem: true))
        // VoiceOver and keyboard presses come without a mouse event.
        #expect(!StatusItemClick.opensMenu(nil, modifiers: [], onStatusItem: false))
    }

    /// The app's last event can be an old right-click somewhere else (VoiceOver presses aren't mouse
    /// events), so only a click on the menu bar icon itself counts.
    @Test func anOldRightClickElsewhereDoesNotOpenTheMenu() {
        #expect(!StatusItemClick.opensMenu(.rightMouseUp, modifiers: [], onStatusItem: false))
        #expect(!StatusItemClick.opensMenu(.leftMouseUp, modifiers: .control, onStatusItem: false))
    }

    // MARK: Dragging the grip

    @Test func widthFollowsThePointerWithinLimits() {
        // Centered under the icon, the right edge moves half as far as the width changes.
        #expect(PopoverSize.width(start: 520, dragX: -50) == 420)
        #expect(PopoverSize.width(start: 520, dragX: 30) == 580)
        #expect(PopoverSize.width(start: 520, dragX: -400) == PopoverSize.minWidth)
        #expect(PopoverSize.width(start: 520, dragX: 400) == PopoverSize.maxWidth)
    }

    /// Near the right edge of the screen the popover slides left to stay on screen, so its right edge
    /// stays put and only its left side moves: the width then changes one-for-one with the pointer.
    @Test func atTheScreenEdgeTheWidthFollowsOneForOne() {
        #expect(PopoverSize.width(start: 520, dragX: -50, atScreenEdge: true) == 470)
        #expect(PopoverSize.width(start: 520, dragX: -50, atScreenEdge: false) == 420)
        #expect(PopoverSize.width(start: 520, dragX: -400, atScreenEdge: true) == PopoverSize.minWidth)
        #expect(PopoverSize.isAtScreenEdge(pointerX: 1508, screenMaxX: 1512))
        #expect(PopoverSize.isAtScreenEdge(pointerX: 1490, screenMaxX: 1512))
        #expect(!PopoverSize.isAtScreenEdge(pointerX: 1300, screenMaxX: 1512))
    }

    @Test func draggingUpPastHalfTheChartHidesItAndDownBringsItBack() {
        let half = PopoverSize.overviewToggleDistance
        #expect(half == ProfileCardView.overviewHeight / 2)
        #expect(PopoverSize.showsOverview(start: true, dragDown: -(half - 1)))
        #expect(!PopoverSize.showsOverview(start: true, dragDown: -(half + 1)))
        #expect(!PopoverSize.showsOverview(start: false, dragDown: half - 1))
        #expect(PopoverSize.showsOverview(start: false, dragDown: half + 1))
        // Sideways drags leave it alone.
        #expect(PopoverSize.showsOverview(start: true, dragDown: 0))
        #expect(!PopoverSize.showsOverview(start: false, dragDown: 0))
    }

    // MARK: What the card shows at each width

    @Test func theDefaultSizeIsTheCardAsItWas() {
        #expect(CardLayout(popoverWidth: PopoverSize.defaultWidth, showsOverview: true) == .standard)
        #expect(CardLayout.standard.weeks == 53 && !CardLayout.standard.compactStats && CardLayout.standard.showsOverview)
    }

    @Test func narrowPopoversStackTheTilesAndShowRecentWeeks() {
        let narrow = CardLayout(popoverWidth: PopoverSize.minWidth, showsOverview: true)
        #expect(narrow.compactStats)
        #expect(narrow.weeks >= 30 && narrow.weeks < 40, "about eight months at the narrowest: \(narrow.weeks)")
        let justBelow = CardLayout(popoverWidth: PopoverSize.compactStatsBelow - 1, showsOverview: true)
        #expect(justBelow.compactStats)
        #expect(!CardLayout(popoverWidth: PopoverSize.compactStatsBelow, showsOverview: true).compactStats)
        // Fewer weeks as the popover narrows, never more than a year.
        let widths = stride(from: PopoverSize.minWidth, through: PopoverSize.maxWidth, by: 10)
        let weeks = widths.map { CardLayout(popoverWidth: $0, showsOverview: true).weeks }
        #expect(weeks == weeks.sorted())
        #expect(weeks.max() == 53)
    }

    @Test func widerPopoversShowTheWholeYearBigger() {
        let wide = CardLayout(popoverWidth: PopoverSize.maxWidth, showsOverview: false)
        #expect(wide.weeks == 53 && !wide.compactStats && !wide.showsOverview)
    }

    @Test func theGraphShowsTheMostRecentWeeks() throws {
        let cal = try ScreenshotTests.garo().calendar
        let days = ProfileCardView.graphDays(cal.days, weeks: 20)
        #expect(days.last == cal.days.last)
        #expect(days.first?.date.weekday == 0, "columns start on a Sunday")
        let columns = Set(days.map { $0.date.adding(days: -$0.date.weekday) })
        #expect(columns.count == 20)
        #expect(ProfileCardView.graphDays(cal.days, weeks: 53) == cal.days)
    }
}

/// The size is saved, survives a restart, and Reset brings back the default.
@MainActor
@Suite("Popover size in the app")
struct PopoverSizeModelTests {
    func model(_ defaults: UserDefaults) -> AppModel {
        let loader = ProfileLoader(client: GitHubClient(transport: FakeTransport()), cache: tempCache(), tokens: MemoryTokenStore())
        return AppModel(loader: loader, prefs: Preferences(defaults: defaults), reloadWidgets: {})
    }

    @Test func startsAtTheDefault() {
        let m = model(scratchDefaults())
        #expect(m.popoverWidth == PopoverSize.defaultWidth)
        #expect(m.showsOverview)
        #expect(!m.hasCustomSize)
        #expect(m.cardLayout == .standard)
    }

    @Test func aDraggedSizeBecomesTheNewDefault() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        m.resizePopover(width: 400, showsOverview: false)
        #expect(m.popoverWidth == 400)
        #expect(!m.showsOverview)
        #expect(m.hasCustomSize)
        #expect(m.cardLayout == CardLayout(popoverWidth: 400, showsOverview: false))

        // Next launch opens at the same size.
        let again = model(defaults)
        #expect(again.popoverWidth == 400)
        #expect(!again.showsOverview)
    }

    @Test func sizesOutsideTheLimitsAreHeldToThem() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        m.resizePopover(width: 90, showsOverview: true)
        #expect(m.popoverWidth == PopoverSize.minWidth)
        m.resizePopover(width: 5000, showsOverview: true)
        #expect(m.popoverWidth == PopoverSize.maxWidth)
        // A broken saved value can't make the popover unusable either.
        defaults.set(-3.5, forKey: "popoverWidth")
        #expect(model(defaults).popoverWidth == PopoverSize.minWidth)
    }

    @Test func resetGoesBackToTheDefaultAndForgetsTheSavedSize() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        m.resizePopover(width: 700, showsOverview: false)
        m.resetPopoverSize()
        #expect(m.popoverWidth == PopoverSize.defaultWidth)
        #expect(m.showsOverview)
        #expect(!m.hasCustomSize)
        #expect(defaults.object(forKey: "popoverWidth") == nil)
        #expect(defaults.object(forKey: "showsOverview") == nil)
        #expect(model(defaults).popoverWidth == PopoverSize.defaultWidth)
    }

    @Test func hidingTheOverviewAloneCountsAsCustom() {
        let m = model(scratchDefaults())
        m.resizePopover(width: PopoverSize.defaultWidth, showsOverview: false)
        #expect(m.hasCustomSize)
    }
}
