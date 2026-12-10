import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// Lock Screen widgets, and the tinted and clear home screen styles: iOS draws these in one tint, so
/// the graph shows "more" by brightness there instead of by its five greens.
@MainActor
@Suite("Lock Screen and tinted widgets")
struct LockWidgetTests {
    let mira = ScreenshotTests.mira()
    let today = ScreenshotTests.today

    @Test func brightnessTellsTheFiveLevelsApart() {
        let s = GraphShading.strengths
        #expect(s.count == 5)
        #expect(s[0] > 0.05, "an empty day must still be a visible square")
        for (a, b) in zip(s, s.dropFirst()) { #expect(b >= a + 0.15, "two levels are too close: \(a) and \(b)") }
        #expect(s[4] == 1)
        // In full color nothing changes: the theme's own colors.
        #expect(GraphShading.theme.colors(theme: .ocean, scheme: .dark) == ColorTheme.ocean.levels(.dark))
        #expect(GraphShading.brightness.colors(theme: .ocean, scheme: .dark) != ColorTheme.ocean.levels(.dark))
    }

    @Test func theLockScreenLinesSayTheSameAsTheCard() {
        let stats = ContributionStats(calendar: mira.calendar, today: today)
        #expect(LockWidgetView.totalLine(mira, today: today) == "\(stats.total.formatted()) Past Year")
        #expect(LockWidgetView.streakLine(mira, today: today) == "5 Day Streak")
        #expect(LockWidgetView.week(mira, today: today).count == 7)
        #expect(LockWidgetView.week(mira, today: today).reduce(0) { $0 + $1.count } == MenuBarNumber.lastSevenDays.value(for: mira, today: today))
        // Nobody active lately: words, not "0 Days Through".
        let quiet = ProfileSnapshot(profile: mira.profile, calendar: ContributionCalendar(days: ProfileCardView.blankDays(2026).filter { $0.date <= today }),
                                    overview: .off, fetchedAt: mira.fetchedAt)
        #expect(LockWidgetView.streakLine(quiet, today: today) == "No Streak")
        #expect(TitleCase.isTitleCase(Labels.sevenDays))
    }

    /// The widget file offers the three Lock Screen shapes on iPhone and iPad only, with the home
    /// screen widget's own Edit Widget choices.
    @Test func theWidgetTargetOffersTheThreeLockScreenShapesOnIPhoneOnly() throws {
        let code = try String(contentsOf: LabelTests.repo.appendingPathComponent("Widgets/Sources/TrackerWidgets.swift"), encoding: .utf8)
        #expect(code.contains(".supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])"))
        let lock = try #require(code.range(of: "struct ContributionLockWidget"))
        let before = code[..<lock.lowerBound]
        #expect(before.components(separatedBy: "#if os(iOS)").count > before.components(separatedBy: "#endif").count, "the Lock Screen widget must be inside #if os(iOS)")
        #expect(code[lock.lowerBound...].contains("intent: ProfilesIntent.self, provider: Provider()"))
    }

    /// Review finding: the Mac's widgets must draw exactly as in 1.3.0, also when macOS shows them
    /// faded or tinted. Brightness shading is for iPhone and iPad only.
    @Test func theMacsWidgetsKeepTheirColorsInEveryRenderingMode() {
        typealias W = WidgetCardView<EmptyView>
        #expect(W.shading(fullColor: false, asked: .theme, onPhone: false) == .theme)
        #expect(W.shading(fullColor: true, asked: .theme, onPhone: false) == .theme)
        #expect(W.shading(fullColor: false, asked: .theme, onPhone: true) == .brightness)
        #expect(W.shading(fullColor: true, asked: .theme, onPhone: true) == .theme)
        // Pictures and tests may ask for brightness outright.
        #expect(W.shading(fullColor: true, asked: .brightness, onPhone: true) == .brightness)
    }
}
