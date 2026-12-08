import Foundation
import StoreKit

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
    // RC2 cannot charge a storefront. Enabling checkout requires a reviewed source change.
    #if SON_SIGORTA_STOREKIT_TEST && targetEnvironment(simulator)
    static let checkoutEnabled = true
    #else
    static let checkoutEnabled = false
    #endif
    private var kinds = [String: String]()
    private var products = [String: Product]()
    private var outstanding = [String: Transaction]()
    private var listener: Task<Void, Never>?

    func run(_ command: String, _ args: [String: Any]) async {
        switch command {
        case "start":
            guard let catalogue = args["kinds"] as? [String: String] else { return }
            kinds = catalogue
            if listener == nil {
                listener = Task {
                    for await result in Transaction.updates { _ = deliver(result) }
                }
            }
            Mailbox.shared.send(["event": "ready", "market": "ios", "checkout": Self.checkoutEnabled])
            for await result in Transaction.unfinished { _ = deliver(result) }
            await entitlements(reconcile: false)
            // A refund can occur while the process is stopped. A missing/offline result
            // alone is insufficient to withdraw a cached theme.
            for (sku, kind) in kinds where kind == "non_consumable" {
                if let result = await Transaction.latest(for: sku),
                   case .verified(let tx) = result, tx.revocationDate != nil {
                    _ = deliver(result, restored: true)
                }
            }
        case "catalog":
            do {
                let found = try await Product.products(for: Array(kinds.keys))
                products = Dictionary(uniqueKeysWithValues: found.filter { matches($0.id, $0.type) }.map { ($0.id, $0) })
                Mailbox.shared.send(["event": "catalog", "prices": products.mapValues { $0.displayPrice }])
            } catch { status("offline") }
        case "buy":
            guard Self.checkoutEnabled, let sku = args["sku"] as? String, let product = products[sku],
                  let nonce = args["intent"] as? String, let uuid = UUID(uuidString: nonce) else {
                status("blocked", args["intent"] as? String)
                return
            }
            do {
                switch try await product.purchase(options: [.appAccountToken(uuid)]) {
                case .success(let result): _ = deliver(result)
                case .userCancelled: status("cancelled", nonce)
                case .pending: status("pending", nonce)
                @unknown default: status("failed")
                }
            } catch { status("failed", nonce) }
        case "restore":
            do {
                try await AppStore.sync()
                await entitlements(reconcile: true)
            } catch { status("offline") }
        case "finish":
            guard let id = args["id"] as? String, let tx = outstanding[id], tx.productID == args["sku"] as? String else { return }
            await tx.finish()
            outstanding.removeValue(forKey: id)
        default: break
        }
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
