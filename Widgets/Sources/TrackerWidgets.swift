import AppIntents
import SwiftUI
import TrackerKit
import WidgetKit

@main
struct TrackerWidgetBundle: WidgetBundle {
    var body: some Widget {
        ContributionWidget()
        #if os(iOS)
        ContributionLockWidget()
        #endif
    }
}

#if os(iOS)
/// The Lock Screen widgets: the same people and the same timeline as the home screen widget, in
/// the three small shapes the Lock Screen has.
struct ContributionLockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ContributionLockWidget", intent: ProfilesIntent.self, provider: Provider()) { entry in
            LockWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("GitHub Contributions")
        .description(PlatformWords.lockWidgetGalleryDescription)
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct LockWidgetEntryView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    private var shape: LockWidgetShape {
        switch family {
        case .accessoryCircular: .circular
        case .accessoryInline: .inline
        default: .rectangular
        }
    }

    var body: some View {
        LockWidgetView(snapshot: entry.snapshot, shape: shape)
            .widgetURL(entry.snapshot.map(PlatformWords.widgetTapURL))
            .containerBackground(for: .widget) {
                if shape == .circular { AccessoryWidgetBackground() }
            }
    }
}
#endif

struct ContributionWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ContributionWidget", intent: ProfilesIntent.self, provider: Provider()) { entry in
            ContributionWidgetView(entry: entry)
        }
        .configurationDisplayName("GitHub Contributions")
        .description(PlatformWords.widgetGalleryDescription)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: Configuration (Edit Widget)

enum ThemeOption: String, AppEnum {
    case green, halloween, ocean, mono

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Color Theme"
    static let caseDisplayRepresentations: [ThemeOption: DisplayRepresentation] = [
        .green: "GitHub Green", .halloween: "Halloween", .ocean: "Ocean", .mono: "Mono"
    ]

    var theme: ColorTheme { ColorTheme(rawValue: rawValue) ?? .green }
}

/// Signed builds can follow the app's favorites through the App Group. Unsigned builds (and anyone who
/// prefers a fixed list) use the up to 5 usernames typed in Edit Widget.
struct ProfilesIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "GitHub Profiles"
    static let description = IntentDescription("Show your app favorites, or type up to 5 GitHub usernames. Use ◀ ▶ on the widget to flip between them.")

    @Parameter(title: "Use My App Favorites", default: true) var useAppFavorites: Bool

    @Parameter(title: "Username 1") var user1: String?
    @Parameter(title: "Username 2") var user2: String?
    @Parameter(title: "Username 3") var user3: String?
    @Parameter(title: "Username 4") var user4: String?
    @Parameter(title: "Username 5") var user5: String?
    @Parameter(title: "Color Theme", default: .green) var theme: ThemeOption

    init() {}

    /// The app's favorites when chosen and available, otherwise the typed usernames.
    var logins: [String] {
        WidgetProfiles.logins(useAppFavorites: useAppFavorites, appFavorites: AppGroup.sharedFavorites(),
                              typed: [user1, user2, user3, user4, user5])
    }
}

// MARK: ◀ ▶ buttons

struct ShiftProfileIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Another Profile"
    static let isDiscoverable = false

    @Parameter(title: "Widget") var key: String
    @Parameter(title: "Step") var delta: Int
    @Parameter(title: "Count") var count: Int

    init() {}

    init(key: String, delta: Int, count: Int) {
        self.key = key
        self.delta = delta
        self.count = count
    }

    func perform() async throws -> some IntentResult {
        WidgetPage.shift(key, by: delta, count: count)
        return .result()
    }
}

// MARK: Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: ProfileSnapshot?
    let avatar: Data?
    let theme: ColorTheme
    let index: Int
    let count: Int
    let key: String
    let message: String?
}

struct Provider: AppIntentTimelineProvider {
    /// Widgets can't show Keychain prompts, so the token store never asks for one here.
    let loader = ProfileLoader(tokens: KeychainTokenStore(canPrompt: false))

    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), snapshot: SampleData.snapshot(), avatar: nil, theme: .green, index: 0, count: 3, key: "", message: nil)
    }

    func snapshot(for configuration: ProfilesIntent, in context: Context) async -> Entry {
        if context.isPreview && configuration.logins.isEmpty { return placeholder(in: context) }
        return await entry(for: configuration)
    }

    func timeline(for configuration: ProfilesIntent, in context: Context) async -> Timeline<Entry> {
        let e = await entry(for: configuration)
        return Timeline(entries: [e], policy: .after(Date().addingTimeInterval(30 * 60)))
    }

    private func entry(for configuration: ProfilesIntent) async -> Entry {
        let logins = configuration.logins
        let key = logins.joined(separator: ",").lowercased()
        let index = WidgetPage.index(for: key, count: logins.count)
        guard logins.indices.contains(index) else {
            return Entry(date: Date(), snapshot: nil, avatar: nil, theme: configuration.theme.theme, index: 0, count: 0, key: key, message: nil)
        }
        // iPhone and iPad: what the app saved in the last 15 minutes is shown as it is, with no
        // download. The Mac's widget shares no folder with the app and downloads as before.
        let result = await loader.loadForWidget(logins[index], reuseYoungerThan: WidgetAppearance.isPhone ? AppModel.staleAfter : 0)
        let avatar = await avatarData(result.snapshot?.profile.avatarURL)
        let message = result.snapshot == nil ? result.error?.errorDescription : nil
        return Entry(date: Date(), snapshot: result.snapshot, avatar: avatar, theme: configuration.theme.theme,
                     index: index, count: logins.count, key: key, message: message)
    }

    /// Widgets can't load images lazily, so fetch a small avatar up front (GitHub's own image host).
    private func avatarData(_ url: URL?) async -> Data? {
        guard let url, url.host?.hasSuffix("githubusercontent.com") == true,
              var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        c.queryItems = (c.queryItems ?? []) + [URLQueryItem(name: "s", value: "96")]
        guard let sized = c.url else { return nil }
        var request = URLRequest(url: sized, timeoutInterval: 10)
        request.setValue(GitHubClient.userAgent, forHTTPHeaderField: "User-Agent")
        return try? await URLSession.shared.data(for: request).0
    }
}

// MARK: View

struct ContributionWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme

    /// Light or dark: on iPhone and iPad the app's Appearance choice, on the Mac the Mac's.
    private var scheme: ColorScheme { WidgetAppearance.scheme(shared: AppGroup.defaults, system: systemScheme) }

    var body: some View {
        Group {
            if let message = entry.message {
                Text(message)
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette(scheme).muted)
            } else {
                #if os(macOS)
                card(content: nil)
                #else
                // iPhone and iPad widgets come in several sizes, some smaller than the Mac's:
                // tell the card how much room it really has.
                GeometryReader { proxy in card(content: proxy.size) }
                #endif
            }
        }
        .environment(\.colorScheme, scheme)
        .widgetURL(entry.snapshot.map(PlatformWords.widgetTapURL))
        .containerBackground(for: .widget) {
            scheme == .dark ? Color(hex: 0x161b22) : Color(hex: 0xf6f8fa)
        }
    }

    private func card(content: CGSize?) -> some View {
        WidgetCardView(snapshot: entry.snapshot, size: size, theme: entry.theme, index: entry.index,
                       count: entry.count, avatarData: entry.avatar, contentHeight: content?.height,
                       contentWidth: content?.width) {
            if entry.count > 1 {
                HStack(spacing: 6) {
                    navButton("arrowtriangle.left.fill", "Previous profile", delta: -1)
                    navButton("arrowtriangle.right.fill", "Next profile", delta: 1)
                }
            }
        }
    }

    private var size: WidgetSize {
        switch family {
        case .systemSmall: .small
        case .systemLarge, .systemExtraLarge: .large
        default: .medium
        }
    }

    private func navButton(_ symbol: String, _ label: String, delta: Int) -> some View {
        Button(intent: ShiftProfileIntent(key: entry.key, delta: delta, count: entry.count)) {
            Image(systemName: symbol)
                .font(.system(size: 9))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Palette(scheme).surface))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette(scheme).fg)
        .accessibilityLabel(label)
    }
}
