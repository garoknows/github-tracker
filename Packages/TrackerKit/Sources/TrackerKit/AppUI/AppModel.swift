#if os(macOS)
import AppKit
import ServiceManagement
#endif
import Observation
import SwiftUI
import WidgetKit

public enum MenuBarIconStyle: String, CaseIterable, Identifiable, Sendable {
    case strip, glyph
    public var id: String { rawValue }
    public var name: String { self == .strip ? "7-day strip" : "Simple icon" }
}

public enum RefreshInterval: Int, CaseIterable, Identifiable, Sendable {
    case fifteen = 15, thirty = 30, hour = 60, threeHours = 180
    public var id: Int { rawValue }
    public var name: String {
        switch self {
        case .fifteen: "15 minutes"
        case .thirty: "30 minutes"
        case .hour: "1 hour"
        case .threeHours: "3 hours"
        }
    }
}

/// Small, non-secret preferences. The token is never stored here.
public struct Preferences {
    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var favorites: [String] {
        get { defaults.stringArray(forKey: "favorites") ?? [] }
        nonmutating set { defaults.set(newValue, forKey: "favorites") }
    }
    var theme: ColorTheme {
        get { defaults.string(forKey: "theme").flatMap(ColorTheme.init) ?? .green }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "theme") }
    }
    var appearance: Appearance {
        get { defaults.string(forKey: Self.appearanceKey).flatMap(Appearance.init) ?? .initial }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.appearanceKey) }
    }
    var iconStyle: MenuBarIconStyle {
        get { defaults.string(forKey: "iconStyle").flatMap(MenuBarIconStyle.init) ?? .strip }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "iconStyle") }
    }
    var interval: RefreshInterval {
        get { RefreshInterval(rawValue: defaults.integer(forKey: "interval")) ?? .thirty }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "interval") }
    }
    /// The card popover's width after dragging its grip; nil means the default width.
    var popoverWidth: CGFloat? {
        get { (defaults.object(forKey: "popoverWidth") as? NSNumber).map { CGFloat($0.doubleValue) } }
        nonmutating set {
            if let newValue { defaults.set(Double(newValue), forKey: "popoverWidth") } else { defaults.removeObject(forKey: "popoverWidth") }
        }
    }
    /// The size picked in Settings; nil means the factory default (80%).
    var defaultScale: CGFloat? {
        get { (defaults.object(forKey: "defaultScale") as? NSNumber).map { CGFloat($0.doubleValue) } }
        nonmutating set {
            if let newValue { defaults.set(Double(newValue), forKey: "defaultScale") } else { defaults.removeObject(forKey: "defaultScale") }
        }
    }
    /// False after the grip was dragged up far enough to hide the Activity overview; nil means the default.
    var showsOverview: Bool? {
        get { defaults.object(forKey: "showsOverview") as? Bool }
        nonmutating set {
            if let newValue { defaults.set(newValue, forKey: "showsOverview") } else { defaults.removeObject(forKey: "showsOverview") }
        }
    }
    /// Off unless chosen, so updating from 1.1.1 (which has no such key) changes nothing.
    var menuBarNumber: MenuBarNumber {
        get { defaults.string(forKey: "menuBarNumber").flatMap(MenuBarNumber.init(saved:)) ?? .off }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "menuBarNumber") }
    }
}

/// Everything the menu bar app shows and does. The first favorite is the Primary one.
@MainActor @Observable
public final class AppModel {
    public static let maxFavorites = 10
    public static let repoURL = URL(string: "https://github.com/garoknows/github-tracker")!

    public enum Screen: Equatable { case cards, settings }

    public private(set) var favorites: [String]
    public private(set) var results: [String: LoadResult] = [:]
    public private(set) var refreshing: Set<String> = []
    /// The card shown. Moving to another person goes back to their last 12 months.
    public var index = 0 { didSet { if index != oldValue { selectedYear = nil } } }
    public var screen: Screen = .cards

    public var theme: ColorTheme { didSet { prefs.theme = theme; onChange?() } }
    public var appearance: Appearance {
        didSet {
            prefs.appearance = appearance
            onChange?()
            // iPhone and iPad widgets draw in the app's light or dark; the Mac's follow the Mac.
            if WidgetAppearance.isPhone { reloadWidgets() }
        }
    }
    public var iconStyle: MenuBarIconStyle { didSet { prefs.iconStyle = iconStyle; onChange?() } }
    public var interval: RefreshInterval { didSet { prefs.interval = interval; scheduleRefresh() } }
    public var menuBarNumber: MenuBarNumber { didSet { prefs.menuBarNumber = menuBarNumber; onChange?() } }

    /// The size chosen in Settings (60%, 80% or 100%): the popover opens at it and Reset returns to it.
    public private(set) var defaultScale: CGFloat = PopoverSize.defaultScale

    /// Settings: pick the size the popover opens at. It applies right away (with the Activity overview)
    /// and replaces any size dragged with the grip. Only the offered sizes are accepted.
    public func setDefaultScale(_ scale: CGFloat) {
        guard PopoverSize.presets.contains(scale) else { return }
        defaultScale = scale
        prefs.defaultScale = scale
        resetPopoverSize()
    }

    /// The width for the size chosen in Settings.
    public var defaultPopoverWidth: CGFloat { PopoverSize.referenceWidth * defaultScale }

    /// The card popover's width (`PopoverSize.defaultWidth` unless the grip was dragged).
    public private(set) var popoverWidth: CGFloat = PopoverSize.defaultWidth
    /// Whether the card shows the Activity overview (dragging the grip up hides it).
    public private(set) var showsOverview = true
    /// True when the size differs from the default, so Reset has something to do.
    public var hasCustomSize: Bool { popoverWidth != defaultPopoverWidth || !showsOverview }
    /// What the card shows at the current size.
    public var cardLayout: CardLayout { CardLayout(popoverWidth: popoverWidth, showsOverview: showsOverview) }

    /// Sets the size while the grip is dragged, within limits, and saves it as the new default.
    public func resizePopover(width: CGFloat, showsOverview: Bool) {
        let width = PopoverSize.clamped(width)
        guard width != popoverWidth || showsOverview != self.showsOverview else { return }
        popoverWidth = width
        self.showsOverview = showsOverview
        prefs.popoverWidth = width
        prefs.showsOverview = showsOverview
    }

    /// The Reset button: back to the default width with the Activity overview, and nothing saved.
    public func resetPopoverSize() {
        popoverWidth = defaultPopoverWidth
        showsOverview = true
        prefs.popoverWidth = nil
        prefs.showsOverview = nil
    }

    public var tokenStatus: String?
    public private(set) var hasToken: Bool

    /// Called when something the menu bar icon depends on changes.
    public var onChange: (() -> Void)?
    /// Called when the popover should close (e.g. after opening a link).
    public var onClose: (() -> Void)?
    /// How a link is opened on iPhone and iPad, where the app passes in the system's own opener.
    /// The Mac app never sets it: there, links go through NSWorkspace as before.
    @ObservationIgnored public var openURLHandler: ((URL) -> Void)?

    let loader: ProfileLoader
    let prefs: Preferences
    /// Tells widgets to redraw (favorites or token changed). Tests pass their own.
    @ObservationIgnored let reloadWidgets: @MainActor () -> Void
    @ObservationIgnored private var timer: Timer?
    /// The load running for each profile, so a second refresh waits for it instead of downloading again.
    @ObservationIgnored private var inFlight: [String: Task<Void, Never>] = [:]
    /// Profiles whose running load started before the token changed, so they load once more after it.
    @ObservationIgnored private var loadAgain: Set<String> = []
    /// How many refreshes waited for a load already running instead of starting their own (tests read it).
    @ObservationIgnored private(set) var joinedRunningLoads = 0

    public convenience init(loader: ProfileLoader = ProfileLoader(), prefs: Preferences = .forApp()) {
        self.init(loader: loader, prefs: prefs, reloadWidgets: { WidgetCenter.shared.reloadAllTimelines() })
    }

    init(loader: ProfileLoader, prefs: Preferences, reloadWidgets: @escaping @MainActor () -> Void) {
        self.loader = loader
        self.prefs = prefs
        self.reloadWidgets = reloadWidgets
        favorites = prefs.favorites
        theme = prefs.theme
        appearance = prefs.appearance
        iconStyle = prefs.iconStyle
        interval = prefs.interval
        menuBarNumber = prefs.menuBarNumber
        let chosen = prefs.defaultScale.flatMap { PopoverSize.presets.contains($0) ? $0 : nil } ?? PopoverSize.defaultScale
        defaultScale = chosen
        popoverWidth = PopoverSize.clamped(prefs.popoverWidth ?? PopoverSize.referenceWidth * chosen)
        showsOverview = prefs.showsOverview ?? true
        // The first read after updating from 1.1.0 moves the token where the widget can read it.
        hasToken = loader.tokens.read() != nil
        if hasToken { reloadWidgets() }
        for login in favorites {
            if let cached = loader.cache.snapshot(for: login) {
                results[login] = LoadResult(snapshot: cached, error: nil)
            }
        }
    }

    // MARK: Current card

    public var primary: String? { favorites.first }
    public var current: String? { favorites.indices.contains(index) ? favorites[index] : nil }
    public var currentResult: LoadResult? { current.flatMap { results[$0] } }
    public var primarySnapshot: ProfileSnapshot? { primary.flatMap { results[$0]?.snapshot } }

    // MARK: Past years

    /// How many past years get a button under the graph, besides the current one.
    public static let pastYearCount = 4

    /// What's known about one past year of one profile.
    public enum YearLoad: Equatable, Sendable {
        case loading
        case loaded(YearSnapshot)
        case failed(TrackerError)
    }

    struct YearKey: Hashable, Sendable {
        let login: String
        let year: Int
    }

    /// The past year shown on the current card, or nil for the usual last 12 months.
    /// It belongs to one person: when someone else is on the card (arrows, or a reorder in Settings
    /// that keeps the card number), it reads nil and is forgotten.
    public var selectedYear: Int? {
        get {
            guard let s = yearSelection, s.login == current else { return nil }
            return s.year
        }
        set {
            if let current, let newValue {
                yearSelection = YearKey(login: current, year: newValue)
            } else {
                yearSelection = nil
            }
        }
    }
    private var yearSelection: YearKey?
    /// Past years loaded this session. They hardly change, so each is downloaded once
    /// (again only on Refresh, or after a failure) and never saved to disk.
    private var yearLoads: [YearKey: YearLoad] = [:]
    @ObservationIgnored private var yearsInFlight: Set<YearKey> = []

    /// The year GitHub's newest day falls in, for the first button under the graph. GitHub dates days
    /// in UTC, so on New Year's Eve evening in the Americas this is already the new year, like on github.com.
    public func currentYear(for login: String) -> Int? {
        results[login]?.snapshot?.calendar.days.last?.date.year
    }

    /// Up to `pastYearCount` years before the current one that GitHub lists for this profile, newest first.
    public func pastYears(for login: String) -> [Int] {
        guard let current = currentYear(for: login), let years = results[login]?.snapshot?.years else { return [] }
        return Array(years.filter { $0 < current }.sorted(by: >).prefix(Self.pastYearCount))
    }

    public func yearLoad(for login: String, year: Int) -> YearLoad? {
        yearLoads[YearKey(login: login, year: year)]
    }

    /// Shows a past year on the current card (nil goes back to the last 12 months). A year is downloaded
    /// the first time it's picked, or again if it failed; picking it while it loads waits for that load.
    public func selectYear(_ year: Int?) async {
        selectedYear = year
        guard let year, let login = current else { return }
        switch yearLoad(for: login, year: year) {
        case .loaded?, .loading?: return
        case .failed?, nil: await loadYear(login, year)
        }
    }

    /// One download per year at a time. A year already shown stays shown while it reloads, and keeps
    /// showing if the reload fails for a passing reason (offline, slowed down, server error).
    private func loadYear(_ login: String, _ year: Int) async {
        let key = YearKey(login: login, year: year)
        guard !yearsInFlight.contains(key) else { return }
        yearsInFlight.insert(key)
        defer { yearsInFlight.remove(key) }
        let previous = yearLoads[key]
        if case .loaded? = previous {} else { yearLoads[key] = .loading }
        let result = await loader.loadYear(login, year: year)
        // Removed while loading: forget it.
        guard favorites.contains(login) else {
            yearLoads[key] = nil
            return
        }
        switch result {
        case .success(let snapshot):
            yearLoads[key] = .loaded(snapshot)
        case .failure(let error):
            if case .loaded? = previous, isTemporary(error) { return }
            yearLoads[key] = .failed(error)
        }
    }

    private func isTemporary(_ error: TrackerError) -> Bool {
        switch error {
        case .offline, .rateLimited, .server: true
        default: false
        }
    }

    public func next() { if !favorites.isEmpty { index = (index + 1) % favorites.count } }
    public func previous() { if !favorites.isEmpty { index = (index - 1 + favorites.count) % favorites.count } }

    /// The note under a card when the last refresh didn't fully work, saying what actually happened.
    /// For example "Offline, showing data from 2 hr ago." Nil when everything is fresh.
    public func offlineMessage(for login: String, now: Date = Date()) -> String? {
        guard let r = results[login], let snap = r.snapshot else { return nil }
        guard let error = r.error else {
            // The graph is fresh but the Activity overview is the last saved one.
            guard r.overviewError != nil, snap.overview.overview != nil else { return nil }
            return "Couldn't refresh the Activity overview, showing the last saved one."
        }
        let age = Format.age(since: snap.fetchedAt, now: now)
        switch error {
        case .rateLimited:
            return "Paused by GitHub, showing data from \(age)."
        case .countsUnreadable:
            return r.estimated ? "GitHub changed its page, daily counts may be off."
                : "GitHub changed its page, daily counts may be off. Showing saved data from \(age)."
        case .markupChanged:
            return "GitHub changed its page, showing data from \(age)."
        case .userNotFound(let gone):
            return "GitHub has no user named @\(gone) anymore. Showing saved data from \(age)."
        default:
            return "Offline, showing data from \(age)."
        }
    }

    // MARK: Favorites

    /// Validates and adds a profile. Returns an error message to show, or nil on success.
    public func add(_ input: String) async -> String? {
        let login: String
        do { login = try Username.normalize(input) } catch { return error.errorDescription }
        if let existing = favorites.firstIndex(where: { $0.caseInsensitiveCompare(login) == .orderedSame }) {
            index = existing
            return "@\(favorites[existing]) is already in your favorites."
        }
        guard favorites.count < Self.maxFavorites else {
            return "You can keep up to \(Self.maxFavorites) favorites. Remove one in Settings first."
        }
        // One download both checks the name exists and fills the card.
        let result = await loader.load(login)
        if result.snapshot == nil, result.error != .markupChanged {
            // .markupChanged means the person exists but GitHub's page changed: add them and show why.
            return (result.error ?? .offline).errorDescription
        }
        // Added twice while the first add was still loading.
        if let existing = favorites.firstIndex(where: { $0.caseInsensitiveCompare(login) == .orderedSame }) {
            index = existing
            return nil
        }
        favorites.append(login)
        saveFavorites()
        index = favorites.count - 1
        results[login] = result
        onChange?()
        return nil
    }

    public func remove(_ login: String) {
        favorites.removeAll { $0 == login }
        saveFavorites()
        results[login] = nil
        yearLoads = yearLoads.filter { $0.key.login != login }
        earlierActivity[login] = nil
        earlierActivityFrom[login] = nil
        selectedYear = nil
        loader.cache.remove(login)
        index = min(index, max(0, favorites.count - 1))
        onChange?()
    }

    public func moveUp(_ login: String) {
        guard let i = favorites.firstIndex(of: login), i > 0 else { return }
        favorites.swapAt(i, i - 1)
        saveFavorites()
        onChange?()
    }

    public func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        favorites.move(fromOffsets: source, toOffset: destination)
        saveFavorites()
        onChange?()
    }

    public func makePrimary(_ login: String) {
        guard let i = favorites.firstIndex(of: login) else { return }
        favorites.insert(favorites.remove(at: i), at: 0)
        saveFavorites()
        index = 0
        onChange?()
    }

    private func saveFavorites() {
        prefs.favorites = favorites
        // Widgets set to "Use my app favorites" read the shared list; tell them it changed.
        reloadWidgets()
    }

    // MARK: Refresh

    /// For screenshots and tests: show a result without touching the network.
    func setResult(_ result: LoadResult, for login: String) {
        results[login] = result
    }

    public func refresh(_ login: String) async {
        await refresh(login, afterChange: false)
    }

    /// One load per profile at a time. A refresh asked for while one is running (the timer and the
    /// Refresh button, say) waits for it instead of downloading the same data again. `afterChange` means
    /// the token changed, so a load that was already running is out of date and one more runs after it.
    func refresh(_ login: String, afterChange: Bool) async {
        if let running = inFlight[login] {
            joinedRunningLoads += 1
            if afterChange { loadAgain.insert(login) }
            await running.value
            return
        }
        refreshing.insert(login)
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            repeat {
                loadAgain.remove(login)
                let result = await loader.load(login)
                // Removed while loading: don't bring it back (the load also re-saved its cache file).
                guard favorites.contains(login) else {
                    loader.cache.remove(login)
                    break
                }
                results[login] = result
                onChange?()
            } while loadAgain.contains(login)
            loadAgain.remove(login)
            refreshing.remove(login)
            inFlight[login] = nil
        }
        inFlight[login] = task
        await task.value
    }

    /// Refreshes favorites one at a time, so GitHub never sees a burst.
    public func refreshAll() async {
        await refreshAll(afterChange: false)
    }

    func refreshAll(afterChange: Bool) async {
        for login in favorites {
            await refresh(login, afterChange: afterChange)
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    /// The Refresh button: the person shown, and the past year shown with them, if any.
    public func refreshCurrent() async {
        guard let current else { return }
        let year = selectedYear
        await refresh(current)
        // One after the other, so GitHub never sees a burst.
        if let year { await loadYear(current, year) }
    }

    /// How old saved data may get before the iPhone app refreshes it when it is opened.
    /// (The Mac app refreshes on its timer instead.)
    public static let staleAfter: TimeInterval = 15 * 60

    /// True when this person has nothing loaded yet, or data fetched `staleAfter` or longer ago.
    func isStale(_ login: String, now: Date) -> Bool {
        guard let fetchedAt = results[login]?.snapshot?.fetchedAt else { return true }
        return now.timeIntervalSince(fetchedAt) >= Self.staleAfter
    }

    /// Refreshes the favorites whose data is stale, one at a time. Fresh ones are left alone.
    public func refreshIfStale(now: Date = Date()) async {
        guard !isSample else { return }
        for login in favorites where isStale(login, now: now) {
            await refresh(login)
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    // MARK: Recent activity (the iPad's panel)

    /// The month before the current one, per person, once it has been loaded this session.
    /// A finished month doesn't change, so it is downloaded once and never saved to disk.
    public private(set) var earlierActivity: [String: ActivityMonth] = [:]
    @ObservationIgnored private var earlierActivityInFlight: Set<String> = []
    /// Which month each loaded "month before" is (its first day), so it is loaded again when the
    /// current month changes while the app stays open.
    @ObservationIgnored private var earlierActivityFrom: [String: CivilDate] = [:]

    /// The months to show for this person, newest first: the current month (from the page every
    /// refresh downloads) and, once loaded, the month before. Empty when GitHub's page had no list.
    public func activityMonths(for login: String) -> [ActivityMonth] {
        guard let current = results[login]?.snapshot?.activity else { return [] }
        // Never the same month twice (the kept list and the month before can coincide around a month change).
        guard let earlier = earlierActivity[login], earlier.title != current.title else { return [current] }
        return [current, earlier]
    }

    /// Loads the month before the current one for this person: one small request, made when the
    /// iPad's panel is on screen, and only until it has succeeded once. A failure shows nothing and
    /// leaves the card alone; the next time the panel appears it is tried again.
    public func loadEarlierActivity(for login: String) async {
        guard favorites.contains(login), !earlierActivityInFlight.contains(login) else { return }
        if isSample {
            if earlierActivity[login] == nil { earlierActivity[login] = SampleProfiles.earlierActivity(for: login) }
            return
        }
        // GitHub's own newest day says which month is the current one (it uses UTC days).
        guard let newest = results[login]?.snapshot?.calendar.days.last?.date else { return }
        let month = ActivityMonth.monthBefore(newest)
        // Already loaded for this very month: nothing to do. Loaded for an earlier one: load again.
        guard earlierActivity[login] == nil || earlierActivityFrom[login] != month.from else { return }
        earlierActivityInFlight.insert(login)
        defer { earlierActivityInFlight.remove(login) }
        let loaded = await loader.loadActivity(login, from: month.from, to: month.to)
        guard favorites.contains(login) else { return }
        if let loaded {
            earlierActivity[login] = loaded
            earlierActivityFrom[login] = month.from
        } else if earlierActivityFrom[login] != month.from {
            // The month it was loaded for is over: better nothing than the wrong month.
            earlierActivity[login] = nil
            earlierActivityFrom[login] = nil
        }
    }

    // MARK: Sample mode (UI tests and pictures)

    /// Made-up people this model may add without the network. Empty in the real app.
    @ObservationIgnored var sampleProfiles: [ProfileSnapshot] = []
    /// True for the model UI tests run with: made-up people, no network, nothing saved for real.
    public var isSample: Bool { !sampleProfiles.isEmpty }

    /// Adds one of the made-up people, exactly as `add` does after a successful download.
    func addSample(_ snapshot: ProfileSnapshot) {
        favorites.append(snapshot.login)
        saveFavorites()
        index = favorites.count - 1
        results[snapshot.login] = LoadResult(snapshot: snapshot, error: nil)
        onChange?()
    }

    public func start() {
        scheduleRefresh()
        Task { await refreshAll() }
    }

    private func scheduleRefresh() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(interval.rawValue * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refreshAll() }
        }
    }

    // MARK: Token

    public func saveAndTestToken(_ token: String) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            loader.tokens.delete()
            hasToken = false
            tokenStatus = "Token removed."
            reloadWidgets()
            return
        }
        tokenStatus = "Testing…"
        do {
            let login = try await loader.client.testToken(trimmed)
            try loader.tokens.save(trimmed)
            hasToken = true
            tokenStatus = "Works. Signed in as @\(login). Saved in your Keychain."
            reloadWidgets()
            await refreshAll(afterChange: true)
        } catch let e as TrackerError {
            tokenStatus = e.errorDescription
        } catch {
            tokenStatus = error.localizedDescription
        }
    }

    public func removeToken() {
        loader.tokens.delete()
        hasToken = false
        tokenStatus = "Token removed from your Keychain."
        reloadWidgets()
    }

    // MARK: Appearance

    #if os(macOS)
    /// Makes the popover's own background follow the Appearance setting. SwiftUI's preferredColorScheme
    /// only changes the content, and the popover's glass otherwise follows the window it's attached to
    /// (the menu bar), so a Light choice on a Dark Mac drew dark text on dark glass.
    /// Call it again after the popover is shown, when its window exists.
    public func applyAppearance(to popover: NSPopover) {
        let chosen: NSAppearance? = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        popover.appearance = chosen
        popover.contentViewController?.view.window?.appearance = chosen
    }
    #endif

    // MARK: Launch at login

    public private(set) var launchAtLogin = AppModel.launchAtLoginIsOn()
    public private(set) var launchAtLoginError: String?

    /// Whether macOS has the app registered to open at login. iPhone and iPad have no such thing.
    private static func launchAtLoginIsOn() -> Bool {
        #if os(macOS)
        SMAppService.mainApp.status == .enabled
        #else
        false
        #endif
    }

    #if os(macOS)
    public func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "macOS didn't allow that. Check System Settings → General → Login Items."
        }
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if on && status == .requiresApproval {
            launchAtLoginError = "Approve Tracker for GitHub in System Settings → General → Login Items."
        }
    }
    #endif

    // MARK: Links

    public func open(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        openURLHandler?(url)
        #endif
        onClose?()
    }

    public func openCurrentProfile() {
        if let current { open(URL(string: "https://github.com/\(current)")!) }
    }

    #if os(macOS)
    public func checkForUpdates() {
        open(Self.repoURL.appendingPathComponent("releases/latest"))
    }
    #endif

    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
}
