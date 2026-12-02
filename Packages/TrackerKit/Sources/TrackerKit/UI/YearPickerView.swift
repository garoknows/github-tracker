import SwiftUI

/// The row of year buttons under the graph: the current year (the usual last 12 months, like GitHub's
/// own year list) and up to four past calendar years.
public struct YearPickerView: View {
    let current: Int
    let past: [Int]
    let selected: Int?
    let select: (Int?) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    /// - Parameters:
    ///   - current: the year of GitHub's newest day; its button shows the last 12 months.
    ///   - past: earlier years, newest first.
    ///   - selected: the past year shown, or nil for the last 12 months.
    public init(current: Int, past: [Int], selected: Int?, select: @escaping (Int?) -> Void) {
        self.current = current
        self.past = past
        self.selected = selected
        self.select = select
    }

    public var body: some View {
        HStack(spacing: 2 * ui) {
            chip(nil)
            ForEach(past, id: \.self) { chip($0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Contribution year")
    }

    private func chip(_ year: Int?) -> some View {
        let palette = Palette(scheme)
        let isSelected = selected == year
        let help: String = year.map { "January to December \(Self.label($0))" } ?? "The last 12 months"
        return Button { select(year) } label: {
            Text(verbatim: Self.label(year ?? current))
                .font(.system(size: 11 * ui, weight: isSelected ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isSelected ? palette.fg : palette.muted)
                .padding(.horizontal, 7 * ui)
                .padding(.vertical, 2 * ui)
                .background(Capsule().fill(isSelected ? palette.fg.opacity(0.1) : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled() // no focus ring on whichever button the popover happens to focus first
        .help(help)
        .accessibilityLabel(Self.accessibilityLabel(year, current: current))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// "2026", never "2,026": years are written out, not formatted as numbers.
    static func label(_ year: Int) -> String { String(year) }

    static func accessibilityLabel(_ year: Int?, current: Int) -> String {
        year.map { "Show \(label($0))" } ?? "Show the last 12 months"
    }
}
