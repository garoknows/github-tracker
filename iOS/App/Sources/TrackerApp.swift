import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    private static let mode = LaunchMode(arguments: ProcessInfo.processInfo.arguments)
    /// The real model, or for UI tests a sample model that can't reach real data (see `LaunchMode`).
    @State private var model = AppModel.forLaunch(TrackerApp.mode)
    @Environment(\.scenePhase) private var scenePhase
    /// The tip jar: Apple's In-App Purchase. Sample mode (tests, pictures) gets three made-up tips
    /// that take no money, unless a test asks for the real store with `-storeKitTips` to try it
    /// against a local StoreKit test file.
    @State private var tips: TipJar

    /// At launch, before any screen: start listening for purchases that finish outside a tap (a tip
    /// approved later, or completed after an interruption), as StoreKit asks of every app that sells.
    init() {
        let jar = TipJar(store: TrackerApp.tipStore, defaults: TrackerApp.remembersThanks ? .standard : nil)
        jar.listen()
        _tips = State(initialValue: jar)
    }

    /// With the real store, a thank-you nobody has seen yet is remembered across a restart. The
    /// sample store takes no money and remembers nothing.
    private static var remembersThanks: Bool { tipStore is AppStoreTipStore }

    private static var tipStore: TipStore {
        #if DEBUG
        if mode != .real, !ProcessInfo.processInfo.arguments.contains("-storeKitTips") { return SampleTipStore() }
        #endif
        return AppStoreTipStore()
    }

    var body: some Scene {
        WindowGroup {
            content
                // A tap on a widget opens that person's card (or their GitHub page if they aren't a favorite).
                .onOpenURL { url in model.openCardLink(url) }
                // On opening the app, refresh whatever is older than 15 minutes.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { Task { await model.refreshIfStale() } }
                }
        }
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        if Self.mode == .diagnostics {
            DiagnosticsView()
        } else {
            PhoneRootView(model: model, tips: tips)
        }
        #else
        PhoneRootView(model: model, tips: tips)
        #endif
    }
}
