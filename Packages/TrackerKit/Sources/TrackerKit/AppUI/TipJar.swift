import Foundation
import Observation

/// One tip the App Store offers: its name and price exactly as the store words them.
public struct TipOffer: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// The price as the store formats it for the person's country ("$2.99").
    public let price: String
    /// The same price as a number, only to put the tips in order.
    public let amount: Decimal

    public init(id: String, name: String, price: String, amount: Decimal) {
        self.id = id
        self.name = name
        self.price = price
        self.amount = amount
    }
}

public enum TipOutcome: Equatable, Sendable {
    /// Paid, and the store's receipt checked out.
    case thanked
    case cancelled
    /// Waiting for an approval (Ask to Buy, for example).
    case pending
    case failed
}

/// A purchase the store reports outside a tap on a tip: one approved later (Ask to Buy), one that
/// was interrupted and then completed, or one left unsettled when the app last quit.
public enum TipUpdate: Equatable, Sendable {
    /// The store's receipt checked out and the purchase is settled with the store. Carries the product ID.
    case paid(String)
    /// Settled with the store, but the store has taken it back (a refund).
    case refunded(String)
    /// The receipt did not check out. Not settled, not thanked.
    case unverified
}

/// The seam to the store. The app uses the App Store (`AppStoreTipStore`); tests use a fake.
public protocol TipStore: Sendable {
    func offers() async throws -> [TipOffer]
    func buy(_ id: String) async throws -> TipOutcome
    /// Purchases that finish outside `buy`, for as long as the stream is read. The app reads it from launch.
    func updates() -> AsyncStream<TipUpdate>
}

/// The tip jar in Settings on iPhone and iPad: three tips, a thank-you, and nothing unlocked.
/// Tips go through Apple's In-App Purchase only (App Store Review Guideline 3.1.1).
@MainActor @Observable
public final class TipJar {
    /// The three tips, as they must be named in App Store Connect and in the local test file.
    public nonisolated static let productIDs = ["io.github.garoknows.tracker.tip.small", "io.github.garoknows.tracker.tip.medium", "io.github.garoknows.tracker.tip.large"]

    /// The three US price points, cheapest first, in step with `productIDs`. The local test file and
    /// the sample store use them; the real products in App Store Connect must use the same three.
    public nonisolated static let pricePoints = ["1.99", "4.99", "9.99"]

    public enum State: Equatable, Sendable {
        case loading
        /// The store gave no tips (not set up yet, offline, not allowed on this device). No prices are made up.
        case unavailable
        case ready([TipOffer])
    }

    public private(set) var state: State = .loading
    /// The line under the tips after one was tapped: thanks, or what happened instead.
    public private(set) var message: String?
    /// The tip being paid for right now, so a second tap can't start a second payment.
    public private(set) var buying: String?

    let store: TipStore
    @ObservationIgnored private var listener: Task<Void, Never>?
    /// The line has not been on screen yet. Until it has, opening Settings does not clear it.
    @ObservationIgnored private var messageUnseen = false
    /// The store thanked through the listener while a tap's own answer was still on its way.
    @ObservationIgnored private var thankedWhileBuying = false
    /// Where an unseen thank-you is remembered across a restart, or nil to remember nothing.
    @ObservationIgnored private let defaults: UserDefaults?
    static let thanksOwedKey = "tipThanksOwed"

    /// - Parameter defaults: where to remember a thank-you nobody has seen yet. The store settles a
    ///   purchase before the app can show anything and never reports it again, so without this a
    ///   thank-you would be lost if the app quit first. Nil (sample mode, tests) remembers nothing.
    public init(store: TipStore, defaults: UserDefaults? = nil) {
        self.store = store
        self.defaults = defaults
        if defaults?.bool(forKey: Self.thanksOwedKey) == true {
            message = AppWords.tipThanks
            messageUnseen = true
        }
    }

    /// Sets the line under the tips. It counts as unseen until `messageShown`; an unseen thank-you
    /// is also remembered across a restart.
    private func show(_ text: String?) {
        message = text
        messageUnseen = text != nil
        defaults?.set(text == AppWords.tipThanks, forKey: Self.thanksOwedKey)
    }

    /// The line under the tips is on screen now (the view says so when it appears).
    public func messageShown() {
        messageUnseen = false
        defaults?.set(false, forKey: Self.thanksOwedKey)
    }

    /// Asks the store for the tips. Only this app's three are kept, cheapest first.
    public func load() async {
        do {
            let offers = try await store.offers().filter { Self.productIDs.contains($0.id) }.sorted { $0.amount < $1.amount }
            state = offers.isEmpty ? .unavailable : .ready(offers)
        } catch {
            state = .unavailable
        }
    }

    /// Settings came on screen: a message that has been on screen before is forgotten (one nobody
    /// has seen yet stays), and the store is asked again unless the tips are already there (so
    /// "not available" after being offline doesn't stick).
    public func settingsOpened() async {
        if buying == nil, !messageUnseen { show(nil) }
        if case .ready = state { return }
        await load()
    }

    /// Starts listening for purchases that finish outside a tap: a tip approved later (Ask to Buy),
    /// one interrupted and then completed, one left unsettled when the app last quit. The app calls
    /// this once at launch, before any screen; calling it again does nothing.
    public func listen() {
        guard listener == nil else { return }
        let stream = store.updates()
        listener = Task { [weak self] in
            for await update in stream { self?.received(update) }
        }
    }

    /// Thanks only for one of this app's tips that the store checked and settled, and did not take back.
    private func received(_ update: TipUpdate) {
        guard case .paid(let id) = update, Self.productIDs.contains(id) else { return }
        show(AppWords.tipThanks)
        if buying != nil { thankedWhileBuying = true }
    }

    /// Pays one tip. Thanks are said only when the store confirms the payment.
    public func tip(_ offer: TipOffer) async {
        guard buying == nil else { return }
        buying = offer.id
        thankedWhileBuying = false
        show(nil)
        defer { buying = nil }
        let answer: String?
        do {
            switch try await store.buy(offer.id) {
            case .thanked: answer = AppWords.tipThanks
            case .cancelled: answer = nil
            case .pending: answer = AppWords.tipPending
            case .failed: answer = AppWords.tipFailed
            }
        } catch {
            answer = AppWords.tipFailed
        }
        // If the store already reported this payment as settled while the answer was on its way,
        // the thank-you stands: the purchase is done and will not be reported again.
        if thankedWhileBuying, answer != AppWords.tipThanks { return }
        show(answer)
    }
}

/// A store that offers three tips and takes no money: for sample mode, pictures and tests. The
/// prices are the three App Store price points the real tips are to use (`TipJar.pricePoints`).
public struct SampleTipStore: TipStore {
    public init() {}

    public func offers() async throws -> [TipOffer] {
        [TipOffer(id: TipJar.productIDs[1], name: "Generous Tip", price: "$4.99", amount: 4.99),
         TipOffer(id: TipJar.productIDs[0], name: "Small Tip", price: "$1.99", amount: 1.99),
         TipOffer(id: TipJar.productIDs[2], name: "Huge Tip", price: "$9.99", amount: 9.99)]
    }

    public func buy(_ id: String) async throws -> TipOutcome { .thanked }

    public func updates() -> AsyncStream<TipUpdate> { AsyncStream { $0.finish() } }
}

#if os(iOS)
import StoreKit

/// The real store: Apple's In-App Purchase. A tip counts only when Apple's signed receipt checks out.
public struct AppStoreTipStore: TipStore {
    public init() {}

    public func offers() async throws -> [TipOffer] {
        try await Product.products(for: TipJar.productIDs).map {
            TipOffer(id: $0.id, name: $0.displayName, price: $0.displayPrice, amount: $0.price)
        }
    }

    public func buy(_ id: String) async throws -> TipOutcome {
        guard let product = try await Product.products(for: [id]).first else { return .failed }
        switch try await product.purchase() {
        case .success(let result):
            // Only a receipt Apple signed counts; anything else is not thanked.
            if case .paid = await Self.settle(result) { return .thanked }
            return .failed
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .failed
        }
    }

    /// Apple's stream of transactions that arrive outside `purchase()`: Ask to Buy approvals,
    /// purchases completed after an interruption, and, once at launch, any that were never settled.
    public func updates() -> AsyncStream<TipUpdate> {
        AsyncStream { continuation in
            let task = Task {
                for await result in Transaction.updates {
                    continuation.yield(await Self.settle(result))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Settles one transaction with the store. A receipt Apple signed is finished (so the store
    /// stops sending it) and counts as paid unless Apple has taken it back; one that doesn't check
    /// out is left alone and never thanked.
    static func settle(_ result: VerificationResult<Transaction>) async -> TipUpdate {
        guard case .verified(let transaction) = result else { return .unverified }
        await transaction.finish()
        return transaction.revocationDate == nil ? .paid(transaction.productID) : .refunded(transaction.productID)
    }
}
#endif
