import Foundation
import MidgarCore
import MidgarOffers

/// What the offers need from the store: who the person is, what things cost here, and when something was asked for or bought.
extension MidgarStore: MidgarOffersShop {
    /// Whether this store sells the product (``MidgarStoreConfiguration/handles(_:)``).
    nonisolated func handles(_ productID: String) -> Bool {
        configuration.handles(productID)
    }

    /// The entitlement a product of this store unlocks, or nil when it grants nothing here.
    public nonisolated func unlock(of productID: String) -> String? {
        configuration.entitlement(of: productID)
    }

    /// The person as their purchases describe them, and what they were given for good. A friend's pass is neither: they are trying the app, and may be offered it. They are known once StoreKit was read and the ledger answered, since either alone can miss something they paid for: StoreKit a purchase under another Apple Account, the ledger one it was never told of.
    public func offerPerson() async -> MidgarOfferPerson {
        let held = entitlements.filter { $0.gift != .pass }
        let lasting = held.filter { $0.kind == .nonConsumable }.map(\.name)
        let rented = held.filter { $0.kind == .subscription }.map(\.name)
        return MidgarOfferPerson(
            tier: offerTier(ownsSomething: !lasting.isEmpty),
            isKnown: hasReadStoreKit && state.ledger != nil && state.pending.isEmpty,
            owns: Set(lasting),
            rents: Set(rented),
            ownedApps: ownedApps(at: clock()),
            country: await storeKit.storefrontCountry()
        )
    }

    public func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? {
        guard let products = try? await storeKit.products(for: productIDs.filter(handles).sorted()) else {
            return nil
        }
        return Dictionary(uniqueKeysWithValues: products.map {
            ($0.id, MidgarOfferQuote(productID: $0.id, price: $0.price, displayPrice: $0.displayPrice, currencyCode: $0.currencyCode))
        })
    }

    public func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MidgarOffersShopEvent.self, bufferingPolicy: .bufferingNewest(32))
        let id = UUID()
        offerListeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeOfferListener(id) }
        }
        return stream
    }

    func tellOffers(_ event: MidgarOffersShopEvent) {
        for listener in offerListeners.values {
            listener.yield(event)
        }
    }

    private func removeOfferListener(_ id: UUID) {
        offerListeners[id] = nil
    }

    private func offerTier(ownsSomething: Bool) -> MidgarOfferTier {
        switch currentTier() {
        case .free, .unknown: .free
        case .trial: .trial
        case .lapsed: .lapsed
        case .paid: ownsSomething ? .owner : .subscriber
        }
    }

    /// The apps this Midgar ID has something running or lasting in, or nil while the ledger has not said. The apps on one device share the ID, so this knows what was bought in the others.
    private func ownedApps(at date: Date) -> Set<String>? {
        state.ledger.map { snapshot in
            Set(snapshot.entitlements.filter { entry in
                entry.granted != MidgarEntitlement.Gift.pass.rawValue && (entry.kind == "non_consumable" || Self.activeExpiry(of: entry, at: date) != nil)
            }.map(\.app))
        }
    }
}

/// What the passes and gifts need besides: calls to the gateway in this person's name, whether purchases here are Apple's sandbox ones, and the payment for a gift.
extension MidgarStore: MidgarPassesShop {
    public func passHTTP() async -> MidgarHTTPClient {
        ledger.http
    }

    public func isSandbox() async -> Bool {
        await ledgerUsesSandbox()
    }

    public func buyGift(_ productID: String) async -> MidgarGiftPayment {
        do {
            switch try await purchaseReceipt(productID) {
            case .purchased(let receipt): return .paid(transactionID: receipt.transactionID)
            case .pending: return .waiting
            case .cancelled: return .cancelled
            }
        } catch {
            log("commerce: the gift \(productID) could not be bought: \(error)")
            return .failed
        }
    }
}
