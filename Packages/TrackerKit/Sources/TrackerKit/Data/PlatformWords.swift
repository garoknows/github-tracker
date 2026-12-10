import Foundation

/// The few words and links that differ between the Mac and the iPhone or iPad. Everything else on
/// screen is shared, so this is the one place to look when a sentence must name a gesture.
public enum PlatformWords {
    /// Shown inside a widget that has no username yet.
    public static var widgetEmptyState: String {
        #if os(macOS)
        "Right-click and choose Edit Widget to add a GitHub username."
        #else
        "Touch and hold, then tap Edit Widget to add a GitHub username."
        #endif
    }

    /// Shown under the widget's name in the widget gallery.
    public static var widgetGalleryDescription: String {
        #if os(macOS)
        "A GitHub contribution graph. Right-click and choose Edit Widget to pick up to 5 people."
        #else
        "A GitHub contribution graph. Touch and hold, then tap Edit Widget to pick up to 5 people."
        #endif
    }

    /// Under the Lock Screen widget's name in the widget gallery.
    public static let lockWidgetGalleryDescription = "One person's contributions on the Lock Screen. Shows your first app favorite, or the first username typed in Edit Widget."

    /// Shown in a Lock Screen widget that has nobody to show yet.
    public static let lockWidgetEmpty = "Open Tracker and add a GitHub username."

    /// Under the token field in Settings, before anything was saved or tested.
    public static var tokenExplanation: String {
        #if os(macOS)
        "Only needed when a profile's quadrant chart doesn't load publicly. Stored in your Mac's Keychain, sent only to GitHub."
        #else
        "Only needed when a profile's activity overview doesn't load publicly. Stored in this device's Keychain, sent only to GitHub."
        #endif
    }

    /// Where a tap on the widget goes: github.com on the Mac, the person's card in the app on iPhone.
    public static func widgetTapURL(for snapshot: ProfileSnapshot) -> URL {
        #if os(macOS)
        snapshot.profileURL
        #else
        AppLink.card(snapshot.login)
        #endif
    }
}

/// Links that open this app at one person's card (used by the iPhone widgets).
public enum AppLink {
    public static let scheme = "trackerforgithub"

    public static func card(_ login: String) -> URL { URL(string: "\(scheme)://card/\(login)")! }

    /// The username in a card link, or nil for any other link or an impossible username.
    public static func login(from url: URL) -> String? {
        guard url.scheme == scheme, url.host == "card" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 1, Username.isValid(parts[0]) else { return nil }
        return parts[0]
    }
}

/// Sentences both apps show, kept in one place so the Mac and the iPhone can't drift apart.
public enum AppWords {
    public static let welcomeTitle = "Welcome to Tracker for GitHub"
    public static let welcomeBody = "Type a GitHub username to see their contribution graph and activity overview. You can add more people later."
    public static let welcomeFootnote = "No account needed. Talks only to GitHub."
    public static let addFieldPrompt = "Username, @handle, or github.com/name"
    public static let tryAgain = Labels.tryAgain
    public static let tokenPermissions = "Needs no permissions: a fine-grained token with only public access, or a classic token with no scopes."
    public static let createTokenURL = URL(string: "https://github.com/settings/personal-access-tokens/new")!
    /// The About line in both apps.
    public static let notAffiliated = "Not affiliated with or endorsed by GitHub, Inc."
    /// The Privacy section of the project's page.
    public static let privacyURL = URL(string: "https://github.com/garoknows/github-tracker#privacy")!

    /// "Updated 4 min ago"
    public static func updated(_ age: String) -> String { "Updated \(age)" }
    /// Under a chart worked out from the API's totals rather than read from GitHub's page.
    public static let computedFromAPI = "Computed from GitHub's API with your token (public activity only)."

    // The iPad's "Recent Activity" panel
    public static let activitySource = "From GitHub's public profile page. Tap a repository to open it on GitHub."
    public static let noActivityList = "GitHub's page didn't include recent activity this time."
    public static func noActivity(in month: String) -> String { "No public activity in \(month)." }
    public static func repositoriesNotShown(_ n: Int) -> String { n == 1 ? "1 more repository" : "\(n) more repositories" }
    /// "23 commits", "12 pull requests", "1 issue": GitHub's count for one repository.
    public static func activityCount(_ n: Int, kind: ActivityMonth.Kind) -> String {
        let (one, many): (String, String) = switch kind {
        case .commits: ("commit", "commits")
        case .pullRequests, .reviews: ("pull request", "pull requests")
        case .issues: ("issue", "issues")
        default: ("contribution", "contributions")
        }
        return n == 1 ? "1 \(one)" : "\(n.formatted()) \(many)"
    }

    // What VoiceOver reads for two small drawn things on the iPhone card
    public static let colorScale = "Color scale from fewer to more contributions"
    public static func favoritePosition(_ position: Int, of count: Int) -> String { "Favorite \(position) of \(count)" }

    // The tip jar (iPhone and iPad)
    public static let tipExplanation = "Tracker is free. A tip is a thank-you: it unlocks nothing."
    public static let tipThanks = "Thank you! That means a lot."
    /// The store has the tip but has not completed it: it waits for somebody's approval (Ask to
    /// Buy) or for something the store needs from the person first. The app can't tell which.
    public static let tipPending = "Your tip isn't complete yet. You'll see a thank-you here when it goes through."
    /// Says only what the app knows: it can't tell whether money moved.
    public static let tipFailed = "The tip didn't go through. You can try again."
    public static let tipsUnavailable = "Tips aren't available right now."

    public static func loading(_ login: String) -> String { "Loading @\(login)…" }
    public static func couldNotLoad(_ login: String) -> String { "Couldn't load @\(login)." }
}
