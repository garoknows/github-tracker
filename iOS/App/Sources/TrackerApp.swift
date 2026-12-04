import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    private static let mode = LaunchMode(arguments: ProcessInfo.processInfo.arguments)
    /// The real model, or for UI tests a sample model that can't reach real data (see `LaunchMode`).
    @State private var model = AppModel.forLaunch(TrackerApp.mode)
    @Environment(\.scenePhase) private var scenePhase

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
            PhoneRootView(model: model)
        }
        #else
        PhoneRootView(model: model)
        #endif
    }
}
