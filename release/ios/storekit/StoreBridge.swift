import Foundation
import StoreKit

#if SON_IOS_ADS
@_silgen_name("son_ads_purchasing")
private func setPurchaseOverlay(_ enabled: Int32) -> Int32
#endif

// Godot calls from its game thread. Only this small mailbox crosses the boundary.
private final class Mailbox: @unchecked Sendable {
    static let shared = Mailbox()
    private let lock = NSLock()
    private var events = [[String: Any]]()

    func send(_ event: [String: Any]) {
        lock.lock()
        defer { lock.unlock() }
        events.append(event)
    }

    func drain() -> String {
        lock.lock()
        defer { lock.unlock() }
        guard !events.isEmpty, let data = try? JSONSerialization.data(withJSONObject: events),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        events.removeAll()
        return json
    }
}

@MainActor
private final class StoreBridge {
    static let shared = StoreBridge()
    // Only the explicit device delivery path and the isolated StoreKit test enable checkout.
    #if (SON_SIGORTA_TESTFLIGHT && !targetEnvironment(simulator)) || (SON_SIGORTA_STOREKIT_TEST && targetEnvironment(simulator))
    static let checkoutEnabled = true
    #else
    static let checkoutEnabled = false
    #endif
    private var kinds = [String: String]()
    private var products = [String: Product]()
    private var outstanding = [String: Transaction]()
    private var listener: Task<Void, Never>?
    private var catalogRequest = 0

    func run(_ command: String, _ args: [String: Any]) async {
        #if SON_IOS_ADS
        let usesOverlay = command == "buy" || command == "restore"
        if usesOverlay && setPurchaseOverlay(1) == 0 {
            status("unavailable", args["intent"] as? String)
            return
        }
        defer { if usesOverlay { _ = setPurchaseOverlay(0) } }
        #endif
        switch command {
        case "start":
            guard let catalogue = args["kinds"] as? [String: String] else { return }
            kinds = catalogue
            if listener == nil {
                listener = Task {
                    for await result in Transaction.updates { _ = deliver(result) }
                }
            }
            Mailbox.shared.send(["event": "ready", "market": "ios", "checkout": Self.checkoutEnabled && AppStore.canMakePayments])
            for await result in Transaction.unfinished { _ = deliver(result) }
            await entitlements(reconcile: false)
        case "catalog":
            catalogRequest += 1
            let request = catalogRequest
            products.removeAll()
            guard AppStore.canMakePayments else { status("restricted"); return }
            do {
                let found = try await Product.products(for: Array(kinds.keys))
                guard request == catalogRequest else { return }
                products = Dictionary(uniqueKeysWithValues: found.filter {
                    matches($0.id, $0.type) && $0.price > 0 && !$0.displayPrice.isEmpty
                }.map { ($0.id, $0) })
                Mailbox.shared.send(["event": "catalog", "checkout": Self.checkoutEnabled && AppStore.canMakePayments,
                                     "prices": products.mapValues { $0.displayPrice }])
            } catch {
                if request == catalogRequest { report(error) }
            }
        case "buy":
            guard AppStore.canMakePayments else { status("restricted", args["intent"] as? String); return }
            guard Self.checkoutEnabled, let sku = args["sku"] as? String, let product = products[sku],
                  let nonce = args["intent"] as? String, let uuid = UUID(uuidString: nonce) else {
                status("unavailable", args["intent"] as? String)
                return
            }
            do {
                // A storefront or price can change while the sheet is open.
                let request = catalogRequest
                let current = try await Product.products(for: [sku])
                guard request == catalogRequest, let offer = current.first, offer.id == sku,
                      matches(sku, offer.type), offer.price == product.price, offer.displayPrice == product.displayPrice else {
                    status("unavailable", nonce)
                    return
                }
                switch try await offer.purchase(options: [.appAccountToken(uuid)]) {
                case .success(let result):
                    guard case .verified(let transaction) = result, transaction.productID == sku,
                          transaction.appAccountToken == uuid else {
                        status("failed", nonce)
                        return
                    }
                    if !deliver(result) { status("failed", nonce) }
                case .userCancelled: status("cancelled", nonce)
                case .pending: status("pending", nonce)
                @unknown default: status("failed", nonce)
                }
            } catch { report(error, nonce) }
        case "restore":
            do {
                try await AppStore.sync()
                await entitlements(reconcile: true)
            } catch { report(error) }
        case "finish":
            guard let id = args["id"] as? String, let tx = outstanding[id], tx.productID == args["sku"] as? String else { return }
            await tx.finish()
            outstanding.removeValue(forKey: id)
        default: break
        }
    }

    private func report(_ error: Error, _ nonce: String? = nil) {
        var state = AppStore.canMakePayments ? "failed" : "restricted"
        if let store = error as? StoreKitError {
            switch store {
            case .userCancelled: state = "cancelled"
            case .networkError: state = "offline"
            case .notAvailableInStorefront: state = "unavailable"
            default: break
            }
        } else if let purchase = error as? Product.PurchaseError {
            switch purchase {
            case .productUnavailable: state = "unavailable"
            case .purchaseNotAllowed: state = "restricted"
            default: break
            }
        } else if error is URLError {
            state = "offline"
        }
        status(state, nonce)
    }

    private func matches(_ sku: String, _ type: Product.ProductType) -> Bool {
        (kinds[sku] == "consumable" && type == .consumable)
            || (kinds[sku] == "non_consumable" && type == .nonConsumable)
    }

    private func entitlements(reconcile: Bool) async {
        var active = [String]()
        var verified = true
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result else { verified = false; continue }
            guard kinds[tx.productID] == "non_consumable" else { continue }
            if deliver(result, restored: true), tx.revocationDate == nil { active.append(String(tx.id)) }
        }
        // A refund can occur while stopped. Missing entitlements are not proof of
        // revocation. Send only a verified StoreKit transaction with its date.
        for (sku, kind) in kinds where kind == "non_consumable" {
            if let result = await Transaction.latest(for: sku),
               case .verified(let tx) = result, tx.revocationDate != nil {
                _ = deliver(result, restored: true)
            }
        }
        if reconcile && verified { Mailbox.shared.send(["event": "ownership", "ids": active]) }
        if !verified { status("failed") }
    }

    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>, restored: Bool = false) -> Bool {
        guard case .verified(let tx) = result, tx.appBundleID == "com.sonsigorta.game",
              matches(tx.productID, tx.productType), tx.purchasedQuantity == 1 else {
            status("failed")
            return false
        }
        let id = String(tx.id)
        // Current entitlements can contain already finished purchases. Only a purchase or update needs finish().
        if !restored { outstanding[id] = tx }
        Mailbox.shared.send(["event": "verified", "id": id, "sku": tx.productID,
                             "intent": tx.appAccountToken?.uuidString.lowercased() ?? "",
                             "revoked": tx.revocationDate != nil, "restored": restored])
        return true
    }

    private func status(_ state: String, _ nonce: String? = nil) {
        Mailbox.shared.send(["event": "status", "state": state, "intent": nonce ?? ""])
    }
}

@_cdecl("son_store_command")
public func sonStoreCommand(_ op: UnsafePointer<CChar>, _ payload: UnsafePointer<CChar>) {
    let command = String(cString: op)
    let data = Data(String(cString: payload).utf8)
    Task { @MainActor in
        guard let args = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        await StoreBridge.shared.run(command, args)
    }
}

@_cdecl("son_store_drain")
public func sonStoreDrain() -> UnsafeMutablePointer<CChar>? { strdup(Mailbox.shared.drain()) }
