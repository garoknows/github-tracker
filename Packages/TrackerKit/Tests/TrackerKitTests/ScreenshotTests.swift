#if os(macOS)
import AppKit
#endif
import SwiftUI
import Testing
@testable import TrackerKit

/// Renders every view and widget size, light and dark, into docs/screenshots/ so they can be
/// compared with the approved mockups. Uses a real offscreen window so AppKit controls draw.
@MainActor
@Suite("Screenshots", .serialized)
struct ScreenshotTests {
    static let outDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("docs/screenshots", isDirectory: true)

    static let today = CivilDate("2026-10-26")!
    static let fetched = Date(timeIntervalSince1970: 1_793_030_000)
    static let now = fetched.addingTimeInterval(240)

    static func garo() throws -> ProfileSnapshot {
        ProfileSnapshot(
            profile: GitHubProfile(login: "garoknows", name: nil, avatarURL: nil),
            calendar: try CalendarParser.parse(try fixture("calendar_active")),
            overview: OverviewParser.parse(try fixture("overview_on")),
            fetchedAt: fetched)
    }

    /// Made-up profiles with no display name, like the website demo's sample profiles.
    static func mira() -> ProfileSnapshot {
        let s = SampleData.snapshot(login: "mira-builds", name: "mira-builds", today: today, seed: 42)
        return ProfileSnapshot(profile: s.profile, calendar: s.calendar,
                               overview: .available(ActivityOverview(commits: 62, issues: 14, pullRequests: 16, codeReview: 8), source: .publicProfile),
                               fetchedAt: fetched)
    }

    static func theo() -> ProfileSnapshot {
        let s = SampleData.snapshot(login: "nightshift-dev", name: "nightshift-dev", today: today, seed: 99)
        return ProfileSnapshot(profile: s.profile, calendar: s.calendar, overview: .off, fetchedAt: fetched)
    }

    #if os(macOS) // these draw with AppKit windows into docs/screenshots, the Mac app's pictures
    static func render<V: View>(_ view: V, name: String, dark: Bool, size: CGSize? = nil) throws {
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        try png(of: view, dark: dark, size: size).write(to: outDir.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
    }

    /// Draws a view offscreen and returns the picture.
    static func png<V: View>(of view: V, dark: Bool, size: CGSize? = nil) throws -> Data {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        let root = view.environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingView(rootView: root)
        host.appearance = appearance
        let fitting = size ?? host.fittingSize
        host.frame = CGRect(origin: .zero, size: fitting)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        return try #require(rep.representation(using: .png, properties: [:]))
    }
    #endif

    static func popoverBackground(_ dark: Bool) -> Color { dark ? Color(hex: 0x161b22) : Color(hex: 0xffffff) }

    #if os(macOS)
    @Test(arguments: [false, true])
    func popoverCard(dark: Bool) throws {
        let card = ProfileCardView(snapshot: try Self.garo(), theme: .green, today: Self.today, now: Self.now)
            .padding(16).frame(width: 520).background(Self.popoverBackground(dark))
        try Self.render(card, name: "popover", dark: dark)

        let noQuad = ProfileCardView(snapshot: Self.theo(), theme: .green, today: Self.today, now: Self.now)
            .padding(16).frame(width: 520).background(Self.popoverBackground(dark))
        try Self.render(noQuad, name: "popover-overview-off", dark: dark)

        let offline = ProfileCardView(snapshot: Self.mira(), theme: .ocean, today: Self.today,
                                      offlineMessage: "Offline, showing data from 2 hr ago.", now: Self.now.addingTimeInterval(7200))
            .padding(16).frame(width: 520).background(Self.popoverBackground(dark))
        try Self.render(offline, name: "popover-offline-ocean", dark: dark)
    }

    /// The card with the year buttons: a past year loaded, one loading, and one that failed.
    /// Uses the fictional sample profile, because the past-year numbers are made up.
    @Test(arguments: [false, true])
    func popoverPastYears(dark: Bool) throws {
        let picker = { (selected: Int?) in
            YearPickerView(current: 2026, past: [2025, 2024, 2023, 2022], selected: selected) { _ in }
        }
        let cases: [(String, ProfileCardView.Period, Int?)] = [
            ("popover-year-2025", .year(try GraphLayoutTests.pastYear()), 2025),
            ("popover-year-loading", .loadingYear(2024), 2024),
            ("popover-year-failed", .failedYear(2023, message: TrackerError.offline.pastYearMessage(2023)), 2023),
            ("popover-years-default", .lastYear, nil),
        ]
        for (name, period, selected) in cases {
            let card = ProfileCardView(snapshot: Self.mira(), theme: .green, today: Self.today, now: Self.now,
                                       period: period, yearPicker: picker(selected), retryYear: {})
                .padding(16).frame(width: 520).background(Self.popoverBackground(dark))
            try Self.render(card, name: name, dark: dark)
        }
    }

    /// The popover after dragging the grip: narrowest, narrowest with the chart hidden, and widest.
    /// Uses the fictional sample profile with a year list, so the year buttons show at every size.
    @Test(arguments: [false, true])
    func popoverSizes(dark: Bool) throws {
        let m = try model(favorites: ["mira-builds", "nightshift-dev"])
        let mira = Self.mira()
        m.setResult(LoadResult(snapshot: ProfileSnapshot(profile: mira.profile, calendar: mira.calendar, overview: mira.overview,
                                                         fetchedAt: mira.fetchedAt, years: [2026, 2025, 2024, 2023, 2022]),
                               error: nil), for: "mira-builds")
        let sizes: [(String, CGFloat, Bool)] = [("narrow", PopoverSize.minWidth, true),
                                                ("narrow-short", PopoverSize.minWidth, false),
                                                ("medium", 440, true),
                                                ("wide", PopoverSize.maxWidth, true)]
        for (name, width, overview) in sizes {
            m.resizePopover(width: width, showsOverview: overview)
            try Self.render(PopoverView(model: m).background(Self.popoverBackground(dark)), name: "popover-size-\(name)", dark: dark)
        }
        // The longest offline note at the narrowest width: the name must stay whole.
        let note = "GitHub has no user named @mira-builds anymore. Showing saved data from 2 hr ago."
        let narrow = ProfileCardView(snapshot: mira, theme: .green, today: Self.today, offlineMessage: note, now: Self.now,
                                     layout: CardLayout(popoverWidth: PopoverSize.minWidth, showsOverview: false))
            .padding(16).frame(width: PopoverSize.minWidth).background(Self.popoverBackground(dark))
        try Self.render(narrow, name: "popover-size-narrow-offline", dark: dark)
    }

    #endif

    func model(favorites: [String]) throws -> AppModel {
        let defaults = UserDefaults(suiteName: "TrackerKitScreenshots-\(UUID().uuidString)")!
        let prefs = Preferences(defaults: defaults)
        prefs.favorites = favorites
        let cache = DiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let model = AppModel(loader: ProfileLoader(client: GitHubClient(transport: FakeTransport()), cache: cache,
                                                   tokens: MemoryTokenStore()), prefs: prefs)
        for snap in [try Self.garo(), Self.mira(), Self.theo()] where favorites.contains(snap.login) {
            model.setResult(LoadResult(snapshot: snap, error: nil), for: snap.login)
        }
        return model
    }

    #if os(macOS)
    @Test(arguments: [false, true])
    func popoverAndSettings(dark: Bool) throws {
        let m = try model(favorites: ["garoknows", "mira-builds", "nightshift-dev"])
        let clock = (today: Self.today, now: Self.now)
        try Self.render(PopoverView(model: m, fixedClock: clock).background(Self.popoverBackground(dark)), name: "popover-full", dark: dark)
        m.screen = .settings
        m.menuBarNumber = .lastSevenDays // show the new setting with a choice made
        try Self.render(PopoverView(model: m).background(Self.popoverBackground(dark)), name: "settings", dark: dark)
        let empty = try model(favorites: [])
        try Self.render(PopoverView(model: empty).background(Self.popoverBackground(dark)), name: "welcome", dark: dark)
    }

    /// The README's popover picture must not depend on the day it is drawn (it once said
    /// "Updated 36 days ago"): the popover draws its card with the clock it is given.
    @Test func popoverPictureUsesTheClockItIsGiven() throws {
        let m = try model(favorites: ["garoknows"])
        func picture(minutesAfterFetch: Double) throws -> Data {
            let now = Self.fetched.addingTimeInterval(minutesAfterFetch * 60)
            return try Self.png(of: PopoverView(model: m, fixedClock: (today: Self.today, now: now)).background(Self.popoverBackground(false)), dark: false)
        }
        let fourMinutes = try picture(minutesAfterFetch: 4)
        #expect(try picture(minutesAfterFetch: 4) == fourMinutes, "the same clock should give the same picture")
        #expect(try picture(minutesAfterFetch: 36 * 24 * 60) != fourMinutes, "a clock 36 days later should change the \"Updated\" text")
        // And it is the card's own text, not something else: the card drawn alone changes the same way.
        let card = { (now: Date) in ProfileCardView(snapshot: try Self.garo(), theme: .green, today: Self.today, now: now).padding(16).frame(width: 520) }
        #expect(try Self.png(of: card(Self.now), dark: false) != Self.png(of: card(Self.fetched.addingTimeInterval(36 * 86400)), dark: false))
    }

    @Test(arguments: [false, true])
    func widgets(dark: Bool) throws {
        let sizes: [(WidgetSize, CGSize)] = [(.small, CGSize(width: 170, height: 170)),
                                             (.medium, CGSize(width: 364, height: 170)),
                                             (.large, CGSize(width: 364, height: 382))]
        for (size, frame) in sizes {
            let view = WidgetCardView(snapshot: try Self.garo(), size: size, theme: .green, index: 0, count: 3,
                                      today: Self.today) { NavCircles() }
                .padding(16)
                .frame(width: frame.width, height: frame.height)
                .background(dark ? Color(hex: 0x161b22) : Color(hex: 0xf6f8fa))
                .clipShape(RoundedRectangle(cornerRadius: 22))
            try Self.render(view, name: "widget-\(size.rawValue)", dark: dark, size: frame)
        }
    }

    @Test(arguments: [false, true])
    func menuBarIcons(dark: Bool) throws {
        let snap = try Self.garo()
        let strip = MenuBarIcon.image(style: .strip, snapshot: snap, theme: .green, dark: dark, today: Self.today)
        let glyph = MenuBarIcon.glyph()
        let view = HStack(spacing: 18) {
            Image(nsImage: strip)
            Image(nsImage: glyph).renderingMode(.template).foregroundStyle(dark ? .white : .black)
        }
        .padding(10)
        .background(dark ? Color(hex: 0x1f2328) : Color(hex: 0xf6f8fa))
        try Self.render(view, name: "menubar-icons", dark: dark)
    }

    /// The menu bar with Settings → Number in menu bar set to "Last year total", for the README.
    @Test(arguments: [false, true])
    func menuBarWithNumber(dark: Bool) throws {
        let snap = try Self.garo()
        let strip = MenuBarIcon.image(style: .strip, snapshot: snap, theme: .green, dark: dark, today: Self.today)
        let title = MenuBarNumber.lastYear.title(for: snap, today: Self.today, locale: Locale(identifier: "en_US")) ?? ""
        let fg: Color = dark ? .white : .black
        let bar = HStack(spacing: 16) {
            Spacer()
            HStack(spacing: 4) {
                Image(nsImage: strip)
                Text(title).font(Font(MenuBarNumber.font()))
            }
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(fg.opacity(0.12)))
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Mon Oct 26  9:41 AM")
        }
        .font(.system(size: 13))
        .foregroundStyle(fg)
        .padding(.horizontal, 12)
        .frame(width: 380, height: 26)
        .background(dark ? Color(hex: 0x1f2328) : Color(hex: 0xf6f8fa))
        // Drawn at twice the size so it stays sharp in the README.
        let big = bar.scaleEffect(2, anchor: .topLeading).frame(width: 760, height: 52, alignment: .topLeading)
        try Self.render(big, name: "menubar-number", dark: dark, size: CGSize(width: 760, height: 52))
    }

    @Test func themes() throws {
        for dark in [false, true] {
            let view = VStack(alignment: .leading, spacing: 10) {
                ForEach(ColorTheme.allCases) { theme in
                    HStack {
                        Text(theme.name).frame(width: 100, alignment: .leading)
                        LegendView(theme: theme)
                    }
                }
            }
            .padding(14)
            .background(Self.popoverBackground(dark))
            try Self.render(view, name: "themes", dark: dark)
        }
    }
    #endif
}
