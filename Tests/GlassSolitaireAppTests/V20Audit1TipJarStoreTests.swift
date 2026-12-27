import Testing
import Foundation
@testable import GlassSolitaireApp

#if GLASS_SOLITAIRE_TIP_JAR
import StoreKit
import StoreKitTest

/// Pre-release audit 1 for v2.0: StoreKit 2 Tip Jar behavior, compiled only with GLASS_SOLITAIRE_TIP_JAR (off by default).
/// Uses the local Resources/GlassSolitaire.storekit configuration, with dialogs disabled.
@Suite(.serialized) @MainActor struct V20Audit1TipJarStoreTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func makeSession() throws -> SKTestSession {
        let url = Self.repoRoot.appendingPathComponent("Resources/GlassSolitaire.storekit")
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    private func unfinished() async -> [String] {
        var found: [String] = []
        for await result in Transaction.unfinished {
            switch result {
            case .verified(let t): found.append("verified \(t.id) \(t.productID)")
            case .unverified(let t, let error): found.append("unverified \(t.id) \(t.productID) \(error)")
            }
        }
        return found
    }

    private func waitUntil(timeout: Duration = .seconds(5), _ condition: () async -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return await condition()
    }

    @Test func loadingTheLocalStoreKitConfigurationListsTheThreeTipsInOrder() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = TipJarStore()
        await store.load()
        #expect(store.loadState == .loaded)
        #expect(store.products.map(\.id) == TipJarProducts.productIDs)
    }

    @Test func aFailedProductLoadShowsUnavailableAndRetryLoadsTheTips() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: StoreKitLoadProductsAPI())
        let store = TipJarStore()
        await store.load()
        #expect(store.loadState == .unavailable)
        #expect(store.products.isEmpty)
        try await session.setSimulatedError(nil as SKTestFailures.LoadProducts?, forAPI: StoreKitLoadProductsAPI())
        await store.load()
        #expect(store.loadState == .loaded)
        #expect(store.products.map(\.id) == TipJarProducts.productIDs)
    }

    @Test func buyingATipThanksTheBuyerAndFinishesTheTransaction() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = TipJarStore()
        await store.load()
        let product = try #require(store.products.first)
        await store.tip(product)
        #expect(store.tipState == .thanked)
        #expect(session.allTransactions().contains { $0.productIdentifier == TipJarProducts.small })
        var timeline: [String] = []
        for step in 0..<12 {
            timeline.append("\(step):\(await unfinished())")
            try? await Task.sleep(for: .milliseconds(100))
        }
        let left = await unfinished()
        #expect(left.isEmpty, "a finished tip must not stay unfinished: \(timeline)")
    }

    @Test func askToBuyLeavesTheTipPendingUntilItIsApproved() async throws {
        let session = try makeSession()
        defer {
            session.askToBuyEnabled = false
            session.clearTransactions()
        }
        let store = TipJarStore()
        store.startTransactionListener()
        await store.load()
        let product = try #require(store.products.first { $0.id == TipJarProducts.medium })
        session.askToBuyEnabled = true
        await store.tip(product)
        #expect(store.tipState == .pending)
        let pending = try #require(session.allTransactions().first { $0.productIdentifier == TipJarProducts.medium })
        #expect(pending.pendingAskToBuyConfirmation)
        #expect(await unfinished().isEmpty, "a tip waiting for approval is not an unfinished transaction yet")

        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        let approved = await waitUntil {
            session.allTransactions().first { $0.identifier == pending.identifier }?.pendingAskToBuyConfirmation == false
        }
        #expect(approved, "the approved Ask to Buy tip should leave the pending state")
        // Approval arrives through Transaction.updates; the launch listener finishes it.
        var timeline: [String] = []
        let finished = await waitUntil {
            timeline.append("\(await unfinished())")
            return await unfinished().isEmpty
        }
        #expect(finished, "the approved tip must be finished by the transaction listener: \(timeline.suffix(3))")
        // Make sure it does not come back as unfinished shortly after.
        try? await Task.sleep(for: .milliseconds(300))
        #expect(await unfinished().isEmpty, "approved tip became unfinished again")
    }

    @Test func aFailedPurchaseReportsThatNothingWasCharged() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = TipJarStore()
        await store.load()
        let product = try #require(store.products.last)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: StoreKitPurchaseAPI())
        await store.tip(product)
        #expect(store.tipState == .failed)
        try await session.setSimulatedError(nil as SKTestFailures.Purchase?, forAPI: StoreKitPurchaseAPI())
    }
}
#endif
