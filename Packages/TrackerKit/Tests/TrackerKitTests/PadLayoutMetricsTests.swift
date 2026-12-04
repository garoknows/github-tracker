import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The iPad uses its screen: a card as wide as the room allows, and the "Recent Activity" panel
/// beside it (landscape) or under it (portrait).
@MainActor
@Suite("iPad layout sizes")
struct PadLayoutMetricsTests {
    /// iPad widths: narrowest for this layout, a 2/3 split, mini and 11-inch portrait, 13-inch portrait,
    /// 11-inch and 13-inch landscape.
    nonisolated static let widths: [CGFloat] = [600, 694, 744, 820, 834, 1032, 1194, 1366]

    @Test func narrowerThan600GetsTheIPhoneLayout() {
        for narrow in [CGFloat(320), 440, 507, 599] { #expect(PadLayout.metrics(width: narrow) == nil) }
        #expect(PadLayout.metrics(width: 600) != nil)
    }

    @Test(arguments: widths)
    func everythingFitsTheWidthAndTheCardUsesIt(width: CGFloat) throws {
        let m = try #require(PadLayout.metrics(width: width))
        let room = width - 2 * PhoneLayout.padding
        #expect(m.scale >= 1 && m.scale <= PadLayout.maxScale)
        #expect(abs(m.cardWidth - PadLayout.designWidth * m.scale) < 0.01)
        if m.panelBeside {
            #expect(width >= PadLayout.besideMinWidth)
            #expect(m.cardWidth + PadLayout.gap + m.panelWidth <= room + 0.5, "card and panel are wider than the screen")
            #expect(m.cardWidth + PadLayout.gap + m.panelWidth >= room - 1, "card and panel leave room unused")
            #expect(m.panelWidth >= 320, "the panel is only \(m.panelWidth) pt wide")
            #expect(m.cardWidth > m.panelWidth)
        } else {
            #expect(width < PadLayout.besideMinWidth)
            #expect(m.cardWidth <= room + 0.5)
            #expect(m.panelWidth <= room + 0.5 && m.panelWidth >= 320)
            // Portrait: the card takes the width, up to its largest size.
            #expect(m.cardWidth >= room - 1 || m.scale == PadLayout.maxScale, "the card is \(m.cardWidth) pt in \(room) pt")
        }
    }

    /// The numbers behind the pictures: a 13-inch iPad in landscape and in portrait.
    @Test func aThirteenInchIPadIsNoLongerASmallCardInTheMiddle() throws {
        let landscape = try #require(PadLayout.metrics(width: 1366))
        #expect(landscape.panelBeside)
        #expect(landscape.cardWidth > 780, "was 683 pt in Phase 1")
        #expect(landscape.panelWidth > 450)
        let portrait = try #require(PadLayout.metrics(width: 1032))
        #expect(!portrait.panelBeside)
        #expect(portrait.cardWidth > 850, "was 683 pt in Phase 1")
    }

    // MARK: Tapping a square (the iPad has no hover)

    @Test func tappingASquarePicksItsDayAndTappingAgainOrElsewhereClearsIt() throws {
        let days = ScreenshotTests.mira().calendar.days
        let layout = ContributionGraphView.Layout(days: days, labels: true, size: CGSize(width: 780, height: 140))
        let day = days[days.count - 30]
        let origin = layout.origin(of: day.date)
        let middle = CGPoint(x: origin.x + layout.cell / 2, y: origin.y + layout.cell / 2)
        typealias G = ContributionGraphView
        #expect(G.tapped(at: middle, current: nil, days: days, layout: layout) == day)
        #expect(G.tapped(at: middle, current: days[3], days: days, layout: layout) == day, "another square replaces the first")
        #expect(G.tapped(at: middle, current: day, days: days, layout: layout) == nil, "the same square again clears it")
        // On the labels, or past the newest day: nothing picked, and what was picked is cleared.
        #expect(G.tapped(at: CGPoint(x: 3, y: 60), current: day, days: days, layout: layout) == nil)
        #expect(G.tapped(at: CGPoint(x: 3, y: 60), current: nil, days: days, layout: layout) == nil)
    }

    /// Six tiles on the iPad's card sit three to a row, so every label has its full size.
    @Test func theIPadCardsSixTilesAreThreeToARow() {
        let items = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: ScreenshotTests.today, sixTiles: true).tileRows
        #expect(items.map(\.count) == [3, 3])
        let mac = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: ScreenshotTests.today).tileRows
        #expect(mac.map(\.count) == [5], "the Mac card keeps its one row of five")
    }

    /// Review finding: the box for a tapped square belongs to the days it was tapped in. Another
    /// year or a refresh brings other days, and the box must go.
    @Test func aTappedDayIsDroppedWhenTheDaysChange() {
        let days = ScreenshotTests.mira().calendar.days
        let tapped = days[days.count - 30]
        typealias G = ContributionGraphView
        #expect(G.kept(tapped, in: days) == tapped)
        #expect(G.kept(tapped, in: ProfileCardView.blankDays(2024)) == nil, "another year: no such day")
        // After a refresh the day is still there but its count changed: the box shows the count as it is now.
        let refreshed = days.map { $0.date == tapped.date ? ContributionDay(date: $0.date, count: $0.count + 4, level: 4) : $0 }
        #expect(G.kept(tapped, in: refreshed)?.count == tapped.count + 4)
        #expect(G.kept(nil, in: days) == nil)
    }
}
