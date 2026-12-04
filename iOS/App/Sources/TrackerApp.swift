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
            PhoneRootView(model: model, applyAppearance: WindowAppearance.apply)
        }
        #else
        PhoneRootView(model: model, applyAppearance: WindowAppearance.apply)
        #endif
    }
}

/// Puts the Appearance choice on the app's windows: light, dark, or nothing set ("System"), which
/// lets the device's own setting through.
@MainActor
enum WindowAppearance {
    static func style(for appearance: Appearance) -> UIUserInterfaceStyle {
        switch appearance {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    static func apply(_ appearance: Appearance) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style(for: appearance) }
        }
    }
}
