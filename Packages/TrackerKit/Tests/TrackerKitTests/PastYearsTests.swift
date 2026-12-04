import Foundation
import Testing
@testable import TrackerKit

/// The year buttons under the graph: which years GitHub offers, loading one past calendar year,
/// its stats, and how the app model keeps and forgets them. All data here is made up.
@Suite("Past years")
struct PastYearsTests {
    // MARK: The year list

    @Test func readsTheYearListNewestFirst() throws {
        #expect(YearParser.years(in: try fixture("contributions_years")) == [2026, 2025, 2024, 2023, 2022, 2021])
    }

    @Test func noYearListMeansNoYears() throws {
        #expect(YearParser.years(in: try fixture("overview_on")).isEmpty)
        #expect(YearParser.years(in: "").isEmpty)
    }

    @Test func repeatedAndOddYearLinksAreIgnored() {
        let html = #"<a id="year-link-2024" class="js-year-link"></a><a id="year-link-2025"></a>"#
            + #"<a id="year-link-2024"></a><a id="year-link-12345"></a><a id="year-link-abcd"></a><a id="year-link-1999"></a>"#
        // GitHub started in 2008, so a year before that can't be real.
        #expect(YearParser.years(in: html) == [2025, 2024])
    }

    // MARK: Loading one past year

    @Test func pastYearURLCoversTheWholeCalendarYear() async throws {
        let t = FakeTransport()
        t.on("/users/quillon-vex/contributions", .init(body: "x"))
        _ = try await GitHubClient(transport: t).calendarHTML(for: "quillon-vex", year: 2025)
        #expect(t.urls == ["https://github.com/users/quillon-vex/contributions?from=2025-01-01&to=2025-12-31"])
    }

    func loader(_ t: FakeTransport) -> ProfileLoader {
        ProfileLoader(client: GitHubClient(transport: t), cache: tempCache(), tokens: MemoryTokenStore())
    }

    @Test func loadsAPastYearWithItsOwnOverviewInOneRequest() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let y = try await loader(t).loadYear("quillon-vex", year: 2025).get()
        #expect(t.urls.count == 1)
        #expect(y.year == 2025)
        #expect(y.calendar.days.count == 365)
        #expect(y.calendar.days.first?.date == CivilDate("2025-01-01"))
        #expect(y.calendar.days.last?.date == CivilDate("2025-12-31"))
        #expect(y.calendar.total == 638)
        #expect(y.overview == .available(ActivityOverview(commits: 61, issues: 9, pullRequests: 23, codeReview: 7),
                                         source: .publicProfile))
    }

    @Test func aPastYearWithTheOverviewTurnedOffSaysSo() async throws {
        let t = FakeTransport()
        t.on("from=2023-01-01", .init(body: try fixture("calendar_year_overview_off")))
        let y = try await loader(t).loadYear("quillon-vex", year: 2023).get()
        #expect(y.calendar.total == 645)
        #expect(y.overview == .off)
    }

    @Test func daysOutsideTheYearAreLeftOut() async throws {
        func cell(_ date: String, _ i: Int, _ text: String) -> String {
            #"<td data-date="\#(date)" id="d-\#(i)" data-level="1" class="ContributionCalendar-day"></td>"#
                + #"<tool-tip for="d-\#(i)">\#(text)</tool-tip>"#
        }
        let html = cell("2024-12-31", 1, "5 contributions on December 31st.")
            + cell("2025-01-01", 2, "2 contributions on January 1st.")
            + cell("2025-12-31", 3, "3 contributions on December 31st.")
            + cell("2026-01-01", 4, "7 contributions on January 1st.")
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: html))
        let y = try await loader(t).loadYear("quillon-vex", year: 2025).get()
        #expect(y.calendar.days.map(\.date.description) == ["2025-01-01", "2025-12-31"])
        #expect(y.calendar.total == 5)
    }

    @Test func pastYearFailuresSayWhatHappened() async throws {
        let notFound = FakeTransport()
        #expect(await loader(notFound).loadYear("nobody-zz9", year: 2025) == .failure(.userNotFound("nobody-zz9")))

        let offline = FakeTransport()
        offline.offline = true
        #expect(await loader(offline).loadYear("quillon-vex", year: 2025) == .failure(.offline))

        let changed = FakeTransport()
        changed.on("from=2025-01-01", .init(body: "<div>a page with no graph</div>"))
        #expect(await loader(changed).loadYear("quillon-vex", year: 2025) == .failure(.markupChanged))

        let noCounts = FakeTransport()
        noCounts.on("from=2025-01-01", .init(body: #"<td data-date="2025-03-04" id="d-1" data-level="2" class="ContributionCalendar-day"></td>"#))
        #expect(await loader(noCounts).loadYear("quillon-vex", year: 2025) == .failure(.countsUnreadable))
    }

    @Test func pastYearMessagesNameTheYear() {
        #expect(TrackerError.offline.pastYearMessage(2025) == "Couldn't reach GitHub to load 2025. Check your internet connection.")
        #expect(TrackerError.markupChanged.pastYearMessage(2024) == "GitHub changed its page, so 2024 can't be shown. Check for an app update.")
        #expect(TrackerError.countsUnreadable.pastYearMessage(2024) == "GitHub changed its page, so 2024 can't be shown. Check for an app update.")
        #expect(TrackerError.server(status: 502).pastYearMessage(2023) == "GitHub returned an error (502) for 2023. Try again in a few minutes.")
        #expect(TrackerError.userNotFound("nobody-zz9").pastYearMessage(2023) == "No GitHub user named 'nobody-zz9'. Check the spelling.")
        let limited = TrackerError.rateLimited(until: Date().addingTimeInterval(600)).pastYearMessage(2023)
        #expect(limited.hasPrefix("GitHub asked us to slow down. Try again in about"))
        #expect(!limited.contains("Trying again"), "past years aren't retried on their own, so don't promise it")
    }

    // MARK: Stats for a past year

    @Test func pastYearStats() throws {
        let cal = try CalendarParser.parse(try fixture("calendar_year"))
        let s = ContributionStats(calendar: cal, today: CivilDate("2025-12-31")!)
        #expect(s.total == 638)
        #expect(s.bestDay == ContributionDay(date: CivilDate("2025-08-17")!, count: 41, level: 4))
        #expect(s.activeDays == 173)
        #expect(s.longestStreak == .init(length: 10, start: CivilDate("2025-03-01"), end: CivilDate("2025-03-10")))
        #expect(abs(s.averagePerDay - 638.0 / 365.0) < 0.0001)
    }

    @Test func activeDaysCountsOnlyDaysWithContributions() {
        let d = CivilDate("2025-06-01")!
        let cal = ContributionCalendar(days: [
            ContributionDay(date: d, count: 0, level: 0),
            ContributionDay(date: d.adding(days: 1), count: 4, level: 2),
            ContributionDay(date: d.adding(days: 2), count: 0, level: 0),
            ContributionDay(date: d.adding(days: 3), count: 1, level: 1),
        ])
        #expect(ContributionStats(calendar: cal, today: d.adding(days: 3)).activeDays == 2)
    }

    // MARK: The year list rides along with every refresh

    @Test func refreshSavesTheYearList() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        t.on("tab=contributions", .init(body: try fixture("contributions_years")))
        let cache = tempCache()
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: cache, tokens: MemoryTokenStore())
        let result = await loader.load("garoknows")
        #expect(result.snapshot?.years == [2026, 2025, 2024, 2023, 2022, 2021])
        #expect(cache.snapshot(for: "garoknows")?.years == [2026, 2025, 2024, 2023, 2022, 2021])
        // Still one request per page: the year list costs nothing extra.
        #expect(t.count("tab=contributions") == 1)
    }

    @Test func theYearListSurvivesAnOverviewHiccup() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        t.on("tab=contributions", .init(body: try fixture("contributions_years")))
        let cache = tempCache()
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: cache, tokens: MemoryTokenStore())
        _ = await loader.load("garoknows")

        t.on("tab=contributions", .init(status: 502))
        let second = await loader.load("garoknows")
        #expect(second.snapshot?.years == [2026, 2025, 2024, 2023, 2022, 2021])
    }

    @Test func aCacheSavedBeforeYearsExistedStillLoads() throws {
        let cache = tempCache()
        let old = ProfileSnapshot(profile: GitHubProfile(login: "quillon-vex", name: nil, avatarURL: nil),
                                  calendar: try CalendarParser.parse(try fixture("calendar_active")),
                                  overview: .off, fetchedAt: Date(timeIntervalSince1970: 1_793_030_000))
        cache.save(old, profileFetchedAt: old.fetchedAt)
        let file = cache.directory.appendingPathComponent("quillon-vex.json")
        let json = try String(contentsOf: file, encoding: .utf8)
        #expect(!json.contains("\"years\""), "the saved file should look like a 1.2.0 cache")
        let read = try #require(cache.snapshot(for: "quillon-vex"))
        #expect(read.years == nil)
        #expect(read.calendar == old.calendar)
    }
}

/// The app model's side: which buttons show, loading once, and going back to the last 12 months.
@MainActor
@Suite("Past years in the app")
struct PastYearsModelTests {
    func model(_ t: FakeTransport, favorites: [String]) -> AppModel {
        let prefs = Preferences(defaults: scratchDefaults())
        prefs.favorites = favorites
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: tempCache(), tokens: MemoryTokenStore())
        return AppModel(loader: loader, prefs: prefs, reloadWidgets: {})
    }

    func snapshot(_ login: String, lastDay: String, years: [Int]?) -> ProfileSnapshot {
        let s = SampleData.snapshot(login: login, name: "Quillon Vex", today: CivilDate(lastDay)!, seed: 5)
        return ProfileSnapshot(profile: s.profile, calendar: s.calendar, overview: s.overview, fetchedAt: s.fetchedAt, years: years)
    }

    func show(_ m: AppModel, _ snap: ProfileSnapshot) {
        m.setResult(LoadResult(snapshot: snap, error: nil), for: snap.login)
    }

    @Test func upToFourYearsBeforeTheCurrentOne() {
        let m = model(FakeTransport(), favorites: ["quillon-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025, 2024, 2023, 2022, 2021]))
        #expect(m.currentYear(for: "quillon-vex") == 2026)
        #expect(m.pastYears(for: "quillon-vex") == [2025, 2024, 2023, 2022])
    }

    @Test func theCurrentYearIsGitHubsYear() {
        // New Year's Eve evening in the Americas: GitHub's newest (UTC) day is already January 1.
        let m = model(FakeTransport(), favorites: ["quillon-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2027-01-01", years: [2027, 2026, 2025]))
        #expect(m.currentYear(for: "quillon-vex") == 2027)
        #expect(m.pastYears(for: "quillon-vex") == [2026, 2025])
    }

    @Test func noYearListMeansNoButtons() {
        let m = model(FakeTransport(), favorites: ["quillon-vex", "other-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: nil))
        show(m, snapshot("other-vex", lastDay: "2026-11-30", years: [2026]))
        #expect(m.pastYears(for: "quillon-vex").isEmpty)
        #expect(m.pastYears(for: "other-vex").isEmpty)
        #expect(m.pastYears(for: "not-a-favorite").isEmpty)
    }

    @Test func pickingAYearLoadsItOnce() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["quillon-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))

        await m.selectYear(2025)
        #expect(m.selectedYear == 2025)
        guard case .loaded(let y)? = m.yearLoad(for: "quillon-vex", year: 2025) else {
            Issue.record("2025 didn't load: \(String(describing: m.yearLoad(for: "quillon-vex", year: 2025)))")
            return
        }
        #expect(y.calendar.total == 638)

        await m.selectYear(nil)
        #expect(m.selectedYear == nil)
        await m.selectYear(2025)
        #expect(t.count("from=2025-01-01") == 1)
    }

    @Test func pickingAYearTwiceWhileItLoadsDownloadsOnce() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year"), delay: 0.5))
        let m = model(t, favorites: ["quillon-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))

        let first = Task { await m.selectYear(2025) }
        try await waitUntil { m.yearLoad(for: "quillon-vex", year: 2025) == .loading }
        await m.selectYear(2025)
        await first.value
        #expect(t.count("from=2025-01-01") == 1)
        #expect(t.peakInFlight("from=2025-01-01") == 1)
    }

    @Test func aFailedYearIsTriedAgainWhenPickedAgain() async throws {
        let t = FakeTransport()
        t.offline = true
        let m = model(t, favorites: ["quillon-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))

        await m.selectYear(2025)
        #expect(m.yearLoad(for: "quillon-vex", year: 2025) == .failed(.offline))

        t.offline = false
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        await m.selectYear(2025)
        #expect(m.yearLoad(for: "quillon-vex", year: 2025).map { if case .loaded = $0 { true } else { false } } == true)
    }

    @Test func switchingPeopleGoesBackToTheLast12Months() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["quillon-vex", "other-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))
        await m.selectYear(2025)
        m.next()
        #expect(m.selectedYear == nil)
        m.previous()
        #expect(m.selectedYear == nil)
        await m.selectYear(2025)
        m.index = 1
        #expect(m.selectedYear == nil)
    }

    /// Reordering in Settings can put someone else on the card without changing the card number.
    @Test func reorderingInSettingsGoesBackToTheLast12Months() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["quillon-vex", "other-vex", "third-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))

        await m.selectYear(2025)
        m.makePrimary("other-vex") // card 0 is now someone else
        #expect(m.current == "other-vex")
        #expect(m.selectedYear == nil)

        m.index = 1 // quillon-vex
        await m.selectYear(2025)
        m.moveUp("quillon-vex") // quillon-vex moves to 0, other-vex to card 1
        #expect(m.current == "other-vex")
        #expect(m.selectedYear == nil)

        m.index = 0 // quillon-vex
        await m.selectYear(2025)
        m.move(fromOffsets: IndexSet(integer: 2), toOffset: 0) // third-vex to the front
        #expect(m.current == "third-vex")
        #expect(m.selectedYear == nil)
    }

    @Test func refreshWhileAYearLoadsDownloadsItOnce() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        // A wide margin: the 12-month refresh must finish while the year is still downloading,
        // even on a busy machine; otherwise Refresh would rightly load the finished year again.
        // (10 s since Dec 4, 2026: with 3 s it failed once on CI, where the suite had grown and the
        // refresh took longer than the year's pretend download.)
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year"), delay: 10))
        let m = model(t, favorites: ["garoknows"])
        show(m, snapshot("garoknows", lastDay: "2026-11-30", years: [2026, 2025]))

        let picking = Task { await m.selectYear(2025) }
        try await waitUntil { m.yearLoad(for: "garoknows", year: 2025) == .loading }
        await m.refreshCurrent()
        #expect(m.yearLoad(for: "garoknows", year: 2025) == .loading, "the year finished before Refresh asked for it")
        await picking.value
        #expect(t.count("from=2025-01-01") == 1)
        #expect(t.peakInFlight("from=2025-01-01") == 1)
    }

    @Test func refreshWithAPastYearShownReloadsThatYearToo() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["garoknows"])
        show(m, snapshot("garoknows", lastDay: "2026-11-30", years: [2026, 2025]))
        await m.selectYear(2025)
        await m.refreshCurrent()
        #expect(t.count("from=2025-01-01") == 2)
        #expect(t.count("/users/garoknows/contributions") == 3) // the year twice, the last 12 months once
    }

    @Test func aShownYearStaysWhenItsRefreshFailsForAPassingReason() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["garoknows"])
        show(m, snapshot("garoknows", lastDay: "2026-11-30", years: [2026, 2025]))
        await m.selectYear(2025)

        t.offline = true
        await m.refreshCurrent()
        guard case .loaded(let y)? = m.yearLoad(for: "garoknows", year: 2025) else {
            Issue.record("2025 was replaced by \(String(describing: m.yearLoad(for: "garoknows", year: 2025)))")
            return
        }
        #expect(y.calendar.total == 638)

        // A page GitHub changed is not a passing reason: say so instead of showing old numbers.
        t.offline = false
        t.on("from=2025-01-01", .init(body: "<div>a page with no graph</div>"))
        await m.refreshCurrent()
        #expect(m.yearLoad(for: "garoknows", year: 2025) == .failed(.markupChanged))
    }

    @Test func refreshWithoutAPastYearLeavesYearsAlone() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["garoknows"])
        show(m, snapshot("garoknows", lastDay: "2026-11-30", years: [2026, 2025]))
        await m.selectYear(2025)
        await m.selectYear(nil)
        await m.refreshCurrent()
        #expect(t.count("from=2025-01-01") == 1)
    }

    @Test func removingSomeoneForgetsTheirYears() async throws {
        let t = FakeTransport()
        t.on("from=2025-01-01", .init(body: try fixture("calendar_year")))
        let m = model(t, favorites: ["quillon-vex", "other-vex"])
        show(m, snapshot("quillon-vex", lastDay: "2026-11-30", years: [2026, 2025]))
        await m.selectYear(2025)
        m.remove("quillon-vex")
        #expect(m.yearLoad(for: "quillon-vex", year: 2025) == nil)
        #expect(m.selectedYear == nil)
    }

    @Test func yearButtonLabelsHaveNoThousandsSeparator() {
        #expect(YearPickerView.label(2026) == "2026")
        #expect(YearPickerView.accessibilityLabel(nil, current: 2026) == "Show the last 12 months")
        #expect(YearPickerView.accessibilityLabel(2024, current: 2026) == "Show 2024")
    }
}

/// GitHub's public graph starts a new day at UTC midnight (4 PM in Las Vegas in winter), so in the
/// evening its newest square already carries tomorrow's date. The app keeps GitHub's date and says so.
@Suite("Evening square")
struct EveningSquareTests {
    @Test func aSquareAfterTheLocalDayExplainsItsDate() {
        let note = Format.utcNote(for: CivilDate("2026-12-02")!, localToday: CivilDate("2026-12-01")!)
        #expect(note == "GitHub's date, in UTC. It's Dec 1 here.")
    }

    @Test func todayAndEarlierSquaresHaveNoNote() {
        let today = CivilDate("2026-12-01")!
        #expect(Format.utcNote(for: today, localToday: today) == nil)
        #expect(Format.utcNote(for: CivilDate("2026-11-30")!, localToday: today) == nil)
        // Past years and widgets don't pass a local day: never a note.
        #expect(Format.utcNote(for: CivilDate("2026-12-02")!, localToday: nil) == nil)
    }

    /// East of UTC it's the other way round: the viewer's day is ahead, GitHub's newest square is
    /// their yesterday, and nothing is labelled.
    @Test func eastOfUTCNothingIsLabelled() {
        #expect(Format.utcNote(for: CivilDate("2026-12-01")!, localToday: CivilDate("2026-12-02")!) == nil)
    }

    /// The card hands its local day to the graph for the last 12 months, and not for a past year.
    @MainActor
    @Test func onlyTheLast12MonthsGraphKnowsTheLocalDay() throws {
        #expect(ProfileCardView.graphLocalToday(period: .lastYear, today: CivilDate("2026-12-01")!) == CivilDate("2026-12-01"))
        #expect(ProfileCardView.graphLocalToday(period: .loadingYear(2025), today: CivilDate("2026-12-01")!) == nil)
    }
}
