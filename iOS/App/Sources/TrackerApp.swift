import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    @State private var model = TrackerApp.makeModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            content
                // A tap on a widget opens that person's card.
                .onOpenURL { url in
                    if let login = AppLink.login(from: url) { model.showCard(for: login) }
                }
                // On opening the app, refresh whatever is older than 15 minutes.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { Task { await model.refreshIfStale() } }
                }
        }
    }

    @ViewBuilder private var content: some View {
        if ProcessInfo.processInfo.arguments.contains("-diagnostics") {
            DiagnosticsView()
        } else {
            PhoneRootView(model: model)
        }
    }

    /// The real model, or for UI tests a model with made-up people and no network:
    /// `-sampleData` starts with three favorites, `-sampleEmpty` with none (the Welcome screen).
    @MainActor
    static func makeModel() -> AppModel {
        let arguments = ProcessInfo.processInfo.arguments
        // `-sampleKeychain` with it: tokens go to the real Keychain, under a name only tests use.
        if arguments.contains("-sampleData") { return .sample(realKeychain: arguments.contains("-sampleKeychain"), reusedStore: true) }
        if arguments.contains("-sampleEmpty") { return .sample(favorites: [], reusedStore: true) }
        return AppModel()
    }
}
