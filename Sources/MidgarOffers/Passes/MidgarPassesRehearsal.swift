#if DEBUG
import Foundation
import MidgarCore

/// A Debug launch with passes in it, so every screen about them can be looked at and walked through before any app lends one.
///
/// `MIDGAR_PASSES_REHEARSAL` in the environment says whose launch it is: `owner` has three passes and nothing sent, `round` has a pass at every step and an app to pick, `friend` was sent one by Anna, `none` has sent them all, and `gifted` and `subscriber` were given the app itself (``MidgarGiftsRehearsal``). Nothing is asked of any server, nothing is remembered or counted, and what is pressed works on a pretend service.
struct MidgarPassesRehearsal {
    private actor Service: MidgarPassesService {
        private var state: MidgarPassStanding
        private var made = 0

        init(_ state: MidgarPassStanding) {
            self.state = state
        }

        func standing() async throws(MidgarPassProblem) -> MidgarPassStanding {
            state
        }

        func lend() async throws(MidgarPassProblem) -> (pass: MidgarPass, isAgain: Bool) {
            guard state.left > 0 else {
                throw .noneLeft
            }
            made += 1
            let pass = MidgarPass(id: "pass-made-\(made)", app: "", state: .sent, sentAt: Date(), link: URL(string: "https://\(MidgarPassLink.host)/pass/rehearsal/AAAAAAAAAAAAAAAAAAAAAA"))
            state.left -= 1
            state.passes.insert(pass, at: 0)
            return (pass, false)
        }

        func takeBack(_ id: String) async throws(MidgarPassProblem) {
            guard let index = state.passes.firstIndex(where: { $0.id == id && $0.state == .sent }) else {
                throw .alreadyUsed
            }
            state.passes[index].state = .returned
            state.left += 1
        }

        func days(of token: String) async throws(MidgarPassProblem) -> Int {
            30
        }

        func claim(_ token: String) async throws(MidgarPassProblem) -> Date? {
            state.borrowedUntil = Date().addingTimeInterval(30 * 86_400)
            return state.borrowedUntil
        }

        func pick(_ app: String, for id: String) async throws(MidgarPassProblem) -> MidgarPass {
            guard let index = state.passes.firstIndex(where: { $0.id == id && $0.state == .ready }) else {
                throw .trouble
            }
            let ready = state.passes[index]
            let picked = MidgarPass(
                id: id, app: ready.app, state: .picked, sentAt: ready.sentAt, claimedAt: ready.claimedAt, endsAt: ready.endsAt,
                boughtAt: ready.boughtAt, readyAt: ready.readyAt, reward: app
            )
            state.passes[index] = picked
            return picked
        }
    }

    private struct Shop: MidgarOffersShop {
        let owns: Bool

        func offerPerson() async -> MidgarOfferPerson { MidgarOfferPerson(tier: owns ? .owner : .free, isKnown: true, owns: owns ? ["pro"] : []) }
        func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? { [:] }
        func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { AsyncStream { $0.finish() } }
    }

    static let key = "MIDGAR_PASSES_REHEARSAL"
    private static let rewards = ["app-of-the-dead", "double-kick", "dream-eater", "flaccy", "helia", "pay-day", "solar-beam", "tailscode"]

    let passes: MidgarPasses

    /// The rehearsal this launch asked for, or nil.
    @MainActor
    init?(slug: String, environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard let role = environment[Self.key] else {
            return nil
        }
        let isFriend = role == "friend"
        let rewards = Self.rewards.filter { $0 != slug }
        let state = switch role {
        case "friend", "gifted", "subscriber": MidgarPassStanding()
        case "round": MidgarPassStanding(days: 30, count: 3, left: 0, owns: true, passes: Self.round(rewards))
        case "none": MidgarPassStanding(days: 30, count: 3, left: 0, owns: true, passes: Array(Self.round(rewards).prefix(2)))
        default: MidgarPassStanding(days: 30, count: 3, left: 3, owns: true)
        }
        var surroundings = MidgarOffers.Surroundings()
        surroundings.signal = { _ in }
        surroundings.directory = FileManager.default.temporaryDirectory.appendingPathComponent("passes-rehearsal-\(UUID().uuidString)")
        var memory = MidgarPassesMemory()
        memory.labels = ["pass-1": "Sam", "pass-2": "Aino", "pass-3": "Leo", "pass-4": "Mum"]
        memory.links = ["pass-1": URL(string: "https://\(MidgarPassLink.host)/pass/\(slug)/AAAAAAAAAAAAAAAAAAAAAA")!]
        memory.invitation = isFriend ? MidgarPassInvitation(token: "AAAAAAAAAAAAAAAAAAAAAA", giver: "Anna") : nil
        MidgarPassesNotebook(directory: surroundings.directory, slug: slug).write(memory)
        let terms = MidgarPassTerms(days: 30, count: 3, rewards: rewards, hold: 14)
        passes = MidgarPasses(slug: slug, service: Service(state), shop: Shop(owns: state.owns), refreshShop: {}, terms: { terms }, surroundings: surroundings)
    }

    /// A pass at every step of the way.
    private static func round(_ rewards: [String]) -> [MidgarPass] {
        func day(_ days: Double) -> Date { Date().addingTimeInterval(days * 86_400) }
        return [
            MidgarPass(id: "pass-1", app: "", state: .sent, sentAt: day(-2)),
            MidgarPass(id: "pass-2", app: "", state: .used, sentAt: day(-20), claimedAt: day(-18), endsAt: day(12)),
            MidgarPass(id: "pass-3", app: "", state: .bought, sentAt: day(-40), claimedAt: day(-38), endsAt: day(-8), boughtAt: day(-5), readyAt: day(9)),
            MidgarPass(id: "pass-4", app: "", state: .ready, sentAt: day(-70), claimedAt: day(-69), endsAt: day(-39), boughtAt: day(-45), readyAt: day(-31), choice: rewards)
        ]
    }
}
#endif
