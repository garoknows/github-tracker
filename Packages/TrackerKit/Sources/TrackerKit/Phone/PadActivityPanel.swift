import SwiftUI

#if os(iOS)
/// The iPad's "Recent Activity" panel: what the person did lately on GitHub, in which repositories
/// and how much, month by month. Everything in it is GitHub's own public list, shown as plain text.
public struct RecentActivityPanel: View {
    let months: [ActivityMonth]
    let theme: ColorTheme
    let open: (URL) -> Void
    @Environment(\.colorScheme) private var scheme

    public init(months: [ActivityMonth], theme: ColorTheme, open: @escaping (URL) -> Void = { _ in }) {
        self.months = months
        self.theme = theme
        self.open = open
    }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(alignment: .leading, spacing: 16) {
            Text(Labels.recentActivity)
                .font(PhoneLayout.font("panelTitle", weight: .semibold))
                .foregroundStyle(palette.fg)
                .accessibilityAddTraits(.isHeader)
            if months.isEmpty {
                note(AppWords.noActivityList)
            }
            ForEach(months, id: \.title) { month in
                monthSection(month)
            }
            if !months.isEmpty {
                Text(AppWords.activitySource)
                    .font(PhoneLayout.font("panelNote"))
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.border))
        .accessibilityIdentifier("recent-activity")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(PhoneLayout.font("panelRow"))
            .foregroundStyle(Palette(scheme).muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func monthSection(_ month: ActivityMonth) -> some View {
        let palette = Palette(scheme)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(month.title)
                    .font(PhoneLayout.font("panelMonth", weight: .semibold))
                    .foregroundStyle(palette.muted)
                    .accessibilityAddTraits(.isHeader)
                Rectangle().fill(palette.border).frame(height: 1)
            }
            if month.groups.isEmpty {
                note(AppWords.noActivity(in: month.title))
            }
            ForEach(Array(month.groups.enumerated()), id: \.offset) { _, group in
                groupSection(group)
            }
        }
    }

    private func groupSection(_ group: ActivityMonth.Group) -> some View {
        let palette = Palette(scheme)
        let most = group.rows.compactMap(\.count).max() ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: Self.symbol(for: group.kind))
                    .font(PhoneLayout.font("panelCount"))
                    .foregroundStyle(theme.accent(scheme))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(group.summary)
                    .font(PhoneLayout.font("panelSummary", weight: .medium))
                    .foregroundStyle(palette.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(group.rows, id: \.repository) { row in
                rowView(row, kind: group.kind, most: most)
            }
            if group.notShown > 0 {
                Text(AppWords.repositoriesNotShown(group.notShown))
                    .font(PhoneLayout.font("panelNote"))
                    .foregroundStyle(palette.muted)
                    .padding(.leading, 28)
            }
        }
    }

    /// One repository: its name (a link to its page on GitHub), GitHub's count, and a bar that
    /// compares the counts within the group.
    private func rowView(_ row: ActivityMonth.Row, kind: ActivityMonth.Kind, most: Int) -> some View {
        let palette = Palette(scheme)
        return Button {
            if let url = row.url { open(url) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.repository)
                        .font(PhoneLayout.font("panelRow"))
                        .foregroundStyle(palette.fg)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    if let count = row.count {
                        Text(AppWords.activityCount(count, kind: kind))
                            .font(PhoneLayout.font("panelCount"))
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                if let count = row.count, most > 0 {
                    GeometryReader { proxy in
                        Capsule().fill(theme.accent(scheme).opacity(0.85))
                            .frame(width: max(4, proxy.size.width * CGFloat(count) / CGFloat(most)))
                    }
                    .frame(height: 4)
                    .accessibilityHidden(true)
                }
            }
            .padding(.leading, 28)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.count.map { "\(row.repository), \(AppWords.activityCount($0, kind: kind))" } ?? row.repository)
        .accessibilityHint("Opens the repository on GitHub")
    }

    static func symbol(for kind: ActivityMonth.Kind) -> String {
        switch kind {
        case .commits: "arrow.up.circle"
        case .createdRepositories: "book.closed"
        case .pullRequests: "arrow.triangle.pull"
        case .issues: "smallcircle.filled.circle"
        case .reviews: "eye"
        case .privateContributions: "lock"
        case .highlight: "flame"
        case .other: "circle"
        }
    }
}
#endif
