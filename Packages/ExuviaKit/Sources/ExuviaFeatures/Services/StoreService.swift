import Foundation
import StoreKit
import ExuviaCore

/// EXUVIA PLUS subscriptions with StoreKit 2 (no third-party SDK).
///
/// - Prices are never hard-coded: `Product.displayPrice` is localized by the App Store.
/// - Entitlements are derived from verified `Transaction.currentEntitlements`.
/// - Testing: `App/Exuvia.storekit` configuration for Xcode/sandbox. Real
///   charges require App Store Connect setup and explicit owner authorization.
/// - What is sold: original content, programs and premium features. OFFLINE
///   (built on system Screen Time capabilities) stays free.
@MainActor
@Observable
public final class StoreService {
    public static let monthlyId = "app.exuvia.plus.monthly"
    public static let annualId = "app.exuvia.plus.annual"
    public static let productIds = [annualId, monthlyId]

    public private(set) var products: [Product] = []
    public private(set) var state: PurchaseState = .idle
    public private(set) var entitlement: SubscriptionEntitlement = .free
    private var updatesTask: Task<Void, Never>?
    var onEntitlementChange: ((SubscriptionEntitlement) -> Void)?

    public init() {}

    public func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refreshEntitlements()
            }
        }
        Task { await loadProducts(); await refreshEntitlements() }
    }

    public func loadProducts() async {
        state = .loading
        do {
            products = try await Product.products(for: Self.productIds).sorted { $0.price > $1.price }
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func purchase(_ product: Product) async {
        state = .purchasing
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    state = .purchased
                } else {
                    state = .failed("verification")
                }
            case .pending: state = .pending
            case .userCancelled: state = .cancelled
            @unknown default: state = .idle
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func restore() async {
        state = .loading
        try? await AppStore.sync()
        await refreshEntitlements()
        state = entitlement.tier == .plus ? .restored : .idle
    }

    public func refreshEntitlements() async {
        var best: SubscriptionEntitlement = .free
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, Self.productIds.contains(t.productID), t.revocationDate == nil else { continue }
            if let exp = t.expirationDate, exp < Date() { continue }
            best = SubscriptionEntitlement(tier: .plus, productId: t.productID, expiresAt: t.expirationDate, isInTrial: t.offerType == .introductory, willRenew: true, verifiedAt: Date())
        }
        entitlement = best
        onEntitlementChange?(best)
    }
}
