import Foundation
import Testing
@testable import TrackerKit

/// The parts of the app model the iPhone app adds: refresh on opening when data is old, the sample
/// mode UI tests run in, and opening a card from a widget link. Shared code, so they run on the Mac too.
@MainActor
@Suite("iPhone app model")
struct PhoneModelTests {
    func model(_ t: FakeTransport, favorites: [String]) -> AppModel {
        let prefs = Preferences(defaults: scratchDefaults())
        prefs.favorites = favorites
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: tempCache(), tokens: MemoryTokenStore())
        return AppModel(loader: loader, prefs: prefs, reloadWidgets: {})
    }

    func snapshot(_ login: String, fetchedAt: Date) -> ProfileSnapshot {
        let s = SampleData.snapshot(login: login, name: login)
        return ProfileSnapshot(profile: s.profile, calendar: s.calendar, overview: s.overview, fetchedAt: fetchedAt)
    }

    @Test func theStalenessLimitIs15Minutes() {
        #expect(AppModel.staleAfter == 15 * 60)
    }

    @Test func openingTheAppRefreshesOnlyDataOlderThan15Minutes() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let m = model(t, favorites: ["garoknows", "mira-builds"])
        let now = Date()
        // 14 minutes old: left alone. 16 minutes old: refreshed.
        m.setResult(LoadResult(snapshot: snapshot("mira-builds", fetchedAt: now.addingTimeInterval(-14 * 60)), error: nil), for: "mira-builds")
        m.setResult(LoadResult(snapshot: snapshot("garoknows", fetchedAt: now.addingTimeInterval(-16 * 60)), error: nil), for: "garoknows")
        await m.refreshIfStale(now: now)
        #expect(t.count("/users/garoknows/contributions") == 1)
        #expect(t.count("/users/mira-builds/contributions") == 0)
        #expect(m.results["garoknows"]?.snapshot?.calendar.total == 93)
    }

    @Test func aFavoriteWithNothingLoadedIsRefreshedOnOpening() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let m = model(t, favorites: ["garoknows"])
        await m.refreshIfStale()
        #expect(t.count("/users/garoknows/contributions") == 1)
    }

    // MARK: Sample mode

    @Test func sampleModeStartsWithThreeMadeUpPeopleAndNoNetwork() async {
        let m = AppModel.sample()
        #expect(m.isSample)
        #expect(m.favorites == ["mira-builds", "nightshift-dev", "octo-sample"])
        for login in m.favorites {
            #expect(m.results[login]?.snapshot != nil)
            #expect(m.offlineMessage(for: login) == nil)
        }
        // Neither opening the app nor pulling to refresh replaces the made-up data with an offline error.
        await m.refreshIfStale(now: Date().addingTimeInterval(3600))
        await m.pullToRefresh()
        for login in m.favorites {
            #expect(m.results[login]?.snapshot != nil)
            #expect(m.results[login]?.error == nil)
        }
        #expect(!m.hasToken)
    }

    @Test func sampleModeAddsAMadeUpPersonAndStillRefusesTheRest() async {
        let m = AppModel.sample(favorites: [])
        #expect(m.isSample && m.favorites.isEmpty)
        #expect(await m.addPerson("@mira-builds") == nil)
        #expect(m.favorites == ["mira-builds"])
        #expect(m.results["mira-builds"]?.snapshot?.login == "mira-builds")
        #expect(await m.addPerson("Mira-Builds") == "@mira-builds is already in your favorites.")
        #expect(await m.addPerson("not a name!") == "'not a name!' isn't a valid GitHub username. Use letters, numbers and single hyphens.")
        // Anyone who isn't made up needs the network, which sample mode doesn't have.
        #expect(await m.addPerson("zz-nobody-9") == TrackerError.offline.errorDescription)
        #expect(m.favorites == ["mira-builds"])
    }

    @Test func aRealModelIsNotInSampleMode() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let m = model(t, favorites: [])
        #expect(!m.isSample)
        // addPerson is plain add there: the made-up names get no shortcut.
        #expect(await m.addPerson("mira-builds") != nil)
        #expect(await m.addPerson("garoknows") == nil)
        #expect(m.favorites == ["garoknows"])
    }

    // MARK: Widget links

    @Test func aWidgetLinkShowsThatPersonsCard() {
        let m = AppModel.sample()
        #expect(m.index == 0)
        #expect(m.showCard(for: "OCTO-sample"))
        #expect(m.current == "octo-sample")
        #expect(!m.showCard(for: "zz-nobody-9"))
        #expect(m.current == "octo-sample")
    }
}
