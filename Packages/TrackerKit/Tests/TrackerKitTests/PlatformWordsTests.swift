import Foundation
import Testing
@testable import TrackerKit

/// The Mac keeps its sentences word for word; the iPhone gets the two from the iPhone plan.
@Suite("Platform words")
struct PlatformWordsTests {
    @Test func widgetSentencesNameTheRightGesture() {
        #if os(macOS)
        #expect(PlatformWords.widgetEmptyState == "Right-click and choose Edit Widget to add a GitHub username.")
        #expect(PlatformWords.widgetGalleryDescription
                == "A GitHub contribution graph. Right-click and choose Edit Widget to pick up to 5 people.")
        #else
        #expect(PlatformWords.widgetEmptyState == "Touch and hold, then tap Edit Widget to add a GitHub username.")
        #expect(PlatformWords.widgetGalleryDescription
                == "A GitHub contribution graph. Touch and hold, then tap Edit Widget to pick up to 5 people.")
        #endif
    }

    @Test func aWidgetTapOpensGitHubOnTheMacAndTheAppOnIPhone() {
        let snapshot = SampleData.snapshot(login: "mira-builds", name: "mira-builds")
        let url = PlatformWords.widgetTapURL(for: snapshot)
        #if os(macOS)
        #expect(url.absoluteString == "https://github.com/mira-builds")
        #else
        #expect(url.absoluteString == "trackerforgithub://card/mira-builds")
        #endif
    }

    @Test func cardLinksCarryOneValidUsername() {
        #expect(AppLink.card("mira-builds").absoluteString == "trackerforgithub://card/mira-builds")
        #expect(AppLink.login(from: AppLink.card("nightshift-dev")) == "nightshift-dev")
        // Anything else is not a card link.
        #expect(AppLink.login(from: URL(string: "https://github.com/mira-builds")!) == nil)
        #expect(AppLink.login(from: URL(string: "trackerforgithub://settings/mira-builds")!) == nil)
        #expect(AppLink.login(from: URL(string: "trackerforgithub://card/")!) == nil)
        #expect(AppLink.login(from: URL(string: "trackerforgithub://card/..%2F..%2Fzz")!) == nil)
        #expect(AppLink.login(from: URL(string: "trackerforgithub://card/a/b")!) == nil)
        #expect(AppLink.login(from: URL(string: "trackerforgithub://card/-bad-")!) == nil)
    }

    /// The widget views take these sentences from here, not from their own copies.
    @Test func widgetSourcesUseTheSharedSentences() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let layouts = try String(contentsOf: root.appendingPathComponent("Packages/TrackerKit/Sources/TrackerKit/UI/WidgetLayouts.swift"), encoding: .utf8)
        let widget = try String(contentsOf: root.appendingPathComponent("Widgets/Sources/TrackerWidgets.swift"), encoding: .utf8)
        #expect(layouts.contains("PlatformWords.widgetEmptyState"))
        #expect(widget.contains("PlatformWords.widgetGalleryDescription"))
        #expect(widget.contains("PlatformWords.widgetTapURL"))
        for text in [layouts, widget] {
            #expect(!text.contains("Right-click"))
            #expect(!text.contains("Touch and hold"))
        }
    }
}
