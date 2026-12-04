import Foundation

/// A transport that never reaches the network: every request fails as if the device were offline.
struct NoNetworkTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}

/// For the UI test that saves a made-up token through the real Settings screen: it answers GitHub's
/// "whose token is this?" question with a made-up name, and is offline for everything else.
struct SampleTokenTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url, url.host == "api.github.com", url.path == "/graphql", request.httpMethod == "POST",
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            throw URLError(.notConnectedToInternet)
        }
        return (Data(#"{"data":{"viewer":{"login":"octo-sample"}}}"#.utf8), response)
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
    /// - Parameter realKeychain: keep the token in the real Keychain (under a name only tests use)
    ///   instead of in memory, and accept any token as belonging to a made-up person.
    ///   - reusedStore: the app passes true, so every launch reuses one throwaway settings file and one
    ///     cache folder (emptied first) instead of leaving a new one behind each time. Tests leave it
    ///     false and each get their own, so they can run side by side.
    public static func sample(favorites: [String] = SampleProfiles.logins, today: CivilDate = CivilDate(Date()),
                              fetchedAt: Date = Date().addingTimeInterval(-240), realKeychain: Bool = false,
                              reusedStore: Bool = false) -> AppModel {
        let suite = reusedStore ? sampleStoreName : "\(sampleStoreName)-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        if reusedStore {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let prefs = Preferences(defaults: defaults)
        prefs.favorites = favorites
        let cache = DiskCache(directory: folder)
        let samples = SampleProfiles.all(today: today, fetchedAt: fetchedAt)
        // Saved copies too, so a refresh that finds no network keeps showing the made-up people.
        for snapshot in samples { cache.save(snapshot, profileFetchedAt: fetchedAt) }
        let transport: HTTPTransport = realKeychain ? SampleTokenTransport() : NoNetworkTransport()
        let tokens: TokenStore = realKeychain ? KeychainTokenStore(service: sampleKeychainService) : MemoryTokenStore()
        let loader = ProfileLoader(client: GitHubClient(transport: transport), cache: cache, tokens: tokens)
        let model = AppModel(loader: loader, prefs: prefs, reloadWidgets: {})
        model.sampleProfiles = samples
        for snapshot in model.sampleProfiles where favorites.contains(snapshot.login) {
            model.setResult(LoadResult(snapshot: snapshot, error: nil), for: snapshot.login)
        }
        return model
    }

    static let sampleStoreName = "TrackerSampleMode"

    /// The Keychain name the token test uses, so it can never touch a real saved token.
    static let sampleKeychainService = "io.github.garoknows.tracker.uitest"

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
