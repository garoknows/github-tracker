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
    @State private var selectedDay: ContributionDay?
    @Environment(\.colorScheme) private var scheme

    public init(snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: ProfileCardView.Period = .lastYear, yearPicker: YearPickerView? = nil,
                retryYear: (() -> Void)? = nil, selectedDay: ContributionDay? = nil) {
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
        VStack(alignment: .leading, spacing: 14) {
            header

            ProfileCardView.headingText(calendar: period.calendar(in: snapshot), period: period, today: today)
                .font(PhoneLayout.font("heading"))
                .foregroundStyle(palette.fg)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                graph
                dayLine
                yearsAndLegend
            }

            tiles

            ActivityOverviewArea(state: period.overview(in: snapshot), period: period, theme: theme,
                                 openSettings: period == .lastYear ? openSettings : nil)
                .frame(maxWidth: .infinity)
                .frame(height: PopoverSize.overviewHeight * PhoneLayout.ui)
        }
        .environment(\.uiScale, PhoneLayout.ui)
        // Another year has other days: forget the tapped one.
        .onChange(of: period.year) { selectedDay = nil }
    }

    // MARK: Header

    private var header: some View {
        let palette = Palette(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AvatarView(profile: snapshot.profile, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    // A very long name wraps onto a second line rather than being cut off.
                    Text(snapshot.profile.displayName)
                        .font(PhoneLayout.font("name", weight: .semibold))
                        .foregroundStyle(palette.fg)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    // A 39-character username gets a little smaller (never under 11 pt) rather than being cut off.
                    Text("@\(snapshot.login)")
                        .font(PhoneLayout.font("login"))
                        .foregroundStyle(palette.muted)
                        .minimumScaleFactor(0.75)
                    // Only for data on screen: a year still loading (or failed) has no time of its own.
                    // The line keeps its room either way, so switching years doesn't move the card.
                    let fetchedAt = period.fetchedAt(in: snapshot)
                    Text(AppWords.updated(Format.age(since: fetchedAt ?? snapshot.fetchedAt, now: now)))
                        .font(PhoneLayout.font("updated"))
                        .foregroundStyle(palette.muted)
                        .opacity(fetchedAt == nil ? 0 : 1)
                        .accessibilityHidden(fetchedAt == nil)
                }
                .lineLimit(1)
                .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            // The note is about the last 12 months; a past year shows its own problems in place.
            if let offlineMessage, period == .lastYear {
                Text(offlineMessage)
                    .font(PhoneLayout.font("note"))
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
                            .font(PhoneLayout.font("day"))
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
                    .font(PhoneLayout.font("day", weight: .medium))
                    .foregroundStyle(palette.fg)
                if let note {
                    Text(note).font(PhoneLayout.font("hint")).foregroundStyle(palette.muted)
                }
            } else {
                Text(Self.tapHint)
                    .font(PhoneLayout.font("hint"))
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
                if let yearPicker { yearPicker.environment(\.uiScale, PhoneLayout.yearButtonScale) }
                Spacer(minLength: 0)
                LegendView(theme: theme)
            }
            VStack(alignment: .leading, spacing: 10) {
                if let yearPicker { yearPicker.environment(\.uiScale, PhoneLayout.yearButtonScale) }
                LegendView(theme: theme)
            }
        }
    }

    // MARK: Stats

    /// The Mac card's five tiles, two to a row.
    static func tileRows(_ items: [ProfileCardView.Tile]) -> [[ProfileCardView.Tile]] {
        stride(from: 0, to: items.count, by: PhoneLayout.tileColumns).map {
            Array(items[$0..<min($0 + PhoneLayout.tileColumns, items.count)])
        }
    }

    private var tiles: some View {
        let items = ProfileCardView(snapshot: snapshot, theme: theme, today: today, period: period).tileItems
        return VStack(spacing: 8) {
            ForEach(Self.tileRows(items), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.title) { StatTile($0.title, value: $0.value, subtitle: $0.subtitle, theme: theme) }
                }
            }
        }
    }
}
#endif
