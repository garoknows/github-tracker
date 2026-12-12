import Foundation
import Testing
@testable import TrackerKit

/// docs/ARCHITECTURE.md lists limits and names the test for each failure mode. These tests read the
/// page and fail when a limit differs from the code or a named test doesn't exist.
@MainActor
@Suite("Architecture page matches the code")
struct ArchitectureDocTests {
    nonisolated static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func page() throws -> String {
        try String(contentsOf: root.appendingPathComponent("docs/ARCHITECTURE.md"), encoding: .utf8)
    }

    /// The cells of every table row under a heading, up to the next heading.
    static func rows(under heading: String, in page: String) -> [[String]] {
        guard let start = page.range(of: heading) else { return [] }
        let rest = page[start.upperBound...]
        let section = rest.range(of: "\n## ").map { rest[..<$0.lowerBound] } ?? rest
        return section.split(separator: "\n").filter { $0.hasPrefix("|") && !$0.hasPrefix("| ---") }.dropFirst().map {
            $0.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    @Test func theLimitsInAppendixBAreTheCodesValues() throws {
        let rows = Self.rows(under: "## Appendix B", in: try Self.page())
        #expect(rows.count >= 10)
        func value(_ name: String) throws -> String {
            try #require(rows.first { $0.first == name }, "Appendix B has no row \"\(name)\"")[1]
        }
        #expect(try value("Favorites") == "\(AppModel.maxFavorites)")
        #expect(try value("Past years offered besides the current one") == "\(AppModel.pastYearCount)")
        #expect(try value("iPhone: saved data counts as old after") == "\(Int(AppModel.staleAfter / 60)) minutes")
        #expect(try value("Name and avatar are kept for") == "\(Int(DiskCache.profileLifetime / 3600)) hours")
        #expect(try value("iPad layout from a width of") == "\(Int(PhoneLayout.cardLayoutMinWidth)) pt")
        #expect(try value("iPad: panel beside the card from a width of") == "\(Int(PadLayout.besideMinWidth)) pt")
        #expect(try value("iPad: the card is drawn at most at") == "\(Int(PadLayout.maxScale * 100))%")
        #expect(try value("Activity groups read per month") == "\(ActivityParser.maxGroups)")
        #expect(try value("iPhone card: the chart is never drawn smaller than") == "\(Int(PhoneCardFit.chartMin)) pt")
        #expect(try value("Largest text scale for the system's larger text sizes") == "\(Int(PhoneLayout.largestTextScale * 100))%")
        #expect(try value("Tips offered") == "\(TipJar.productIDs.count)")
        #expect(try value("Repositories read per activity group") == "\(ActivityParser.maxRows)")
        #expect(try value("Longest activity sentence kept") == "\(ActivityParser.maxSummaryLength) characters")
        #expect(try value("Smallest text on iPhone") == "\(Int(PhoneLayout.minimumFont)) pt")
        // These live in code a test can't call; check the number is written where the page says.
        let sources = Self.root.appendingPathComponent("Packages/TrackerKit/Sources/TrackerKit")
        let model = try String(contentsOf: sources.appendingPathComponent("AppUI/AppModel.swift"), encoding: .utf8)
        let client = try String(contentsOf: sources.appendingPathComponent("Networking/GitHubClient.swift"), encoding: .utf8)
        let widget = try String(contentsOf: Self.root.appendingPathComponent("Widgets/Sources/TrackerWidgets.swift"), encoding: .utf8)
        #expect(try value("Pause between two people in a refresh") == "400 ms" && model.contains(".milliseconds(400)"))
        #expect(try value("Request timeout") == "20 seconds" && client.contains("timeoutInterval: 20)"))
        #expect(try value("Widget avatar download timeout") == "10 seconds" && widget.contains("timeoutInterval: 10)"))
        #expect(try value("Widget asks for a new timeline after") == "30 minutes" && widget.contains("addingTimeInterval(30 * 60)"))
        #expect(try value("Usernames typed into one widget") == "5" && widget.contains("var user5") && !widget.contains("var user6"))
        #expect(try value("iPhone widget reuses a saved snapshot younger than") == "\(Int(AppModel.staleAfter / 60)) minutes"
                && widget.contains("reuseYoungerThan: WidgetAppearance.isPhone ? AppModel.staleAfter : 0"))
    }

    @Test func everyTestNamedInAppendixCExists() throws {
        let rows = Self.rows(under: "## Appendix C", in: try Self.page())
        #expect(rows.count >= 12)
        let folder = Self.root.appendingPathComponent("Packages/TrackerKit/Tests/TrackerKitTests")
        let tests = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        for row in rows {
            let name = try #require(row.last).trimmingCharacters(in: CharacterSet(charactersIn: "`"))
            #expect(tests.contains("func \(name)("), "Appendix C names a test that doesn't exist: \(name)")
        }
    }
}
