import Foundation
import Testing
@testable import TrackerKit

/// Where the iPad's "Recent Activity" comes from: the current month out of the page every refresh
/// already downloads, and the month before from one more small request, made once per person.
@MainActor
@Suite("Recent activity loading")
struct ActivityLoadingTests {
    func model(_ t: FakeTransport, favorites: [String] = ["garoknows"]) -> AppModel {
        let prefs = Preferences(defaults: scratchDefaults())
        prefs.favorites = favorites
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: tempCache(), tokens: MemoryTokenStore())
        return AppModel(loader: loader, prefs: prefs, reloadWidgets: {})
    }

    /// GitHub's profile fragment as it really comes: the overview chart and the activity list in one page.
    func stubbed(_ t: FakeTransport) throws {
        try stubbedGaro(t)
        t.on("tab=contributions", .init(body: try fixture("overview_on") + (try fixture("activity_month"))))
    }

    @Test func aRefreshReadsTheCurrentMonthFromThePageItAlreadyDownloads() async throws {
        let t = FakeTransport()
        try stubbed(t)
        let m = model(t)
        await m.refresh("garoknows")
        let snapshot = try #require(m.results["garoknows"]?.snapshot)
        #expect(snapshot.activity?.title == "November 2026")
        #expect(snapshot.activity?.groups.first?.rows.first == .init(repository: "mira-builds/zz-lantern-kit", count: 23))
        // The overview is still read from the same page, and nothing more was downloaded than before:
        // the graph, the profile fragment, and name and avatar.
        #expect(snapshot.overview.overview != nil)
        #expect(t.urls.count == 3, "requests: \(t.urls.count)")
        #expect(t.count("tab=overview") == 0)
        // Saved with the card, so it is there offline.
        #expect(m.loader.cache.snapshot(for: "garoknows")?.activity == snapshot.activity)
    }

    @Test func aPageWithoutTheListStillLoadsTheCard() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let m = model(t)
        await m.refresh("garoknows")
        let result = try #require(m.results["garoknows"])
        #expect(result.snapshot?.activity == nil)
        #expect(result.error == nil && result.snapshot?.calendar.total == 93)
        #expect(m.activityMonths(for: "garoknows").isEmpty)
    }

    /// When the profile fragment can't be fetched, the saved list is kept (W12), like the saved chart.
    @Test func aFailedRefreshKeepsTheSavedActivity() async throws {
        let t = FakeTransport()
        try stubbed(t)
        let m = model(t)
        await m.refresh("garoknows")
        t.on("tab=contributions", .init(status: 502))
        await m.refresh("garoknows")
        #expect(m.results["garoknows"]?.snapshot?.activity?.title == "November 2026")
    }

    @Test func theMonthBeforeIsWorkedOutFromGitHubsNewestDay() {
        func range(_ day: String) -> [String] {
            let r = ActivityMonth.monthBefore(CivilDate(day)!)
            return [r.from.description, r.to.description]
        }
        #expect(range("2026-12-04") == ["2026-11-01", "2026-11-30"])
        #expect(range("2026-12-31") == ["2026-11-01", "2026-11-30"])
        #expect(range("2027-01-01") == ["2026-12-01", "2026-12-31"])
        #expect(range("2026-03-15") == ["2026-02-01", "2026-02-28"])
        #expect(range("2028-03-01") == ["2028-02-01", "2028-02-29"])
    }

    @Test func theMonthBeforeIsOneRequestMadeOncePerPerson() async throws {
        let t = FakeTransport()
        try stubbed(t)
        t.on("tab=overview", .init(body: try fixture("activity_month").replacingOccurrences(of: "November <span", with: "September <span")))
        let m = model(t)
        await m.refresh("garoknows")
        let before = t.urls.count
        await m.loadEarlierActivity(for: "garoknows")
        #expect(t.urls.count == before + 1)
        // GitHub's newest day in the saved graph is in October 2026, so the month before is September.
        let request = try #require(t.requests.last)
        let url = try #require(request.url?.absoluteString)
        #expect(url == "https://github.com/garoknows?tab=overview&from=2026-09-01&to=2026-09-30&include_header=no")
        #expect(request.value(forHTTPHeaderField: "X-Requested-With") == "XMLHttpRequest")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(m.earlierActivity["garoknows"]?.title == "September 2026")
        #expect(m.activityMonths(for: "garoknows").map(\.title) == ["November 2026", "September 2026"])
        // Asked again (the panel appears again, another refresh): no second download.
        await m.loadEarlierActivity(for: "garoknows")
        await m.refresh("garoknows")
        await m.loadEarlierActivity(for: "garoknows")
        #expect(t.count("tab=overview") == 1)
    }

    /// W7: when the month before can't be loaded or read, it is simply not shown, and may be tried again.
    @Test func aFailedEarlierMonthShowsNothingAndCanBeTriedAgain() async throws {
        let t = FakeTransport()
        try stubbed(t)
        t.on("tab=overview", .init(status: 502))
        let m = model(t)
        await m.refresh("garoknows")
        await m.loadEarlierActivity(for: "garoknows")
        #expect(m.earlierActivity["garoknows"] == nil)
        #expect(m.activityMonths(for: "garoknows").map(\.title) == ["November 2026"])
        #expect(m.results["garoknows"]?.error == nil, "a failed extra month must not mark the card as failed")
        t.on("tab=overview", .init(body: "<html>no list here</html>"))
        await m.loadEarlierActivity(for: "garoknows")
        #expect(m.earlierActivity["garoknows"] == nil)
        t.on("tab=overview", .init(body: try fixture("activity_empty")))
        await m.loadEarlierActivity(for: "garoknows")
        #expect(m.earlierActivity["garoknows"]?.title == "December 2026")
        #expect(t.count("tab=overview") == 3)
    }

    @Test func nothingIsAskedForSomeoneWithNoCardOrWhoWasRemoved() async throws {
        let t = FakeTransport()
        try stubbed(t)
        let m = model(t)
        await m.loadEarlierActivity(for: "garoknows") // nothing loaded yet: no date to work from
        await m.loadEarlierActivity(for: "zz-not-a-favorite")
        #expect(t.count("tab=overview") == 0)
        await m.refresh("garoknows")
        t.on("tab=overview", .init(body: try fixture("activity_empty")))
        await m.loadEarlierActivity(for: "garoknows")
        m.remove("garoknows")
        #expect(m.earlierActivity["garoknows"] == nil)
    }

    /// Sample mode has made-up activity and never asks the network for more.
    @Test func sampleModeShowsMadeUpActivityWithoutTheNetwork() async {
        let m = AppModel.sample()
        await m.loadEarlierActivity(for: "mira-builds")
        let months = m.activityMonths(for: "mira-builds")
        #expect(months.count == 2)
        #expect(months.allSatisfy { month in month.groups.flatMap(\.rows).allSatisfy { $0.repository.contains("zz-") } }, "sample repositories must look made up")
        // One sample person has a quiet month, so that state is in the pictures too.
        #expect(m.activityMonths(for: "octo-sample").first?.groups.isEmpty == true)
    }

    // MARK: Review findings

    /// The app is left running over a month change: the "month before" must follow, not stay the
    /// month it was when first loaded.
    @Test func theMonthBeforeFollowsWhenTheMonthChanges() async throws {
        let t = FakeTransport()
        try stubbed(t)
        t.on("tab=overview", .init(body: try fixture("activity_empty").replacingOccurrences(of: "December 2026", with: "September 2026")))
        let m = model(t)
        await m.refresh("garoknows")
        await m.loadEarlierActivity(for: "garoknows")
        #expect(m.earlierActivity["garoknows"]?.title == "September 2026")
        // A later refresh brings a graph whose newest day is in the next month.
        let snapshot = try #require(m.results["garoknows"]?.snapshot)
        let last = try #require(snapshot.calendar.days.last)
        let next = ContributionDay(date: CivilDate(year: last.date.year, month: last.date.month, day: 1).adding(days: 32), count: 1, level: 1)
        m.setResult(LoadResult(snapshot: ProfileSnapshot(profile: snapshot.profile, calendar: ContributionCalendar(days: snapshot.calendar.days + [next]),
                                                         overview: snapshot.overview, fetchedAt: snapshot.fetchedAt, years: snapshot.years,
                                                         activity: ActivityMonth(title: "November 2026", groups: [])), error: nil), for: "garoknows")
        t.on("tab=overview", .init(body: try fixture("activity_empty").replacingOccurrences(of: "December 2026", with: "October 2026")))
        await m.loadEarlierActivity(for: "garoknows")
        #expect(t.urls.last?.contains("from=2026-10-01&to=2026-10-31") == true)
        #expect(m.activityMonths(for: "garoknows").map(\.title) == ["November 2026", "October 2026"])
    }

    /// The same month never shows twice (the kept list and the "month before" can coincide when a
    /// refresh fails around a month change).
    @Test func theSameMonthIsNeverListedTwice() async throws {
        let t = FakeTransport()
        try stubbed(t)
        t.on("tab=overview", .init(body: try fixture("activity_month")))
        let m = model(t)
        await m.refresh("garoknows")
        await m.loadEarlierActivity(for: "garoknows")
        #expect(m.earlierActivity["garoknows"]?.title == "November 2026")
        #expect(m.activityMonths(for: "garoknows").map(\.title) == ["November 2026"])
    }
}
