#if os(macOS)
import AppKit
#endif
import SwiftUI
import Testing
@testable import TrackerKit

/// Regression tests for the 1.0.0 bug: the year graph collapsed to zero height inside the menu bar
/// popover, because it was fully flexible and the popover measured its content with no room for it.
/// Tests that put real windows on your screen. Off by default, in normal runs and on CI; turn on with
/// `TRACKER_LIVE_UI_TESTS=1` only when regenerating screenshots (see CONTRIBUTING.md).
enum LiveUITests {
    static func enabled(environment: [String: String] = ProcessInfo.processInfo.environment,
                        hasScreen: Bool = false) -> Bool {
        environment["TRACKER_LIVE_UI_TESTS"] == "1" && hasScreen
    }

    /// For `.enabled(if:)`: the variable is set to 1 and there is a screen to draw on.
    static var enabled: Bool {
        #if os(macOS)
        enabled(hasScreen: NSScreen.main != nil)
        #else
        false // the live test opens a Mac popover
        #endif
    }
}

@MainActor
@Suite("Graph layout", .serialized)
struct GraphLayoutTests {
    func graphSize(_ view: some View, proposing size: CGSize) -> CGSize {
        NSHostingController(rootView: view).sizeThatFits(in: size)
    }

    @Test(arguments: [CGFloat(0), 1, 10_000, .greatestFiniteMagnitude])
    func graphKeepsItsHeightWhateverHeightIsOffered(height: CGFloat) throws {
        let days = try ScreenshotTests.garo().calendar.days
        let size = graphSize(ContributionGraphView(days: days, theme: .green), proposing: CGSize(width: 488, height: height))
        // 53 weeks with labels at 488 pt wide is about 70 pt tall.
        #expect(abs(size.width - 488) < 0.5, "graph was \(size)")
        #expect(size.height > 60 && size.height < 80, "graph was \(size)")
    }

    @Test func widgetGraphsRespectTheirCap() throws {
        let cal = try ScreenshotTests.garo().calendar
        let small = graphSize(ContributionGraphView(days: cal.lastWeeks(12), theme: .green, showLabels: false, interactive: false, maxHeight: 58),
                              proposing: CGSize(width: 138, height: 0))
        #expect(small.height > 40 && small.height <= 58, "small widget graph was \(small)")
        let large = graphSize(ContributionGraphView(days: cal.lastWeeks(26), theme: .green, showLabels: true, interactive: false, maxHeight: 92),
                              proposing: CGSize(width: 332, height: 0))
        #expect(large.height > 60 && large.height <= 92, "large widget graph was \(large)")
    }

    static func pastYear() throws -> YearSnapshot {
        let html = try fixture("calendar_year")
        return YearSnapshot(year: 2025, calendar: try CalendarParser.parse(html), overview: OverviewParser.parse(html),
                            fetchedAt: ScreenshotTests.fetched)
    }

    static let picker = YearPickerView(current: 2026, past: [2025, 2024, 2023, 2022], selected: 2025) { _ in }

    /// The year buttons share a row with the color legend and must never push it out of the popover.
    @Test func yearButtonsAndLegendFitThePopoverWidth() {
        let row = HStack(spacing: 8) { Self.picker; LegendView(theme: .green) }.fixedSize()
        let width = NSHostingView(rootView: row).fittingSize.width
        // 520 pt popover minus 16 pt padding on each side.
        #expect(width > 200 && width <= 488, "year row with legend was \(width) pt wide")
    }

    /// Switching years, and waiting for one to load, must not make the popover grow or shrink.
    @Test func cardKeepsItsSizeInEveryPeriod() throws {
        let garo = try ScreenshotTests.garo()
        let periods: [ProfileCardView.Period] = [.lastYear, .year(try Self.pastYear()), .loadingYear(2024),
                                                 .failedYear(2023, message: TrackerError.offline.pastYearMessage(2023))]
        // Also with the longest offline note, which wraps to two lines and only shows for the last 12 months.
        let notes: [String?] = [nil, "GitHub changed its page, daily counts may be off. Showing saved data from 2 hr ago."]
        for note in notes {
            var sizes: [CGSize] = []
            for period in periods {
                let card = ProfileCardView(snapshot: garo, theme: .green, today: ScreenshotTests.today, offlineMessage: note,
                                           now: ScreenshotTests.now, period: period, yearPicker: Self.picker, retryYear: {})
                    .padding(16).frame(width: 520)
                sizes.append(NSHostingView(rootView: card).fittingSize)
            }
            for size in sizes {
                #expect(size.width == 520, "card was \(size)")
                #expect(abs(size.height - sizes[0].height) <= 1,
                        "card heights differ by period with note \(note ?? "none"): \(sizes.map(\.height))")
            }
        }
    }

    func card(_ layout: CardLayout, picker: YearPickerView? = GraphLayoutTests.picker) throws -> some View {
        ProfileCardView(snapshot: try ScreenshotTests.garo(), theme: .green, today: ScreenshotTests.today,
                        now: ScreenshotTests.now, yearPicker: picker, layout: layout)
            .environment(\.uiScale, layout.scale)
            .padding(16 * layout.scale)
            .frame(width: PopoverSize.referenceWidth * layout.scale)
    }

    /// Resizing scales the whole card together, so it looks the same at every size: its height follows
    /// the width in step, instead of rows reflowing or text shrinking on its own.
    @Test(arguments: [CGFloat(0.6), 0.8, 1.2, 1.4])
    func theCardScalesInStepWithThePopover(scale: CGFloat) throws {
        let base = NSHostingView(rootView: try card(CardLayout(scale: 1, showsOverview: true))).fittingSize
        let scaled = NSHostingView(rootView: try card(CardLayout(scale: scale, showsOverview: true))).fittingSize
        let ratio = scaled.height / base.height
        #expect(abs(ratio - scale) <= 0.03 * scale, "at \(scale) the card is \(scaled.height) pt tall, \(ratio) of \(base.height)")
    }

    /// The year buttons with the legend, and the worded footer, fit at every size: nothing gets cut off,
    /// and the popover never switches to a different-looking footer.
    @Test(arguments: [CGFloat(0.6), 0.7, 0.8, 1, 1.4])
    func rowsFitAtEverySize(scale: CGFloat) throws {
        let content = PopoverSize.referenceWidth * scale - 32 * scale
        let row = NSHostingView(rootView: HStack(spacing: 8 * scale) { Self.picker; LegendView(theme: .green) }
            .environment(\.uiScale, scale).fixedSize()).fittingSize.width
        #expect(row <= content, "year row \(row) pt, room \(content)")

        #if os(macOS) // the popover footer exists only on the Mac
        let m = try ScreenshotTests().model(favorites: ["garoknows"])
        m.resizePopover(width: 600, showsOverview: true) // Reset showing: the widest footer
        let footer = NSHostingView(rootView: PopoverFooter(model: m, iconsOnly: false, toggleAdd: {})
            .environment(\.uiScale, scale).fixedSize()).fittingSize.width
        // The footer has 12 pt on the left and room for the grip on the right, scaled.
        let room = PopoverSize.referenceWidth * scale - 12 * scale - PopoverFooter.trailingRoom(scale)
        #expect(footer <= room, "footer \(footer) pt, room \(room)")
        #endif
    }

    /// The chart draws its labels outside its own layout box, so a layout test can't see them spill over:
    /// check its label room directly at every size (60% once pushed them into the tiles and arrows).
    @Test(arguments: [CGFloat(0.6), 0.7, 0.8, 1, 1.4])
    func overviewLabelsStayInsideTheChart(scale: CGFloat) {
        let size = CGSize(width: (PopoverSize.referenceWidth - 32) * scale, height: PopoverSize.overviewHeight * scale)
        let m = QuadrantView.metrics(size: size, radiusScale: 0.3, ui: scale)
        #expect(m.neededHeight <= size.height, "at \(scale) the chart needs \(m.neededHeight) of \(size.height) pt")
    }

    /// Widgets are never scaled, so at scale 1 the chart is drawn exactly as before (the 1.2.0 formula).
    @Test(arguments: [CGSize(width: 184, height: 172), CGSize(width: 250, height: 200), CGSize(width: 140, height: 120),
                      CGSize(width: 488, height: 186)])
    func unscaledChartIsUnchanged(size: CGSize) {
        let s = min(size.width, size.height)
        for radiusScale in [CGFloat(0.23), 0.3] {
            let m = QuadrantView.metrics(size: size, radiusScale: radiusScale, ui: 1)
            #expect(m.font == max(9, s * 0.06))
            #expect(m.radius == max(20, min(s * radiusScale, size.width / 2 - s * 0.06 * 6.5)))
        }
    }

    /// The hover box for the evening square has two lines; with the longest wording it must fit the
    /// room the graph keeps for it at its right edge (where that square always is).
    @Test func eveningHoverBoxFitsItsRoom() {
        let day = ContributionDay(date: CivilDate("2026-09-30")!, count: 1_234, level: 4)
        let note = Format.utcNote(for: day.date, localToday: CivilDate("2026-09-29")!)
        let width = NSHostingView(rootView: ContributionGraphView.tooltipBox(day, note: note)).fittingSize.width
        #expect(width <= ContributionGraphView.tooltipRoomWithNote, "hover box is \(width) pt")
        let plain = NSHostingView(rootView: ContributionGraphView.tooltipBox(day, note: nil)).fittingSize.width
        #expect(plain <= ContributionGraphView.tooltipRoom, "plain hover box is \(plain) pt")
        // The smallest popover's graph still has that much room.
        #expect((PopoverSize.referenceWidth - 32) * PopoverSize.minScale >= ContributionGraphView.tooltipRoomWithNote)
    }

    /// Dragging up hides the Activity overview and the popover gets shorter by its height, with no gap.
    @Test(arguments: [CGFloat(0.8), 1])
    func hidingTheOverviewShortensTheCard(scale: CGFloat) throws {
        let full = NSHostingView(rootView: try card(CardLayout(scale: scale, showsOverview: true))).fittingSize.height
        let short = NSHostingView(rootView: try card(CardLayout(scale: scale, showsOverview: false))).fittingSize.height
        #expect(abs((full - short) - (PopoverSize.overviewHeight + 10) * scale) <= 1.5, "full \(full), without overview \(short)")
    }

    #if os(macOS) // a real Mac popover on the real screen
    /// Opens a real NSPopover on screen, exactly like the app, checks the graph was laid out with real
    /// height (in 1.0.0 it got almost none), and saves a screenshot of the live pixels.
    /// Puts windows on your screen, so it only runs with TRACKER_LIVE_UI_TESTS=1.
    @Test(.enabled(if: LiveUITests.enabled, "Puts windows on screen: set TRACKER_LIVE_UI_TESTS=1 to run"),
          arguments: [false, true])
    func livePopover(dark: Bool) throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)

        let screenshots = ScreenshotTests()
        let model = try screenshots.model(favorites: ["garoknows", "mira-builds", "nightshift-dev"])
        // Pick the opposite of whatever the Mac uses half the time, like a user choosing Light or Dark in Settings.
        model.appearance = dark ? .dark : .light

        let anchor = NSWindow(contentRect: NSRect(x: 200, y: 900, width: 60, height: 30), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        anchor.isReleasedWhenClosed = false
        anchor.orderFrontRegardless()
        let popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = false
        popover.contentViewController = NSHostingController(rootView: PopoverView(model: model))
        model.applyAppearance(to: popover)
        AspectSizer.lastPlacedSize = .zero
        popover.show(relativeTo: anchor.contentView!.bounds, of: anchor.contentView!, preferredEdge: .minY)
        model.applyAppearance(to: popover)
        defer { popover.close(); anchor.close() }
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))

        let content = try #require(popover.contentViewController?.view)
        let graph = AspectSizer.lastPlacedSize
        #expect(graph.width > 450 && graph.height > 60, "graph in the live popover was laid out at \(graph)")

        let window = try #require(content.window)
        let image = try #require(CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber),
                                                         [.boundsIgnoreFraming, .bestResolution]))
        let rep = NSBitmapImageRep(cgImage: image)

        // The popover's own background must follow the Appearance setting, or text becomes unreadable
        // (seen on a Dark Mac with Appearance set to Light). On any Mac, one of the two cases is the
        // opposite of the system mode. Sample an empty patch of background left of the quadrant.
        let brightness = averageBrightness(rep, x: 0.06...0.10, y: 0.50...0.53)
        if dark {
            #expect(brightness < 0.35, "Dark appearance but the popover background brightness is \(brightness)")
        } else {
            #expect(brightness > 0.65, "Light appearance but the popover background brightness is \(brightness)")
        }
        try rep.representation(using: .png, properties: [:])!
            .write(to: ScreenshotTests.outDir.appendingPathComponent("popover-live-\(dark ? "dark" : "light").png"))
    }

    /// Mean perceived brightness (0 = black, 1 = white) of a region given as fractions of the image size.
    func averageBrightness(_ rep: NSBitmapImageRep, x: ClosedRange<Double>, y: ClosedRange<Double>) -> Double {
        var total = 0.0, n = 0.0
        let w = Double(rep.pixelsWide), h = Double(rep.pixelsHigh)
        for px in Int(x.lowerBound * w)...Int(x.upperBound * w) {
            for py in Int(y.lowerBound * h)...Int(y.upperBound * h) {
                guard let c = rep.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else { continue }
                total += 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
                n += 1
            }
        }
        return n > 0 ? total / n : 0
    }
    #endif
}
