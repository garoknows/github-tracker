#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import TrackerKit

/// Draws iPhone and iPad views offscreen in the simulator, measures them, and saves pictures to
/// `build/ios-pictures/views` in the project folder on the Mac running the simulator.
@MainActor
enum PhoneRender {
    static let outDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/ios-pictures/views", isDirectory: true)

    /// The size a view wants at this width (its height, and its width if it can't get that narrow).
    static func size(of view: some View, width: CGFloat) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }

    static func png(of view: some View, size: CGSize, dark: Bool) throws -> Data {
        let root = view
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(PhoneLayout.background(dark ? .dark : .light))
            .environment(\.colorScheme, dark ? .dark : .light)
            .ignoresSafeArea()
        let host = UIHostingController(rootView: root)
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            if !host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) {
                host.view.layer.render(in: context.cgContext)
            }
        }
        window.isHidden = true
        return try #require(image.pngData())
    }

    /// Saves a picture of the view at this width, as tall as its content (at least `minHeight`).
    @discardableResult
    static func save(_ view: some View, name: String, width: CGFloat, minHeight: CGFloat = 0, dark: Bool) throws -> Data {
        let height = max(minHeight, size(of: view, width: width).height.rounded(.up))
        let data = try png(of: view, size: CGSize(width: width, height: height), dark: dark)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        try data.write(to: outDir.appendingPathComponent("\(name)-\(Int(width))-\(dark ? "dark" : "light").png"))
        return data
    }

    /// How many clearly different colors a picture has (a blank picture has one).
    static func distinctColors(_ png: Data) throws -> Int {
        let image = try #require(UIImage(data: png)?.cgImage)
        let w = 64, h = 64
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let context = try #require(CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var seen = Set<UInt32>()
        for i in stride(from: 0, to: pixels.count, by: 4) {
            seen.insert(UInt32(pixels[i] >> 4) << 8 | UInt32(pixels[i + 1] >> 4) << 4 | UInt32(pixels[i + 2] >> 4))
        }
        return seen.count
    }
}

/// The cards the layout tests and pictures use: made-up people at a fixed date.
@MainActor
enum PhoneSamples {
    static let today = ScreenshotTests.today
    static let now = ScreenshotTests.now
    static let picker = { (selected: Int?) in
        YearPickerView(current: 2026, past: [2025, 2024, 2023, 2022], selected: selected) { _ in }
    }
    /// The longest note the app can show.
    static let longNote = "GitHub has no user named @mira-builds anymore. Showing saved data from 2 hr ago."
    /// GitHub's longest username (39 characters), with no display name and no avatar.
    static let longLogin = "zz-a-very-long-made-up-handle-for-tests"

    static func longNameSnapshot() -> ProfileSnapshot {
        let s = SampleData.snapshot(login: longLogin, name: longLogin, today: today, seed: 5)
        return ProfileSnapshot(profile: GitHubProfile(login: longLogin, name: nil, avatarURL: nil), calendar: s.calendar,
                               overview: .needsToken, fetchedAt: ScreenshotTests.fetched)
    }

    static func zeroSnapshot() -> ProfileSnapshot {
        let empty = ProfileCardView.blankDays(2026).filter { $0.date <= today }
        return ProfileSnapshot(profile: GitHubProfile(login: "octo-sample", name: nil, avatarURL: nil),
                               calendar: ContributionCalendar(days: empty), overview: .unavailable, fetchedAt: ScreenshotTests.fetched)
    }

    /// Every state of the card, by name.
    static func cards() throws -> [(String, PhoneCardView)] {
        let mira = ScreenshotTests.mira()
        func card(_ snapshot: ProfileSnapshot, theme: ColorTheme = .green, note: String? = nil, now: Date = PhoneSamples.now,
                  period: ProfileCardView.Period = .lastYear, selected: Int? = nil, years: Bool = true,
                  today: CivilDate = PhoneSamples.today, day: ContributionDay? = nil) -> PhoneCardView {
            PhoneCardView(snapshot: snapshot, theme: theme, today: today, offlineMessage: note, now: now, openSettings: {},
                          period: period, yearPicker: years ? picker(selected) : nil, retryYear: {}, selectedDay: day)
        }
        let evening = try #require(mira.calendar.days.last)
        return [
            ("card", card(mira)),
            ("card-no-years", card(ScreenshotTests.theo(), years: false)),
            ("card-offline", card(mira, theme: .ocean, note: "Offline, showing data from 2 hr ago.", now: now.addingTimeInterval(7200))),
            ("card-long-note", card(mira, note: longNote, now: now.addingTimeInterval(7200))),
            ("card-rate-limited", card(mira, theme: .halloween, note: "Paused by GitHub, showing data from 2 hr ago.", now: now.addingTimeInterval(7200))),
            ("card-year-2025", card(mira, period: .year(try GraphLayoutTests.pastYear()), selected: 2025)),
            ("card-year-loading", card(mira, period: .loadingYear(2024), selected: 2024)),
            ("card-year-failed", card(mira, period: .failedYear(2023, message: TrackerError.offline.pastYearMessage(2023)), selected: 2023)),
            ("card-long-name", card(longNameSnapshot(), theme: .mono, years: false)),
            ("card-zero", card(zeroSnapshot(), years: false)),
            ("card-day-tapped", card(mira, day: mira.calendar.days[mira.calendar.days.count - 12])),
            // The evening west of UTC: GitHub's newest square is dated after the viewer's own day.
            ("card-evening-note", card(mira, today: evening.date.adding(days: -1), day: evening)),
        ]
    }
}

@MainActor
@Suite("iPhone layout", .serialized)
struct PhoneLayoutTests {
    /// iPhone widths: an old small phone, the smallest and largest current ones, and the narrowest
    /// iPad split view.
    nonisolated static let widths: [CGFloat] = [320, 375, 402, 440]

    /// W26: nothing on the card may be wider than the screen it is on.
    @Test(arguments: widths)
    func noCardStateIsWiderThanTheScreen(width: CGFloat) throws {
        for (name, card) in try PhoneSamples.cards() {
            let size = PhoneRender.size(of: card.padding(PhoneLayout.padding), width: width)
            #expect(size.width <= width + 0.5, "\(name) wants \(size.width) pt on a \(width) pt screen")
            #expect(size.height > 500, "\(name) is only \(size.height) pt tall")
        }
    }

    @Test(arguments: widths)
    func welcomeAndAddFitTheScreen(width: CGFloat) {
        let model = AppModel.sample(favorites: [])
        let field = PhoneAddField(text: .constant("zz-a-very-long-made-up-handle-for-tests"), busy: false, submit: {})
            .padding(PhoneLayout.padding)
        #expect(PhoneRender.size(of: field, width: width).width <= width + 0.5)
        let welcome = PhoneRender.size(of: PhoneWelcomeView(model: model), width: width)
        #expect(welcome.width <= width + 0.5, "Welcome wants \(welcome.width) pt on a \(width) pt screen")
    }

    /// After a refresh the tapped day shows its count as it is now, not as it was when tapped.
    @Test func theTappedDayFollowsARefresh() {
        let date = CivilDate("2026-10-20")!
        let tapped = ContributionDay(date: date, count: 3, level: 2)
        let refreshed = ContributionCalendar(days: [ContributionDay(date: date, count: 9, level: 4)])
        #expect(PhoneCardView.current(tapped, in: refreshed)?.count == 9)
        #expect(PhoneCardView.current(tapped, in: ContributionCalendar(days: [])) == nil)
        #expect(PhoneCardView.current(nil, in: refreshed) == nil)
    }

    @Test func tilesAreTwoToARow() throws {
        let items = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: PhoneSamples.today).sixTileItems
        #expect(items.count == 6)
        let rows = PhoneCardView.tileRows(items)
        #expect(rows.map(\.count) == [2, 2, 2], "an even 2 by 3 grid, no tile alone on a row")
        #expect(rows.flatMap { $0 } == items)
        #expect(PhoneLayout.tileColumns == 2)
    }

    @Test func theGraphKeepsFullSizeSquaresAndScrollsSideways() {
        let days = ScreenshotTests.mira().calendar.days
        let size = PhoneGraphView.contentSize(days: days)
        let layout = PhoneGraphView.layout(days: days)
        #expect(layout.cell >= 10, "squares are \(layout.cell) pt")
        #expect(abs(layout.cell - 12) < 0.1)
        #expect(size.width > 440, "a year of full-size squares is wider than any iPhone, so it scrolls")
        // Its Mon/Wed/Fri and month labels: at least 11 pt.
        #expect(max(7 * PhoneLayout.ui, layout.step * 0.72) >= PhoneLayout.minimumFont)
    }

    @Test func tappingASquareFindsItsDay() throws {
        let days = ScreenshotTests.mira().calendar.days
        let layout = PhoneGraphView.layout(days: days)
        for day in [days[0], days[100], try #require(days.last)] {
            let origin = layout.origin(of: day.date)
            let middle = CGPoint(x: origin.x + layout.cell / 2, y: origin.y + layout.cell / 2)
            #expect(PhoneGraphView.day(at: middle, days: days) == day)
        }
        // On the weekday labels, above the squares, or past the last day: no day.
        #expect(PhoneGraphView.day(at: CGPoint(x: 4, y: layout.padTop + 20), days: days) == nil)
        #expect(PhoneGraphView.day(at: CGPoint(x: layout.padLeft + 40, y: 2), days: days) == nil)
        let last = layout.origin(of: try #require(days.last).date)
        #expect(PhoneGraphView.day(at: CGPoint(x: last.x + layout.cell / 2, y: last.y + layout.step * 1.5), days: days) == nil
                || days.last?.date.weekday == 6)
    }

    /// "Nothing under 11 pt": the sizes the iPhone views set, the shared pieces at the iPhone scale,
    /// and no stray fixed size typed into an iPhone view.
    @Test func noTextIsSmallerThan11Points() throws {
        for (name, size) in PhoneLayout.fonts {
            #expect(size >= PhoneLayout.minimumFont, "\(name) is \(size) pt")
        }
        #expect(PhoneLayout.minimumFont == 11)
        #expect(PhoneLayout.smallestSharedFont >= 11)
        #expect(11 * PhoneLayout.yearButtonScale >= 11)
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/TrackerKit/Phone")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        #expect(files.count >= 4)
        for file in files where file.lastPathComponent != "PhoneLayout.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.range(of: #"\.system\(size: [0-9]"#, options: .regularExpression) == nil,
                    "\(file.lastPathComponent) sets a font size itself instead of using PhoneLayout.font")
        }
    }
}

/// Larger text from iOS Settings: the card and the other screens get larger text and still fit the
/// width of an iPhone. (An offscreen picture enlarges text only because the size is handed to the
/// view here; the running app is checked by a UI test that starts it with a larger text size.)
@MainActor
@Suite("Larger text on iPhone", .serialized)
struct PhoneLargerTextTests {
    nonisolated static let sizes: [DynamicTypeSize] = [.xxxLarge, .accessibility1, .accessibility5]

    @Test(arguments: sizes, [CGFloat(375), 402])
    func everyCardStateStillFitsTheWidthAndIsTaller(size: DynamicTypeSize, width: CGFloat) throws {
        for (name, card) in try PhoneSamples.cards() {
            let usual = PhoneRender.size(of: card.padding(PhoneLayout.padding), width: width)
            let larger = PhoneRender.size(of: card.padding(PhoneLayout.padding).environment(\.dynamicTypeSize, size), width: width)
            #expect(larger.width <= width + 0.5, "\(name) at \(size) wants \(larger.width) pt on a \(width) pt screen")
            #expect(larger.height > usual.height + 20, "\(name) at \(size) is \(larger.height) pt tall, \(usual.height) at the usual size: the text did not grow")
        }
    }

    @Test(arguments: sizes, [CGFloat(375), 402])
    func welcomeAndThePanelStillFit(size: DynamicTypeSize, width: CGFloat) {
        let welcome = PhoneRender.size(of: PhoneWelcomeView(model: AppModel.sample(favorites: [])).environment(\.dynamicTypeSize, size), width: width)
        #expect(welcome.width <= width + 0.5)
        let panel = PhoneRender.size(of: RecentActivityPanel(months: PadLayoutTests.longMonths, theme: .green).environment(\.dynamicTypeSize, size), width: width)
        #expect(panel.width <= width + 0.5)
    }

    @Test(arguments: [false, true])
    func pictures(dark: Bool) throws {
        let card = try #require(PhoneSamples.cards().first).1
        for (name, size) in [("xxxlarge", DynamicTypeSize.xxxLarge), ("accessibility", .accessibility3)] {
            let data = try PhoneRender.save(card.padding(PhoneLayout.padding).environment(\.dynamicTypeSize, size), name: "larger-text-\(name)-card", width: 402, dark: dark)
            #expect(try PhoneRender.distinctColors(data) > 8)
            try PhoneRender.save(PhoneSettingsView(model: AppModel.sample()).environment(\.dynamicTypeSize, size), name: "larger-text-\(name)-settings", width: 402, minHeight: 1500, dark: dark)
        }
    }
}

/// The iPhone card on screens of real height: everything, the chart and its labels included, is on
/// the first screen. Rooms are the card's area less its margins: 664 pt was measured on the iPhone 17
/// simulator (a 696 pt area); the others follow from the same bars on their screens. 375 x 667 is
/// the smallest iPhone that runs iOS 17 (no simulator of that size is installed here).
@MainActor
@Suite("iPhone card on real screens", .serialized)
struct PhoneScreenFitTests {
    struct Screen: Sendable, CustomStringConvertible {
        let name: String, width: CGFloat, room: CGFloat
        var description: String { name }
    }
    nonisolated static let screens = [
        Screen(name: "iphone-17", width: 402, room: 664),
        Screen(name: "iphone-pro-max", width: 440, room: 746),
        Screen(name: "iphone-390", width: 390, room: 634),
        Screen(name: "iphone-mini", width: 375, room: 602),
        Screen(name: "iphone-se", width: 375, room: 533),
    ]

    func cards(room: CGFloat) throws -> [(String, PhoneCardView)] {
        let mira = ScreenshotTests.mira()
        func card(_ snapshot: ProfileSnapshot, period: ProfileCardView.Period = .lastYear, selected: Int? = nil, years: Bool = true,
                  day: ContributionDay? = nil) -> PhoneCardView {
            PhoneCardView(snapshot: snapshot, theme: .green, today: PhoneSamples.today, now: PhoneSamples.now, openSettings: {},
                          period: period, yearPicker: years ? PhoneSamples.picker(selected) : nil, retryYear: {}, selectedDay: day, room: room)
        }
        return [
            ("card", card(mira)),
            ("year-2025", card(mira, period: .year(try GraphLayoutTests.pastYear()), selected: 2025)),
            ("year-loading", card(mira, period: .loadingYear(2024), selected: 2024)),
            ("overview-off", card(ScreenshotTests.theo(), years: false)),
            ("needs-token", card(PhoneSamples.longNameSnapshot(), years: false)),
            ("day-tapped", card(mira, day: mira.calendar.days[mira.calendar.days.count - 12])),
        ]
    }

    @Test(arguments: screens)
    func theWholeCardFitsTheScreenWithoutScrolling(screen: Screen) throws {
        for (name, card) in try cards(room: screen.room) {
            let size = PhoneRender.size(of: card, width: screen.width - 2 * PhoneLayout.padding)
            #expect(size.height <= screen.room + 0.5, "\(name) is \(size.height) pt tall on \(screen.name), which has \(screen.room) pt")
            #expect(size.width <= screen.width - 2 * PhoneLayout.padding + 0.5, "\(name) is too wide on \(screen.name)")
            // And it uses the room it has: no more than the roomy chart's worth of empty space under it.
            #expect(size.height >= screen.room - PhoneCardFit.chartMax, "\(name) is only \(size.height) pt tall on \(screen.name)")
        }
    }

    /// With a long note above the graph on the smallest screen the card may not fit; then it keeps
    /// its full-size chart and scrolls, rather than squeezing the chart below its smallest size.
    @Test func whatCannotFitScrollsWithAFullSizeChart() throws {
        let card = PhoneCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: PhoneSamples.today, offlineMessage: PhoneSamples.longNote,
                                 now: PhoneSamples.now, yearPicker: PhoneSamples.picker(nil), room: 300)
        let size = PhoneRender.size(of: card, width: 343)
        #expect(size.height > 300 + PhoneCardFit.chartMax)
    }

    /// The pictures: each screen at its real height, with the page dots' strip under the card.
    @Test(arguments: screens, [false, true])
    func pictures(screen: Screen, dark: Bool) throws {
        for (name, card) in try cards(room: screen.room) where ["card", "year-2025", "overview-off"].contains(name) {
            let view = card.padding(PhoneLayout.padding).frame(height: screen.room + 2 * PhoneLayout.padding, alignment: .top)
            let data = try PhoneRender.png(of: view, size: CGSize(width: screen.width, height: screen.room + 2 * PhoneLayout.padding), dark: dark)
            try FileManager.default.createDirectory(at: PhoneRender.outDir, withIntermediateDirectories: true)
            try data.write(to: PhoneRender.outDir.appendingPathComponent("fit-\(screen.name)-\(name)-\(dark ? "dark" : "light").png"))
            #expect(try PhoneRender.distinctColors(data) > 8)
        }
    }
}

/// iPad: the card as large as the room allows, with the "Recent Activity" panel beside it
/// (landscape) or under it (portrait); the iPhone layout when narrow.
@MainActor
@Suite("iPad layout", .serialized)
struct PadLayoutTests {
    /// iPad widths: just wide enough, a 2/3 split, 11-inch portrait, 13-inch portrait, 11-inch and 13-inch landscape.
    nonisolated static let widths: [CGFloat] = [600, 694, 820, 1032, 1194, 1366]

    static let months = [SampleProfiles.busyMonth(title: "October 2026", owner: "mira-builds"),
                         SampleProfiles.earlierActivity(for: "mira-builds", today: PhoneSamples.today)]
    /// The longest names GitHub allows, and a count in the thousands.
    static let longMonths = [ActivityMonth(title: "October 2026", groups: [
        .init(kind: .commits, summary: "Created 12,345 commits in 25 repositories", rows: [
            .init(repository: "zz-a-very-long-made-up-handle-for-tests/zz-a-very-long-made-up-repository-name-that-goes-on-and-on-for-the-layout-test", count: 12_345),
            .init(repository: "zz-ok/zz-short", count: 1),
        ], notShown: 23),
    ])]

    func layout(_ width: CGFloat, note: String? = nil, period: ProfileCardView.Period = .lastYear, selected: Int? = nil,
                activity: [ActivityMonth] = PadLayoutTests.months) -> PhoneCardLayout {
        PhoneCardLayout(width: width, snapshot: ScreenshotTests.mira(), theme: .green, today: PhoneSamples.today,
                        offlineMessage: note, now: PhoneSamples.now, openSettings: {}, period: period,
                        yearPicker: PhoneSamples.picker(selected), retryYear: {}, isPad: true, activity: activity)
    }

    @Test func narrowWidthsAndEveryIPhoneGetTheIPhoneLayout() throws {
        // An iPhone, and an iPad app squeezed into a narrow split view.
        for narrow in [CGFloat(320), 375, 440, 507, 599] {
            #expect(PhoneCardLayout.padMetrics(forWidth: narrow, isPad: true) == nil, "\(narrow) pt should get the iPhone layout")
        }
        // An iPhone on its side is wide, and still gets the iPhone layout.
        for wide in [CGFloat(667), 874, 956] {
            #expect(PhoneCardLayout.padMetrics(forWidth: wide, isPad: false) == nil, "an iPhone \(wide) pt wide should keep the iPhone layout")
        }
        #expect(PhoneCardLayout.padMetrics(forWidth: 600, isPad: true) != nil)
        #expect(!layout(440).showsPanel && layout(820).showsPanel)
    }

    /// W26: at every iPad width, in every state, the card is no wider than the screen.
    @Test(arguments: widths)
    func theCardIsNeverWiderThanTheScreen(width: CGFloat) throws {
        let states: [(String, PhoneCardLayout)] = [
            ("card", layout(width)),
            ("long note", layout(width, note: PhoneSamples.longNote)),
            ("year", layout(width, period: .year(try GraphLayoutTests.pastYear()), selected: 2025)),
            ("failed year", layout(width, period: .failedYear(2023, message: TrackerError.offline.pastYearMessage(2023)), selected: 2023)),
            ("no activity list", layout(width, activity: [])),
            ("quiet month", layout(width, activity: [ActivityMonth(title: "October 2026", groups: [])])),
            ("long repository names", layout(width, activity: PadLayoutTests.longMonths)),
        ]
        for (name, view) in states {
            let size = PhoneRender.size(of: view.padding(PhoneLayout.padding), width: width)
            #expect(size.width <= width + 0.5, "\(name) wants \(size.width) pt on a \(width) pt screen")
            #expect(size.height > 300, "\(name) is only \(size.height) pt tall")
        }
    }

    /// The panel alone, at the narrowest and widest it gets: a row is measured by itself, because a
    /// row inside a stack that clips would hide being too wide (L140).
    @Test(arguments: [CGFloat(320), 420, 498, 878])
    func thePanelAndItsLongestRowFitTheirWidth(width: CGFloat) {
        for months in [PadLayoutTests.months, PadLayoutTests.longMonths, []] {
            let size = PhoneRender.size(of: RecentActivityPanel(months: months, theme: .green), width: width)
            #expect(size.width <= width + 0.5, "the panel wants \(size.width) pt in \(width) pt")
            #expect(size.height > 60)
        }
    }

    @Test(arguments: [CGFloat(820), 1032, 1194, 1366], [false, true])
    func pictures(width: CGFloat, dark: Bool) throws {
        let states: [(String, PhoneCardLayout)] = [
            ("ipad-card", layout(width)),
            ("ipad-card-offline", layout(width, note: "Offline, showing data from 2 hr ago.")),
            ("ipad-card-year-2025", layout(width, period: .year(try GraphLayoutTests.pastYear()), selected: 2025)),
            ("ipad-card-no-activity-list", layout(width, activity: [])),
            ("ipad-card-long-names", layout(width, activity: PadLayoutTests.longMonths)),
        ]
        for (name, view) in states {
            let data = try PhoneRender.save(view.padding(PhoneLayout.padding), name: name, width: width, minHeight: 800, dark: dark)
            #expect(try PhoneRender.distinctColors(data) > 8, "\(name) at \(width) looks blank")
        }
        try PhoneRender.save(PhoneWelcomeView(model: AppModel.sample(favorites: [])), name: "ipad-welcome", width: width, minHeight: 800, dark: dark)
        try PhoneRender.save(PhoneSettingsView(model: AppModel.sample()), name: "ipad-settings", width: width, minHeight: 1250, dark: dark)
    }

    /// Only a picture, for comparison: the Mac card simply scaled down to a 402 pt iPhone. Not a mode in the app.
    @Test(arguments: [false, true])
    func comparisonPictureOfTheMacCardScaledDownToAnIPhone(dark: Bool) throws {
        let width: CGFloat = 402
        let scale = (width - 2 * PhoneLayout.padding) / (PopoverSize.referenceWidth - 32)
        let card = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: PhoneSamples.today, now: PhoneSamples.now,
                                   yearPicker: PhoneSamples.picker(nil), layout: CardLayout(scale: scale, showsOverview: true))
            .environment(\.uiScale, scale)
            .frame(width: width - 2 * PhoneLayout.padding)
            .padding(PhoneLayout.padding)
        let data = try PhoneRender.png(of: card, size: CGSize(width: width, height: 874), dark: dark)
        try FileManager.default.createDirectory(at: PhoneRender.outDir, withIntermediateDirectories: true)
        try data.write(to: PhoneRender.outDir.appendingPathComponent("compare-scaled-mac-card-\(dark ? "dark" : "light").png"))
        // And the iPhone layout at the same size, to put beside it.
        let phone = try PhoneRender.png(of: try #require(PhoneSamples.cards().first).1.padding(PhoneLayout.padding),
                                        size: CGSize(width: width, height: 874), dark: dark)
        try phone.write(to: PhoneRender.outDir.appendingPathComponent("compare-iphone-layout-\(dark ? "dark" : "light").png"))
        #expect(data != phone)
    }
}

/// Home screen widget sizes in points, from Apple's Human Interface Guidelines (read Dec 3, 2026),
/// by screen: 375x667, 375x812, 390x844 and 393x852, 430x932. The guidelines list no sizes for 402
/// and 440 pt wide screens; the nearest rows are used.
enum WidgetSizes {
    /// 120 to 141 are iPad home screen sizes for the small widget.
    static let small: [CGFloat] = [120, 136, 141, 148, 155, 158, 170]
    static let medium: [CGSize] = [CGSize(width: 321, height: 148), CGSize(width: 329, height: 155),
                                   CGSize(width: 338, height: 158), CGSize(width: 364, height: 170)]
    static let large: [CGSize] = [CGSize(width: 321, height: 324), CGSize(width: 329, height: 345),
                                  CGSize(width: 338, height: 354), CGSize(width: 364, height: 382)]
    /// The system keeps this much room around a widget's content.
    static let margin: CGFloat = 16

    static func all() -> [(WidgetSize, CGSize)] {
        small.map { (.small, CGSize(width: $0, height: $0)) } + medium.map { (.medium, $0) } + large.map { (.large, $0) }
    }
}

@MainActor
@Suite("iPhone widgets", .serialized)
struct PhoneWidgetTests {
    func card(_ size: WidgetSize, in frame: CGSize, snapshot: ProfileSnapshot?, count: Int = 3) -> some View {
        WidgetCardView(snapshot: snapshot, size: size, theme: .green, index: 0, count: count, today: PhoneSamples.today,
                       contentHeight: frame.height - 2 * WidgetSizes.margin,
                       contentWidth: frame.width - 2 * WidgetSizes.margin) { NavCircles() }
    }

    /// W26: at every iPhone widget size, the widget's rows fit inside it. The Mac's layouts were made
    /// for the largest of these sizes; smaller ones give the graph less height.
    @Test func everyLayoutFitsEveryIPhoneWidgetSize() throws {
        for snapshot in [ScreenshotTests.mira(), ScreenshotTests.theo(), PhoneSamples.longNameSnapshot()] {
            for (size, frame) in WidgetSizes.all() {
                let room = CGSize(width: frame.width - 2 * WidgetSizes.margin, height: frame.height - 2 * WidgetSizes.margin)
                let wants = UIHostingController(rootView: card(size, in: frame, snapshot: snapshot)).sizeThatFits(in: room)
                #expect(wants.height <= room.height + 0.5,
                        "\(size) widget for @\(snapshot.login) wants \(wants.height) pt of height, has \(room.height) (widget \(frame))")
                #expect(wants.width <= room.width + 0.5,
                        "\(size) widget for @\(snapshot.login) wants \(wants.width) pt of width, has \(room.width) (widget \(frame))")
            }
        }
    }

    /// The Mac is not given a height, and gets the design's graph heights exactly as before.
    @Test func withoutAHeightTheGraphKeepsTheDesignSize() {
        typealias W = WidgetCardView<EmptyView>
        #expect(W.graphCap(.small, contentHeight: nil, hasDots: true) == 58)
        #expect(W.graphCap(.medium, contentHeight: nil, hasDots: true) == 60)
        #expect(W.graphCap(.large, contentHeight: nil, hasDots: false) == 92)
        // A large widget with room to spare also keeps the design height.
        #expect(W.graphCap(.large, contentHeight: 382 - 32, hasDots: true) == 92)
        // Smaller widgets get a shorter graph, never a vanishing one.
        #expect(W.graphCap(.small, contentHeight: 148 - 32, hasDots: false) < 58)
        #expect(W.graphCap(.small, contentHeight: 40, hasDots: false) == 24)
    }

    @Test(arguments: [false, true])
    func pictures(dark: Bool) throws {
        let background = dark ? Color(hex: 0x161b22) : Color(hex: 0xf6f8fa)
        func save(_ view: some View, _ name: String, _ frame: CGSize) throws {
            let widget = view
                .padding(WidgetSizes.margin)
                .frame(width: frame.width, height: frame.height)
                .background(background)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .padding(8)
            let data = try PhoneRender.png(of: widget, size: CGSize(width: frame.width + 16, height: frame.height + 16), dark: dark)
            try FileManager.default.createDirectory(at: PhoneRender.outDir, withIntermediateDirectories: true)
            try data.write(to: PhoneRender.outDir.appendingPathComponent("\(name)-\(Int(frame.width))x\(Int(frame.height))-\(dark ? "dark" : "light").png"))
            #expect(try PhoneRender.distinctColors(data) > 3, "\(name) looks blank")
        }
        for (size, frame) in WidgetSizes.all() {
            try save(card(size, in: frame, snapshot: ScreenshotTests.mira()), "widget-\(size.rawValue)", frame)
        }
        // No username yet, and a profile whose Activity overview is off, at the common iPhone size.
        let common: [(WidgetSize, CGSize)] = [(.small, CGSize(width: 158, height: 158)), (.medium, CGSize(width: 338, height: 158)),
                                              (.large, CGSize(width: 338, height: 354))]
        for (size, frame) in common {
            try save(card(size, in: frame, snapshot: nil, count: 0), "widget-empty-\(size.rawValue)", frame)
            try save(card(size, in: frame, snapshot: ScreenshotTests.theo(), count: 1), "widget-one-person-\(size.rawValue)", frame)
        }
    }
}

/// Lock Screen widgets at the sizes iOS gives them (rectangular about 160 x 72, round 72, on the
/// smallest iPhones a little less), and the home screen widgets as the tinted and clear styles draw
/// them: one tint, more by brightness.
@MainActor
@Suite("iPhone Lock Screen and tinted widgets", .serialized)
struct PhoneLockWidgetTests {
    nonisolated static let rectangles = [CGSize(width: 150, height: 66), CGSize(width: 160, height: 72), CGSize(width: 172, height: 76)]

    @Test(arguments: rectangles)
    func theRectangularWidgetFitsItsSpace(frame: CGSize) {
        for snapshot in [ScreenshotTests.mira(), PhoneSamples.longNameSnapshot(), PhoneSamples.zeroSnapshot()] {
            let wants = UIHostingController(rootView: LockWidgetView(snapshot: snapshot, shape: .rectangular, today: PhoneSamples.today)).sizeThatFits(in: frame)
            #expect(wants.height <= frame.height + 0.5, "@\(snapshot.login): \(wants.height) pt of height in \(frame.height)")
            #expect(wants.width <= frame.width + 0.5, "@\(snapshot.login): \(wants.width) pt of width in \(frame.width)")
        }
        // Fitting is not enough: a line that is cut short ("5 Days Throu…") also "fits". The two lines
        // of numbers must be whole at this width (a long username may be cut; that can't be helped).
        let lines = LockWidgetView(snapshot: ScreenshotTests.mira(), shape: .rectangular, today: PhoneSamples.today).fixedSize()
        let whole = UIHostingController(rootView: lines).sizeThatFits(in: CGSize(width: 1000, height: 1000))
        #expect(whole.width <= frame.width + 0.5, "uncut, the lines are \(whole.width) pt wide in a \(frame.width) pt widget")
    }

    @Test(arguments: [CGFloat(58), 72, 76])
    func theRoundWidgetFitsItsCircle(side: CGFloat) {
        let wants = UIHostingController(rootView: LockWidgetView(snapshot: ScreenshotTests.mira(), shape: .circular, today: PhoneSamples.today))
            .sizeThatFits(in: CGSize(width: side, height: side))
        #expect(wants.width <= side + 0.5 && wants.height <= side + 0.5, "\(wants) in \(side)")
    }

    @Test func pictures() throws {
        func save(_ view: some View, _ name: String, _ size: CGSize) throws {
            // The Lock Screen draws widgets in white over the wallpaper: a dark gray stands in for it.
            let framed = view.foregroundStyle(.white).frame(width: size.width, height: size.height)
                .padding(10).background(Color(hex: 0x3a3f47))
            let data = try PhoneRender.png(of: framed, size: CGSize(width: size.width + 20, height: size.height + 20), dark: true)
            try FileManager.default.createDirectory(at: PhoneRender.outDir, withIntermediateDirectories: true)
            try data.write(to: PhoneRender.outDir.appendingPathComponent("\(name).png"))
            #expect(try PhoneRender.distinctColors(data) > 2, "\(name) looks blank")
        }
        let mira = ScreenshotTests.mira()
        try save(LockWidgetView(snapshot: mira, shape: .rectangular, today: PhoneSamples.today), "lock-rectangular", CGSize(width: 160, height: 72))
        try save(LockWidgetView(snapshot: mira, shape: .circular, today: PhoneSamples.today).background(Circle().fill(.white.opacity(0.15))), "lock-circular", CGSize(width: 72, height: 72))
        try save(LockWidgetView(snapshot: mira, shape: .inline, today: PhoneSamples.today).font(.system(size: 15)), "lock-inline", CGSize(width: 220, height: 24))
        try save(LockWidgetView(snapshot: nil, shape: .rectangular, today: PhoneSamples.today), "lock-rectangular-empty", CGSize(width: 160, height: 72))
        // The home screen widgets as the tinted style draws them (the tint itself is iOS's).
        for (size, frame) in [(WidgetSize.small, CGSize(width: 158, height: 158)), (.medium, CGSize(width: 338, height: 158)), (.large, CGSize(width: 338, height: 354))] {
            let card = WidgetCardView(snapshot: mira, size: size, theme: .green, index: 0, count: 1, today: PhoneSamples.today,
                                      contentHeight: frame.height - 32, contentWidth: frame.width - 32)
                .environment(\.graphShading, .brightness)
                .padding(16)
            let data = try PhoneRender.png(of: card.frame(width: frame.width, height: frame.height).background(Color(hex: 0x1b1f24)),
                                           size: frame, dark: true)
            try data.write(to: PhoneRender.outDir.appendingPathComponent("widget-tinted-\(size.rawValue).png"))
        }
    }
}

/// The pictures of every iPhone screen, light and dark, at the three iPhone widths.
@MainActor
@Suite("iPhone pictures", .serialized)
struct PhonePictureTests {
    @Test(arguments: [CGFloat(375), 402, 440], [false, true])
    func cards(width: CGFloat, dark: Bool) throws {
        for (name, card) in try PhoneSamples.cards() {
            let data = try PhoneRender.save(card.padding(PhoneLayout.padding), name: name, width: width, dark: dark)
            #expect(try PhoneRender.distinctColors(data) > 8, "\(name) at \(width) looks blank")
        }
    }

    @Test(arguments: [CGFloat(375), 402, 440], [false, true])
    func welcomeAndStates(width: CGFloat, dark: Bool) throws {
        let empty = AppModel.sample(favorites: [])
        let welcome = try PhoneRender.save(PhoneWelcomeView(model: empty), name: "welcome", width: width, minHeight: 700, dark: dark)
        #expect(try PhoneRender.distinctColors(welcome) > 4)

        // Loading, and failed with nothing saved (the reason and Try again), as whole pages.
        let model = AppModel.sample(favorites: ["mira-builds", "zz-not-loaded-yet", "zz-nobody-9"])
        model.setResult(LoadResult(snapshot: nil, error: .userNotFound("zz-nobody-9")), for: "zz-nobody-9")
        try PhoneRender.save(PhoneCardPage(model: model, login: "zz-not-loaded-yet"), name: "page-loading", width: width, minHeight: 500, dark: dark)
        try PhoneRender.save(PhoneCardPage(model: model, login: "zz-nobody-9"), name: "page-failed", width: width, minHeight: 500, dark: dark)
        model.setResult(LoadResult(snapshot: nil, error: .offline), for: "zz-nobody-9")
        try PhoneRender.save(PhoneCardPage(model: model, login: "zz-nobody-9"), name: "page-failed-offline", width: width, minHeight: 500, dark: dark)
        model.setResult(LoadResult(snapshot: nil, error: .rateLimited(until: Date().addingTimeInterval(1500))), for: "zz-nobody-9")
        try PhoneRender.save(PhoneCardPage(model: model, login: "zz-nobody-9"), name: "page-failed-rate-limited", width: width, minHeight: 500, dark: dark)
    }

    @Test(arguments: [CGFloat(375), 402, 440], [false, true])
    func settings(width: CGFloat, dark: Bool) throws {
        let model = AppModel.sample()
        let data = try PhoneRender.save(PhoneSettingsView(model: model), name: "settings", width: width, minHeight: 1250, dark: dark)
        #expect(try PhoneRender.distinctColors(data) > 4)
        let ten = AppModel.sample(favorites: [])
        for i in 1...10 { ten.addSample(SampleData.snapshot(login: "zz-made-up-\(i)", name: "zz-made-up-\(i)", today: PhoneSamples.today, seed: UInt64(i))) }
        try PhoneRender.save(PhoneSettingsView(model: ten), name: "settings-ten", width: width, minHeight: 1500, dark: dark)
        // Ten favorites: the page dots still fit the screen.
        let dots = PhoneRender.size(of: PageDots(count: 10, index: 3, size: 8), width: width)
        #expect(dots.width <= width - 2 * PhoneLayout.padding, "ten page dots are \(dots.width) pt wide")
    }
}
#endif
