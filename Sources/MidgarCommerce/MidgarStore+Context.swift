import Foundation
import MidgarCore

extension MidgarStore {
    /// What the customer bought and may use now, in a few words for whoever helps them: the names of the entitlements, `lapsed` once something they had has ended, nil when they never had any. The bug board sends it along with a report.
    public var purchaseSummary: String? {
        switch currentTier() {
        case .free, .unknown: nil
        case .lapsed: "lapsed"
        case .trial, .paid: Set(entitlements.map(\.name)).sorted().joined(separator: ", ")
        }
    }

    /// Tells signals what only the store knows, after every refresh: whether the install pays, and which running subscriptions had their renewal turned off. Signals turns both into closed-set words on the device, so the counts can be read by tier and a cancellation can be counted without anything that names the customer.
    func noteContext() async {
        await note(.tier(currentTier()))
        await noteRenewalsOff()
    }

    /// Free until an entitlement was ever held, lapsed after one ended, a trial while every active entitlement is a free introductory period or a friend's pass, paid otherwise. A pass that ended leaves the person as free as before it, since nothing they had chosen is gone. Credits and other consumables grant no entitlement, so an install that only bought those stays free.
    func currentTier() -> MidgarSignal.Tier {
        let active = entitlements
        guard !active.isEmpty else {
            return state.hadEntitlement == true ? .lapsed : .free
        }
        if state.hadEntitlement != true, active.contains(where: { $0.gift != .pass }) {
            state.hadEntitlement = true
            persist()
        }
        return active.allSatisfy { $0.gift == .pass || trialProducts.contains($0.productID) } ? .trial : .paid
    }

    /// Tells signals once about each running subscription whose renewal is off. Turning it back on, or the subscription ending, forgets it, so a later change of mind counts again.
    private func noteRenewalsOff() async {
        guard configuration.mode == .purchases else {
            return
        }
        let renewals = await storeKit.renewals().filter { handles($0.productID) }
        let told = Set(state.renewalsOff ?? [])
        var off: Set<String> = []
        for renewal in renewals where !renewal.willAutoRenew {
            let key = String(renewal.originalID)
            off.insert(key)
            if !told.contains(key) {
                await note(.renewalOff(startedAt: renewal.startedAt))
            }
        }
        if off != told {
            state.renewalsOff = off.isEmpty ? nil : off.sorted()
            persist()
        }
    }
}
