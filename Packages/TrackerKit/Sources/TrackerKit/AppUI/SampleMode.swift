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
        let (this, _) = monthTitles(today: today)
        return [
            ProfileSnapshot(profile: mira.profile, calendar: mira.calendar,
                            overview: .available(ActivityOverview(commits: 62, issues: 14, pullRequests: 16, codeReview: 8), source: .publicProfile),
                            fetchedAt: fetchedAt, years: years, activity: busyMonth(title: this, owner: "mira-builds")),
            ProfileSnapshot(profile: night.profile, calendar: night.calendar, overview: .off, fetchedAt: fetchedAt, years: nil,
                            activity: ActivityMonth(title: this, groups: [
                                .init(kind: .commits, summary: "Created 4 commits in 1 repository",
                                      rows: [.init(repository: "nightshift-dev/zz-moth-lamp", count: 4)]),
                            ])),
            // A quiet month, so that state is seen too.
            ProfileSnapshot(profile: octo.profile, calendar: octo.calendar, overview: octo.overview, fetchedAt: fetchedAt, years: nil,
                            activity: ActivityMonth(title: this, groups: [])),
        ]
    }

    /// "December 2026" and "November 2026" for a day in December 2026.
    static func monthTitles(today: CivilDate) -> (this: String, before: String) {
        let names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let before = ActivityMonth.monthBefore(today).from
        return ("\(names[today.month - 1]) \(today.year)", "\(names[before.month - 1]) \(before.year)")
    }

    /// A made-up month with every kind of line GitHub writes. The repository names are invented.
    static func busyMonth(title: String, owner: String) -> ActivityMonth {
        ActivityMonth(title: title, groups: [
            .init(kind: .commits, summary: "Created 37 commits in 3 repositories", rows: [
                .init(repository: "\(owner)/zz-lantern-kit", count: 23),
                .init(repository: "zz-made-up-org/zz-quill-and-ink", count: 13),
                .init(repository: "\(owner)/zz-paper-boat", count: 1),
            ]),
            .init(kind: .createdRepositories, summary: "Created 1 repository", rows: [.init(repository: "\(owner)/zz-tin-whistle", count: nil)]),
            .init(kind: .pullRequests, summary: "Opened 14 pull requests in 2 repositories", rows: [
                .init(repository: "zz-made-up-org/zz-quill-and-ink", count: 12),
                .init(repository: "\(owner)/zz-paper-boat", count: 2),
            ]),
            .init(kind: .reviews, summary: "Reviewed 9 pull requests in 1 repository",
                  rows: [.init(repository: "zz-made-up-org/zz-quill-and-ink", count: 9)]),
            .init(kind: .issues, summary: "Opened 1 issue in 1 repository", rows: [.init(repository: "\(owner)/zz-tin-whistle", count: 1)]),
        ])
    }

    /// The made-up month before the current one, for sample mode (the real app downloads it).
    static func earlierActivity(for login: String, today: CivilDate = CivilDate(Date())) -> ActivityMonth {
        let (_, before) = monthTitles(today: today)
        guard login != "octo-sample" else { return ActivityMonth(title: before, groups: []) }
        return ActivityMonth(title: before, groups: [
            .init(kind: .commits, summary: "Created 58 commits in 2 repositories", rows: [
                .init(repository: "\(login)/zz-lantern-kit", count: 41),
                .init(repository: "\(login)/zz-paper-boat", count: 17),
            ], notShown: 3),
            .init(kind: .privateContributions, summary: "5 contributions in private repositories", rows: []),
        ])
    }
}

/// How the iPhone app was started. Everything except a plain start is for tests, and none of those
/// may read, change or delete the real favorites or a real saved token.
public enum LaunchMode: Equatable, Sendable {
    /// The real app.
    case real
    /// `-sampleData`: three made-up people, no network. With `-sampleKeychain`, tokens go to the
    /// real Keychain under a name only tests use.
    case sampleData(realKeychain: Bool)
    /// `-sampleEmpty`: no favorites yet (the Welcome screen), no network.
    case sampleEmpty
    /// `-diagnostics`: the storage self-check screen.
    case diagnostics

    /// True in Debug and test builds, where the switches below work. A Release build (what goes to
    /// the App Store) has no code that reads them: it always starts the real app.
    public static var testSwitchesCompiledIn: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    public init(arguments: [String]) {
        #if DEBUG
        self.init(arguments: arguments, testSwitches: true)
        #else
        self = .real
        #endif
    }

    #if DEBUG
    /// - Parameter testSwitches: false reads the arguments the way a Release build does: not at all.
    init(arguments: [String], testSwitches: Bool) {
        guard testSwitches else {
            self = .real
            return
        }
        if arguments.contains("-diagnostics") {
            self = .diagnostics
        } else if arguments.contains("-sampleData") {
            self = .sampleData(realKeychain: arguments.contains("-sampleKeychain"))
        } else if arguments.contains("-sampleEmpty") {
            self = .sampleEmpty
        } else {
            self = .real
        }
    }
    #endif

    /// Only a plain start works with the user's own favorites, token and GitHub.
    public var usesRealData: Bool { self == .real }
}

extension AppModel {
    /// The model for a launch mode: the real one, or a sample model that can't reach real data.
    public static func forLaunch(_ mode: LaunchMode) -> AppModel {
        switch mode {
        case .real: AppModel()
        case .sampleData(let realKeychain): .sample(realKeychain: realKeychain, reusedStore: true)
        // The self-check screen shows no cards; it still gets a sample model, so nothing behind it
        // reads the real favorites or token or talks to GitHub.
        case .sampleEmpty, .diagnostics: .sample(favorites: [], reusedStore: true)
        }
    }

    /// A link that opened the app (a tap on a widget). A favorite's card is shown; for anyone else
    /// (a widget may show typed usernames that aren't favorites) their GitHub page is opened, as a
    /// tap on the Mac's widget does. Other links are ignored.
    public func openCardLink(_ url: URL) {
        guard let login = AppLink.login(from: url) else { return }
        // Through the app's own opener only (set on iPhone and iPad). The Mac never gets these links.
        if !showCard(for: login), let page = URL(string: "https://github.com/\(login)") {
            openURLHandler?(page)
        }
    }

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
        // Never the app's real settings: if the throwaway suite can't be opened, stop rather than fall back.
        guard let defaults = UserDefaults(suiteName: suite) else {
            preconditionFailure("Sample mode could not open its throwaway settings.")
        }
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
