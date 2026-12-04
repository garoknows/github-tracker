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
