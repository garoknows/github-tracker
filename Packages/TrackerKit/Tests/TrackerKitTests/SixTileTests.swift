import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The sixth stat tile on iPhone and iPad: "Last 7 Days", seven days ending on the day the streak
/// tile names (the Mac's menu bar number whenever GitHub's newest day is active). Not "Today":
/// GitHub's day is a UTC day, so a "Today" tile reads 0 every evening west of UTC.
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

    // MARK: The end date (Phase 3b)

    /// A year of days ending on GitHub's newest day, with the given counts on the last days (oldest
    /// first) and one contribution on every tenth day before them.
    static func calendar(endingOn last: CivilDate, lastCounts: [Int]) -> ContributionCalendar {
        let start = last.adding(days: -364)
        let days = (0..<365).map { i -> ContributionDay in
            let fromEnd = 364 - i
            let count = fromEnd < lastCounts.count ? lastCounts[lastCounts.count - 1 - fromEnd] : (i % 10 == 0 ? 1 : 0)
            return ContributionDay(date: start.adding(days: i), count: count, level: count == 0 ? 0 : min(4, 1 + count / 10))
        }
        return ContributionCalendar(days: days)
    }

    func tiles(_ calendar: ContributionCalendar, today: CivilDate) -> (seven: ProfileCardView.Tile, streak: ProfileCardView.Tile) {
        let snap = ProfileSnapshot(profile: mira.profile, calendar: calendar, overview: .off, fetchedAt: mira.fetchedAt)
        let items = card(snap, today: today).sixTileItems
        return (items.first { $0.title == "Last 7 Days" }!, items.first { $0.title == "Current Streak" }!)
    }

    /// Seen on a run late in the evening of Dec 9, 2026, west of UTC: GitHub (UTC) already lists Dec 10, still
    /// empty; the last active day is Dec 9. Both tiles name Dec 9, and the seven days are the seven
    /// that end there.
    @Test func bothTilesNameTheSameEndDateWhileGitHubsNewestDayIsStillEmpty() {
        let dec10 = CivilDate(year: 2026, month: 12, day: 10)
        //                                              Dec 3  4   5  6  7   8   9  10
        let calendar = Self.calendar(endingOn: dec10, lastCounts: [13, 31, 7, 0, 0, 41, 96, 0])
        let t = tiles(calendar, today: dec10.adding(days: -1))
        #expect(t.streak.subtitle == "Through Dec 9")
        #expect(t.seven.subtitle == "Through Dec 9")
        #expect(t.seven.value == "188", "the seven days Dec 3 to Dec 9: 13 + 31 + 7 + 0 + 0 + 41 + 96")
        #expect(!t.seven.subtitle.contains("Dec 10"), "a date that looks like tomorrow")
    }

    /// Once GitHub's newest day has a contribution, both tiles end there, and the date (which can
    /// look like tomorrow in the evening west of UTC) always comes with the word "Through".
    @Test func bothTilesMoveToGitHubsNewestDayOnceItIsActive() {
        let dec10 = CivilDate(year: 2026, month: 12, day: 10)
        let calendar = Self.calendar(endingOn: dec10, lastCounts: [13, 31, 7, 0, 0, 41, 96, 3])
        for local in [dec10.adding(days: -1), dec10] {
            let t = tiles(calendar, today: local)
            #expect(t.streak.subtitle == "Through Dec 10")
            #expect(t.seven.subtitle == "Through Dec 10")
            #expect(t.seven.value == "178", "Dec 4 to Dec 10: 31 + 7 + 0 + 0 + 41 + 96 + 3")
        }
    }

    /// Every case of the last two days being empty or not, seen from the day before GitHub's newest
    /// day, on it and the day after: whenever the streak tile names a day, the seven-day tile names
    /// the same one; it never shows a bare range; and its number is the seven days ending on the day it names.
    @Test func theSevenDayTileNeverDisagreesWithTheStreakTile() {
        let last = CivilDate(year: 2026, month: 3, day: 1)
        var compared = 0
        for (before, newest) in [(0, 0), (0, 17), (23, 0), (23, 17)] {
            let calendar = Self.calendar(endingOn: last, lastCounts: [5, 0, 9, 2, 0, 11, 4, before, newest])
            for local in [last.adding(days: -1), last, last.adding(days: 1)] {
                let t = tiles(calendar, today: local)
                #expect(t.seven.subtitle.hasPrefix("Through "), "\(t.seven.subtitle)")
                #expect(!t.seven.subtitle.contains("–"))
                if t.streak.subtitle.hasPrefix("Through ") {
                    #expect(t.seven.subtitle == t.streak.subtitle, "before \(before), newest \(newest), seen on \(local)")
                    compared += 1
                }
                let seven = calendar.lastSevenDays(forLocal: local)
                #expect(seven.count == 7)
                #expect(t.seven.subtitle == Labels.through(seven[6].date))
                #expect(t.seven.value == seven.reduce(0) { $0 + $1.count }.formatted())
                #expect(zip(seven, seven.dropFirst()).allSatisfy { $0.date.adding(days: 1) == $1.date }, "seven days in a row")
            }
        }
        #expect(compared >= 6, "too few cases had a streak to compare: \(compared)")
    }

    /// The Lock Screen's 7-day number and squares are the tile's seven days.
    @Test func theLockScreenCountsTheSameSevenDays() {
        let dec10 = CivilDate(year: 2026, month: 12, day: 10)
        let calendar = Self.calendar(endingOn: dec10, lastCounts: [13, 31, 7, 0, 0, 41, 96, 0])
        let snap = ProfileSnapshot(profile: mira.profile, calendar: calendar, overview: .off, fetchedAt: mira.fetchedAt)
        let local = dec10.adding(days: -1)
        let week = LockWidgetView.week(snap, today: local)
        #expect(week.map(\.date) == calendar.lastSevenDays(forLocal: local).map(\.date))
        #expect(week.last?.date == CivilDate(year: 2026, month: 12, day: 9))
        #expect(week.reduce(0) { $0 + $1.count } == 188)
    }

    /// The Mac's menu bar number and strip are not changed by this (1.3.0 keeps working as released):
    /// they still show GitHub's newest seven days, the empty newest day included.
    @Test func theMacsMenuBarNumberIsUntouched() {
        let dec10 = CivilDate(year: 2026, month: 12, day: 10)
        let calendar = Self.calendar(endingOn: dec10, lastCounts: [13, 31, 7, 0, 0, 41, 96, 0])
        let snap = ProfileSnapshot(profile: mira.profile, calendar: calendar, overview: .off, fetchedAt: mira.fetchedAt)
        let local = dec10.adding(days: -1)
        #expect(MenuBarNumber.lastSevenDays.value(for: snap, today: local) == 175, "Dec 4 to Dec 10: 31 + 7 + 0 + 0 + 41 + 96 + 0")
        #expect(MenuBarIcon.stripDays(calendar, today: local).last?.date == dec10)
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
        // Under it: the last of the seven days, as GitHub dates it (the sample's newest day is active).
        #expect(try #require(mira.calendar.days.last).count > 0)
        #expect(tile.subtitle == "Through Oct 26")
    }

    /// The evening west of UTC: GitHub's newest day is already the viewer's tomorrow. The tile counts
    /// it, like the heading total does, and says so with GitHub's dates.
    @Test func last7DaysCountsGitHubsNewestDayInTheEveningWestOfUTC() throws {
        let evening = today.adding(days: -1)
        let tile = try #require(card(mira, today: evening).sixTileItems.first { $0.title == "Last 7 Days" })
        #expect(tile.value == MenuBarNumber.lastSevenDays.value(for: mira, today: evening)?.formatted())
        #expect(tile.subtitle == "Through Oct 26")
        // Early morning east of UTC: the viewer's day has no square yet; the newest seven that exist.
        let ahead = today.adding(days: 1)
        let early = try #require(card(mira, today: ahead).sixTileItems.first { $0.title == "Last 7 Days" })
        #expect(early.subtitle == "Through Oct 26")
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
