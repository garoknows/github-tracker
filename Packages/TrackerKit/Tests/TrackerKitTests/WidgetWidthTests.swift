import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The medium widget's graph fills the widget's width: it shows as many weeks as fit at the height
/// there is, instead of a fixed 20 weeks that ended halfway across on an iPhone.
@MainActor
@Suite("Medium widget width")
struct WidgetWidthTests {
    typealias W = WidgetCardView<EmptyView>
    /// iPhone medium widget sizes from Apple's table (see `WidgetSizes` in the iPhone layout tests).
    nonisolated static let mediums: [CGSize] = [CGSize(width: 321, height: 148), CGSize(width: 329, height: 155),
                                    CGSize(width: 338, height: 158), CGSize(width: 364, height: 170)]
    static let margin: CGFloat = 16

    /// The size the graph takes when it is offered the widget's whole content width.
    func graphSize(weeks: Int, width: CGFloat, cap: CGFloat) -> CGSize {
        let days = ScreenshotTests.mira().calendar.lastWeeks(weeks)
        let layout = ContributionGraphView.Layout(days: days, labels: false, size: nil)
        #expect(layout.columns == weeks)
        return AspectSizer(aspect: layout.nominalAspect, idealWidth: layout.nominalWidth, maxHeight: cap)
            .size(for: ProposedViewSize(width: width, height: nil))
    }

    @Test(arguments: mediums, [false, true])
    func theGraphFillsTheWidthAtEveryIPhoneSize(frame: CGSize, dots: Bool) {
        let width = frame.width - 2 * Self.margin
        let cap = W.graphCap(.medium, contentHeight: frame.height - 2 * Self.margin, hasDots: dots)
        let weeks = W.mediumWeeks(width: width, cap: cap)
        let size = graphSize(weeks: weeks, width: width, cap: cap)
        #expect(size.height <= cap + 0.5)
        #expect(weeks > 20 && weeks <= 53, "\(weeks) weeks")
        if weeks < 53 {
            #expect(size.width >= width - 1, "the graph is \(size.width) pt wide in \(width) pt (\(weeks) weeks)")
            // And no fewer weeks would do: with one week less, a graph this wide is taller than the room.
            let fewer = ContributionGraphView.Layout(days: ScreenshotTests.mira().calendar.lastWeeks(weeks - 1), labels: false, size: nil)
            #expect(width / fewer.nominalAspect > cap)
        } else {
            // The smallest iPhone with page dots has so little height that even a whole year of weeks
            // doesn't reach across: the year is shown, and it spans most of the width.
            #expect(size.width >= width * 0.9, "the graph is \(size.width) pt wide in \(width) pt (a whole year)")
        }
    }

    /// The Mac's medium widget is as in 1.3.0: 20 weeks.
    @Test func theMacKeepsTwentyWeeks() {
        #expect(W.mediumWeeks(width: nil, cap: 60) == 20)
    }

    /// A widget wider than a year of weeks shows the year, not more.
    @Test func neverMoreThanAYearNorFewerThanTwentyWeeks() {
        #expect(W.mediumWeeks(width: 2000, cap: 60) == 53)
        #expect(W.mediumWeeks(width: 100, cap: 60) == 20)
    }

    /// Text in an iPhone widget: the numbers row and the @username are never under 11 pt.
    /// The Mac's widgets keep their 1.3.0 sizes.
    @Test func iPhoneWidgetTextIsAtLeast11Points() {
        #expect(12 * W.statsScaleFloor(onPhone: true) >= 11)
        #expect(W.statsScaleFloor(onPhone: false) == 0.8)
        #expect(ProfileHeader.loginSize(avatarSize: 30, minimum: 11) == 11)
        #expect(abs(ProfileHeader.loginSize(avatarSize: 30, minimum: 0) - 9.9) < 0.01)
        #expect(ProfileHeader.loginSize(avatarSize: 48, minimum: 11) > 15)
    }

    // MARK: Small widget

    /// Small widget sizes: iPhone (148 to 170, Apple's table) and iPad (120 to 170).
    nonisolated static let smalls: [CGFloat] = [120, 136, 141, 148, 155, 158, 170]

    /// The small widget's graph spans the widget under the name, instead of a block at the top left
    /// (12 weeks at a capped height were 70 of 126 pt wide on an iPhone 17).
    @Test(arguments: smalls)
    func theSmallWidgetsGraphFillsTheWidth(side: CGFloat) {
        let room = side - 2 * Self.margin
        let cap = W.graphCap(.small, contentHeight: room, hasDots: false)
        let weeks = W.smallWeeks(width: room, cap: cap)
        let size = graphSize(weeks: weeks, width: room, cap: cap)
        #expect(size.height <= cap + 0.5)
        #expect(weeks >= 12 && weeks < 53, "\(weeks) weeks")
        #expect(size.width >= room - 1, "the graph is \(size.width) pt wide in \(room) pt (\(weeks) weeks, \(cap) pt high)")
        // Squares a finger-width widget can still show: at least 3 pt each.
        #expect(size.width / (CGFloat(weeks) * 13 - 3) * 10 >= 3)
    }

    /// The Mac's small widget is as in 1.3.0: 12 weeks.
    @Test func theMacsSmallWidgetKeepsTwelveWeeks() {
        #expect(W.smallWeeks(width: nil, cap: 58) == 12)
    }
}
