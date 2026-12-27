import StoreKit
import StoreKitTest
import XCTest

final class LocalStoreTests: XCTestCase {
    private var backlog = [[String: Any]]()

    private func command(_ operation: String, _ args: [String: Any] = [:]) throws {
        let data = try JSONSerialization.data(withJSONObject: args)
        let payload = try XCTUnwrap(String(data: data, encoding: .utf8))
        operation.withCString { op in payload.withCString { sonStoreCommand(op, $0) } }
    }

    private func next(_ name: String, matching: ([String: Any]) -> Bool = { _ in true }) async throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(15)
        repeat {
            if let ptr = sonStoreDrain() {
                let data = Data(String(cString: ptr).utf8)
                free(ptr)
                backlog += try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
            }
            if let index = backlog.firstIndex(where: { $0["event"] as? String == name && matching($0) }) {
                return backlog.remove(at: index)
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        } while Date() < deadline
        throw NSError(domain: "SonSigortaStoreTest", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "Timed out waiting for \(name). States: \(backlog.compactMap { $0["state"] as? String })"
        ])
    }

    private func unfinished(_ id: String) async -> Bool {
        for await result in Transaction.unfinished {
            if case .verified(let tx) = result, String(tx.id) == id { return true }
        }
        return false
    }

    func testVerifiedPurchaseFinishRestoreAndRefund() async throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "LocalProducts", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: fixture)
        session.storefront = "TUR"
        session.locale = Locale(identifier: "tr_TR")
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let source = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "iap_products", withExtension: "json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: source)) as? [String: [String: Any]])
        let kinds = catalog.compactMapValues { $0["type"] as? String }
        try command("start", ["kinds": kinds])
        let ready = try await next("ready")
        XCTAssertEqual(ready["checkout"] as? Bool, true)
        try command("catalog")
        let prices = try await next("catalog")
        let storeProducts = try XCTUnwrap(prices["prices"] as? [String: String])
        guard Set(storeProducts.keys) == Set(kinds.keys) else {
            XCTFail("Expected six local StoreKit products, received \(storeProducts.keys.sorted())")
            return
        }
        let items = try await Product.products(for: Array(kinds.keys))
        XCTAssertEqual(items.count, 6)
        for item in items {
            XCTAssertGreaterThan(item.price, 0)
            XCTAssertEqual(storeProducts[item.id], item.displayPrice)
            XCTAssertEqual(item.priceFormatStyle.currencyCode, "TRY")
            print("Local StoreKit price", item.id, item.displayPrice)
        }
        print("StoreKitTest resolved all six canonical products")

        let removeAds = "com.sonsigorta.game.remove_ads"
        var adsID = ""
        var permanent = Set<String>()
        for sku in kinds.keys.sorted() {
            let nonce = UUID().uuidString.lowercased()
            try command("buy", ["sku": sku, "intent": nonce])
            let receipt = try await next("verified") { $0["sku"] as? String == sku && $0["intent"] as? String == nonce }
            let id = try XCTUnwrap(receipt["id"] as? String)
            XCTAssertEqual(receipt["revoked"] as? Bool, false)
            let beforeCommit = await unfinished(id)
            XCTAssertTrue(beforeCommit, "The native bridge must wait for the durable game commit")
            try command("finish", ["id": id, "sku": sku])
            let deadline = Date().addingTimeInterval(8)
            while await unfinished(id), Date() < deadline { try await Task.sleep(nanoseconds: 100_000_000) }
            let afterCommit = await unfinished(id)
            XCTAssertFalse(afterCommit)
            print("StoreKitTest verified purchase and deferred finish for \(sku)")
            if sku == removeAds { adsID = id }
            if kinds[sku] == "non_consumable" { permanent.insert(id) }
        }
        try command("restore")
        let owned = try await next("ownership")
        XCTAssertEqual(Set(try XCTUnwrap(owned["ids"] as? [String])), permanent)
        XCTAssertEqual(permanent.count, 3)
        XCTAssertTrue(permanent.contains(adsID))
        let purchase = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == removeAds })
        try session.refundTransaction(identifier: try XCTUnwrap(.init(exactly: purchase.identifier)))
        _ = try await next("verified") { $0["id"] as? String == adsID && $0["revoked"] as? Bool == true }
        print("StoreKitTest restored both themes and Remove Ads and verified its refund")

        if #available(iOS 17, *) {
            let cancelled = UUID().uuidString.lowercased()
            try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
            try command("buy", ["sku": removeAds, "intent": cancelled])
            _ = try await next("status") { $0["state"] as? String == "cancelled" && $0["intent"] as? String == cancelled }
            try await session.setSimulatedError(nil, forAPI: .purchase)
            print("StoreKitTest cancelled Remove Ads")
        }
        session.askToBuyEnabled = true
        let pending = UUID().uuidString.lowercased()
        try command("buy", ["sku": removeAds, "intent": pending])
        _ = try await next("status") { $0["state"] as? String == "pending" && $0["intent"] as? String == pending }
        XCTAssertFalse(backlog.contains { $0["event"] as? String == "verified" && $0["intent"] as? String == pending })
        print("StoreKitTest pending Remove Ads, no verified purchase")
    }
}
