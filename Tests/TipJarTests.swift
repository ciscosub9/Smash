import Testing
import StoreKitTest
@testable import Smash

/// Locates the test bundle's copy of `Smash.storekit`; `Bundle.main` is the
/// host app, which deliberately doesn't ship a StoreKit configuration.
private final class TipJarTestBundleLocator: NSObject {}

/// Exercises the real StoreKit purchase flow against `Smash.storekit`, the
/// same local configuration the simulator scheme uses. Serialized because a
/// process has one StoreKit test environment at a time.
@Suite("Tip jar", .serialized)
@MainActor
struct TipJarTests {
    private func makeSession() throws -> SKTestSession {
        let bundle = Bundle(for: TipJarTestBundleLocator.self)
        let url = try #require(
            bundle.url(forResource: "Smash", withExtension: "storekit"),
            "Smash.storekit missing from the test bundle"
        )
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    @Test("Tier identifiers match the store configuration")
    func tierIdentifiers() {
        #expect(TipTier.allCases.map(\.productID) == [
            "com.smashapp.smash.tip.small",
            "com.smashapp.smash.tip.medium",
            "com.smashapp.smash.tip.large",
        ])
        #expect(Set(TipTier.allCases.map(\.title)).count == TipTier.allCases.count)
        #expect(Set(TipTier.allCases.map(\.symbol)).count == TipTier.allCases.count)
    }

    @Test("Products load in tier order with a price each")
    func loadsOffers() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }

        let jar = TipJar()
        await jar.loadProducts()

        #expect(jar.isUnavailable == false)
        #expect(jar.offers.map(\.tier) == TipTier.allCases)
        #expect(jar.offers.allSatisfy { !$0.price.isEmpty })
        #expect(jar.offers.allSatisfy { $0.product != nil })
    }

    @Test("Buying a tip finishes the transaction")
    func buysTip() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }

        let jar = TipJar()
        await jar.loadProducts()
        let bought = await jar.purchase(.medium)

        #expect(bought)
        #expect(jar.message == TipTier.medium.thanks)
        #expect(jar.messageIsPositive)
        #expect(jar.purchasingTier == nil)
    }

    @Test("Typed text parses into a dollar amount")
    func parsesAmounts() {
        #expect(TipJar.amount(from: "") == 0)
        #expect(TipJar.amount(from: "abc") == 0)
        #expect(TipJar.amount(from: "5") == 5)
        #expect(TipJar.amount(from: "5.00") == 5)
        #expect(TipJar.amount(from: "5,00") == 5)
        #expect(TipJar.amount(from: ".99") == Decimal(99) / 100)
        #expect(TipJar.amount(from: "$12.50") == Decimal(1250) / 100)
        #expect(TipJar.amount(from: "1,234") == 1234)
    }

    @Test("A custom amount maps to the closest chargeable plan")
    func mapsCustomAmount() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }

        let jar = TipJar()
        await jar.loadProducts()

        let plan = try #require(jar.plan(for: Decimal(999) / 100))
        let offer = try #require(jar.offers.first { $0.tier == plan.tier })

        #expect(plan.total <= Decimal(999) / 100)
        #expect(plan.count >= 1 && plan.count <= TipJar.maxQuantity)
        #expect(plan.total == offer.unitPrice * Decimal(plan.count))
        #expect(!plan.totalText.isEmpty)
        #expect(jar.plan(for: Decimal(10) / 100) == nil)
        #expect(jar.plan(for: 0) == nil)
    }

    @Test("Buying several coffees in one purchase")
    func buysMultipleCoffees() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }

        let jar = TipJar()
        await jar.loadProducts()
        let bought = await jar.purchase(.small, quantity: 3)

        #expect(bought)
        #expect(jar.message == "Thank you — that's 3 coffees!")
        #expect(jar.messageIsPositive)
    }

    @Test("Loading twice keeps one offer per tier")
    func loadsOnce() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }

        let jar = TipJar()
        await jar.loadProducts()
        await jar.loadProducts()

        #expect(jar.offers.count == TipTier.allCases.count)
        #expect(jar.offers.map(\.tier) == TipTier.allCases)
    }
}
