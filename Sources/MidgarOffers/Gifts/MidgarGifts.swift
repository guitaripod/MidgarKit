import Foundation
import MidgarCore

/// Gifts: a person pays for the app, sends a link, and whoever opens it first has the app for good.
///
/// ``MidgarOffers/configure(slug:shop:alsoOwns:)`` makes ``shared``. What a gift costs and says is a campaign's (`deal.kind` `gift`), so without one nothing is sold, while the gifts somebody has already given stay in reach. The Kit's own screens (`MidgarPassDoor` in `MidgarPortal`) show all of it.
///
/// A gift is its payment: the service turns every payment the ledger knows into a gift whenever the giver looks, so a phone that is closed right after paying loses nothing.
@MainActor
public final class MidgarGifts {
    public internal(set) static var shared: MidgarGifts?

    /// Posted on the main thread each time ``standing`` or ``invitation`` has changed.
    public nonisolated static let didChange = Notification.Name("MidgarGiftsDidChange")

    /// How long after a payment the ledger may take to know of it: the waits between the looks.
    private static let looksAfterPayment: [Duration] = [.zero, .seconds(1), .seconds(2), .seconds(4), .seconds(8)]
    private static let laterLooks: [Duration] = [.seconds(20), .seconds(40), .seconds(80)]

    public let slug: String
    public private(set) var standing = MidgarGiftStanding()
    /// A gift somebody sent this person and they have not answered.
    public private(set) var invitation: MidgarGiftInvitation?

    private let service: any MidgarGiftsService
    private let shop: any MidgarOffersShop
    private let pay: @Sendable (String) async -> MidgarGiftPayment
    private let refreshShop: @Sendable () async -> Void
    private let surroundings: MidgarOffers.Surroundings
    private let notebook: MidgarGiftsNotebook
    private var memory: MidgarGiftsMemory
    private var askedAt: Date?
    private var asking: Task<Void, Never>?

    /// - Parameters:
    ///   - pay: Takes the payment for a gift product in the App Store's sheet.
    ///   - refreshShop: Asks the app's store what the person owns again.
    init(
        slug: String, service: any MidgarGiftsService, shop: any MidgarOffersShop, pay: @escaping @Sendable (String) async -> MidgarGiftPayment,
        refreshShop: @escaping @Sendable () async -> Void, surroundings: MidgarOffers.Surroundings
    ) {
        self.slug = slug
        self.service = service
        self.shop = shop
        self.pay = pay
        self.refreshShop = refreshShop
        self.surroundings = surroundings
        notebook = MidgarGiftsNotebook(directory: surroundings.directory, slug: slug)
        memory = notebook.read()
        invitation = memory.invitation
        standing = memory.standing ?? MidgarGiftStanding()
    }

    /// How the giver signs a gift, as they wrote it last on a gift or a pass.
    public var signature: String? {
        memory.signature ?? MidgarPasses.shared?.signature
    }

    // MARK: Staying up to date

    /// Asks the service what became of the gifts, at most every 15 minutes unless forced. Only of someone it can concern: an owner, or a person who has given or been given something here.
    public func refresh(force: Bool = false) async {
        if let asking {
            await asking.value
            guard force else { return }
        }
        let task = Task { await look(force: force) }
        asking = task
        await task.value
        asking = nil
    }

    private func look(force: Bool) async {
        if !force, let askedAt, surroundings.now().timeIntervalSince(askedAt) < MidgarOffersClient.shortestPause {
            return
        }
        guard await concernsThem() else {
            return
        }
        do {
            let answer = try await service.standing()
            askedAt = surroundings.now()
            keep(memory.dress(answer))
        } catch {
            surroundings.logger("gifts \(slug): \(error)")
        }
    }

    private func concernsThem() async -> Bool {
        guard !memory.isInvolved else {
            return true
        }
        let person = await shop.offerPerson()
        return !person.owns.isEmpty || !person.rents.isEmpty
    }

    private func keep(_ next: MidgarGiftStanding) {
        memory.standing = next
        notebook.write(memory)
        guard next != standing else {
            return
        }
        standing = next
        announce()
    }

    private func announce() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    // MARK: Giving

    /// Takes the payment and returns the gift with its link, signed with the giver's name when they gave one.
    ///
    /// - Parameters:
    ///   - productID: The gift product of the campaign they answered.
    ///   - label: Who it is for. It stays on this phone.
    ///   - signature: The name the friend reads. It travels in the part of the link no server sees.
    public func give(_ productID: String, for label: String?, signedBy signature: String?) async throws(MidgarGiftProblem) -> MidgarGift {
        memory.signature = signature.flatMap(MidgarPassLink.name)
        notebook.write(memory)
        let id = switch await pay(productID) {
        case .paid(let transactionID): "gift-\(transactionID)"
        case .waiting: throw MidgarGiftProblem.waitsForApproval
        case .cancelled: throw MidgarGiftProblem.cancelled
        case .failed: throw MidgarGiftProblem.trouble
        }
        memory.labels[id] = label.flatMap(MidgarPassLink.name)
        memory.isInvolved = true
        notebook.write(memory)
        for wait in Self.looksAfterPayment {
            try? await surroundings.sleep(wait)
            await refresh(force: true)
            if let gift = standing.given.first(where: { $0.id == id }), gift.link != nil {
                return gift
            }
        }
        looksLater(for: id)
        throw .isOnItsWay
    }

    /// Goes on looking for a gift whose link is late, for as long as somebody may still be waiting for it.
    private func looksLater(for id: String) {
        Task { [weak self, sleep = surroundings.sleep] in
            for wait in Self.laterLooks {
                try? await sleep(wait)
                guard let self else { return }
                await refresh(force: true)
                if standing.given.contains(where: { $0.id == id && $0.link != nil }) { return }
            }
        }
    }

    // MARK: Being given the app

    /// Takes a link that opened the app. True when it is a gift of this app, which then waits as ``invitation`` until the person answers, however often the app is closed before.
    @discardableResult
    public func receive(_ url: URL) -> Bool {
        guard let link = MidgarPassLink(url, slug: slug, kind: .gift) else {
            return false
        }
        guard invitation?.token != link.token else {
            return true
        }
        invite(MidgarGiftInvitation(token: link.token, giver: link.giver))
        return true
    }

    /// Asks whether the gift is still good and whether this person can use it, before they are asked anything. One that is no good to them is put away.
    public func readInvitation() async throws(MidgarGiftProblem) {
        guard var asked = invitation else {
            throw .gone
        }
        do throws(MidgarGiftProblem) {
            guard !isOwn(asked.token) else { throw .own }
            let entitlement = try await service.entitlement(of: asked.token)
            let person = await whoTheyAre()
            guard !person.owns.contains(entitlement) else { throw .alreadyHad }
            asked.isSubscribed = person.rents.contains(entitlement)
        } catch {
            if error.isFinal { decline() }
            throw error == .alreadyUsed && !standing.received.isEmpty ? .isTheirs : error
        }
        guard invitation?.token == asked.token else {
            return
        }
        invite(asked)
    }

    /// Makes the gift theirs. The app is open when this returns.
    ///
    /// - Returns: Whether they pay for the same thing by the month, which goes on until they cancel it.
    @discardableResult
    public func accept() async throws(MidgarGiftProblem) -> Bool {
        guard let invitation else {
            throw .gone
        }
        let entitlement: String
        do throws(MidgarGiftProblem) {
            entitlement = try await service.claim(invitation.token)
        } catch {
            if error.isFinal { decline() }
            throw error
        }
        memory.givers[entitlement] = invitation.giver
        memory.isInvolved = true
        let isSubscribed = await whoTheyAre().rents.contains(entitlement)
        await refreshShop()
        invite(nil)
        await refresh(force: true)
        return isSubscribed
    }

    /// Puts the invitation away. The gift stays good: the same link brings it back.
    public func decline() {
        invite(nil)
    }

    private func isOwn(_ token: String) -> Bool {
        standing.given.contains { $0.link.flatMap { MidgarPassLink($0, slug: slug, kind: .gift) }?.token == token }
    }

    /// A link can open the app before its store has read what the person has, so this gives it a few seconds.
    private func whoTheyAre() async -> MidgarOfferPerson {
        var person = await shop.offerPerson()
        for _ in 0..<4 where !person.isKnown {
            try? await surroundings.sleep(.seconds(1))
            person = await shop.offerPerson()
        }
        return person
    }

    private func invite(_ next: MidgarGiftInvitation?) {
        guard next != invitation else {
            return
        }
        invitation = next
        memory.invitation = next
        notebook.write(memory)
        announce()
    }
}
