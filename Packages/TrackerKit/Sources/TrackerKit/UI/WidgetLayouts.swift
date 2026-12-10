import SwiftUI
import WidgetKit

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
    /// The width the widget really has for its content; nil on the Mac. The medium widget uses it to
    /// pick how many weeks fill the row.
    let contentWidth: CGFloat?
    let navigation: Navigation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var rendering
    /// What the surroundings ask for (pictures and tests can ask for brightness; a widget asks for nothing).
    @Environment(\.graphShading) private var askedShading

    public init(snapshot: ProfileSnapshot?, size: WidgetSize, theme: ColorTheme, index: Int = 0, count: Int = 1,
                today: CivilDate = CivilDate(Date()), avatarData: Data? = nil, contentHeight: CGFloat? = nil,
                contentWidth: CGFloat? = nil, @ViewBuilder navigation: () -> Navigation) {
        self.contentHeight = contentHeight
        self.contentWidth = contentWidth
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
            // Full color on the usual home screen. In the tinted and clear styles iOS draws the widget
            // in one tint, so there the graph shows "more" by brightness.
            content(snapshot)
                .environment(\.graphShading, Self.shading(fullColor: rendering == .fullColor, asked: askedShading, onPhone: WidgetAppearance.isPhone))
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
            let weeks = Self.smallWeeks(width: contentWidth, cap: graphCap)
            let graph = ContributionGraphView(days: snap.calendar.lastWeeks(weeks), theme: theme, showLabels: false, interactive: false, maxHeight: graphCap)
                .frame(maxWidth: .infinity, alignment: .leading)
            if Self.smallIsCompact(contentHeight: contentHeight) {
                // The smaller iPads: name and number on one line, the graph under them.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(snap.profile.displayName).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.fg)
                        Spacer(minLength: 2)
                        Text(s.total.formatted()).font(.system(size: 15, weight: .bold)).foregroundStyle(palette.fg).layoutPriority(1)
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(snap.profile.displayName), \(s.total.formatted()) \(Self.totalLabel)")
                    graph
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30, minimumLoginSize: loginFloor)
                    graph
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(s.total.formatted()).font(.system(size: onPhone ? 24 : 26, weight: .bold)).foregroundStyle(palette.fg)
                        Text(Self.totalLabel).font(.system(size: 12)).foregroundStyle(palette.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .medium:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30, minimumLoginSize: loginFloor)
                    Spacer()
                    navigation
                }
                ContributionGraphView(days: snap.calendar.lastWeeks(Self.mediumWeeks(width: contentWidth, cap: graphCap)), theme: theme,
                                      showLabels: false, interactive: false, maxHeight: graphCap)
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
                .minimumScaleFactor(Self.statsScaleFloor(onPhone: onPhone))
                if count > 1 { PageDots(count: count, index: index, size: 5).frame(maxWidth: .infinity) }
            }
        case .large:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    ProfileHeader(profile: snap.profile, avatarData: avatarData, avatarSize: 30, minimumLoginSize: loginFloor)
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
                .minimumScaleFactor(Self.statsScaleFloor(onPhone: onPhone))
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
            // Compact (the smaller iPads): one line of name and number (about 18 pt) and its gap.

            fixed = smallIsCompact(contentHeight: contentHeight) ? 28 : 84
        case .medium:
            design = 60
            // 68, not the 66 first measured: the @username is 11 pt in iPhone widgets now, which makes the header 1.3 pt taller.
            fixed = 68 + (hasDots ? 13 : 0)
        case .large:
            design = 92
            fixed = 76 + (hasChart ? 120 : 150) + (hasDots ? 15 : 0)
        }
        guard let contentHeight else { return design }
        return max(24, min(design, (contentHeight - fixed).rounded(.down)))
    }

    /// How the graph shows "more" in a widget. On iPhone and iPad: by brightness wherever iOS draws
    /// the widget in one tint (anything but full color). On the Mac: always as asked, which is the
    /// theme's colors, exactly as in 1.3.0, whatever macOS does with the widget.
    static func shading(fullColor: Bool, asked: GraphShading, onPhone: Bool) -> GraphShading {
        onPhone && !fullColor ? .brightness : asked
    }

    /// How many weeks the small widget's graph shows: as many as span the widget's width at the
    /// height there is, never fewer than the design's 12. The Mac gives no width and keeps 12.
    static func smallWeeks(width: CGFloat?, cap: CGFloat) -> Int { weeksToFill(width: width, cap: cap, atLeast: 12) }

    /// How many weeks the medium widget's graph shows, by the same rule, never fewer than the
    /// design's 20. The Mac gives no width and keeps 20.
    static func mediumWeeks(width: CGFloat?, cap: CGFloat) -> Int { weeksToFill(width: width, cap: cap, atLeast: 20) }

    /// The graph keeps its shape, so at a fixed height more weeks make it wider: this is the fewest
    /// weeks (the largest squares) whose graph spans `width` without growing taller than `cap`.
    /// Never fewer than `atLeast`, never more than a year.
    static func weeksToFill(width: CGFloat?, cap: CGFloat, atLeast: Int) -> Int {
        guard let width, cap > 0 else { return atLeast }
        // A graph of n weeks without labels is (13n - 3) wide and 88 tall, in the design's units.
        let step = ContributionGraphView.Layout.nominalStep
        let gap = step - ContributionGraphView.Layout.nominalCell
        let rows = 7 * step - gap
        let weeks = ((rows * width / cap + gap) / step).rounded(.up)
        return max(atLeast, min(53, Int(weeks)))
    }

    /// A small widget with less than this much height (the smaller iPads) has no room for three rows:
    /// its number moves up beside the name and the graph takes everything under them.
    static var smallCompactBelow: CGFloat { 112 }
    static func smallIsCompact(contentHeight: CGFloat?) -> Bool { (contentHeight ?? .infinity) < smallCompactBelow }

    /// The smallest the numbers row may shrink to, as a share of its 12 pt: 11 pt on iPhone and iPad,
    /// 9.6 pt on the Mac as before.
    static func statsScaleFloor(onPhone: Bool) -> CGFloat { onPhone ? 11.0 / 12.0 : 0.8 }

    /// True when this card is drawn for an iPhone or iPad widget (which says how much room it has).
    private var onPhone: Bool { contentHeight != nil }
    private var loginFloor: CGFloat { onPhone ? 11 : 0 }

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
                today: CivilDate = CivilDate(Date()), avatarData: Data? = nil, contentHeight: CGFloat? = nil,
                contentWidth: CGFloat? = nil) {
        self.init(snapshot: snapshot, size: size, theme: theme, index: index, count: count, today: today,
                  avatarData: avatarData, contentHeight: contentHeight, contentWidth: contentWidth) { EmptyView() }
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

/// The three Lock Screen widget shapes on iPhone and iPad.
public enum LockWidgetShape: String, CaseIterable, Sendable {
    case rectangular, circular, inline
}

/// A Lock Screen widget: one person's numbers in the one tint the Lock Screen allows.
public struct LockWidgetView: View {
    let snapshot: ProfileSnapshot?
    let shape: LockWidgetShape
    let today: CivilDate

    public init(snapshot: ProfileSnapshot?, shape: LockWidgetShape, today: CivilDate = CivilDate(Date())) {
        self.snapshot = snapshot
        self.shape = shape
        self.today = today
    }

    /// The card's "Last 7 Days": seven days ending where the streak does (see `lastSevenDays`).
    static func week(_ snapshot: ProfileSnapshot, today: CivilDate) -> [ContributionDay] {
        snapshot.calendar.lastSevenDays(forLocal: today)
    }

    /// "737 Past Year"
    static func totalLine(_ snapshot: ProfileSnapshot, today: CivilDate) -> String {
        "\(ContributionStats(calendar: snapshot.calendar, today: today).total.formatted()) \(Labels.pastYear)"
    }

    /// "5 Day Streak" (short: the Lock Screen's rectangle is about 160 pt wide), or "No Streak".
    static func streakLine(_ snapshot: ProfileSnapshot, today: CivilDate) -> String {
        let streak = ContributionStats(calendar: snapshot.calendar, today: today).currentStreak
        return streak.length > 0 ? "\(streak.length) \(Labels.dayStreak)" : Labels.noStreak
    }

    public var body: some View {
        if let snapshot {
            switch shape {
            case .inline:
                Text(Self.totalLine(snapshot, today: today))
            case .circular:
                let week = Self.week(snapshot, today: today)
                VStack(spacing: 0) {
                    Text(week.reduce(0) { $0 + $1.count }.formatted())
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                    Text(Labels.sevenDays).font(.system(size: 11, weight: .medium))
                }
                .lineLimit(1)
                .padding(4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Format.contributions(week.reduce(0) { $0 + $1.count })) in the last 7 days, @\(snapshot.login)")
            case .rectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("@\(snapshot.login)").font(.system(size: 13, weight: .semibold))
                    Text(Self.totalLine(snapshot, today: today)).font(.system(size: 13))
                    HStack(spacing: 6) {
                        // The last seven days as squares: brighter means more.
                        HStack(spacing: 2) {
                            ForEach(Self.week(snapshot, today: today), id: \.date) { day in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(GraphShading.strengths[day.level]))
                                    .frame(width: 8, height: 8)
                            }
                        }
                        .accessibilityHidden(true)
                        Text(Self.streakLine(snapshot, today: today)).font(.system(size: 12)).minimumScaleFactor(0.9)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        } else {
            Text(shape == .circular ? Labels.appName : PlatformWords.lockWidgetEmpty)
                .font(.system(size: shape == .circular ? 11 : 12))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
        }
    }
}
