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
            XCTFail("Expected five local StoreKit products, received \(storeProducts.keys.sorted())")
            return
        }
        let items = try await Product.products(for: Array(kinds.keys))
        XCTAssertEqual(items.count, 5)
        for item in items {
            XCTAssertGreaterThan(item.price, 0)
            XCTAssertEqual(storeProducts[item.id], item.displayPrice)
            XCTAssertEqual(item.priceFormatStyle.currencyCode, "TRY")
            print("Local StoreKit price", item.id, item.displayPrice)
        }
        print("StoreKitTest resolved all five canonical products")

        let theme = "com.sonsigorta.game.theme_copper"
        var themeID = ""
        var themes = Set<String>()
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
            if sku == theme { themeID = id }
            if kinds[sku] == "non_consumable" { themes.insert(id) }
        }
        try command("restore")
        let owned = try await next("ownership")
        XCTAssertEqual(Set(try XCTUnwrap(owned["ids"] as? [String])), themes)
        XCTAssertEqual(themes.count, 2)
        let themePurchase = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == theme })
        try session.refundTransaction(identifier: try XCTUnwrap(UInt(exactly: themePurchase.identifier)))
        _ = try await next("verified") { $0["id"] as? String == themeID && $0["revoked"] as? Bool == true }
        print("StoreKitTest restored only both permanent themes and verified the copper refund")
    }
}
