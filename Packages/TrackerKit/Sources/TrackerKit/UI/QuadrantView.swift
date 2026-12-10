import SwiftUI

/// GitHub's Activity overview cross: Code review up, Issues right, Pull requests down, Commits left,
/// with the filled shape and the percentage at each axis.
public struct QuadrantView: View {
    let overview: ActivityOverview
    let theme: ColorTheme
    /// Axis length as a share of the smaller side. Widgets keep the original 0.23; the popover,
    /// which gives the chart its own row, draws it larger.
    let radiusScale: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    /// The cross's arm length and its labels' size for a canvas.
    struct Metrics: Equatable {
        let radius: CGFloat
        let font: CGFloat
        var lineHeight: CGFloat { font * 1.25 }
        /// Height the cross needs with two label lines above and below it.
        var neededHeight: CGFloat { 2 * (radius + 4 + 2 * lineHeight) }
    }

    nonisolated static func metrics(size: CGSize, radiusScale: CGFloat, ui: CGFloat) -> Metrics {
        let s = min(size.width, size.height)
        // Leave room for the side labels ("Commits", "Issues") inside the canvas.
        // The floors (shortest arm, smallest text) scale with the popover, so a small popover's chart
        // keeps its proportions instead of its labels outgrowing their room. Widgets stay at scale 1.
        let radius = max(20 * ui, min(s * radiusScale, size.width / 2 - s * 0.06 * 6.5))
        return Metrics(radius: radius, font: max(9 * ui, s * 0.06))
    }

    public init(overview: ActivityOverview, theme: ColorTheme, radiusScale: CGFloat = 0.23) {
        self.overview = overview
        self.theme = theme
        self.radiusScale = radiusScale
    }

    public var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let m = Self.metrics(size: size, radiusScale: radiusScale, ui: ui)
            let r = m.radius
            let colors = theme.levels(scheme)
            let line = colors[3]
            let palette = Palette(scheme)
            let o = overview

            var axes = Path()
            axes.move(to: CGPoint(x: c.x, y: c.y - r)); axes.addLine(to: CGPoint(x: c.x, y: c.y + r))
            axes.move(to: CGPoint(x: c.x - r, y: c.y)); axes.addLine(to: CGPoint(x: c.x + r, y: c.y))
            context.stroke(axes, with: .color(line), lineWidth: max(1.5, s / 100))

            let values = [o.codeReview, o.issues, o.pullRequests, o.commits]
            let points = [
                CGPoint(x: c.x, y: c.y - r * CGFloat(o.codeReview) / 100),
                CGPoint(x: c.x + r * CGFloat(o.issues) / 100, y: c.y),
                CGPoint(x: c.x, y: c.y + r * CGFloat(o.pullRequests) / 100),
                CGPoint(x: c.x - r * CGFloat(o.commits) / 100, y: c.y)
            ]
            var shape = Path()
            shape.addLines(points)
            shape.closeSubpath()
            context.fill(shape, with: .color(colors[2].opacity(0.55)))
            context.stroke(shape, with: .color(line), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            for (p, v) in zip(points, values) where v > 0 {
                let d = 3.2 * ui
                let dot = Path(ellipseIn: CGRect(x: p.x - d, y: p.y - d, width: 2 * d, height: 2 * d))
                context.fill(dot, with: .color(palette.surface))
                context.stroke(dot, with: .color(line), lineWidth: 2 * ui)
            }

            let font = m.font
            // Percentage on top, axis name below, both hugging the end of the axis.
            func label(_ pct: Int, _ name: String, at p: CGPoint, anchor: UnitPoint) {
                let lineHeight = m.lineHeight
                let nameText = Text(name).font(.system(size: font)).foregroundColor(palette.muted)
                let pctText = Text("\(pct)%").font(.system(size: font, weight: .semibold)).foregroundColor(palette.fg)
                let rows: [Text] = pct > 0 ? [pctText, nameText] : [nameText]
                let blockHeight = lineHeight * CGFloat(rows.count)
                let top: CGFloat = switch anchor {
                case .bottom: p.y - blockHeight
                case .top: p.y
                default: p.y - blockHeight / 2
                }
                let rowAnchor: UnitPoint = anchor == .trailing ? .trailing : anchor == .leading ? .leading : .center
                for (i, row) in rows.enumerated() {
                    context.draw(row, at: CGPoint(x: p.x, y: top + lineHeight * (CGFloat(i) + 0.5)), anchor: rowAnchor)
                }
            }
            label(o.codeReview, Labels.codeReview, at: CGPoint(x: c.x, y: c.y - r - 4), anchor: .bottom)
            label(o.pullRequests, Labels.pullRequests, at: CGPoint(x: c.x, y: c.y + r + 4), anchor: .top)
            label(o.commits, Labels.commits, at: CGPoint(x: c.x - r - 6, y: c.y), anchor: .trailing)
            label(o.issues, Labels.issues, at: CGPoint(x: c.x + r + 6, y: c.y), anchor: .leading)
        }
        .frame(minWidth: 160, minHeight: 120)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Activity overview: \(overview.commits)% commits, \(overview.issues)% issues, \(overview.pullRequests)% pull requests, \(overview.codeReview)% code review")
    }
}

/// Calm dashed box shown instead of the chart, with the reason.
public struct QuadrantPlaceholder: View {
    let state: OverviewState
    let message: String?
    let openSettings: (() -> Void)?
    /// The box's smallest height; nil is the design's 150 pt (times the scale).
    let minHeight: CGFloat?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uiScale) private var ui

    /// - Parameter message: replaces the state's own wording (used for past years).
    public init(state: OverviewState, message: String? = nil, openSettings: (() -> Void)? = nil, minHeight: CGFloat? = nil) {
        self.minHeight = minHeight
        self.state = state
        self.message = message
        self.openSettings = openSettings
    }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(spacing: 8 * ui) {
            Text(message ?? state.placeholderMessage ?? "")
                .multilineTextAlignment(.center)
            if state == .needsToken, let openSettings {
                Button(Labels.openSettings, action: openSettings)
                    .controlSize(.small)
            }
        }
        .font(.system(size: 12 * ui))
        .foregroundStyle(palette.muted)
        .padding(12 * ui)
        .frame(maxWidth: .infinity, minHeight: minHeight ?? 150 * ui)
        .overlay(RoundedRectangle(cornerRadius: 10 * ui).strokeBorder(palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }
}
