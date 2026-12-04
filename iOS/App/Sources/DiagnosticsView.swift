import SwiftUI
import TrackerKit
import WidgetKit

/// Shown only when the app is started with the `-diagnostics` launch argument (UI tests do that).
/// Lists what this build may store and share, so a test can read it off the screen.
struct DiagnosticsView: View {
    @State private var lines: [String] = []

    var body: some View {
        List {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                Text(line)
                    .font(.system(size: 14))
                    .accessibilityIdentifier("diag-\(i)")
            }
        }
        .task {
            var all = StorageDiagnostics.run().lines
            // What the widget would read: the favorites list in the shared settings.
            all.append("Favorites the widget would see: \(AppGroup.sharedFavorites().count)")
            lines = all
        }
    }
}
