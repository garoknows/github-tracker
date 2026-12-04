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

    @Test func theTokenNoteNamesTheRightDevice() {
        #if os(macOS)
        #expect(PlatformWords.tokenExplanation
                == "Only needed when a profile's quadrant chart doesn't load publicly. Stored in your Mac's Keychain, sent only to GitHub.")
        #else
        #expect(!PlatformWords.tokenExplanation.contains("Mac"))
        #expect(PlatformWords.tokenExplanation.contains("this device's Keychain"))
        #endif
    }

    /// The App Store's rules: the iPhone app and its widgets never mention GitHub Sponsors (or any
    /// other way to pay outside the App Store), and have no "Check for updates". This reads every
    /// source file that goes into the iPhone app: the app and UI test folders, the widgets, and the
    /// shared code minus the parts compiled only for the Mac.
    static func forbiddenWords(in root: URL) throws -> [String] {
        var hits: [String] = []
        var files = 0
        for folder in ["iOS", "Widgets/Sources", "Packages/TrackerKit/Sources/TrackerKit"] {
            guard let walker = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in walker where ["swift", "plist", "entitlements", "strings"].contains(file.pathExtension) {
                files += 1
                var text = try String(contentsOf: file, encoding: .utf8)
                // Leave out what only the Mac compiles.
                while let start = text.range(of: "#if os(macOS)"), let end = text.range(of: "#endif", range: start.upperBound..<text.endIndex) {
                    // A block with an #else keeps its iPhone half.
                    if let other = text.range(of: "#else", range: start.upperBound..<end.lowerBound) {
                        text.removeSubrange(start.lowerBound..<other.upperBound)
                    } else {
                        text.removeSubrange(start.lowerBound..<end.upperBound)
                    }
                }
                let lower = text.lowercased()
                for word in ["sponsor", "check for updates"] where lower.contains(word) {
                    hits.append("\(file.lastPathComponent): \(word)")
                }
            }
        }
        if files < 20 { hits.append("only \(files) files read: the search is looking in the wrong place") }
        return hits
    }

    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test func nothingInTheIPhoneAppMentionsSponsorsOrCheckForUpdates() throws {
        #expect(try Self.forbiddenWords(in: Self.repoRoot) == [])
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
