import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The iPhone card is laid out for the height its screen really has, so the chart and its labels
/// are on the first screen instead of cut off at the page dots.
@MainActor
@Suite("iPhone card fits its screen")
struct PhoneCardFitTests {
    typealias Fit = PhoneCardFit

    @Test func theChartTakesWhatIsLeftBetweenItsSmallestAndLargestSize() {
        // iPhone 17: 664 pt of room (measured in the simulator). With 480 pt above the chart, it gets 184.
        #expect(Fit.chartHeight(room: 664, above: 480, minimum: Fit.chartMin) == 184)
        // Plenty of room: no larger than on the roomy card.
        #expect(Fit.chartHeight(room: 900, above: 480, minimum: Fit.chartMin) == Fit.chartMax)
        // Exactly the smallest chart fits.
        #expect(Fit.chartHeight(room: 480 + Fit.chartMin, above: 480, minimum: Fit.chartMin) == Fit.chartMin)
        // Not even the smallest fits (a long note above, say): the full-size chart, and the card scrolls.
        #expect(Fit.chartHeight(room: 480 + Fit.chartMin - 1, above: 480, minimum: Fit.chartMin) == Fit.chartMax)
        // No room given (pictures, the roomy card): full size.
        #expect(Fit.chartHeight(room: nil, above: 480, minimum: Fit.chartMin) == Fit.chartMax)
    }

    /// Whatever height the chart gets, its four labels stay inside it: the arms get shorter, the text
    /// never smaller than 11 pt, the arms never shorter than the chart's own floor.
    @Test(arguments: [CGFloat(112), 120, 132, 150, 158, 184, 200, 223.2])
    func theChartsLabelsFitInsideItsHeight(height: CGFloat) {
        let scale = Fit.radiusScale(chartHeight: height)
        let m = QuadrantView.metrics(size: CGSize(width: 343, height: height), radiusScale: scale, ui: Fit.chartUI)
        #expect(m.neededHeight <= height + 0.5, "a \(height) pt chart needs \(m.neededHeight) pt for its arms and labels")
        #expect(m.font >= PhoneLayout.minimumFont - 0.001, "labels are \(m.font) pt")
        #expect(m.radius >= 20 * Fit.chartUI - 0.001)
        #expect(scale <= 0.3 + 0.0001, "never larger than the roomy card's chart")
    }

    @Test func theRoomyChartIsDrawnAsBefore() {
        #expect(abs(Fit.radiusScale(chartHeight: Fit.chartMax) - 0.3) < 0.0001)
    }

    @Test func shortScreensGetThreeTilesToARowAndNoTextUnder11Points() {
        let roomy = Fit.style(room: nil), fit = Fit.style(room: 664), small = Fit.style(room: 543)
        #expect(roomy.tileColumns == 2 && roomy.tileScale == PhoneLayout.ui && roomy.spacing == 14)
        #expect(fit.tileColumns == 2 && small.tileColumns == 3)
        // The smallest text in a tile is 10.5 pt at scale 1.
        for style in [roomy, fit, small] { #expect(10.5 * style.tileScale >= PhoneLayout.minimumFont, "tile text is \(10.5 * style.tileScale) pt") }
        #expect(small.spacing < fit.spacing && fit.spacing < roomy.spacing)
    }
}
