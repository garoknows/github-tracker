import Foundation
import Security
import Testing
@testable import TrackerKit

/// A pretend Keychain with the two stores macOS has: the older login keychain, and the data
/// protection keychain that needs an access group the app is entitled to.
final class FakeKeychain: KeychainBackend, @unchecked Sendable {
    private let lock = NSLock()
    var legacy: Data?
    var shared: Data?
    /// False for a build macOS won't let use the access group (errSecMissingEntitlement).
    var entitled = true
    /// How many times the old item's secret was asked for. Each one can mean a Keychain prompt.
    private(set) var legacySecretReads = 0
    private(set) var sharedGroups: Set<String> = []

    init(legacy: String? = nil, shared: String? = nil, entitled: Bool = true) {
        self.legacy = legacy.map { Data($0.utf8) }
        self.shared = shared.map { Data($0.utf8) }
        self.entitled = entitled
    }

    private func isShared(_ q: [String: Any]) -> Bool {
        guard q[kSecUseDataProtectionKeychain as String] as? Bool == true else { return false }
        if let g = q[kSecAttrAccessGroup as String] as? String { sharedGroups.insert(g) }
        return true
    }

    func copy(_ q: [String: Any]) -> (OSStatus, Data?) {
        lock.withLock {
            let s = isShared(q)
            if s && !entitled { return (errSecMissingEntitlement, nil) }
            guard let item = s ? shared : legacy else { return (errSecItemNotFound, nil) }
            guard q[kSecReturnData as String] as? Bool == true else { return (errSecSuccess, nil) }
            if !s { legacySecretReads += 1 }
            return (errSecSuccess, item)
        }
    }

    func add(_ a: [String: Any]) -> OSStatus {
        lock.withLock {
            let s = isShared(a)
            if s && !entitled { return errSecMissingEntitlement }
            let data = a[kSecValueData as String] as? Data
            if s { shared = data } else { legacy = data }
            return errSecSuccess
        }
    }

    func update(_ q: [String: Any], _ changes: [String: Any]) -> OSStatus {
        lock.withLock {
            let s = isShared(q)
            if s && !entitled { return errSecMissingEntitlement }
            guard (s ? shared : legacy) != nil else { return errSecItemNotFound }
            let data = changes[kSecValueData as String] as? Data
            if s { shared = data } else { legacy = data }
            return errSecSuccess
        }
    }

    func delete(_ q: [String: Any]) -> OSStatus {
        lock.withLock {
            let s = isShared(q)
            if s && !entitled { return errSecMissingEntitlement }
            guard (s ? shared : legacy) != nil else { return errSecItemNotFound }
            if s { shared = nil } else { legacy = nil }
            return errSecSuccess
        }
    }
}

@Suite("Token in the Keychain")
struct TokenStoreTests {
    static let group = "ABCDE12345.io.github.garoknows.tracker"

    func app(_ k: FakeKeychain, group: String? = Self.group) -> KeychainTokenStore {
        KeychainTokenStore(accessGroup: group, canPrompt: true, backend: k, separateLegacyKeychain: true) // the Mac's two keychains, on any platform
    }

    func widget(_ k: FakeKeychain, group: String? = Self.group) -> KeychainTokenStore {
        KeychainTokenStore(accessGroup: group, canPrompt: false, backend: k, separateLegacyKeychain: true) // the Mac's two keychains, on any platform
    }

    @Test func upgradeMovesTheOldTokenOnce() {
        let k = FakeKeychain(legacy: "old-token")
        #expect(app(k).lookup() == .found("old-token"))
        #expect(k.shared == Data("old-token".utf8))
        #expect(k.legacy == nil, "the old copy should be deleted after the move")
        #expect(app(k).lookup() == .found("old-token"))
        #expect(k.legacySecretReads == 1, "at most one possible Keychain prompt")
        #expect(k.sharedGroups == [Self.group])
    }

    @Test func widgetBeforeTheMoveSaysOpenTrackerAndNeverPrompts() {
        let k = FakeKeychain(legacy: "old-token")
        #expect(widget(k).lookup() == .unreadable)
        #expect(k.legacySecretReads == 0)
        #expect(k.legacy != nil, "the widget must not delete or move anything")

        // Once the app has run, the widget reads the shared token silently.
        _ = app(k).lookup()
        #expect(widget(k).lookup() == .found("old-token"))
    }

    @Test func signedSaveGoesToTheSharedKeychainOnly() throws {
        let k = FakeKeychain(legacy: "stale")
        try app(k).save("new-token")
        #expect(k.shared == Data("new-token".utf8))
        #expect(k.legacy == nil)
        #expect(widget(k).lookup() == .found("new-token"))
        try app(k).save("newer-token")
        #expect(widget(k).lookup() == .found("newer-token"))
    }

    @Test func deleteRemovesBothCopies() throws {
        let k = FakeKeychain(legacy: "a", shared: "b")
        app(k).delete()
        #expect(k.legacy == nil && k.shared == nil)
        #expect(app(k).lookup() == .none)
        #expect(widget(k).lookup() == .none)
    }

    @Test func unsignedBuildKeepsTheLoginKeychain() throws {
        let k = FakeKeychain()
        try app(k, group: nil).save("tok")
        #expect(k.legacy == Data("tok".utf8))
        #expect(k.shared == nil)
        #expect(k.sharedGroups.isEmpty)
        #expect(app(k, group: nil).lookup() == .found("tok"))
        #expect(widget(k, group: nil).lookup() == .unreadable)
    }

    @Test func missingEntitlementFallsBackWithoutFailing() throws {
        let k = FakeKeychain(entitled: false)
        try app(k).save("tok")
        #expect(k.legacy == Data("tok".utf8))
        #expect(app(k).lookup() == .found("tok"))
        #expect(widget(k).lookup() == .unreadable)
        app(k).delete()
        #expect(app(k).lookup() == .none)
    }

    @Test func nothingSaved() {
        let k = FakeKeychain()
        #expect(app(k).lookup() == .none)
        #expect(widget(k).lookup() == .none)
        #expect(k.legacySecretReads == 0)
    }

    @Test func memoryStore() throws {
        let s = MemoryTokenStore()
        #expect(s.read() == nil)
        try s.save("abc")
        #expect(s.read() == "abc")
        s.delete()
        #expect(s.read() == nil)
        #expect(MemoryTokenStore(unreadable: true).lookup() == .unreadable)
    }
}

/// A pretend Keychain like an iPhone's: one keychain, items filed under an access group. A search,
/// change or delete that names no group applies to every group the app may use; an add that names
/// no group files the item under the app's own group.
final class OneKeychain: KeychainBackend, @unchecked Sendable {
    private let lock = NSLock()
    static let own = "own"
    /// Items by access group.
    var items: [String: Data] = [:]
    /// False for a build that may not use the shared group (errSecMissingEntitlement).
    var entitled = true
    /// When set, every attempt to write (add or change) fails with this, as a locked or broken Keychain would.
    var writeFailure: OSStatus?

    init(entitled: Bool = true) { self.entitled = entitled }

    /// The groups a query touches, or nil when it names a group this build may not use.
    private func groups(_ q: [String: Any]) -> [String]? {
        if let g = q[kSecAttrAccessGroup as String] as? String { return entitled ? [g] : nil }
        return items.keys.sorted()
    }

    func copy(_ q: [String: Any]) -> (OSStatus, Data?) {
        lock.withLock {
            guard let groups = groups(q) else { return (errSecMissingEntitlement, nil) }
            guard let g = groups.first(where: { items[$0] != nil }) else { return (errSecItemNotFound, nil) }
            return (errSecSuccess, q[kSecReturnData as String] as? Bool == true ? items[g] : nil)
        }
    }

    func add(_ a: [String: Any]) -> OSStatus {
        lock.withLock {
            if let writeFailure { return writeFailure }
            let named = a[kSecAttrAccessGroup as String] as? String
            if named != nil && !entitled { return errSecMissingEntitlement }
            let g = named ?? Self.own
            guard items[g] == nil else { return errSecDuplicateItem }
            items[g] = a[kSecValueData as String] as? Data
            return errSecSuccess
        }
    }

    func update(_ q: [String: Any], _ changes: [String: Any]) -> OSStatus {
        lock.withLock {
            guard let groups = groups(q) else { return errSecMissingEntitlement }
            let found = groups.filter { items[$0] != nil }
            guard !found.isEmpty else { return errSecItemNotFound }
            if let writeFailure { return writeFailure }
            for g in found { items[g] = changes[kSecValueData as String] as? Data }
            return errSecSuccess
        }
    }

    func delete(_ q: [String: Any]) -> OSStatus {
        lock.withLock {
            guard let groups = groups(q) else { return errSecMissingEntitlement }
            let found = groups.filter { items[$0] != nil }
            guard !found.isEmpty else { return errSecItemNotFound }
            for g in found { items[g] = nil }
            return errSecSuccess
        }
    }
}

/// The token on an iPhone or iPad, where there is one keychain and not the Mac's two.
@Suite("Token in an iPhone's Keychain")
struct PhoneTokenStoreTests {
    static let group = "group.io.github.garoknows.tracker"

    func app(_ k: OneKeychain, group: String? = Self.group) -> KeychainTokenStore {
        KeychainTokenStore(accessGroup: group, canPrompt: true, backend: k, separateLegacyKeychain: false)
    }

    func widget(_ k: OneKeychain) -> KeychainTokenStore {
        KeychainTokenStore(accessGroup: Self.group, canPrompt: false, backend: k, separateLegacyKeychain: false)
    }

    /// The bug the simulator showed on Dec 4, 2026: saving said "Saved", and the token was gone again,
    /// because clearing "the old keychain" cleared the only keychain there is.
    @Test func aSavedTokenIsStillThereAfterSaving() throws {
        let k = OneKeychain()
        try app(k).save("made-up-token-1")
        #expect(k.items == [Self.group: Data("made-up-token-1".utf8)])
        #expect(app(k).lookup() == .found("made-up-token-1"))
        // And the widget, which shares the group, reads the same one.
        #expect(widget(k).lookup() == .found("made-up-token-1"))
    }

    @Test func savingAgainReplacesTheTokenAndRemoveDeletesIt() throws {
        let k = OneKeychain()
        try app(k).save("made-up-token-1")
        try app(k).save("made-up-token-2")
        #expect(app(k).lookup() == .found("made-up-token-2"))
        #expect(k.items.count == 1)
        app(k).delete()
        #expect(k.items.isEmpty)
        #expect(app(k).lookup() == .none)
        #expect(widget(k).lookup() == .none)
    }

    /// When the shared group is refused, the token is kept under the app's own group instead, and found again.
    @Test func whenTheSharedGroupIsRefusedTheTokenStaysInTheAppsOwnGroup() throws {
        let k = OneKeychain(entitled: false)
        try app(k).save("made-up-token-3")
        #expect(k.items == [OneKeychain.own: Data("made-up-token-3".utf8)])
        #expect(app(k).lookup() == .found("made-up-token-3"))
        app(k).delete()
        #expect(k.items.isEmpty)
    }

    /// A token saved while the group was refused is still found once the group works, and a new save
    /// leaves one token, not two.
    @Test func aTokenSavedInTheOwnGroupIsFoundLaterAndNotDoubled() throws {
        let k = OneKeychain(entitled: false)
        try app(k).save("made-up-token-4")
        k.entitled = true
        #expect(app(k).lookup() == .found("made-up-token-4"))
        try app(k).save("made-up-token-5")
        #expect(app(k).lookup() == .found("made-up-token-5"))
        #expect(k.items.count == 1)
    }

    /// A save that fails must leave the token that was there (found by a review on Dec 4, 2026: the
    /// first fix cleared every copy before writing the new one).
    @Test func aFailedSaveKeepsTheOldToken() throws {
        for entitled in [true, false] {
            let k = OneKeychain(entitled: entitled)
            try app(k).save("made-up-token-7")
            k.writeFailure = errSecInteractionNotAllowed
            #expect(throws: KeychainTokenStore.KeychainError.self) { try app(k).save("made-up-token-8") }
            #expect(app(k).lookup() == .found("made-up-token-7"), "the old token is gone after a failed save")
            #expect(k.items.count == 1)
        }
        // With nothing saved before, a failed save leaves nothing behind.
        let empty = OneKeychain()
        empty.writeFailure = errSecInteractionNotAllowed
        #expect(throws: KeychainTokenStore.KeychainError.self) { try app(empty).save("made-up-token-9") }
        #expect(empty.items.isEmpty)
    }

    @Test func withNoGroupAtAllTheTokenIsSavedAndFound() throws {
        let k = OneKeychain()
        try app(k, group: nil).save("made-up-token-6")
        #expect(app(k, group: nil).lookup() == .found("made-up-token-6"))
        #expect(k.items == [OneKeychain.own: Data("made-up-token-6".utf8)])
    }

    @Test func thisPlatformKnowsHowManyKeychainsItHas() {
        #if os(macOS)
        #expect(KeychainTokenStore.platformHasSeparateLegacyKeychain)
        #else
        #expect(!KeychainTokenStore.platformHasSeparateLegacyKeychain)
        #endif
    }
}

@Suite("Widget without a readable token")
struct WidgetTokenTests {
    @Test func saysOpenTrackerInsteadOfAddAToken() async throws {
        let t = FakeTransport()
        t.on("/users/octo/contributions", .init(body: try fixture("calendar_active")))
        t.on("tab=contributions", .init(body: "<div>unexpected</div>"))
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: tempCache(), tokens: MemoryTokenStore(unreadable: true))
        let r = await loader.load("octo")
        #expect(r.snapshot?.overview == .tokenUnreadable)
        #expect(r.snapshot?.overview.placeholderMessage == "Open Tracker to use your token.")
        #expect(!t.requests.contains { $0.value(forHTTPHeaderField: "Authorization") != nil })
    }

    @Test func tokenNeverReachesTheDiskCache() async throws {
        let t = FakeTransport()
        t.on("/users/octo/contributions", .init(body: try fixture("calendar_active")))
        t.on("tab=contributions", .init(body: "<div>unexpected</div>"))
        t.on("api.github.com/graphql", .init(body: """
        {"data":{"user":{"login":"octo","name":null,"avatarUrl":null,"url":"https://github.com/octo","contributionsCollection":{
          "totalCommitContributions":3,"totalIssueContributions":1,"totalPullRequestContributions":0,"totalPullRequestReviewContributions":0,
          "contributionCalendar":{"totalContributions":4,"weeks":[]}}}}}
        """))
        let cache = tempCache()
        let secret = "test-secret-value-never-cache-7f3a9c"
        let loader = ProfileLoader(client: GitHubClient(transport: t), cache: cache, tokens: MemoryTokenStore(secret))
        #expect(await loader.load("octo").snapshot?.overview.overview != nil)
        let files = try FileManager.default.contentsOfDirectory(at: cache.directory, includingPropertiesForKeys: nil)
        #expect(!files.isEmpty)
        for f in files {
            #expect(!(try String(contentsOf: f, encoding: .utf8)).contains(secret))
        }
    }
}
