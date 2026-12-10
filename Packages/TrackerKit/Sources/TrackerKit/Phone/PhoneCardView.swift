import SwiftUI

#if os(iOS)
/// One person's card, laid out for an iPhone: full-size text, a year graph that scrolls sideways,
/// stat tiles in two columns, and the Activity overview below. It shows the same data and words as
/// the Mac card (`ProfileCardView`), in a different arrangement.
public struct PhoneCardView: View {
    let snapshot: ProfileSnapshot
    let theme: ColorTheme
    let today: CivilDate
    let offlineMessage: String?
    let now: Date
    let openSettings: (() -> Void)?
    let period: ProfileCardView.Period
    let yearPicker: YearPickerView?
    let retryYear: (() -> Void)?
    /// The height the screen has for this card, or nil to draw it at its roomy size (it then scrolls
    /// on any iPhone). See `PhoneCardFit`.
    let room: CGFloat?
    @State private var selectedDay: ContributionDay?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize

    private var style: PhoneCardFit.Style { PhoneCardFit.style(room: room) }
    /// The factor for the text size chosen in iOS Settings; the tiles, year buttons and legend grow by it too.
    private var textScale: CGFloat { PhoneLayout.textScale(textSize) }

    public init(snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: ProfileCardView.Period = .lastYear, yearPicker: YearPickerView? = nil,
                retryYear: (() -> Void)? = nil, selectedDay: ContributionDay? = nil, room: CGFloat? = nil) {
        self.room = room
        self.snapshot = snapshot
        self.theme = theme
        self.today = today
        self.offlineMessage = offlineMessage
        self.now = now
        self.openSettings = openSettings
        self.period = period
        self.yearPicker = yearPicker
        self.retryYear = retryYear
        self._selectedDay = State(initialValue: selectedDay)
    }

    public var body: some View {
        let palette = Palette(scheme)
        let overview = period.overview(in: snapshot)
        // Everything above the chart keeps its own height; the chart (last) takes what is left.
        FitCardLayout(room: room, spacing: style.spacing, chartMinimum: overview?.overview != nil ? PhoneCardFit.chartMin : PhoneCardFit.noteMin) {
            header

            heading
                .phoneFont("heading")
                .foregroundStyle(palette.fg)
                .lineLimit(style.dayInHeading ? 1 : nil)
                .minimumScaleFactor(style.dayInHeading ? 0.75 : 1)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                graph
                if !style.dayInHeading { dayLine }
                yearsAndLegend
            }

            tiles

            GeometryReader { proxy in
                ActivityOverviewArea(state: overview, period: period, theme: theme,
                                     openSettings: period == .lastYear ? openSettings : nil,
                                     radiusScale: PhoneCardFit.radiusScale(chartHeight: proxy.size.height),
                                     noteMinHeight: room == nil ? nil : PhoneCardFit.noteMin - 8)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .environment(\.uiScale, PhoneCardFit.chartUI)
        }
        .environment(\.uiScale, PhoneLayout.ui * textScale)
        // Another year has other days: forget the tapped one.
        .onChange(of: period.year) { selectedDay = nil }
    }

    /// "737 contributions in the last year". On the shortest screens a tapped day takes its place
    /// ("7 contributions on Oct 21, 2026") until it is tapped away, since there is no line to spare.
    private var heading: Text {
        if style.dayInHeading, let day = Self.current(selectedDay, in: period.calendar(in: snapshot)) {
            return Text(Format.tooltip(day))
        }
        return ProfileCardView.headingText(calendar: period.calendar(in: snapshot), period: period, today: today)
    }

    // MARK: Header

    private var header: some View {
        let palette = Palette(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AvatarView(profile: snapshot.profile, size: style.avatar)
                VStack(alignment: .leading, spacing: 2) {
                    // A very long name wraps onto a second line rather than being cut off.
                    Text(snapshot.profile.displayName)
                        .phoneFont("name", weight: .semibold)
                        .foregroundStyle(palette.fg)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    // A 39-character username gets a little smaller (never under 11 pt) rather than being cut off.
                    // Only for data on screen: a year still loading (or failed) has no time of its own.
                    // The line keeps its room either way, so switching years doesn't move the card.
                    let fetchedAt = period.fetchedAt(in: snapshot)
                    let updated = Text(AppWords.updated(Format.age(since: fetchedAt ?? snapshot.fetchedAt, now: now)))
                        .phoneFont("updated")
                        .foregroundStyle(palette.muted)
                        .opacity(fetchedAt == nil ? 0 : 1)
                        .accessibilityHidden(fetchedAt == nil)
                    let login = Text("@\(snapshot.login)")
                        .phoneFont("login")
                        .foregroundStyle(palette.muted)
                        .minimumScaleFactor(0.75)
                    if style.compactHeader {
                        // The shortest screens: one line for both, or two when a long username needs the line.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) { login.fixedSize(); updated.fixedSize() }
                            VStack(alignment: .leading, spacing: 2) { login; updated }
                        }
                    } else {
                        login
                        updated
                    }
                }
                .lineLimit(1)
                .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            // The note is about the last 12 months; a past year shows its own problems in place.
            if let offlineMessage, period == .lastYear {
                Text(offlineMessage)
                    .phoneFont("note")
                    .foregroundStyle(PhoneLayout.noteColor(scheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PhoneLayout.noteColor(scheme).opacity(0.6)))
            }
        }
    }

    // MARK: Graph

    @ViewBuilder private var graph: some View {
        switch period {
        case .lastYear:
            PhoneGraphView(days: snapshot.calendar.days, theme: theme,
                           localToday: ProfileCardView.graphLocalToday(period: period, today: today), selected: $selectedDay)
        case .year(let y):
            PhoneGraphView(days: y.calendar.days, theme: theme, selected: $selectedDay)
        case .loadingYear(let y):
            PhoneGraphView(days: ProfileCardView.blankDays(y), theme: theme, interactive: false, selected: .constant(nil))
                .opacity(0.4)
                .overlay { ProgressView() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading \(YearPickerView.label(y))")
        case .failedYear(let y, let message):
            PhoneGraphView(days: ProfileCardView.blankDays(y), theme: theme, interactive: false, selected: .constant(nil))
                .opacity(0.25)
                .accessibilityHidden(true)
                .overlay {
                    VStack(spacing: 8) {
                        Text(message)
                            .phoneFont("day")
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let retryYear { Button(AppWords.tryAgain, action: retryYear).buttonStyle(.bordered).controlSize(.small) }
                    }
                    .foregroundStyle(Palette(scheme).fg)
                    .padding(.horizontal, 12)
                }
        }
    }

    /// What the Mac shows on hover: "7 contributions on Oct 21, 2026", with the UTC note where it applies.
    /// The line keeps its place when no square is picked, so the card doesn't jump.
    private var dayLine: some View {
        let palette = Palette(scheme)
        // The tapped day as it is now: after a refresh its count may have changed.
        let selectedDay = Self.current(selectedDay, in: period.calendar(in: snapshot))
        let note = selectedDay.flatMap {
            Format.utcNote(for: $0.date, localToday: ProfileCardView.graphLocalToday(period: period, today: today))
        }
        return VStack(alignment: .leading, spacing: 2) {
            if let selectedDay {
                Text(Format.tooltip(selectedDay))
                    .phoneFont("day", weight: .medium)
                    .foregroundStyle(palette.fg)
                if let note {
                    Text(note).phoneFont("hint").foregroundStyle(palette.muted)
                }
            } else {
                Text(Self.tapHint)
                    .phoneFont("hint")
                    .foregroundStyle(palette.muted)
                    .opacity(period.calendar(in: snapshot) == nil ? 0 : 1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    static let tapHint = "Tap a square to see that day."

    /// The day with the tapped day's date in the data on screen now, or nil if it is no longer there.
    static func current(_ tapped: ContributionDay?, in calendar: ContributionCalendar?) -> ContributionDay? {
        guard let tapped else { return nil }
        return calendar?.days.first { $0.date == tapped.date }
    }

    /// Year buttons and the color legend on one line when they fit, otherwise on two.
    private var yearsAndLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                if let yearPicker { yearPicker.environment(\.uiScale, style.yearScale * min(textScale, 1.2)) }
                Spacer(minLength: 0)
                LegendView(theme: theme).accessibilityStandIn(AppWords.colorScale)
            }
            VStack(alignment: .leading, spacing: 10) {
                if let yearPicker { yearPicker.environment(\.uiScale, style.yearScale * min(textScale, 1.2)) }
                LegendView(theme: theme).accessibilityStandIn(AppWords.colorScale)
            }
        }
    }

    // MARK: Stats

    /// The six tiles, two to a row (three on the shortest screens).
    static func tileRows(_ items: [ProfileCardView.Tile], columns: Int = PhoneLayout.tileColumns) -> [[ProfileCardView.Tile]] {
        stride(from: 0, to: items.count, by: max(1, columns)).map {
            Array(items[$0..<min($0 + max(1, columns), items.count)])
        }
    }

    private var tiles: some View {
        let items = ProfileCardView(snapshot: snapshot, theme: theme, today: today, period: period).sixTileItems
        return VStack(spacing: 8) {
            ForEach(Self.tileRows(items, columns: style.tileColumns), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.title) { StatTile($0.title, value: $0.value, subtitle: $0.subtitle, theme: theme) }
                }
            }
        }
        .environment(\.uiScale, style.tileScale * textScale)
    }
}

/// Stacks the card's parts top to bottom. Every part keeps the height it asks for except the last
/// (the chart), which gets what `PhoneCardFit.chartHeight` leaves it.
struct FitCardLayout: Layout {
    let room: CGFloat?
    let spacing: CGFloat
    let chartMinimum: CGFloat

    private func heights(_ subviews: Subviews, width: CGFloat) -> [CGFloat] {
        guard !subviews.isEmpty else { return [] }
        var all = subviews.dropLast().map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        let above = all.reduce(0, +) + spacing * CGFloat(subviews.count - 1)
        all.append(PhoneCardFit.chartHeight(room: room, above: above, minimum: chartMinimum))
        return all
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 375, height: 0)).width
        let all = heights(subviews, width: width)
        return CGSize(width: width, height: all.reduce(0, +) + spacing * CGFloat(max(0, all.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, height) in zip(subviews, heights(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height + spacing
        }
    }
}
#endif
