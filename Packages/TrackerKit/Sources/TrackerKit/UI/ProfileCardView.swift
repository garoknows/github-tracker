import SwiftUI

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
            if let imageData, let image = NSImage(data: imageData) {
                Image(nsImage: image).resizable().scaledToFill()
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
    @Environment(\.colorScheme) private var scheme

    public init(profile: GitHubProfile, avatarData: Data? = nil, avatarSize: CGFloat = 40) {
        self.profile = profile
        self.avatarData = avatarData
        self.avatarSize = avatarSize
    }

    public var body: some View {
        HStack(spacing: 10) {
            AvatarView(profile: profile, imageData: avatarData, size: avatarSize)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName)
                    .font(.system(size: avatarSize * 0.4, weight: .semibold))
                    .foregroundStyle(Palette(scheme).fg)
                Text("@\(profile.login)")
                    .font(.system(size: avatarSize * 0.33))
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

    public init(_ title: String, value: String, subtitle: String, theme: ColorTheme) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.theme = theme
    }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(palette.muted)
            Text(value).font(.system(size: 16, weight: .bold)).foregroundStyle(theme.accent(scheme))
            Text(subtitle).font(.system(size: 10.5)).foregroundStyle(palette.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border))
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
    @Environment(\.colorScheme) private var scheme

    public init(snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: Period = .lastYear, yearPicker: YearPickerView? = nil, retryYear: (() -> Void)? = nil,
                layout: CardLayout = .standard) {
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                ProfileHeader(profile: snapshot.profile)
                    .layoutPriority(1) // in a narrow popover the offline note wraps, the name doesn't
                Spacer(minLength: 8)
                // Both lines keep their space in every period, so switching years never moves the card;
                // they're only hidden where they'd describe data that isn't on screen.
                VStack(alignment: .trailing, spacing: 4) {
                    // Only for data on screen: a year still loading (or failed) has no time of its own.
                    let fetchedAt = shownFetchedAt
                    Text("Updated \(Format.age(since: fetchedAt ?? snapshot.fetchedAt, now: now))")
                        .font(.system(size: 11)).foregroundStyle(palette.muted)
                        .opacity(fetchedAt == nil ? 0 : 1)
                        .accessibilityHidden(fetchedAt == nil)
                    // The note is about the last 12 months; a past year shows its own problems in place.
                    if let offlineMessage {
                        let shown = period == .lastYear
                        Text(offlineMessage)
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: scheme == .dark ? 0xd29922 : 0x9a6700))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: scheme == .dark ? 0xd29922 : 0x9a6700).opacity(0.6)))
                            .help(shown ? offlineMessage : "")
                            .opacity(shown ? 1 : 0)
                            .accessibilityHidden(!shown)
                    }
                }
            }

            heading
                .font(.system(size: 14))
                .foregroundStyle(palette.fg)

            VStack(spacing: 6) {
                graph
                // In a narrow popover the year buttons matter more than the color legend.
                ViewThatFits(in: .horizontal) {
                    graphFooter(legend: true)
                    graphFooter(legend: false)
                }
            }

            tiles

            if layout.showsOverview {
                overview
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.overviewHeight)
            }
        }
    }

    private func graphFooter(legend: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            if let yearPicker { yearPicker }
            Spacer(minLength: 0)
            if legend { LegendView(theme: theme) }
        }
    }

    private var shownFetchedAt: Date? {
        switch period {
        case .lastYear: snapshot.fetchedAt
        case .year(let y): y.fetchedAt
        case .loadingYear, .failedYear: nil
        }
    }

    private var shownCalendar: ContributionCalendar? {
        switch period {
        case .lastYear: snapshot.calendar
        case .year(let y): y.calendar
        case .loadingYear, .failedYear: nil
        }
    }

    // MARK: Heading

    @ViewBuilder private var heading: some View {
        if let calendar = shownCalendar {
            let n = calendar.total
            let noun = n == 1 ? "contribution" : "contributions"
            let when = period.year.map { "in \(YearPickerView.label($0))" } ?? "in the last year"
            Text(verbatim: n.formatted()).bold() + Text(verbatim: " \(noun) \(when)")
        } else {
            Text(verbatim: "Contributions in \(YearPickerView.label(period.year ?? today.year))")
        }
    }

    // MARK: Graph

    @ViewBuilder private var graph: some View {
        switch period {
        case .lastYear:
            ContributionGraphView(days: Self.graphDays(snapshot.calendar.days, weeks: layout.weeks), theme: theme)
        case .year(let y):
            ContributionGraphView(days: Self.graphDays(y.calendar.days, weeks: layout.weeks), theme: theme)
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
                    VStack(spacing: 6) {
                        Text(message)
                            .font(.system(size: 12))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let retryYear { Button("Try again", action: retryYear).controlSize(.small) }
                    }
                    .foregroundStyle(Palette(scheme).fg)
                    .padding(.horizontal, 24)
                }
        }
    }

    /// The empty squares of a year, so the card keeps its size while that year loads or after it failed.
    private func blankGraph(_ year: Int) -> some View {
        ContributionGraphView(days: Self.graphDays(Self.blankDays(year), weeks: layout.weeks), theme: theme, interactive: false)
            .accessibilityHidden(true)
    }

    /// The most recent `weeks` columns of the graph (all of them when that's a year or more).
    nonisolated static func graphDays(_ days: [ContributionDay], weeks: Int) -> [ContributionDay] {
        weeks >= 53 ? days : ContributionCalendar(days: days).lastWeeks(weeks)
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

    /// The five tiles, in one row, or in a two-column grid when the popover is narrow.
    @ViewBuilder private var tiles: some View {
        let items = tileItems
        if layout.compactStats {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(items, id: \.title) { StatTile($0.title, value: $0.value, subtitle: $0.subtitle, theme: theme) }
            }
        } else {
            HStack(spacing: 6) {
                ForEach(items, id: \.title) { StatTile($0.title, value: $0.value, subtitle: $0.subtitle, theme: theme) }
            }
        }
    }

    var tileItems: [Tile] {
        if let year = period.year {
            let s = shownCalendar.map { ContributionStats(calendar: $0, today: CivilDate(year: year, month: 12, day: 31)) }
            let days = CivilDate.isLeap(year) ? 366 : 365
            return [
                Tile(title: "Total", value: s.map { $0.total.formatted() } ?? "–", subtitle: "in \(YearPickerView.label(year))"),
                bestDayTile(s),
                Tile(title: "Average", value: s.map { String(format: "%.2f", $0.averagePerDay) } ?? "–", subtitle: "per day"),
                Tile(title: "Active days", value: s.map { Format.days($0.activeDays) } ?? "–", subtitle: "of \(days)"),
                longestStreakTile(s),
            ]
        }
        let s = ContributionStats(calendar: snapshot.calendar, today: today)
        return [
            Tile(title: "Total", value: s.total.formatted(), subtitle: "last 12 months"),
            bestDayTile(s),
            Tile(title: "Average", value: String(format: "%.2f", s.averagePerDay), subtitle: "per day"),
            Tile(title: "Current streak", value: Format.days(s.currentStreak.length), subtitle: s.currentStreakSubtitle),
            longestStreakTile(s),
        ]
    }

    private func bestDayTile(_ s: ContributionStats?) -> Tile {
        Tile(title: "Best day", value: s.map { "\($0.bestDay?.count ?? 0)" } ?? "–",
             subtitle: s?.bestDay.map { Format.short($0.date) } ?? "–")
    }

    private func longestStreakTile(_ s: ContributionStats?) -> Tile {
        let streak = s?.longestStreak
        return Tile(title: "Longest streak", value: streak.map { Format.days($0.length) } ?? "–",
                    subtitle: streak?.start.map { "\(Format.short($0)) – \(Format.short(streak!.end!))" } ?? "–")
    }

    // MARK: Activity overview

    private var overviewState: OverviewState? {
        switch period {
        case .lastYear: snapshot.overview
        case .year(let y): y.overview
        case .loadingYear, .failedYear: nil
        }
    }

    /// The chart on its own, centered and large. Its four axes are labelled, so no description is needed;
    /// only a chart computed from the API (not GitHub's own numbers) gets a one-line note.
    @ViewBuilder private var overview: some View {
        if let state = overviewState, let o = state.overview {
            VStack(spacing: 2) {
                QuadrantView(overview: o, theme: theme, radiusScale: 0.3)
                if case .available(_, .graphQL) = state {
                    Text("Computed from GitHub's API with your token (public activity only).")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette(scheme).muted)
                }
            }
        } else if let state = overviewState {
            QuadrantPlaceholder(state: state, message: placeholderMessage(for: state),
                                openSettings: period == .lastYear ? openSettings : nil)
                .frame(maxWidth: 340, maxHeight: 150)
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
