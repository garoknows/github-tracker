import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// Dark by default on iPhone and iPad; the Mac keeps following the system. A saved choice always wins.
@MainActor
@Suite("Appearance")
struct AppearanceTests {
    @Test func aNewInstallIsDarkOnIPhoneAndFollowsTheSystemOnTheMac() {
        #expect(Appearance.initial(onPhone: true) == .dark)
        #expect(Appearance.initial(onPhone: false) == .system)
        // What this very build starts with, when nothing was ever saved.
        let fresh = Preferences(defaults: scratchDefaults())
        #if os(iOS)
        #expect(fresh.appearance == .dark)
        #else
        #expect(fresh.appearance == .system)
        #endif
    }

    @Test(arguments: Appearance.allCases)
    func aSavedChoiceIsKept(saved: Appearance) {
        let defaults = scratchDefaults()
        defaults.set(saved.rawValue, forKey: "appearance")
        #expect(Preferences(defaults: defaults).appearance == saved)
    }

    /// The Settings picker still offers all three.
    @Test func settingsStillOffersSystemLightAndDark() {
        #expect(Appearance.allCases.map(\.name) == ["System", "Light", "Dark"])
    }

    // MARK: Widgets

    @Test func anIPhoneWidgetIsDarkWhenNothingIsShared() {
        #expect(WidgetAppearance.scheme(shared: nil, system: .light, onPhone: true) == .dark)
        #expect(WidgetAppearance.scheme(shared: scratchDefaults(), system: .light, onPhone: true) == .dark)
    }

    @Test func anIPhoneWidgetFollowsTheAppsChoice() {
        let shared = scratchDefaults()
        shared.set("light", forKey: "appearance")
        #expect(WidgetAppearance.scheme(shared: shared, system: .dark, onPhone: true) == .light)
        shared.set("dark", forKey: "appearance")
        #expect(WidgetAppearance.scheme(shared: shared, system: .light, onPhone: true) == .dark)
        // System: whatever the device is in.
        shared.set("system", forKey: "appearance")
        #expect(WidgetAppearance.scheme(shared: shared, system: .light, onPhone: true) == .light)
        #expect(WidgetAppearance.scheme(shared: shared, system: .dark, onPhone: true) == .dark)
    }

    /// The Mac's widgets are as in 1.3.0: the system's light or dark, whatever the app's setting says.
    @Test func aMacWidgetFollowsTheSystem() {
        let shared = scratchDefaults()
        shared.set("dark", forKey: "appearance")
        #expect(WidgetAppearance.scheme(shared: shared, system: .light, onPhone: false) == .light)
        #expect(WidgetAppearance.scheme(shared: nil, system: .dark, onPhone: false) == .dark)
    }

    /// The widget reads the very key the app writes.
    @Test func theAppWritesItsChoiceWhereTheWidgetReadsIt() {
        let defaults = scratchDefaults()
        let prefs = Preferences(defaults: defaults)
        prefs.appearance = .light
        #expect(WidgetAppearance.scheme(shared: defaults, system: .dark, onPhone: true) == .light)
    }

    /// Changing Appearance in the iPhone app tells the widgets to redraw; on the Mac nothing changes.
    @Test func changingAppearanceRedrawsTheWidgetsOnIPhoneOnly() {
        var reloads = 0
        let prefs = Preferences(defaults: scratchDefaults())
        let loader = ProfileLoader(client: GitHubClient(transport: FakeTransport()), cache: tempCache(), tokens: MemoryTokenStore())
        let model = AppModel(loader: loader, prefs: prefs, reloadWidgets: { reloads += 1 })
        let before = reloads
        model.appearance = .light
        #if os(iOS)
        #expect(reloads == before + 1)
        #else
        #expect(reloads == before)
        #endif
        #expect(prefs.appearance == .light)
    }
}
