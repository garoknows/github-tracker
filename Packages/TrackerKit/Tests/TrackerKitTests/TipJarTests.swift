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

    // What the store reports outside a tap. Each call to `updates` is counted; `send` reaches every listener.
    private var listeners: [AsyncStream<TipUpdate>.Continuation] = []
    var listenerCount: Int { lock.withLock { listeners.count } }

    func updates() -> AsyncStream<TipUpdate> {
        AsyncStream { continuation in lock.withLock { listeners.append(continuation) } }
    }

    func send(_ update: TipUpdate) {
        for listener in lock.withLock({ listeners }) { listener.yield(update) }
    }
}

/// The tip jar: three tips, a thank-you, nothing unlocked, and no thanks unless the store confirms.
@MainActor
@Suite("Tip jar")
struct TipJarTests {
    static let three = [TipOffer(id: TipJar.productIDs[2], name: "Huge Tip", price: "$9.99", amount: 9.99),
                        TipOffer(id: TipJar.productIDs[0], name: "Small Tip", price: "$1.99", amount: 1.99),
                        TipOffer(id: TipJar.productIDs[1], name: "Generous Tip", price: "$4.99", amount: 4.99)]

    func jar(_ store: FakeTipStore) -> TipJar { TipJar(store: store) }

    @Test func threeTipsCheapestFirstWithTheStoresOwnPrices() async {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three + [TipOffer(id: "zz.some.other.product", name: "Not a Tip", price: "$99.13", amount: 99.13)])
        let jar = jar(store)
        #expect(jar.state == .loading)
        await jar.load()
        guard case .ready(let offers) = jar.state else { Issue.record("not ready: \(jar.state)"); return }
        #expect(offers.map(\.price) == ["$1.99", "$4.99", "$9.99"], "cheapest first, and only this app's three tips")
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
        jar.messageShown()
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

    /// The sample store's tips cost nothing and carry the three agreed price points, cheapest with
    /// the "small" product and so on.
    @Test func theSampleStoreOffersTheThreeTipsAtTheAgreedPricePoints() async throws {
        let offers = try await SampleTipStore().offers().sorted { $0.amount < $1.amount }
        #expect(offers.map(\.id) == TipJar.productIDs)
        #expect(offers.map(\.price) == TipJar.pricePoints.map { "$" + $0 })
        #expect(TipJar.pricePoints == ["1.99", "4.99", "9.99"])
    }

    /// The local StoreKit test file offers exactly the app's three product IDs, as tips that are
    /// used up when bought (consumable), at the three agreed price points. The real products in App
    /// Store Connect have to match the same IDs and price points.
    @Test func theLocalStoreKitFileHasTheThreeProductsAtTheAgreedPricePoints() throws {
        struct File: Decodable {
            struct Product: Decodable { let productID: String; let displayPrice: String; let type: String }
            let products: [Product]
        }
        let data = try Data(contentsOf: LabelTests.repo.appendingPathComponent("iOS/StoreKit/Tips.storekit"))
        let file = try JSONDecoder().decode(File.self, from: data)
        let byID = Dictionary(file.products.map { ($0.productID, $0) }, uniquingKeysWith: { a, _ in a })
        #expect(file.products.count == 3)
        for (id, price) in zip(TipJar.productIDs, TipJar.pricePoints) {
            #expect(byID[id]?.displayPrice == price, "\(id) costs \(byID[id]?.displayPrice ?? "nothing") in the test file")
            #expect(byID[id]?.type == "Consumable")
        }
    }

    // MARK: Purchases that finish outside a tap (Phase 3b)

    /// Lets the jar's listener take what the fake store sent (bounded, so a deaf jar fails instead of hanging).
    func settle(until done: @autoclosure () -> Bool = false) async {
        for _ in 0..<2_000 where !done() { await Task.yield() }
    }

    func listeningJar() async -> (TipJar, FakeTipStore) {
        let store = FakeTipStore()
        store.offersResult = .success(Self.three)
        let jar = jar(store)
        jar.listen()
        await settle(until: store.listenerCount > 0)
        return (jar, store)
    }

    /// A tip approved later (Ask to Buy), or interrupted and then completed, is thanked when the store
    /// reports it, with nobody tapping anything.
    @Test func aTipTheStoreReportsLaterIsThanked() async {
        let (jar, store) = await listeningJar()
        #expect(store.listenerCount == 1, "the jar does not listen to the store")
        await jar.settingsOpened()
        store.outcome = .success(.pending)
        await jar.tip(Self.three[1])
        #expect(jar.message == AppWords.tipPending)
        store.send(.paid(TipJar.productIDs[0]))
        await settle(until: jar.message == AppWords.tipThanks)
        #expect(jar.message == AppWords.tipThanks)
    }

    /// Only a purchase whose receipt checked out, that is settled and was not refunded, is thanked;
    /// and only for this app's three tips.
    @Test func nothingElseTheStoreReportsIsThanked() async {
        for update in [TipUpdate.unverified, .refunded(TipJar.productIDs[0]), .paid("zz.some.other.product")] {
            let (jar, store) = await listeningJar()
            await jar.settingsOpened()
            store.send(update)
            await settle()
            #expect(jar.message == nil, "\(update) was answered with: \(jar.message ?? "")")
        }
    }

    /// Asking twice to listen makes one listener, not two.
    @Test func listeningTwiceIsOneListener() async {
        let (jar, store) = await listeningJar()
        jar.listen()
        await settle()
        #expect(store.listenerCount == 1)
    }

    /// A thank-you stays until its line has really been on screen. Opening Settings does not count
    /// (the Tip Jar is far down the list): only the line appearing does. After that, the next time
    /// Settings opens it is gone.
    @Test func aThankYouStaysUntilItsLineWasOnScreen() async {
        let (jar, store) = await listeningJar()
        store.send(.paid(TipJar.productIDs[2]))
        await settle(until: jar.message != nil)
        // Settings opened and closed twice without scrolling down to the Tip Jar.
        await jar.settingsOpened()
        await jar.settingsOpened()
        #expect(jar.message == AppWords.tipThanks, "the thank-you was thrown away before anybody saw it")
        jar.messageShown()
        #expect(jar.message == AppWords.tipThanks, "it must not vanish while it is being read")
        await jar.settingsOpened()
        #expect(jar.message == nil, "a thank-you seen once came back")
    }

    /// The store settles the purchase before the app can show anything, so it will never report it
    /// again. If the app quits before the thank-you was on screen, the next launch still shows it,
    /// once; a thank-you that was seen does not come back after a restart.
    @Test func anUnseenThankYouSurvivesQuittingTheApp() async throws {
        let name = "tipjar-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = FakeTipStore()
        store.offersResult = .success(Self.three)
        let first = TipJar(store: store, defaults: defaults)
        first.listen()
        await settle(until: store.listenerCount > 0)
        store.send(.paid(TipJar.productIDs[0]))
        await settle(until: first.message != nil)
        #expect(first.message == AppWords.tipThanks)
        // The app quits; the store has nothing more to report at the next launch.
        let second = TipJar(store: FakeTipStore(), defaults: defaults)
        #expect(second.message == AppWords.tipThanks, "the thank-you was lost with the app's memory")
        await second.settingsOpened()
        #expect(second.message == AppWords.tipThanks)
        second.messageShown()
        let third = TipJar(store: FakeTipStore(), defaults: defaults)
        #expect(third.message == nil, "a thank-you that was seen came back after a restart")
        // Other lines are not kept across a restart: only a thank-you is owed.
        store.outcome = .success(.pending)
        let fourth = TipJar(store: store, defaults: defaults)
        await fourth.load()
        await fourth.tip(Self.three[0])
        #expect(fourth.message == AppWords.tipPending)
        #expect(TipJar(store: FakeTipStore(), defaults: defaults).message == nil)
        // A jar without a place to remember (sample mode) keeps nothing.
        #expect(TipJar(store: FakeTipStore()).message == nil)
    }

    /// The store reports the payment as settled while the tap's own answer is still on its way, and
    /// that answer then says "not complete" or "cancelled": the thank-you stands, because the
    /// purchase is settled and will not be reported again.
    @Test func aLateAnswerToTheTapDoesNotTakeBackAThankYou() async {
        for late in [TipOutcome.pending, .cancelled, .failed] {
            let (jar, store) = await listeningJar()
            await jar.load()
            let gate = Gate()
            store.gate = gate
            store.outcome = .success(late)
            let tap = Task { await jar.tip(Self.three[0]) }
            for _ in 0..<10_000 where store.boughtCount == 0 { await Task.yield() }
            store.send(.paid(Self.three[0].id))
            await settle(until: jar.message == AppWords.tipThanks)
            #expect(jar.message == AppWords.tipThanks, "the listener's thank-you did not show while the tap was still waiting")
            await gate.open()
            await tap.value
            #expect(jar.message == AppWords.tipThanks, "a late '\(late)' replaced the thank-you")
        }
    }

    /// The sample store reports nothing by itself and its stream ends, so sample mode can't thank anybody unasked.
    @Test func theSampleStoreReportsNothingLater() async {
        var count = 0
        for await _ in SampleTipStore().updates() { count += 1 }
        #expect(count == 0)
    }

    /// The app starts listening when it launches, before any screen: the launch code asks for it.
    @Test func theAppListensFromLaunch() throws {
        let app = try String(contentsOf: LabelTests.repo.appendingPathComponent("iOS/App/Sources/TrackerApp.swift"), encoding: .utf8)
        let launch = try #require(app.range(of: "init() {"), "the app has no launch code")
        let body = try #require(app.range(of: "var body: some Scene"))
        #expect(launch.lowerBound < body.lowerBound)
        // Real lines of code, not comments: the jar that listens is the one the screens get.
        let lines = app[launch.upperBound..<body.lowerBound].split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let listen = try #require(lines.firstIndex(of: "jar.listen()"), "the app does not start listening at launch")
        let made = try #require(lines.firstIndex { $0.hasPrefix("let jar = TipJar(store: TrackerApp.tipStore") })
        let kept = try #require(lines.firstIndex(of: "_tips = State(initialValue: jar)"), "the jar that listens is not the one the screens use")
        #expect(made < listen && made < kept)
    }

    // MARK: Review findings

    /// The sentences say only what the app knows. It does not know whether money moved when a
    /// payment fails or a receipt doesn't check out, so it must not say "you were not charged"; and
    /// a tip that is only waiting for approval is not thanked yet.
    @Test func theWordsClaimNothingTheAppCannotKnow() {
        #expect(!AppWords.tipFailed.lowercased().contains("not charged"))
        // Not thanked ahead of time: it only says a thank-you will come.
        #expect(!AppWords.tipPending.lowercased().hasPrefix("thank"))
        #expect(AppWords.tipPending != AppWords.tipThanks)
        // The store reports "not complete yet" for Ask to Buy and for an interrupted payment alike
        // (seen with the local StoreKit file, Dec 9, 2026), so the line names neither cause.
        #expect(!AppWords.tipPending.lowercased().contains("approv"))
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
        jar.messageShown()
        await jar.settingsOpened()
        #expect(jar.message == nil)
        #expect(jar.state == .ready(offers), "tips that are loaded stay as they are")
    }
}
