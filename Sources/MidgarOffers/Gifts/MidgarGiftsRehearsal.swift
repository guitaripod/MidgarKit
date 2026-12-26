#if DEBUG
import Foundation
import MidgarCore

/// The gifts of a Debug launch that rehearses passes (`MIDGAR_PASSES_REHEARSAL`), so every screen about them can be walked through before anything is sold.
///
/// `round` has gifts at every step and one that was received, `gifted` was given the app by Anna, `subscriber` was too and pays by the month already, and everyone else has given nothing yet. Paying takes a second and costs nothing.
struct MidgarGiftsRehearsal {
    private actor Service: MidgarGiftsService {
        private var state: MidgarGiftStanding

        init(_ state: MidgarGiftStanding) {
            self.state = state
        }

        func standing() async throws(MidgarGiftProblem) -> MidgarGiftStanding { state }
        func entitlement(of token: String) async throws(MidgarGiftProblem) -> String { "pro" }

        func claim(_ token: String) async throws(MidgarGiftProblem) -> String {
            state.received = [MidgarGiftReceived(entitlement: "pro", at: Date())]
            return "pro"
        }

        func pay() async -> MidgarGiftPayment {
            try? await Task.sleep(for: .seconds(1))
            let number = "\(200_000_000 + state.given.count)"
            state.given.insert(MidgarGift(id: "gift-\(number)", entitlement: "pro", state: .waiting, madeAt: Date(), link: MidgarGiftsRehearsal.link), at: 0)
            return .paid(transactionID: number)
        }
    }

    private struct Shop: MidgarOffersShop {
        let person: MidgarOfferPerson

        func offerPerson() async -> MidgarOfferPerson { person }
        func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? { [:] }
        func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { AsyncStream { $0.finish() } }
    }

    private static let link = URL(string: "https://\(MidgarPassLink.host)/gift/rehearsal/AAAAAAAAAAAAAAAAAAAAAA")!

    let gifts: MidgarGifts

    @MainActor
    init(slug: String, role: String = ProcessInfo.processInfo.environment[MidgarPassesRehearsal.key] ?? "") {
        let isFriend = ["gifted", "subscriber"].contains(role)
        let state = role == "round" ? Self.round : MidgarGiftStanding()
        var surroundings = MidgarOffers.Surroundings()
        surroundings.signal = { _ in }
        surroundings.directory = FileManager.default.temporaryDirectory.appendingPathComponent("gifts-rehearsal-\(UUID().uuidString)")
        var memory = MidgarGiftsMemory()
        memory.labels = ["gift-1": "Sam", "gift-2": "Aino", "gift-3": "Leo"]
        memory.givers = ["pro": "Anna"]
        memory.standing = memory.dress(state)
        memory.invitation = isFriend ? MidgarGiftInvitation(token: "BBBBBBBBBBBBBBBBBBBBBB", giver: "Anna") : nil
        MidgarGiftsNotebook(directory: surroundings.directory, slug: slug).write(memory)
        let service = Service(state)
        let person = switch role {
        case "gifted": MidgarOfferPerson(tier: .free, isKnown: true)
        case "subscriber": MidgarOfferPerson(tier: .subscriber, isKnown: true, rents: ["pro"])
        default: MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"])
        }
        gifts = MidgarGifts(slug: slug, service: service, shop: Shop(person: person), pay: { _ in await service.pay() }, refreshShop: {}, surroundings: surroundings)
    }

    /// A gift at every step of the way, and one that was received.
    private static var round: MidgarGiftStanding {
        func day(_ days: Double) -> Date { Date().addingTimeInterval(days * 86_400) }
        return MidgarGiftStanding(
            given: [
                MidgarGift(id: "gift-1", entitlement: "pro", state: .waiting, madeAt: day(-1), link: link),
                MidgarGift(id: "gift-2", entitlement: "pro", state: .opened, madeAt: day(-12), openedAt: day(-10)),
                MidgarGift(id: "gift-3", entitlement: "pro", state: .refunded, madeAt: day(-30))
            ],
            received: [MidgarGiftReceived(entitlement: "pro", at: day(-60))]
        )
    }
}
#endif
