import Foundation
import Security

/// A self-check of where this build can keep things: the App Group it shares with its widget, and
/// the Keychain. It writes only throwaway values under its own names and removes them again; the
/// real token and favorites are never read or changed. Used by the iPhone app's test-only
/// diagnostics screen, so a UI test can report what the simulator (or a device) really allows.
public struct StorageDiagnostics: Equatable, Sendable {
    /// The App Group named in Info.plist, or nil.
    public let groupIdentifier: String?
    /// The system handed out a folder for that group.
    public let groupContainerAvailable: Bool
    /// That folder is a shared group folder, not one inside the app's own container.
    public let groupContainerIsShared: Bool
    /// A value written to the group's settings could be read back.
    public let groupDefaultsRoundTrip: Bool
    /// Result of adding a throwaway item to the Keychain in the shared access group (0 is success);
    /// nil when there is no group.
    public let sharedKeychainStatus: Int32?
    /// Result of adding a throwaway item to the Keychain with no access group (0 is success).
    public let plainKeychainStatus: Int32
    /// The token store, pointed at a throwaway name, saved a value and read the same value back.
    public let tokenStoreRoundTrip: Bool
    /// What the token store said: the Keychain's refusal number when saving failed, and what reading found.
    public let tokenStoreDetail: String

    static let service = "io.github.garoknows.tracker.selfcheck"
    static let value = "zz-selfcheck-not-a-token"

    public static func run() -> StorageDiagnostics {
        let group = AppGroup.identifier
        let container = group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        var defaultsRoundTrip = false
        if let defaults = AppGroup.defaults {
            let key = "selfcheck.\(UUID().uuidString)"
            defaults.set(value, forKey: key)
            defaultsRoundTrip = defaults.string(forKey: key) == value
            defaults.removeObject(forKey: key)
        }

        let keychain = SystemKeychain()
        func tryAdd(accessGroup: String?) -> Int32 {
            var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                        kSecAttrService as String: service,
                                        kSecAttrAccount as String: "probe-\(accessGroup == nil ? "plain" : "shared")"]
            if let accessGroup {
                query[kSecUseDataProtectionKeychain as String] = true
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            _ = keychain.delete(query)
            var add = query
            add[kSecValueData as String] = Data(value.utf8)
            let status = keychain.add(add)
            _ = keychain.delete(query)
            return status
        }

        let store = KeychainTokenStore(service: service, account: "store", accessGroup: group, canPrompt: true)
        store.delete()
        var storeRoundTrip = false
        var storeDetail: String
        do {
            try store.save(value)
            let found = store.lookup()
            storeRoundTrip = found == .found(value)
            switch found {
            case .found(let text): storeDetail = text == value ? "saved, read back the same" : "saved, read back something else"
            case .none: storeDetail = "saved, then found nothing"
            case .unreadable: storeDetail = "saved, then could not read"
            }
        } catch let error as KeychainTokenStore.KeychainError {
            storeDetail = "save refused (status \(error.status))"
        } catch {
            storeDetail = "save failed"
        }
        store.delete()

        return StorageDiagnostics(
            groupIdentifier: group,
            groupContainerAvailable: container != nil,
            groupContainerIsShared: container?.path.contains("/AppGroup/") ?? false,
            groupDefaultsRoundTrip: defaultsRoundTrip,
            sharedKeychainStatus: group.map { tryAdd(accessGroup: $0) },
            plainKeychainStatus: tryAdd(accessGroup: nil),
            tokenStoreRoundTrip: storeRoundTrip,
            tokenStoreDetail: storeDetail)
    }

    /// One plain line per fact, for the diagnostics screen and the test's report.
    public var lines: [String] {
        [
            "App Group named in Info.plist: \(groupIdentifier ?? "none")",
            "App Group folder available: \(groupContainerAvailable ? "yes" : "no")",
            "App Group folder is a shared group folder: \(groupContainerIsShared ? "yes" : "no")",
            "App Group settings write and read back: \(groupDefaultsRoundTrip ? "yes" : "no")",
            "Keychain, shared group item: \(sharedKeychainStatus.map { $0 == 0 ? "saved (status 0)" : "refused (status \($0))" } ?? "no group")",
            "Keychain, plain item: \(plainKeychainStatus == 0 ? "saved (status 0)" : "refused (status \(plainKeychainStatus))")",
            "Token store saves and reads back: \(tokenStoreRoundTrip ? "yes" : "no") (\(tokenStoreDetail))",
        ]
    }
}
