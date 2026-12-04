import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    @State private var model = TrackerApp.makeModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            PhoneRootView(model: model)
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

    /// The real model, or for UI tests a model with made-up people and no network:
    /// `-sampleData` starts with three favorites, `-sampleEmpty` with none (the Welcome screen).
    @MainActor
    static func makeModel() -> AppModel {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sampleData") { return .sample() }
        if arguments.contains("-sampleEmpty") { return .sample(favorites: []) }
        return AppModel()
    }
}
