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

/// The seam to the store. The app uses the App Store (`AppStoreTipStore`); tests use a fake.
public protocol TipStore: Sendable {
    func offers() async throws -> [TipOffer]
    func buy(_ id: String) async throws -> TipOutcome
}

/// The tip jar in Settings on iPhone and iPad: three tips, a thank-you, and nothing unlocked.
/// Tips go through Apple's In-App Purchase only (App Store Review Guideline 3.1.1).
@MainActor @Observable
public final class TipJar {
    /// The three tips, as they must be named in App Store Connect and in the local test file.
    public nonisolated static let productIDs = ["io.github.garoknows.tracker.tip.small", "io.github.garoknows.tracker.tip.medium", "io.github.garoknows.tracker.tip.large"]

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

    public init(store: TipStore) {
        self.store = store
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

    /// Settings came on screen: an old message is forgotten, and the store is asked again unless the
    /// tips are already there (so "not available" after being offline doesn't stick).
    public func settingsOpened() async {
        if buying == nil { message = nil }
        if case .ready = state { return }
        await load()
    }

    /// Pays one tip. Thanks are said only when the store confirms the payment.
    public func tip(_ offer: TipOffer) async {
        guard buying == nil else { return }
        buying = offer.id
        message = nil
        defer { buying = nil }
        do {
            switch try await store.buy(offer.id) {
            case .thanked: message = AppWords.tipThanks
            case .cancelled: message = nil
            case .pending: message = AppWords.tipPending
            case .failed: message = AppWords.tipFailed
            }
        } catch {
            message = AppWords.tipFailed
        }
    }
}

/// A store that offers three made-up tips and takes no money: for sample mode, pictures and tests.
public struct SampleTipStore: TipStore {
    public init() {}

    public func offers() async throws -> [TipOffer] {
        [TipOffer(id: TipJar.productIDs[1], name: "Generous Tip", price: "$4.87", amount: 4.87),
         TipOffer(id: TipJar.productIDs[0], name: "Small Tip", price: "$1.93", amount: 1.93),
         TipOffer(id: TipJar.productIDs[2], name: "Huge Tip", price: "$9.71", amount: 9.71)]
    }

    public func buy(_ id: String) async throws -> TipOutcome { .thanked }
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
            guard case .verified(let transaction) = result else { return .failed }
            await transaction.finish()
            return .thanked
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .failed
        }
    }
}
#endif
