import Foundation
import Testing
@testable import TrackerKit

/// A fake store: scripted offers and outcomes, and a count of what was asked of it.
final class FakeTipStore: TipStore, @unchecked Sendable {
    private let lock = NSLock()
    var offersResult: Result<[TipOffer], Error> = .success([])
    var outcome: Result<TipOutcome, Error> = .success(.thanked)
    var gate: Gate?
    private(set) var bought: [String] = []

    func offers() async throws -> [TipOffer] { try lock.withLock { offersResult }.get() }

    func buy(_ id: String) async throws -> TipOutcome {
        lock.withLock { bought.append(id) }
        if let gate { await gate.wait() }
        return try lock.withLock { outcome }.get()
    }

    var boughtCount: Int { lock.withLock { bought.count } }
}

/// The tip jar: three tips, a thank-you, nothing unlocked, and no thanks unless the store confirms.
@MainActor
@Suite("Tip jar")
struct TipJarTests {
    static let three = [TipOffer(id: TipJar.productIDs[2], name: "Huge Tip", price: "$9.71", amount: 9.71),
                        TipOffer(id: TipJar.productIDs[0], name: "Small Tip", price: "$1.93", amount: 1.93),
                        TipOffer(id: TipJar.productIDs[1], name: "Generous Tip", price: "$4.87", amount: 4.87)]

    func jar(_ store: FakeTipStore) -> TipJar { TipJar(store: store) }

    @Test func threeTipsCheapestFirstWithTheStoresOwnPrices() async {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three + [TipOffer(id: "zz.some.other.product", name: "Not a Tip", price: "$99.13", amount: 99.13)])
        let jar = jar(store)
        #expect(jar.state == .loading)
        await jar.load()
        guard case .ready(let offers) = jar.state else { Issue.record("not ready: \(jar.state)"); return }
        #expect(offers.map(\.price) == ["$1.93", "$4.87", "$9.71"], "cheapest first, and only this app's three tips")
        #expect(offers.map(\.id) == TipJar.productIDs)
        #expect(TipJar.productIDs.count == 3 && Set(TipJar.productIDs).count == 3)
    }

    /// W7: when the store gives nothing or fails, the section says tips are unavailable. No made-up prices.
    @Test func noTipsOrAStoreErrorMeansUnavailable() async {
        let empty = FakeTipStore()
        let first = jar(empty)
        await first.load()
        #expect(first.state == .unavailable)
        let broken = FakeTipStore()
        broken.offersResult = .failure(URLError(.notConnectedToInternet))
        let second = jar(broken)
        await second.load()
        #expect(second.state == .unavailable)
        #expect(second.message == nil)
    }

    @Test func aPaidTipIsThanked() async {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three)
        let jar = jar(store)
        await jar.load()
        await jar.tip(Self.three[1])
        #expect(store.bought == [TipJar.productIDs[0]])
        #expect(jar.message == AppWords.tipThanks)
        #expect(jar.buying == nil)
    }

    /// Only a confirmed payment is thanked: cancelling says nothing, waiting says so, and a failure
    /// (or a receipt that doesn't check out) says the person was not charged.
    @Test func nothingButAConfirmedPaymentIsThanked() async {
        for (outcome, expected) in [(Result<TipOutcome, Error>.success(.cancelled), nil), (.success(.pending), AppWords.tipPending),
                                    (.success(.failed), AppWords.tipFailed), (.failure(URLError(.timedOut)), AppWords.tipFailed)] as [(Result<TipOutcome, Error>, String?)] {
            let store = FakeTipStore()
            store.offersResult = .success(Self.three)
            store.outcome = outcome
            let jar = jar(store)
            await jar.load()
            await jar.tip(Self.three[0])
            #expect(jar.message == expected, "\(outcome)")
            #expect(jar.message != AppWords.tipThanks)
            #expect(jar.buying == nil)
        }
    }

    /// A second tap while a payment is under way starts no second payment.
    @Test func aSecondTapWhileOnePaymentRunsDoesNothing() async {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three)
        let gate = Gate()
        store.gate = gate
        let jar = jar(store)
        await jar.load()
        let first = Task { await jar.tip(Self.three[0]) }
        // Wait until the first payment has reached the store (bounded, so a broken jar fails instead of hanging).
        for _ in 0..<10_000 where store.boughtCount == 0 { await Task.yield() }
        #expect(store.boughtCount == 1, "the first tap never reached the store")
        #expect(jar.buying == Self.three[0].id)
        await jar.tip(Self.three[1])
        #expect(store.boughtCount == 1)
        await gate.open()
        await first.value
        #expect(jar.message == AppWords.tipThanks && jar.buying == nil)
    }

    /// A thank-you goes away when another tip is started, so an old "thank you" never sits under a failure.
    @Test func anEarlierMessageIsClearedWhenATipStarts() async {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three)
        let jar = jar(store)
        await jar.load()
        await jar.tip(Self.three[0])
        #expect(jar.message == AppWords.tipThanks)
        store.outcome = .success(.cancelled)
        await jar.tip(Self.three[0])
        #expect(jar.message == nil)
    }

    /// The App Store's rule for tips: In-App Purchase only, and no word of any other way to give.
    @Test func theTipJarNamesNoOtherWayToPay() throws {
        let sources = LabelTests.sources
        for file in ["AppUI/TipJar.swift", "Phone/PhoneSettingsView.swift", "Data/PlatformWords.swift"] {
            let code = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8).lowercased()
            for word in ["sponsor", "paypal", "patreon", "donat", "buymeacoffee", "ko-fi"] {
                #expect(!code.contains(word), "\(file) mentions \(word)")
            }
        }
        for sentence in [AppWords.tipExplanation, AppWords.tipThanks, AppWords.tipPending, AppWords.tipFailed, AppWords.tipsUnavailable] {
            #expect(!sentence.isEmpty)
        }
        #expect(AppWords.tipExplanation.contains("unlocks nothing"))
    }

    /// The sample store's tips are plainly made up and cost nothing.
    @Test func theSampleStoreOffersThreeMadeUpTips() async throws {
        let offers = try await SampleTipStore().offers()
        #expect(Set(offers.map(\.id)) == Set(TipJar.productIDs))
        #expect(offers.allSatisfy { !$0.price.hasSuffix(".99") && !$0.price.hasSuffix(".00") })
    }

    // MARK: Review findings

    /// The sentences say only what the app knows. It does not know whether money moved when a
    /// payment fails or a receipt doesn't check out, so it must not say "you were not charged"; and
    /// a tip that is only waiting for approval is not thanked yet.
    @Test func theWordsClaimNothingTheAppCannotKnow() {
        #expect(!AppWords.tipFailed.lowercased().contains("not charged"))
        #expect(!AppWords.tipPending.lowercased().contains("thank"))
    }

    /// Opening Settings again asks the store again when there were no tips (it was offline, say),
    /// and an old thank-you is gone.
    @Test func openingSettingsAgainRetriesAndForgetsTheOldMessage() async {
        let store = FakeTipStore()
        store.offersResult = .failure(URLError(.notConnectedToInternet))
        let jar = jar(store)
        await jar.settingsOpened()
        #expect(jar.state == .unavailable)
        store.offersResult = .success(Self.three)
        await jar.settingsOpened()
        guard case .ready(let offers) = jar.state else { Issue.record("still \(jar.state)"); return }
        await jar.tip(offers[0])
        #expect(jar.message == AppWords.tipThanks)
        await jar.settingsOpened()
        #expect(jar.message == nil)
        #expect(jar.state == .ready(offers), "tips that are loaded stay as they are")
    }
}
