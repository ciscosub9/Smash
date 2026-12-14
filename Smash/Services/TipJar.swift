import Foundation
import Observation
import StoreKit

/// The three one-time support purchases. Apple requires tips to run through
/// in-app purchase, so these are StoreKit consumables — never an external
/// checkout. Each raw value matches a product in App Store Connect and in the
/// local `Smash.storekit` test configuration.
nonisolated enum TipTier: String, CaseIterable, Identifiable, Sendable {
    case small
    case medium
    case large

    var id: String { rawValue }

    /// Product identifier. Keep in sync with App Store Connect and
    /// `Smash.storekit`; changing one without the others breaks the jar.
    var productID: String { "com.smashapp.smash.tip.\(rawValue)" }

    var title: String {
        switch self {
        case .small: "Small coffee"
        case .medium: "Nice coffee"
        case .large: "Round of coffees"
        }
    }

    var detail: String {
        switch self {
        case .small: "A quick thank you."
        case .medium: "Keeps the lights on."
        case .large: "You're a legend."
        }
    }

    var symbol: String {
        switch self {
        case .small: "cup.and.saucer"
        case .medium: "cup.and.saucer.fill"
        case .large: "mug.fill"
        }
    }

    var thanks: String {
        switch self {
        case .small: "Thank you — that's a coffee!"
        case .medium: "Thank you — that's a big help!"
        case .large: "Thank you — you just made my week!"
        }
    }
}

/// A tip ready to show in the jar: the tier, its localised price, and the
/// StoreKit product behind it. The product is nil only in the DEBUG
/// screenshot/demo path, where the simulator has no StoreKit configuration.
nonisolated struct TipOffer: Identifiable, Sendable {
    let tier: TipTier
    /// Localised price string from the store, e.g. "$0.99".
    let price: String
    /// Numeric price, used to work out how many units a custom amount buys.
    let unitPrice: Decimal
    let currencyCode: String
    let product: Product?

    var id: String { tier.id }
}

/// The closest chargeable tip to an amount the player typed. StoreKit can't
/// charge a free-form price, so this is the best combination of one tier and
/// a quantity that never exceeds the amount entered.
nonisolated struct TipPlan: Equatable, Sendable {
    let tier: TipTier
    let count: Int
    let total: Decimal
    let totalText: String
}

/// Loads the tip products and runs purchases through Apple's payment sheet.
/// A single instance lives on the app environment so the toolbar button and
/// the Profile row share one purchase state.
@MainActor
@Observable
final class TipJar {
    /// Offers in tier order, cheapest first.
    private(set) var offers: [TipOffer] = []
    private(set) var isLoading = false
    /// True when StoreKit answered but had nothing to sell — usually the
    /// product IDs aren't live in App Store Connect yet, or the device is
    /// offline. Drives the "unavailable" state with a retry button.
    private(set) var isUnavailable = false
    private(set) var purchasingTier: TipTier?
    /// StoreKit caps a single consumable purchase at ten units.
    static let maxQuantity = 10
    /// Thank-you or error copy shown under the header.
    private(set) var message: String?
    /// Whether `message` is good news, so the banner can pick its icon.
    private(set) var messageIsPositive = false

    private var updates: Task<Void, Never>?

    /// Starts the transaction listener. Safe to call more than once.
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                self?.message = "Thank you for supporting Smash!"
                self?.messageIsPositive = true
            }
        }
    }

    /// Parses what the player typed into a decimal amount. Handles both
    /// decimal conventions ("5.00" and "5,00"), strips currency symbols, and
    /// treats a lone three-digit tail as a grouping separator ("1,234").
    nonisolated static func amount(from text: String) -> Decimal {
        let kept = text.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard !kept.isEmpty else { return 0 }

        let separators: Set<Character> = [".", ","]
        let allDigits = kept.filter(\.isNumber)
        guard let lastSeparator = kept.lastIndex(where: { separators.contains($0) }) else {
            return Decimal(string: allDigits) ?? 0
        }

        let tail = kept[kept.index(after: lastSeparator)...]
        let isGrouping = tail.count == 3
            && tail.allSatisfy(\.isNumber)
            && allDigits.count > tail.count
        if isGrouping {
            return Decimal(string: allDigits) ?? 0
        }

        let fractionDigits = tail.allSatisfy(\.isNumber) ? tail.count : 0
        guard fractionDigits > 0 else {
            return Decimal(string: allDigits) ?? 0
        }
        let whole = allDigits.dropLast(fractionDigits)
        let fraction = allDigits.suffix(fractionDigits)
        return Decimal(string: "\(whole).\(fraction)") ?? 0
    }

    /// The currency symbol for the store the products came from.
    var currencySymbol: String {
        guard let code = offers.first?.currencyCode else { return "$" }
        return Self.currencyFormatter(code: code).currencySymbol ?? code
    }

    /// Maps a typed amount to the closest chargeable tip that doesn't exceed
    /// it. Returns nil when the amount is below the cheapest unit.
    ///
    /// Counts are compared one at a time rather than divided out: a repeating
    /// decimal quotient (9.99 ÷ 0.99) loses its integer part when bridged to
    /// `NSDecimalNumber`, so multiplication keeps the maths exact.
    func plan(for amount: Decimal) -> TipPlan? {
        guard amount > 0 else { return nil }
        var best: TipPlan?

        for offer in offers where offer.unitPrice > 0 {
            for count in 1...Self.maxQuantity {
                let total = offer.unitPrice * Decimal(count)
                guard total <= amount else { break }

                let candidate = TipPlan(
                    tier: offer.tier,
                    count: count,
                    total: total,
                    totalText: Self.currencyText(total, code: offer.currencyCode)
                )

                if let current = best {
                    // Prefer the closest total; on a tie, the bigger tier with
                    // fewer units — "$4.99" reads better than "5 small coffees".
                    if candidate.total > current.total
                        || (candidate.total == current.total && candidate.count < current.count) {
                        best = candidate
                    }
                } else {
                    best = candidate
                }
            }
        }
        return best
    }

    func loadProducts() async {
        // Don't show a store the device cannot buy from (parental controls).
        guard AppStore.canMakePayments else {
            offers = []
            isUnavailable = true
            message = "Purchases aren't available on this device."
            messageIsPositive = false
            return
        }
        guard offers.isEmpty, !isLoading else { return }
        isLoading = true
        isUnavailable = false
        defer { isLoading = false }

        let ids = TipTier.allCases.map(\.productID)
        do {
            let products = try await Product.products(for: ids)
            offers = Self.offers(from: products)
            isUnavailable = offers.isEmpty
        } catch {
            offers = Self.demoOffersIfRequested()
            isUnavailable = offers.isEmpty
        }

        if offers.isEmpty {
            offers = Self.demoOffersIfRequested()
            isUnavailable = offers.isEmpty
        }
    }

    /// Buys one tip. Returns true when the store confirmed and finished the
    /// transaction; cancellations and pending approvals return false.
    @discardableResult
    func purchase(_ tier: TipTier, quantity: Int = 1) async -> Bool {
        guard purchasingTier == nil else { return false }
        guard let offer = offers.first(where: { $0.tier == tier }) else { return false }
        guard let product = offer.product else {
            message = "Demo mode — this is a preview of the tip jar. Nothing was charged."
            messageIsPositive = false
            return false
        }

        // Claim the jar before the first await, or a second tap in the same
        // run loop can start a second purchase before either one finishes.
        purchasingTier = tier
        defer { purchasingTier = nil }

        let count = min(Self.maxQuantity, max(1, quantity))
        message = nil
        messageIsPositive = false

        do {
            let options: Set<Product.PurchaseOption> = count > 1 ? [.quantity(count)] : []
            switch try await product.purchase(options: options) {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    message = "That purchase couldn't be verified. Nothing was charged."
                    messageIsPositive = false
                    return false
                }
                await transaction.finish()
                message = count == 1
                    ? tier.thanks
                    : "Thank you — that's \(count) coffees!"
                messageIsPositive = true
                return true
            case .userCancelled:
                return false
            case .pending:
                message = "Your tip is pending approval. Thank you!"
                messageIsPositive = true
                return false
            @unknown default:
                return false
            }
        } catch {
            message = "The purchase couldn't be completed. Please try again."
            messageIsPositive = false
            return false
        }
    }

    private static func offers(from products: [Product]) -> [TipOffer] {
        let order = Dictionary(
            uniqueKeysWithValues: TipTier.allCases.enumerated().map { ($1.productID, $0) }
        )
        return products
            .sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
            .compactMap { product -> TipOffer? in
                guard let tier = TipTier.allCases.first(where: { $0.productID == product.id }) else {
                    return nil
                }
                return TipOffer(
                    tier: tier,
                    price: product.displayPrice,
                    unitPrice: product.price,
                    currencyCode: product.priceFormatStyle.currencyCode,
                    product: product
                )
            }
    }

    /// The simulator launched straight from `simctl` has no StoreKit
    /// configuration, so screenshots can pass `-tipsDemo` to render sample
    /// prices. Debug builds only — shipping builds stay honest.
    private static func demoOffersIfRequested() -> [TipOffer] {
        #if DEBUG
        guard CommandLine.arguments.contains("-tipsDemo") else { return [] }
        let prices = ["$0.99", "$2.99", "$4.99"]
        let unitPrices = [Decimal(99) / 100, Decimal(299) / 100, Decimal(499) / 100]
        return TipTier.allCases.enumerated().map { index, tier in
            TipOffer(
                tier: tier,
                price: prices[index],
                unitPrice: unitPrices[index],
                currencyCode: "USD",
                product: nil
            )
        }
        #else
        return []
        #endif
    }

    private static func currencyFormatter(code: String) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = .current
        return formatter
    }

    private static func currencyText(_ value: Decimal, code: String) -> String {
        currencyFormatter(code: code).string(from: value as NSDecimalNumber) ?? "\(value)"
    }
}
