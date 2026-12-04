import Foundation

/// A transport that never reaches the network: every request fails as if the device were offline.
struct NoNetworkTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}

/// The made-up people shown in sample mode. The same handles as the website demo and the Mac pictures.
public enum SampleProfiles {
    public static let logins = ["mira-builds", "nightshift-dev", "octo-sample"]

    public static func all(today: CivilDate = CivilDate(Date()), fetchedAt: Date = Date().addingTimeInterval(-240)) -> [ProfileSnapshot] {
        let years = (0...4).map { today.year - $0 }
        let mira = SampleData.snapshot(login: "mira-builds", name: "mira-builds", today: today, seed: 42)
        let night = SampleData.snapshot(login: "nightshift-dev", name: "nightshift-dev", today: today, seed: 99)
        let octo = SampleData.snapshot(login: "octo-sample", name: "octo-sample", today: today, seed: 7)
        return [
            ProfileSnapshot(profile: mira.profile, calendar: mira.calendar,
                            overview: .available(ActivityOverview(commits: 62, issues: 14, pullRequests: 16, codeReview: 8), source: .publicProfile),
                            fetchedAt: fetchedAt, years: years),
            ProfileSnapshot(profile: night.profile, calendar: night.calendar, overview: .off, fetchedAt: fetchedAt, years: nil),
            ProfileSnapshot(profile: octo.profile, calendar: octo.calendar, overview: octo.overview, fetchedAt: fetchedAt, years: nil),
        ]
    }
}

extension AppModel {
    /// A model filled with made-up people that never touches the network, the Keychain or the real
    /// saved settings. The iPhone app uses it when started with a launch argument, so UI tests and
    /// pictures never depend on GitHub.
    public static func sample(favorites: [String] = SampleProfiles.logins, today: CivilDate = CivilDate(Date()),
                              fetchedAt: Date = Date().addingTimeInterval(-240)) -> AppModel {
        let suite = "TrackerSampleMode-\(UUID().uuidString)"
        let prefs = Preferences(defaults: UserDefaults(suiteName: suite) ?? .standard)
        prefs.favorites = favorites
        let cache = DiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true))
        let loader = ProfileLoader(client: GitHubClient(transport: NoNetworkTransport()), cache: cache, tokens: MemoryTokenStore())
        let model = AppModel(loader: loader, prefs: prefs, reloadWidgets: {})
        model.sampleProfiles = SampleProfiles.all(today: today, fetchedAt: fetchedAt)
        for snapshot in model.sampleProfiles where favorites.contains(snapshot.login) {
            model.setResult(LoadResult(snapshot: snapshot, error: nil), for: snapshot.login)
        }
        return model
    }

    /// Adding a person from the iPhone screens. In sample mode the made-up people are added without
    /// the network; everything else goes through `add`, with its usual messages.
    public func addPerson(_ input: String) async -> String? {
        if isSample, let login = try? Username.normalize(input),
           let sample = sampleProfiles.first(where: { $0.login.caseInsensitiveCompare(login) == .orderedSame }),
           !favorites.contains(where: { $0.caseInsensitiveCompare(login) == .orderedSame }),
           favorites.count < Self.maxFavorites {
            addSample(sample)
            return nil
        }
        return await add(input)
    }

    /// Pull to refresh: the person shown (and the past year shown with them). Nothing in sample mode.
    public func pullToRefresh() async {
        guard !isSample else { return }
        await refreshCurrent()
    }

    /// Shows this person's card (a tap on a widget). False when they aren't a favorite.
    @discardableResult
    public func showCard(for login: String) -> Bool {
        guard let i = favorites.firstIndex(where: { $0.caseInsensitiveCompare(login) == .orderedSame }) else { return false }
        index = i
        return true
    }
}
