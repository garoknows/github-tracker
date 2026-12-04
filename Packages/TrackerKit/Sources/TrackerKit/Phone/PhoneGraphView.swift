import SwiftUI

#if os(iOS)
/// The year graph on iPhone: squares at full size, scrolling sideways, opening on the newest weeks.
/// The Mon / Wed / Fri labels stay put at the left while the weeks scroll under them.
/// Tapping a square picks that day (the Mac shows the same on hover).
public struct PhoneGraphView: View {
    let days: [ContributionDay]
    let theme: ColorTheme
    let localToday: CivilDate?
    let interactive: Bool
    @Binding var selected: ContributionDay?
    @Environment(\.colorScheme) private var scheme

    public init(days: [ContributionDay], theme: ColorTheme, localToday: CivilDate? = nil, interactive: Bool = true,
                selected: Binding<ContributionDay?>) {
        self.days = days
        self.theme = theme
        self.localToday = localToday
        self.interactive = interactive
        self._selected = selected
    }

    /// The whole graph's size at the iPhone square size (wider than the screen: it scrolls).
    static func contentSize(days: [ContributionDay]) -> CGSize {
        let nominal = ContributionGraphView.Layout(days: days, labels: true, size: nil)
        let width = (nominal.nominalWidth * PhoneLayout.graphScale).rounded(.up)
        return CGSize(width: width, height: (width / nominal.nominalAspect).rounded(.up))
    }

    static func layout(days: [ContributionDay]) -> ContributionGraphView.Layout {
        ContributionGraphView.Layout(days: days, labels: true, size: contentSize(days: days))
    }

    /// The day whose square is at this point of the graph, or nil between or outside the squares' days.
    static func day(at point: CGPoint, days: [ContributionDay]) -> ContributionDay? {
        guard let date = layout(days: days).date(at: point) else { return nil }
        return days.first { $0.date == date }
    }

    public var body: some View {
        let size = Self.contentSize(days: days)
        let layout = Self.layout(days: days)
        ZStack(alignment: .topLeading) {
            ScrollView(.horizontal, showsIndicators: false) {
                ContributionGraphView(days: days, theme: theme, interactive: false, localToday: localToday)
                    .frame(width: size.width, height: size.height)
                    .overlay(alignment: .topLeading) { selectionOutline(layout) }
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        guard interactive else { return }
                        selected = Self.day(at: tap.location, days: days)
                    })
                    // Room for the outline around a tapped square in the newest week.
                    .padding(.trailing, 2)
            }
            .defaultScrollAnchor(.trailing)

            weekdayLabels(layout)
                .frame(width: layout.padLeft, height: size.height)
                .background(PhoneLayout.background(scheme))
                // A tap on the labels picks nothing: the squares scrolled under them are hidden.
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
        }
        .frame(height: size.height)
        .environment(\.uiScale, PhoneLayout.ui)
    }

    @ViewBuilder private func selectionOutline(_ layout: ContributionGraphView.Layout) -> some View {
        if let selected, days.contains(where: { $0.date == selected.date }) {
            let origin = layout.origin(of: selected.date)
            RoundedRectangle(cornerRadius: max(1, layout.cell * 0.2))
                .strokeBorder(Palette(scheme).fg, lineWidth: 1.5)
                .frame(width: layout.cell + 3, height: layout.cell + 3)
                .offset(x: origin.x - 1.5, y: origin.y - 1.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Mon, Wed and Fri, drawn exactly where the graph draws them, on the screen's own background.
    private func weekdayLabels(_ layout: ContributionGraphView.Layout) -> some View {
        Canvas { context, _ in
            let fontSize = max(7 * PhoneLayout.ui, layout.step * 0.72)
            for (row, name) in [(1, "Mon"), (3, "Wed"), (5, "Fri")] {
                context.draw(Text(name).font(.system(size: fontSize)).foregroundColor(Palette(scheme).muted),
                             at: CGPoint(x: 0, y: layout.padTop + CGFloat(row) * layout.step + layout.cell), anchor: .bottomLeading)
            }
        }
    }
}
#endif
