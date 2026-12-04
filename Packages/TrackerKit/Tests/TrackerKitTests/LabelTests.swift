import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// Labels are in Title Case ("Best Day", "Last 12 Months"); sentences are left as sentences.
@MainActor
@Suite("Labels")
struct LabelTests {
    static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/TrackerKit")
    static let repo = sources.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The checker itself: it must reject the old labels, or a clean result means nothing (L70).
    @Test func theCheckerTellsTitleCaseFromSentenceCase() {
        for bad in ["Best day", "Current streak", "last 12 months", "per day", "Code review", "Save and test",
                    "Report an issue", "GitHub contributions", "Add a person", "in 2025", "Open On github", "The best of"] {
            #expect(!TitleCase.isTitleCase(bad), "\(bad) was accepted")
        }
        for good in ["Best Day", "Last 12 Months", "Open on GitHub", "Add a Person", "Save and Test", "In 2025",
                     "GitHub Token (Optional)", "Days Through Nov 12", "Username 1", "Total"] {
            #expect(TitleCase.isTitleCase(good), "\(good) was refused")
        }
    }

    @Test func everyLabelIsInTitleCase() {
        #expect(Labels.all.count > 40)
        for label in Labels.all {
            #expect(TitleCase.isTitleCase(label), "\(label) is not in Title Case")
        }
        let day = CivilDate("2026-11-12")!
        #expect(Labels.through(day) == "Through Nov 12")
        #expect(Labels.daysThrough(day, count: 7) == "Days Through Nov 12")
        #expect(Labels.daysThrough(day, count: 1) == "Day Through Nov 12")
    }

    /// The stat tiles, for the last 12 months and for a past year: every title and every line under a number.
    @Test func theStatTilesUseTitleCase() throws {
        let card = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: ScreenshotTests.today)
        #expect(card.tileItems.map(\.title) == ["Total", "Best Day", "Average", "Current Streak", "Longest Streak"])
        #expect(card.tileItems[0].subtitle == "Last 12 Months")
        #expect(card.tileItems[2].subtitle == "Per Day")
        #expect(card.tileItems[3].subtitle.hasPrefix("Through "))
        let year = ProfileCardView(snapshot: ScreenshotTests.mira(), theme: .green, today: ScreenshotTests.today,
                                   period: .year(try GraphLayoutTests.pastYear()))
        #expect(year.tileItems.map(\.title) == ["Total", "Best Day", "Average", "Active Days", "Longest Streak"])
        #expect(year.tileItems[0].subtitle == "In 2025")
        #expect(year.tileItems[3].subtitle == "Of 365")
        for tile in card.tileItems + year.tileItems {
            #expect(TitleCase.isTitleCase(tile.title), "\(tile.title)")
            #expect(TitleCase.isTitleCase(tile.subtitle), "\(tile.subtitle)")
        }
        // Nobody active lately: the line under Current Streak is a label too.
        let quiet = ContributionStats(calendar: ContributionCalendar(days: []), today: ScreenshotTests.today)
        #expect(quiet.currentStreakSubtitle == "No Recent Activity")
    }

    /// Short texts typed straight into a view (a title, a button, a tile) are how sentence case crept in.
    /// In the shared views and the iPhone screens they must come from `Labels` (or be a whole sentence
    /// from `AppWords`), so this test finds none typed in place.
    @Test func noLabelIsTypedStraightIntoASharedOrIPhoneView() throws {
        var files = try FileManager.default.contentsOfDirectory(at: Self.sources.appendingPathComponent("Phone"), includingPropertiesForKeys: nil)
        files += ["UI/ProfileCardView.swift", "UI/WidgetLayouts.swift", "UI/QuadrantView.swift", "UI/YearPickerView.swift"]
            .map { Self.sources.appendingPathComponent($0) }
        files = files.filter { $0.pathExtension == "swift" }
        #expect(files.count >= 9)
        let pattern = #"(^|[^A-Za-z])(Text|Button|Label|Link|Picker|LabeledContent|Tile|stat|label|navigationTitle)\((title: |[a-zA-Z.]+, )?"[A-Za-z]"#
        // The pattern must find the old way of writing it.
        #expect(#"Button("Save and test") {"#.range(of: pattern, options: .regularExpression) != nil)
        #expect(#"Tile(title: "Best day", value: x)"#.range(of: pattern, options: .regularExpression) != nil)
        #expect(#"label(o.codeReview, "Code review", at: p)"#.range(of: pattern, options: .regularExpression) != nil)
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                #expect(line.range(of: pattern, options: .regularExpression) == nil,
                        "\(file.lastPathComponent):\(i + 1) types a label in place")
            }
        }
    }

    /// The widget's name in the gallery and the Edit Widget rows are typed in the widget's own file
    /// (the system needs them there), so they are read from it and checked.
    @Test func theWidgetGalleryAndEditWidgetUseTitleCase() throws {
        let code = try String(contentsOf: Self.repo.appendingPathComponent("Widgets/Sources/TrackerWidgets.swift"), encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"(?:title: |configurationDisplayName\(|DisplayRepresentation = |LocalizedStringResource = |\.[a-z]+: )"([^"\\]+)""#)
        var found: [String] = []
        for match in regex.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            found.append(String(code[Range(match.range(at: 1), in: code)!]))
        }
        #expect(found.contains("GitHub Contributions"))
        #expect(found.contains("Use My App Favorites"))
        #expect(found.contains("Color Theme"))
        #expect(found.count >= 12, "only \(found.count) names found in the widget file")
        for name in found {
            #expect(TitleCase.isTitleCase(name), "the widget file says \(name)")
        }
    }

    /// One line for both apps: the Mac's fuller wording, on iPhone too.
    @Test func bothAppsSayTheSameAboutGitHub() throws {
        #expect(AppWords.notAffiliated == "Not affiliated with or endorsed by GitHub, Inc.")
        let mac = try String(contentsOf: Self.sources.appendingPathComponent("AppUI/SettingsView.swift"), encoding: .utf8)
        let phone = try String(contentsOf: Self.sources.appendingPathComponent("Phone/PhoneSettingsView.swift"), encoding: .utf8)
        #expect(mac.contains("AppWords.notAffiliated") && phone.contains("AppWords.notAffiliated"))
        #expect(!mac.contains("Not affiliated with"), "the Mac's Settings types the line instead of sharing it")
    }
}
