#if os(macOS)
import AppKit
#endif
import SwiftUI
import Testing
@testable import TrackerKit

/// The right-click menu on the menu bar icon, and the popover's drag-to-resize grip.
@MainActor
@Suite("Right-click and resize")
struct ResizeTests {
    // MARK: Right-click

    #if os(macOS) // the menu bar icon and its clicks exist only on the Mac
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

    #endif

    // MARK: Dragging the grip

    /// The default is 80% of the size the card was designed at; Settings offers 60%, 80% and 100%;
    /// the grip goes from 60% to 140%.
    @Test func sizesAreProportionsOfTheDesign() {
        #expect(PopoverSize.referenceWidth == 520)
        #expect(PopoverSize.defaultWidth == 416)
        #expect(PopoverSize.presets == [0.6, 0.8, 1.0])
        #expect(PopoverSize.minWidth == 312)
        #expect(PopoverSize.maxWidth == 728)
        #expect(PopoverSize.scale(forWidth: PopoverSize.defaultWidth) == 0.8)
        #expect(PopoverSize.scale(forWidth: 520) == 1)
        #expect(PopoverSize.scale(forWidth: 10) == 0.6)
        #expect(PopoverSize.scale(forWidth: 5000) == 1.4)
    }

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

    /// Dragging up past half of the chart hides it; the chart is drawn at the popover's scale.
    @Test(arguments: [CGFloat(0.8), 1, 1.4])
    func draggingUpPastHalfTheChartHidesItAndDownBringsItBack(scale: CGFloat) {
        let half = PopoverSize.overviewHeight * scale / 2
        #expect(PopoverSize.showsOverview(start: true, dragDown: -(half - 1), scale: scale))
        #expect(!PopoverSize.showsOverview(start: true, dragDown: -(half + 1), scale: scale))
        #expect(!PopoverSize.showsOverview(start: false, dragDown: half - 1, scale: scale))
        #expect(PopoverSize.showsOverview(start: false, dragDown: half + 1, scale: scale))
        // Sideways drags leave it alone.
        #expect(PopoverSize.showsOverview(start: true, dragDown: 0, scale: scale))
        #expect(!PopoverSize.showsOverview(start: false, dragDown: 0, scale: scale))
    }

    @Test func theLayoutIsTheScaleAndWhetherTheChartShows() {
        #expect(CardLayout(popoverWidth: PopoverSize.defaultWidth, showsOverview: true) == CardLayout(scale: 0.8, showsOverview: true))
        #expect(CardLayout(popoverWidth: 728, showsOverview: false) == CardLayout(scale: 1.4, showsOverview: false))
        #expect(CardLayout.standard.scale == 1 && CardLayout.standard.showsOverview)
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
        #expect(m.cardLayout == CardLayout(scale: 0.8, showsOverview: true))
    }

    @Test func aDraggedSizeBecomesTheNewDefault() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        m.resizePopover(width: 600, showsOverview: false)
        #expect(m.popoverWidth == 600)
        #expect(!m.showsOverview)
        #expect(m.hasCustomSize)
        #expect(m.cardLayout == CardLayout(popoverWidth: 600, showsOverview: false))

        // Next launch opens at the same size.
        let again = model(defaults)
        #expect(again.popoverWidth == 600)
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

    /// Settings picks the size the popover opens at; it applies right away and Reset comes back to it.
    @Test func theSizeChosenInSettingsIsTheNewDefault() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        #expect(m.defaultScale == 0.8)
        m.setDefaultScale(1.0)
        #expect(m.defaultScale == 1.0)
        #expect(m.defaultPopoverWidth == 520)
        #expect(m.popoverWidth == 520)
        #expect(!m.hasCustomSize)

        m.resizePopover(width: 600, showsOverview: false)
        #expect(m.hasCustomSize)
        m.resetPopoverSize()
        #expect(m.popoverWidth == 520 && m.showsOverview)

        // Remembered after a restart.
        let again = model(defaults)
        #expect(again.defaultScale == 1.0)
        #expect(again.popoverWidth == 520)

        m.setDefaultScale(0.6)
        #expect(m.popoverWidth == 312)
        #expect(model(defaults).popoverWidth == 312)
    }

    @Test func onlyTheOfferedSizesCanBeTheDefault() {
        let defaults = scratchDefaults()
        let m = model(defaults)
        m.setDefaultScale(0.73)
        #expect(m.defaultScale == 0.8)
        defaults.set(5.0, forKey: "defaultScale")
        #expect(model(defaults).defaultScale == 0.8)
    }

    @Test func hidingTheOverviewAloneCountsAsCustom() {
        let m = model(scratchDefaults())
        m.resizePopover(width: PopoverSize.defaultWidth, showsOverview: false)
        #expect(m.hasCustomSize)
    }
}
