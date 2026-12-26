import Foundation
import MidgarCore

/// What the gifts ask of the offers service.
protocol MidgarGiftsService: Sendable {
    func standing() async throws(MidgarGiftProblem) -> MidgarGiftStanding
    /// The entitlement a gift opens, when a friend can still open it.
    func entitlement(of token: String) async throws(MidgarGiftProblem) -> String
    /// Makes it theirs, and says which entitlement that is.
    func claim(_ token: String) async throws(MidgarGiftProblem) -> String
}

/// The gift routes of the offers service, `/v1/offers/gifts`.
struct MidgarGiftsClient: MidgarGiftsService {
    private struct Standing: Decodable, Sendable {
        struct Given: Decodable {
            let id: String
            let entitlement: String
            let state: String
            let madeAt: Double
            let openedAt: Double?
            let link: URL?

            /// Nil for a state this version does not know.
            var gift: MidgarGift? {
                MidgarGift.State(rawValue: state).map {
                    MidgarGift(id: id, entitlement: entitlement, state: $0, madeAt: date(madeAt), openedAt: openedAt.map(date), link: link)
                }
            }
        }

        struct Received: Decodable {
            let entitlement: String
            let at: Double
        }

        let given: [Given]
        let received: [Received]
    }

    private struct Peek: Decodable, Sendable {
        let app: String
        let entitlement: String
        let state: String
    }

    private struct Claim: Encodable, Sendable {
        let token: String
        let environment: String
    }

    private struct Claimed: Decodable, Sendable {
        struct Gift: Decodable { let entitlement: String }

        let gift: Gift
    }

    let slug: String
    let shop: any MidgarPassesShop

    func standing() async throws(MidgarGiftProblem) -> MidgarGiftStanding {
        let environment = URLQueryItem(name: "environment", value: await shop.environment())
        let answer: Standing = try await ask(MidgarRequest(service: "offers", path: "gifts", query: [environment]))
        return MidgarGiftStanding(given: answer.given.compactMap(\.gift), received: answer.received.map { MidgarGiftReceived(entitlement: $0.entitlement, at: date($0.at)) })
    }

    func entitlement(of token: String) async throws(MidgarGiftProblem) -> String {
        let peek: Peek = try await ask(MidgarRequest(service: "offers", path: "gift/\(token)"))
        guard peek.app == slug else {
            throw .otherApp
        }
        switch peek.state {
        case "open": return peek.entitlement
        case "gone": throw .gone
        default: throw .alreadyUsed
        }
    }

    func claim(_ token: String) async throws(MidgarGiftProblem) -> String {
        let body = Claim(token: token, environment: await shop.environment())
        let answer: Claimed = try await ask(MidgarRequest(service: "offers", path: "gifts/claim", method: .post, body: body, idempotent: true))
        return answer.gift.entitlement
    }

    private func ask<Answer: Decodable & Sendable>(_ request: MidgarRequest) async throws(MidgarGiftProblem) -> Answer {
        do throws(MidgarHTTPError) {
            return try await shop.passHTTP().send(request)
        } catch {
            throw MidgarGiftProblem(error)
        }
    }
}

private func date(_ milliseconds: Double) -> Date {
    Date(timeIntervalSince1970: milliseconds / 1_000)
}

extension MidgarGiftProblem {
    init(_ error: MidgarHTTPError) {
        switch error.serverCode {
        case "already_used": self = .alreadyUsed
        case "no_gift", "taken_back": self = .gone
        case "own_gift": self = .own
        case "other_app", "other_environment": self = .otherApp
        case "already_had": self = .alreadyHad
        default:
            switch error {
            case .offline, .timeout: self = .offline
            default: self = .trouble
            }
        }
    }
}
