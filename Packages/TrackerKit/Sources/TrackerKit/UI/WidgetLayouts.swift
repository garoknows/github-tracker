import SwiftUI

/// The three widget layouts from the mockup. They live here (not in the widget target) so the
/// snapshot tests can render them; the widget passes its interactive ◀ ▶ buttons in as `navigation`.
public enum WidgetSize: String, CaseIterable, Sendable {
    case small, medium, large
}

public struct WidgetCardView<Navigation: View>: View {
    let snapshot: ProfileSnapshot?
    let size: WidgetSize
    let theme: ColorTheme
    let index: Int
    let count: Int
    let today: CivilDate
    let avatarData: Data?
    /// The height the widget really has for its content. Nil on the Mac, whose widgets always have
    /// room for the design; an iPhone's are smaller, so the graph there takes what is left.
    let contentHeight: CGFloat?
    let navigation: Navigation
    @Environment(\.colorScheme) private var scheme

    public init(snapshot: ProfileSnapshot?, size: WidgetSize, theme: ColorTheme, index: Int = 0, count: Int = 1,
                today: CivilDate = CivilDate(Date()), avatarData: Data? = nil, contentHeight: CGFloat? = nil,
                @ViewBuilder navigation: () -> Navigation) {
        self.contentHeight = contentHeight
        self.snapshot = snapshot
        self.size = size
        self.theme = theme
        self.index = index
        self.count = count
        self.today = today
        self.avatarData = avatarData
        self.navigation = navigation()
    }

    public var body: some View {
        if let snapshot {
            content(snapshot)
        } else {
            VStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill").font(.title2).foregroundStyle(theme.accent(scheme))
                Text(PlatformWords.widgetEmptyState)
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette(scheme).muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func content(_ snap: ProfileSnapshot) -> some View {
        let s = ContributionStats(calendar: snap.calendar, today: today)
        let palette = Palette(scheme)
        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 8) {
                ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30)
                ContributionGraphView(days: snap.calendar.lastWeeks(12), theme: theme, showLabels: false, interactive: false, maxHeight: graphCap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(s.total.formatted()).font(.system(size: 26, weight: .bold)).foregroundStyle(palette.fg)
                    Text(Self.totalLabel).font(.system(size: 12)).foregroundStyle(palette.muted)
                }
                .accessibilityElement(children: .combine)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .medium:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30)
                    Spacer()
                    navigation
                }
                ContributionGraphView(days: snap.calendar.lastWeeks(20), theme: theme, showLabels: false, interactive: false, maxHeight: graphCap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                HStack(spacing: 14) {
                    stat("\(s.total.formatted())", Self.totalLabel)
                    stat("\(s.currentStreak.length)", Self.streakLabel(s.currentStreak))
                    HStack(spacing: 3) {
                        Text(Labels.best).foregroundStyle(palette.muted)
                        Text("\(s.bestDay?.count ?? 0)").bold().foregroundStyle(palette.fg)
                    }
                    Spacer()
                }
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                if count > 1 { PageDots(count: count, index: index, size: 5).frame(maxWidth: .infinity) }
            }
        case .large:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30)
                    Spacer()
                    navigation
                }
                ContributionGraphView(days: snap.calendar.lastWeeks(26), theme: theme, showLabels: true, interactive: false, maxHeight: graphCap)
                // A narrower iPhone widget keeps the three numbers closer together, so their labels stay whole.
                HStack(spacing: contentHeight == nil ? 14 : 8) {
                    stat("\(s.total.formatted())", Self.totalLabel)
                    stat("\(s.currentStreak.length)", Self.streakLabel(s.currentStreak))
                    stat("\(s.longestStreak.length)", Labels.longest)
                    Spacer()
                }
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Group {
                    if let o = snap.overview.overview {
                        QuadrantView(overview: o, theme: theme)
                    } else {
                        QuadrantPlaceholder(state: snap.overview)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if count > 1 { PageDots(count: count, index: index, size: 5).frame(maxWidth: .infinity) }
            }
        }
    }

    /// The tallest the graph may be: the design's height, or less in a widget too small for it.
    var graphCap: CGFloat {
        Self.graphCap(size, contentHeight: contentHeight, hasDots: count > 1, hasChart: snapshot?.overview.overview != nil)
    }

    /// - Parameter contentHeight: nil gives the design's height (58, 60 or 92 pt), which is what the Mac uses.
    /// - Parameter hasChart: the large widget shows the chart (at least 120 pt) rather than the note in its place (150 pt).
    static func graphCap(_ size: WidgetSize, contentHeight: CGFloat?, hasDots: Bool, hasChart: Bool = true) -> CGFloat {
        let design: CGFloat
        /// The rows that can't shrink: header, numbers, the chart's smallest size, page dots, and the gaps
        /// (measured in the simulator at every iPhone widget size).
        let fixed: CGFloat
        switch size {
        case .small:
            design = 58
            fixed = 86
        case .medium:
            design = 60
            fixed = 66 + (hasDots ? 13 : 0)
        case .large:
            design = 92
            fixed = 76 + (hasChart ? 120 : 150) + (hasDots ? 15 : 0)
        }
        guard let contentHeight else { return design }
        return max(24, min(design, (contentHeight - fixed).rounded(.down)))
    }

    /// Label next to the widget's total. The total covers the last 12 months (like "in the last year"
    /// in the popover), not the calendar year.
    static var totalLabel: String { Labels.pastYear }

    /// Label next to the widget's streak number: "Days Through Nov 12" (GitHub's date for the last active day).
    static func streakLabel(_ streak: ContributionStats.Streak) -> String {
        guard let end = streak.end else { return Labels.dayStreak }
        return Labels.daysThrough(end, count: streak.length)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(value).bold().foregroundStyle(Palette(scheme).fg)
            Text(label).foregroundStyle(Palette(scheme).muted)
        }
        .accessibilityElement(children: .combine)
    }
}

extension WidgetCardView where Navigation == EmptyView {
    public init(snapshot: ProfileSnapshot?, size: WidgetSize, theme: ColorTheme, index: Int = 0, count: Int = 1,
                today: CivilDate = CivilDate(Date()), avatarData: Data? = nil, contentHeight: CGFloat? = nil) {
        self.init(snapshot: snapshot, size: size, theme: theme, index: index, count: count, today: today,
                  avatarData: avatarData, contentHeight: contentHeight) { EmptyView() }
    }
}

/// Static ◀ ▶ circles used in screenshots; the widget swaps in real AppIntent buttons.
public struct NavCircles: View {
    @Environment(\.colorScheme) private var scheme
    public init() {}
    public var body: some View {
        HStack(spacing: 6) {
            ForEach(["arrowtriangle.left.fill", "arrowtriangle.right.fill"], id: \.self) { name in
                Image(systemName: name)
                    .font(.system(size: 9))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Palette(scheme).surface))
                    .foregroundStyle(Palette(scheme).fg)
            }
        }
    }
}
