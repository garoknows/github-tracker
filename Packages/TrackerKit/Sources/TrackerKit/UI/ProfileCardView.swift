import SwiftUI

extension Image {
    /// A picture from downloaded bytes (an avatar), or nil when they aren't a picture.
    /// The Mac and the iPhone read pictures with different system types; this is the one place that differs.
    init?(pictureData data: Data) {
        #if os(macOS)
        guard let image = NSImage(data: data) else { return nil }
        self.init(nsImage: image)
        #else
        guard let image = UIImage(data: data) else { return nil }
        self.init(uiImage: image)
        #endif
    }
}

/// Round avatar: the real picture when we have it, otherwise initials on a stable color.
public struct AvatarView: View {
    let profile: GitHubProfile
    let imageData: Data?
    let size: CGFloat

    public init(profile: GitHubProfile, imageData: Data? = nil, size: CGFloat = 40) {
        self.profile = profile
        self.imageData = imageData
        self.size = size
    }

    public var body: some View {
        Group {
            if let imageData, let image = Image(pictureData: imageData) {
                image.resizable().scaledToFill()
            } else if imageData == nil, let url = profile.avatarURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { initials }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initials: some View {
        Circle().fill(avatarColor(for: profile.login))
            .overlay(Text(profile.initials).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white))
    }
}

public struct ProfileHeader: View {
    let profile: GitHubProfile
    let avatarData: Data?
    let avatarSize: CGFloat
    /// iPhone and iPad widgets ask for 11 pt at least; elsewhere the size follows the avatar.
    let minimumLoginSize: CGFloat
    @Environment(\.colorScheme) private var scheme

    public init(profile: GitHubProfile, avatarData: Data? = nil, avatarSize: CGFloat = 40, minimumLoginSize: CGFloat = 0) {
        self.minimumLoginSize = minimumLoginSize
        self.profile = profile
        self.avatarData = avatarData
        self.avatarSize = avatarSize
    }

    /// The @username's size: a third of the avatar's, but never under `minimum`.
    static func loginSize(avatarSize: CGFloat, minimum: CGFloat) -> CGFloat { max(minimum, avatarSize * 0.33) }

    public var body: some View {
        HStack(spacing: 10) {
            AvatarView(profile: profile, imageData: avatarData, size: avatarSize)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName)
                    .font(.system(size: avatarSize * 0.4, weight: .semibold))
                    .foregroundStyle(Palette(scheme).fg)
                Text("@\(profile.login)")
                    .font(.system(size: Self.loginSize(avatarSize: avatarSize, minimum: minimumLoginSize)))
                    .foregroundStyle(Palette(scheme).muted)
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

public struct StatTile: View {
    let title: String
    let value: String
    let subtitle: String
    let theme: ColorTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    public init(_ title: String, value: String, subtitle: String, theme: ColorTheme) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.theme = theme
    }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(alignment: .leading, spacing: 2 * ui) {
            Text(title).font(.system(size: 11 * ui)).foregroundStyle(palette.muted)
            Text(value).font(.system(size: 16 * ui, weight: .bold)).foregroundStyle(theme.accent(scheme))
            Text(subtitle).font(.system(size: 10.5 * ui)).foregroundStyle(palette.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8 * ui)
        .padding(.vertical, 7 * ui)
        .background(RoundedRectangle(cornerRadius: 8 * ui).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 8 * ui).strokeBorder(palette.border))
        .accessibilityElement(children: .combine)
    }
}

public struct PageDots: View {
    let count: Int
    let index: Int
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    public init(count: Int, index: Int, size: CGFloat = 6) {
        self.count = count
        self.index = index
        self.size = size
    }

    public var body: some View {
        HStack(spacing: size * 0.8) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i == index ? Palette(scheme).fg : Palette(scheme).muted.opacity(0.45))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Favorite \(index + 1) of \(count)")
    }
}

/// The full card shown in the menu bar popover.
public struct ProfileCardView: View {
    /// What the graph, stats and chart show: the usual last 12 months, or one past calendar year.
    public enum Period: Equatable {
        case lastYear
        case loadingYear(Int)
        case year(YearSnapshot)
        case failedYear(Int, message: String)

        var year: Int? {
            switch self {
            case .lastYear: nil
            case .loadingYear(let y), .failedYear(let y, _): y
            case .year(let s): s.year
            }
        }
    }

    /// Height of the Activity overview area, the same with or without a chart so the popover
    /// doesn't jump when switching years.
    static let overviewHeight: CGFloat = PopoverSize.overviewHeight

    let snapshot: ProfileSnapshot
    let theme: ColorTheme
    let today: CivilDate
    let offlineMessage: String?
    let now: Date
    let openSettings: (() -> Void)?
    let period: Period
    let yearPicker: YearPickerView?
    let retryYear: (() -> Void)?
    let layout: CardLayout
    /// Six tiles in the row instead of five (the iPad's card). The Mac's card has five.
    let sixTiles: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    public init(snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: Period = .lastYear, yearPicker: YearPickerView? = nil, retryYear: (() -> Void)? = nil,
                layout: CardLayout = .standard, sixTiles: Bool = false) {
        self.sixTiles = sixTiles
        self.snapshot = snapshot
        self.theme = theme
        self.today = today
        self.offlineMessage = offlineMessage
        self.now = now
        self.openSettings = openSettings
        self.period = period
        self.yearPicker = yearPicker
        self.retryYear = retryYear
        self.layout = layout
    }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(alignment: .leading, spacing: 10 * ui) {
            HStack(alignment: .top) {
                ProfileHeader(profile: snapshot.profile, avatarSize: 40 * ui)
                    .layoutPriority(1) // in a narrow popover the offline note wraps, the name doesn't
                Spacer(minLength: 8 * ui)
                // Both lines keep their space in every period, so switching years never moves the card;
                // they're only hidden where they'd describe data that isn't on screen.
                VStack(alignment: .trailing, spacing: 4 * ui) {
                    // Only for data on screen: a year still loading (or failed) has no time of its own.
                    let fetchedAt = shownFetchedAt
                    Text(AppWords.updated(Format.age(since: fetchedAt ?? snapshot.fetchedAt, now: now)))
                        .font(.system(size: 11 * ui)).foregroundStyle(palette.muted)
                        .opacity(fetchedAt == nil ? 0 : 1)
                        .accessibilityHidden(fetchedAt == nil)
                    // The note is about the last 12 months; a past year shows its own problems in place.
                    if let offlineMessage {
                        let shown = period == .lastYear
                        Text(offlineMessage)
                            .font(.system(size: 10 * ui))
                            .foregroundStyle(Color(hex: scheme == .dark ? 0xd29922 : 0x9a6700))
                            .padding(.horizontal, 6 * ui).padding(.vertical, 1 * ui)
                            .overlay(RoundedRectangle(cornerRadius: 6 * ui).strokeBorder(Color(hex: scheme == .dark ? 0xd29922 : 0x9a6700).opacity(0.6)))
                            .help(shown ? offlineMessage : "")
                            .opacity(shown ? 1 : 0)
                            .accessibilityHidden(!shown)
                    }
                }
            }

            heading
                .font(.system(size: 14 * ui))
                .foregroundStyle(palette.fg)

            VStack(spacing: 6 * ui) {
                graph
                HStack(alignment: .center, spacing: 8 * ui) {
                    if let yearPicker { yearPicker }
                    Spacer(minLength: 0)
                    LegendView(theme: theme)
                }
            }

            tiles

            if layout.showsOverview {
                overview
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.overviewHeight * ui)
            }
        }
    }

    private var shownFetchedAt: Date? { period.fetchedAt(in: snapshot) }

    private var shownCalendar: ContributionCalendar? { period.calendar(in: snapshot) }

    // MARK: Heading

    private var heading: Text { Self.headingText(calendar: shownCalendar, period: period, today: today) }

    /// "93 contributions in the last year", or the plain title while a past year loads or after it failed.
    static func headingText(calendar: ContributionCalendar?, period: Period, today: CivilDate) -> Text {
        if let calendar {
            let n = calendar.total
            let noun = n == 1 ? "contribution" : "contributions"
            let when = period.year.map { "in \(YearPickerView.label($0))" } ?? "in the last year"
            return Text(verbatim: n.formatted()).bold() + Text(verbatim: " \(noun) \(when)")
        }
        return Text(verbatim: "Contributions in \(YearPickerView.label(period.year ?? today.year))")
    }

    // MARK: Graph

    @ViewBuilder private var graph: some View {
        switch period {
        case .lastYear:
            ContributionGraphView(days: snapshot.calendar.days, theme: theme,
                                  localToday: Self.graphLocalToday(period: period, today: today))
        case .year(let y):
            ContributionGraphView(days: y.calendar.days, theme: theme)
        case .loadingYear(let y):
            blankGraph(y)
                .opacity(0.4)
                .overlay { ProgressView().controlSize(.small) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading \(YearPickerView.label(y))")
        case .failedYear(let y, let message):
            blankGraph(y)
                .opacity(0.25)
                .overlay {
                    VStack(spacing: 6 * ui) {
                        Text(message)
                            .font(.system(size: 12 * ui))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let retryYear { Button(Labels.tryAgain, action: retryYear).controlSize(.small) }
                    }
                    .foregroundStyle(Palette(scheme).fg)
                    .padding(.horizontal, 24 * ui)
                }
        }
    }

    /// The empty squares of a year, so the card keeps its size while that year loads or after it failed.
    private func blankGraph(_ year: Int) -> some View {
        ContributionGraphView(days: Self.blankDays(year), theme: theme, interactive: false)
            .accessibilityHidden(true)
    }

    /// The viewer's day, given to the graph so a square GitHub dates later can say why. Past years end on
    /// December 31, so they never need it.
    static func graphLocalToday(period: Period, today: CivilDate) -> CivilDate? {
        period == .lastYear ? today : nil
    }

    static func blankDays(_ year: Int) -> [ContributionDay] {
        let first = CivilDate(year: year, month: 1, day: 1)
        let count = CivilDate.isLeap(year) ? 366 : 365
        return (0..<count).map { ContributionDay(date: first.adding(days: $0), count: 0, level: 0) }
    }

    // MARK: Stats

    /// One stat tile's three lines.
    struct Tile: Hashable {
        let title: String
        let value: String
        let subtitle: String
    }

    /// The tiles row by row: the Mac's five in one row; the iPad's six in two rows of three, so each
    /// label keeps its full size (six in one row would squeeze "Longest Streak").
    var tileRows: [[Tile]] {
        guard sixTiles else { return [tileItems] }
        let items = sixTileItems
        return [Array(items.prefix(3)), Array(items.dropFirst(3))]
    }

    private var tiles: some View {
        VStack(spacing: 6 * ui) {
            ForEach(tileRows, id: \.self) { row in
                HStack(spacing: 6 * ui) {
                    ForEach(row, id: \.title) { StatTile($0.title, value: $0.value, subtitle: $0.subtitle, theme: theme) }
                }
            }
        }
    }

    var tileItems: [Tile] {
        if let year = period.year {
            let s = shownCalendar.map { ContributionStats(calendar: $0, today: CivilDate(year: year, month: 12, day: 31)) }
            let days = CivilDate.isLeap(year) ? 366 : 365
            return [
                Tile(title: Labels.total, value: s.map { $0.total.formatted() } ?? "–", subtitle: Labels.inYear(YearPickerView.label(year))),
                bestDayTile(s),
                Tile(title: Labels.average, value: s.map { String(format: "%.2f", $0.averagePerDay) } ?? "–", subtitle: Labels.perDay),
                Tile(title: Labels.activeDays, value: s.map { Format.days($0.activeDays) } ?? "–", subtitle: Labels.ofDays(days)),
                longestStreakTile(s),
            ]
        }
        let s = ContributionStats(calendar: snapshot.calendar, today: today)
        return [
            Tile(title: Labels.total, value: s.total.formatted(), subtitle: Labels.lastTwelveMonths),
            bestDayTile(s),
            Tile(title: Labels.average, value: String(format: "%.2f", s.averagePerDay), subtitle: Labels.perDay),
            Tile(title: Labels.currentStreak, value: Format.days(s.currentStreak.length), subtitle: s.currentStreakSubtitle),
            longestStreakTile(s),
        ]
    }

    /// The iPhone and iPad cards' six tiles: the five above with one more after Total, so they pair
    /// up two to a row. For the last 12 months that is "Last 7 Days" (seven days ending where the streak does; never
    /// "Today", which GitHub's UTC days would turn to 0 every evening west of UTC). A past year has no
    /// last 7 days, so it shows that year's best month.
    var sixTileItems: [Tile] {
        var items = tileItems
        items.insert(period.year == nil ? lastSevenDaysTile : bestMonthTile, at: 1)
        return items
    }

    private var lastSevenDaysTile: Tile {
        let days = snapshot.calendar.lastSevenDays(forLocal: today)
        // "Through Dec 9": the last of the seven days as GitHub dates it, worded like the streak tile
        // (and the Mac), so a date that is the viewer's tomorrow never stands there bare.
        let through = days.last.map { Labels.through($0.date) } ?? "–"
        return Tile(title: Labels.lastSevenDays, value: days.reduce(0) { $0 + $1.count }.formatted(), subtitle: through)
    }

    private var bestMonthTile: Tile {
        let best = shownCalendar.flatMap(Self.bestMonth)
        return Tile(title: Labels.bestMonth, value: best.map { $0.total.formatted() } ?? "–",
                    subtitle: best.map { Format.monthName($0.month) } ?? "–")
    }

    /// The month with the most contributions (the earlier one when two tie), or nil when there were none.
    static func bestMonth(in calendar: ContributionCalendar) -> (month: Int, total: Int)? {
        var totals = [Int: Int]()
        for day in calendar.days { totals[day.date.month, default: 0] += day.count }
        return totals.sorted { $0.key < $1.key }.reduce(nil) { best, entry in
            entry.value > (best?.total ?? 0) ? (month: entry.key, total: entry.value) : best
        }
    }

    private func bestDayTile(_ s: ContributionStats?) -> Tile {
        Tile(title: Labels.bestDay, value: s.map { "\($0.bestDay?.count ?? 0)" } ?? "–",
             subtitle: s?.bestDay.map { Format.short($0.date) } ?? "–")
    }

    private func longestStreakTile(_ s: ContributionStats?) -> Tile {
        let streak = s?.longestStreak
        return Tile(title: Labels.longestStreak, value: streak.map { Format.days($0.length) } ?? "–",
                    subtitle: streak?.start.map { "\(Format.short($0)) – \(Format.short(streak!.end!))" } ?? "–")
    }

    // MARK: Activity overview

    private var overview: some View {
        ActivityOverviewArea(state: period.overview(in: snapshot), period: period, theme: theme, openSettings: openSettings)
    }
}

extension ProfileCardView.Period {
    /// When the data on screen was fetched; nil while a past year loads or after it failed.
    func fetchedAt(in snapshot: ProfileSnapshot) -> Date? {
        switch self {
        case .lastYear: snapshot.fetchedAt
        case .year(let y): y.fetchedAt
        case .loadingYear, .failedYear: nil
        }
    }

    func calendar(in snapshot: ProfileSnapshot) -> ContributionCalendar? {
        switch self {
        case .lastYear: snapshot.calendar
        case .year(let y): y.calendar
        case .loadingYear, .failedYear: nil
        }
    }

    func overview(in snapshot: ProfileSnapshot) -> OverviewState? {
        switch self {
        case .lastYear: snapshot.overview
        case .year(let y): y.overview
        case .loadingYear, .failedYear: nil
        }
    }
}

/// The Activity overview part of a card: the chart, or the calm box that says why there is none.
/// The Mac card and the iPhone card both show exactly this.
struct ActivityOverviewArea: View {
    let state: OverviewState?
    let period: ProfileCardView.Period
    let theme: ColorTheme
    let openSettings: (() -> Void)?
    /// The chart's arm length as a share of its smaller side (0.3 on the Mac and the roomy cards).
    var radiusScale: CGFloat = 0.3
    /// The smallest height of the note shown in place of a chart; nil is the design's 150 pt.
    var noteMinHeight: CGFloat? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    /// The chart on its own, centered and large. Its four axes are labelled, so no description is needed;
    /// only a chart computed from the API (not GitHub's own numbers) gets a one-line note.
    @ViewBuilder var body: some View {
        if let state, let o = state.overview {
            VStack(spacing: 2 * ui) {
                QuadrantView(overview: o, theme: theme, radiusScale: radiusScale)
                if case .available(_, .graphQL) = state {
                    Text(AppWords.computedFromAPI)
                        .font(.system(size: 10.5 * ui))
                        .foregroundStyle(Palette(scheme).muted)
                }
            }
        } else if let state {
            QuadrantPlaceholder(state: state, message: placeholderMessage(for: state),
                                openSettings: period == .lastYear ? openSettings : nil, minHeight: noteMinHeight)
                .frame(maxWidth: 340 * ui, maxHeight: noteMinHeight == nil ? 150 * ui : .infinity)
        } else {
            Color.clear
        }
    }

    /// For a past year, GitHub's page either has the chart, says the owner turned it off, or has neither.
    /// A token can't help there, so don't suggest one.
    private func placeholderMessage(for state: OverviewState) -> String? {
        guard let year = period.year, state != .off else { return nil }
        return "GitHub didn't include an Activity overview for \(YearPickerView.label(year))."
    }
}
