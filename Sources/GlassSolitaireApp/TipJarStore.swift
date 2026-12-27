import Foundation

/// Tip Jar product identifiers, in display order. The Tip Jar is compiled only when
/// `GLASS_SOLITAIRE_TIP_JAR` is defined (off by default, including the free Mac App Store build).
enum TipJarProducts {
    static let small = "io.glasssolitaire.mac.tip.small"
    static let medium = "io.glasssolitaire.mac.tip.medium"
    static let large = "io.glasssolitaire.mac.tip.large"
    static let productIDs = [small, medium, large]

    /// Where the privacy policy is published (App Review Guideline 5.1.1(i)).
    static let privacyPolicyURL = URL(string: "https://github.com/notfutureself/glass-solitaire/blob/main/PRIVACY.md")!
}

#if GLASS_SOLITAIRE_TIP_JAR
import StoreKit
import Observation

/// Optional tips in the Mac App Store build, through StoreKit 2. A tip is a consumable purchase
/// and unlocks nothing.
@MainActor @Observable
final class TipJarStore {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case unavailable
    }

    enum TipState: Equatable {
        case none
        case purchasing
        case thanked
        case pending
        case failed
    }

    static let shared = TipJarStore()

    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    private(set) var tipState: TipState = .none
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    /// Finishes a verified tip. StoreKit Testing sometimes leaves the transaction unfinished
    /// after `finish()` on the copy returned by the purchase or by `Transaction.updates`
    /// (seen with transaction id 0 in the Xcode environment), so any copy of the same
    /// transaction still listed in `Transaction.unfinished` is finished as well.
    static func finishTip(_ transaction: Transaction) async {
        await transaction.finish()
        for await result in Transaction.unfinished {
            guard case .verified(let leftover) = result, leftover.id == transaction.id else { continue }
            await leftover.finish()
        }
    }

    /// Listens for transactions created outside the purchase flow (Ask to Buy, interrupted
    /// purchases) from launch on, and finishes them.
    func startTransactionListener() {
        guard updatesTask == nil else { return }
        updatesTask = Task.detached {
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                await Self.finishTip(transaction)
            }
        }
    }

    func load() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let loaded = try await Product.products(for: TipJarProducts.productIDs)
            let order = TipJarProducts.productIDs
            products = loaded.sorted {
                (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count)
            }
            loadState = products.isEmpty ? .unavailable : .loaded
        } catch {
            products = []
            loadState = .unavailable
        }
    }

    /// Result of a purchase started from a `ProductView` purchase button.
    func handle(completion result: Result<Product.PurchaseResult, any Error>) async {
        switch result {
        case .success(.success(let verification)):
            guard case .verified(let transaction) = verification else {
                tipState = .failed
                return
            }
            await Self.finishTip(transaction)
            tipState = .thanked
        case .success(.userCancelled):
            tipState = .none
        case .success(.pending):
            tipState = .pending
        case .success:
            tipState = .none
        case .failure:
            tipState = .failed
        }
    }

    func tip(_ product: Product) async {
        tipState = .purchasing
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    tipState = .failed
                    return
                }
                await Self.finishTip(transaction)
                tipState = .thanked
            case .userCancelled:
                tipState = .none
            case .pending:
                tipState = .pending
            @unknown default:
                tipState = .none
            }
        } catch {
            tipState = .failed
        }
    }
}
#endif
