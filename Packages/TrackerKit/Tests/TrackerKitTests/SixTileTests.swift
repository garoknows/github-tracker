import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The sixth stat tile on iPhone and iPad: "Last 7 Days", the same number as the Mac's menu bar
/// option. Not "Today": GitHub's day is a UTC day, so a "Today" tile reads 0 every evening west of UTC.
@MainActor
@Suite("Six stat tiles")
struct SixTileTests {
    let mira = ScreenshotTests.mira()
    let today = ScreenshotTests.today

    func card(_ snapshot: ProfileSnapshot, today: CivilDate, period: ProfileCardView.Period = .lastYear) -> ProfileCardView {
        ProfileCardView(snapshot: snapshot, theme: .green, today: today, period: period)
    }

    @Test func sixTilesInPairsAndTheMacCardKeepsFive() {
        let c = card(mira, today: today)
        #expect(c.sixTileItems.map(\.title) == ["Total", "Last 7 Days", "Best Day", "Average", "Current Streak", "Longest Streak"])
        #expect(c.tileItems.map(\.title) == ["Total", "Best Day", "Average", "Current Streak", "Longest Streak"])
        // The five shared tiles are the very same tiles, only with one more between them.
        #expect(c.sixTileItems.filter { $0.title != "Last 7 Days" } == c.tileItems)
        #expect(!c.sixTileItems.contains { $0.title.lowercased().contains("today") })
    }

    @Test func last7DaysIsTheMenuBarsNumber() throws {
        let c = card(mira, today: today)
        let tile = try #require(c.sixTileItems.first { $0.title == "Last 7 Days" })
        let menuBar = try #require(MenuBarNumber.lastSevenDays.value(for: mira, today: today))
        #expect(menuBar > 0, "the sample person should have recent activity, or this proves little")
        #expect(tile.value == menuBar.formatted())
        // By hand: the newest seven days GitHub lists.
        let seven = mira.calendar.days.suffix(7)
        #expect(tile.value == seven.reduce(0) { $0 + $1.count }.formatted())
        // Under it: the seven days, as GitHub dates them.
        #expect(tile.subtitle == "Oct 20 – Oct 26")
    }

    /// The evening west of UTC: GitHub's newest day is already the viewer's tomorrow. The tile counts
    /// it, like the heading total does, and says so with GitHub's dates.
    @Test func last7DaysCountsGitHubsNewestDayInTheEveningWestOfUTC() throws {
        let evening = today.adding(days: -1)
        let tile = try #require(card(mira, today: evening).sixTileItems.first { $0.title == "Last 7 Days" })
        #expect(tile.value == MenuBarNumber.lastSevenDays.value(for: mira, today: evening)?.formatted())
        #expect(tile.subtitle == "Oct 20 – Oct 26")
        // Early morning east of UTC: the viewer's day has no square yet; the newest seven that exist.
        let ahead = today.adding(days: 1)
        let early = try #require(card(mira, today: ahead).sixTileItems.first { $0.title == "Last 7 Days" })
        #expect(early.subtitle == "Oct 20 – Oct 26")
    }

    @Test func nobodyActiveShowsZeroNotADash() throws {
        let empty = ContributionCalendar(days: ProfileCardView.blankDays(2026).filter { $0.date <= today })
        let snap = ProfileSnapshot(profile: mira.profile, calendar: empty, overview: .off, fetchedAt: mira.fetchedAt)
        let tile = try #require(card(snap, today: today).sixTileItems.first { $0.title == "Last 7 Days" })
        #expect(tile.value == "0")
    }

    /// A past year has no "last 7 days"; its sixth tile is the month with the most contributions.
    @Test func aPastYearShowsItsBestMonthInstead() throws {
        let year = try GraphLayoutTests.pastYear()
        let c = card(mira, today: today, period: .year(year))
        #expect(c.sixTileItems.map(\.title) == ["Total", "Best Month", "Best Day", "Average", "Active Days", "Longest Streak"])
        var byMonth = [Int: Int]()
        for day in year.calendar.days { byMonth[day.date.month, default: 0] += day.count }
        let best = try #require(byMonth.max { ($0.value, -$0.key) < ($1.value, -$1.key) })
        let tile = c.sixTileItems[1]
        #expect(tile.value == best.value.formatted())
        #expect(tile.subtitle == Format.monthName(best.key))
        // Still loading, or failed: dashes, like its neighbours.
        let loading = card(mira, today: today, period: .loadingYear(2024)).sixTileItems
        #expect(loading.count == 6)
        #expect(loading[1].title == "Best Month" && loading[1].value == "–" && loading[1].subtitle == "–")
    }

    @Test func everySixthTileLabelIsTitleCase() throws {
        let year = card(mira, today: today, period: .year(try GraphLayoutTests.pastYear()))
        for tile in card(mira, today: today).sixTileItems + year.sixTileItems {
            #expect(TitleCase.isTitleCase(tile.title), "\(tile.title)")
        }
    }

    /// Review finding: a past year with nothing in it has no best month ("–"), like its Best Day.
    @Test func aPastYearWithNothingInItHasNoBestMonth() {
        let empty = YearSnapshot(year: 2024, calendar: ContributionCalendar(days: ProfileCardView.blankDays(2024)), overview: .off, fetchedAt: mira.fetchedAt)
        let tile = card(mira, today: today, period: .year(empty)).sixTileItems[1]
        #expect(tile.title == "Best Month")
        #expect(tile.value == "–" && tile.subtitle == "–", "shows \(tile.value) / \(tile.subtitle)")
        #expect(ProfileCardView.bestMonth(in: ContributionCalendar(days: [])) == nil)
    }
}
