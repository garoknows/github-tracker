import Foundation
import Testing

/// The privacy manifests Apple asks for (one in the app, one in the widget extension): no tracking,
/// nothing collected, and the one "required reason" API the code uses, UserDefaults, with its reasons.
@Suite("Privacy manifest")
struct PrivacyManifestTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let manifests = ["iOS/App/Resources/PrivacyInfo.xcprivacy", "iOS/Widgets/Resources/PrivacyInfo.xcprivacy"]

    static func manifest(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repo.appendingPathComponent(path))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test(arguments: manifests)
    func noTrackingAndNothingCollected(path: String) throws {
        let m = try Self.manifest(path)
        #expect(m["NSPrivacyTracking"] as? Bool == false)
        #expect((m["NSPrivacyTrackingDomains"] as? [Any])?.isEmpty == true)
        #expect((m["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
    }

    /// UserDefaults is declared with both reasons: the app's own settings, and settings shared with
    /// its own widget through the App Group.
    @Test(arguments: manifests)
    func userDefaultsIsDeclaredWithItsReasons(path: String) throws {
        let apis = try #require(try Self.manifest(path)["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(apis.count == 1)
        #expect(apis.first?["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults")
        #expect(Set(apis.first?["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? []) == ["CA92.1", "1C8F.1"])
    }

    /// The manifest says UserDefaults is the only such API. The code must agree: no file dates, no
    /// time since start-up, no free disk space, no keyboard list in what ships.
    @Test func theShippedCodeUsesNoOtherRequiredReasonAPI() throws {
        let folders = ["Packages/TrackerKit/Sources", "iOS/App/Sources", "Widgets/Sources"]
        let other = ["creationDate", "modificationDate", "contentModificationDateKey", "creationDateKey", "systemUptime",
                     "mach_absolute_time", "volumeAvailableCapacity", "systemFreeSize", "activeInputModes", "fileModificationDate"]
        var scanned = 0, usesDefaults = false
        for folder in folders {
            let walker = try #require(FileManager.default.enumerator(at: Self.repo.appendingPathComponent(folder), includingPropertiesForKeys: nil))
            for case let file as URL in walker where file.pathExtension == "swift" {
                let code = try String(contentsOf: file, encoding: .utf8)
                scanned += 1
                if code.contains("UserDefaults") { usesDefaults = true }
                for name in other {
                    #expect(!code.contains(name), "\(file.lastPathComponent) uses \(name), which the privacy manifest does not declare")
                }
            }
        }
        #expect(scanned > 30)
        #expect(usesDefaults, "the search should at least find the API the manifest does declare")
    }

    /// Both manifests go into their targets: the project definition names both folders.
    @Test func theProjectIncludesBothManifests() throws {
        let project = try String(contentsOf: Self.repo.appendingPathComponent("project.yml"), encoding: .utf8)
        #expect(project.contains("- path: iOS/App/Resources"))
        #expect(project.contains("- path: iOS/Widgets/Resources"))
        let generated = try String(contentsOf: Self.repo.appendingPathComponent("TrackerForGitHub.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(generated.components(separatedBy: "PrivacyInfo.xcprivacy in Resources").count - 1 >= 2, "the manifests are not copied into both targets")
    }
}
