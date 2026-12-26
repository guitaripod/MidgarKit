import Foundation
import MidgarCore

/// The app's store, seen from the passes: a client that says who is asking, the kind of purchases this install makes, and a way to look again at what the person has. `MidgarStore` is the one that ships.
public protocol MidgarPassesShop: MidgarOffersShop {
    func passHTTP() async -> MidgarHTTPClient
    /// Whether this install buys in Apple's sandbox, where a pass counts its days in minutes.
    func isSandbox() async -> Bool
    /// Asks what the person owns again, after they were given something.
    func refresh() async
    /// Takes the payment for a gift product in the App Store's sheet.
    func buyGift(_ productID: String) async -> MidgarGiftPayment
}

extension MidgarPassesShop {
    /// The kind of purchases this install makes, as the services call it.
    func environment() async -> String {
        await isSandbox() ? "Sandbox" : "Production"
    }
}

/// What the passes ask of the offers service.
protocol MidgarPassesService: Sendable {
    func standing() async throws(MidgarPassProblem) -> MidgarPassStanding
    func lend() async throws(MidgarPassProblem) -> (pass: MidgarPass, isAgain: Bool)
    func takeBack(_ id: String) async throws(MidgarPassProblem)
    /// How long a pass opens the app, when a friend can still use it.
    func days(of token: String) async throws(MidgarPassProblem) -> Int
    /// Starts the friend's month and says when it ends.
    func claim(_ token: String) async throws(MidgarPassProblem) -> Date?
    func pick(_ app: String, for id: String) async throws(MidgarPassProblem) -> MidgarPass
}

/// The pass routes of the offers service, `/v1/offers/passes`.
struct MidgarPassesClient: MidgarPassesService {
    private struct Terms: Decodable {
        let days: Int
        let count: Int
    }

    private struct Wire: Decodable {
        let id: String
        let app: String
        let state: String
        let sentAt: Double
        let claimedAt: Double?
        let endsAt: Double?
        let boughtAt: Double?
        let readyAt: Double?
        let reward: String?
        let choice: [String]?
        let again: Bool?

        /// Nil for a state this version does not know.
        var pass: MidgarPass? {
            MidgarPass.State(rawValue: state).map {
                MidgarPass(
                    id: id, app: app, state: $0, sentAt: Self.date(sentAt), claimedAt: claimedAt.map(Self.date), endsAt: endsAt.map(Self.date),
                    boughtAt: boughtAt.map(Self.date), readyAt: readyAt.map(Self.date), reward: reward, choice: choice ?? []
                )
            }
        }

        static func date(_ milliseconds: Double) -> Date {
            Date(timeIntervalSince1970: milliseconds / 1_000)
        }
    }

    private struct Standing: Decodable, Sendable {
        struct Borrowed: Decodable {
            let endsAt: Double
        }

        let terms: Terms?
        let owns: Bool
        let left: Int
        let passes: [Wire]
        let borrowed: Borrowed?
    }

    private struct Lent: Decodable, Sendable {
        let pass: Wire
        let link: URL
    }

    private struct One: Decodable, Sendable {
        let pass: Wire
    }

    private struct Peek: Decodable, Sendable {
        let app: String
        let days: Int
        let state: String
    }

    private struct Environment: Encodable, Sendable {
        let environment: String
    }

    private struct Claim: Encodable, Sendable {
        let token: String
        let environment: String
    }

    private struct Choice: Encodable, Sendable {
        let app: String
    }

    let slug: String
    let shop: any MidgarPassesShop

    func standing() async throws(MidgarPassProblem) -> MidgarPassStanding {
        let environment = await shop.environment()
        let answer: Standing = try await ask(MidgarRequest(service: "offers", path: "passes", query: [URLQueryItem(name: "environment", value: environment)]))
        return MidgarPassStanding(
            days: answer.terms?.days ?? 0, count: answer.terms?.count ?? 0, left: answer.left, owns: answer.owns,
            passes: answer.passes.compactMap(\.pass), borrowedUntil: answer.borrowed.map { Wire.date($0.endsAt) }
        )
    }

    func lend() async throws(MidgarPassProblem) -> (pass: MidgarPass, isAgain: Bool) {
        let answer: Lent = try await ask(MidgarRequest(service: "offers", path: "passes", method: .post, body: Environment(environment: await shop.environment())))
        guard var pass = answer.pass.pass else {
            throw .trouble
        }
        pass.link = answer.link
        return (pass, answer.pass.again ?? false)
    }

    func takeBack(_ id: String) async throws(MidgarPassProblem) {
        do throws(MidgarHTTPError) {
            _ = try await shop.passHTTP().sendRaw(MidgarRequest(service: "offers", path: "passes/\(id)", method: .delete))
        } catch {
            throw MidgarPassProblem(error)
        }
    }

    func days(of token: String) async throws(MidgarPassProblem) -> Int {
        let peek: Peek = try await ask(MidgarRequest(service: "offers", path: "pass/\(token)"))
        guard peek.app == slug else {
            throw .otherApp
        }
        switch peek.state {
        case "open": return peek.days
        case "gone": throw .gone
        default: throw .alreadyUsed
        }
    }

    func claim(_ token: String) async throws(MidgarPassProblem) -> Date? {
        let answer: One = try await ask(MidgarRequest(
            service: "offers", path: "passes/claim", method: .post, body: Claim(token: token, environment: await shop.environment()), idempotent: true
        ))
        return answer.pass.pass?.endsAt
    }

    func pick(_ app: String, for id: String) async throws(MidgarPassProblem) -> MidgarPass {
        let answer: One = try await ask(MidgarRequest(service: "offers", path: "passes/\(id)/reward", method: .post, body: Choice(app: app), idempotent: true))
        guard let pass = answer.pass.pass else {
            throw .trouble
        }
        return pass
    }

    private func ask<Answer: Decodable & Sendable>(_ request: MidgarRequest) async throws(MidgarPassProblem) -> Answer {
        do throws(MidgarHTTPError) {
            return try await shop.passHTTP().send(request)
        } catch {
            throw MidgarPassProblem(error)
        }
    }
}

extension MidgarPassProblem {
    init(_ error: MidgarHTTPError) {
        switch error.serverCode {
        case "not_lending": self = .notLending
        case "not_yours": self = .notYours
        case "none_left": self = .noneLeft
        case "already_used": self = .alreadyUsed
        case "no_pass", "returned": self = .gone
        case "own_pass": self = .own
        case "other_app", "other_environment": self = .otherApp
        case "already_had": self = .alreadyHad
        case "already_yours": self = .alreadyYours
        case "not_attested": self = .notADevice
        default:
            switch error {
            case .offline, .timeout: self = .offline
            default: self = .trouble
            }
        }
    }

    /// Whether the pass itself is what stands in the way, so the invitation can be put away.
    var isFinal: Bool {
        [.alreadyUsed, .gone, .own, .otherApp, .alreadyHad].contains(self)
    }
}
