import StoreKit
import SwiftUI

@MainActor
final class Membership: ObservableObject {
    static let ids = ["com.lumebeauty.premium.monthly", "com.lumebeauty.premium.yearly"]
    @Published private(set) var products: [Product] = []
    @Published private(set) var premium = false
    @Published private(set) var busy = false
    @Published var message: String?
    private var updates: Task<Void, Never>?
    private var expiry: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result, Self.ids.contains(transaction.productID) {
                    await self.refresh()
                    await transaction.finish()
                } else if case .unverified = result {
                    self.message = StudioError.purchase.localizedDescription
                }
            }
        }
    }

    deinit {
        updates?.cancel()
        expiry?.cancel()
    }

    func refresh() async {
        var until: Date?
        for await status in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let value) = status, Self.ids.contains(value.productID),
                !value.isUpgraded, value.revocationDate == nil,
                let date = value.expirationDate, date > Date()
            else { continue }
            until = max(until ?? date, date)
        }
        premium = until != nil
        expiry?.cancel()
        if let date = until {
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(1, date.timeIntervalSinceNow))) } catch { return }
                await self?.refresh()
            }
        }
    }

    func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            products = try await Product.products(for: Self.ids).sorted { $0.price < $1.price }
            if products.isEmpty { throw StudioError.unavailable }
        } catch { message = error.localizedDescription }
    }

    func purchase(_ product: Product?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            guard let product else {
                try await AppStore.sync()
                await refresh()
                message =
                    premium ? String(localized: "Premium active") : String(localized: "No active subscription")
                return
            }
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await refresh()
                await transaction.finish()
            case .success(.unverified): throw StudioError.purchase
            case .pending: throw StudioError.waiting
            case .userCancelled: break
            @unknown default: throw StudioError.purchase
            }
        } catch { message = error.localizedDescription }
    }
}
