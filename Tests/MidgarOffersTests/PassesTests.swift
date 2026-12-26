import Foundation
import MidgarCore
import Testing
@testable import MidgarOffers

private let token = "AbCdEfGhIjKlMnOpQrStUv"
private let owner = MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"])
private let stranger = MidgarOfferPerson(tier: .free, isKnown: true)

/// The service as a test wants it: it answers what it is told and remembers what it was asked.
private final class Desk: MidgarPassesService, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: Result<MidgarPassStanding, MidgarPassProblem> = .success(MidgarPassStanding())
    private var refusal: MidgarPassProblem?
    private var log: [String] = []
    var isAgain = false

    var asked: [String] { lock.withLock { log } }

    func say(_ standing: MidgarPassStanding) { lock.withLock { answer = .success(standing) } }
    func refuse(_ problem: MidgarPassProblem?) { lock.withLock { refusal = problem } }

    private func note(_ line: String) throws(MidgarPassProblem) {
        let refusal = lock.withLock {
            log.append(line)
            return self.refusal
        }
        if let refusal { throw refusal }
    }

    func standing() async throws(MidgarPassProblem) -> MidgarPassStanding {
        try note("standing")
        return try lock.withLock { answer }.get()
    }

    func lend() async throws(MidgarPassProblem) -> (pass: MidgarPass, isAgain: Bool) {
        try note("lend")
        return (MidgarPass(id: "pass-new", app: "flaccy", state: .sent, sentAt: testNow, link: URL(string: "https://midgarcorp.cc/pass/flaccy/\(token)")), isAgain)
    }

    func takeBack(_ id: String) async throws(MidgarPassProblem) { try note("takeBack \(id)") }

    func days(of token: String) async throws(MidgarPassProblem) -> Int {
        try note("days \(token)")
        return 30
    }

    func claim(_ token: String) async throws(MidgarPassProblem) -> Date? {
        try note("claim \(token)")
        return testNow.addingTimeInterval(30 * 86_400)
    }

    func pick(_ app: String, for id: String) async throws(MidgarPassProblem) -> MidgarPass {
        try note("pick \(app) \(id)")
        return MidgarPass(id: id, app: "flaccy", state: .picked, sentAt: testNow, reward: app)
    }
}

/// One phone with passes on it.
@MainActor
private final class Phone {
    let desk = Desk()
    let world: World
    var terms: MidgarPassTerms? = MidgarPassTerms(days: 30, count: 3, rewards: ["helia"], hold: 14)
    private(set) var storeRefreshes = 0

    init(_ person: MidgarOfferPerson = owner) {
        world = World(shop: FakeShop(person))
        world.settle()
    }

    func passes() -> MidgarPasses {
        var around = MidgarOffers.Surroundings()
        around.now = { [world] in world.now }
        around.sleep = { _ in }
        around.signal = { [world] in world.count($0) }
        around.directory = world.directory
        around.logger = { _ in }
        let passes = MidgarPasses(slug: "flaccy", service: desk, shop: world.shop, refreshShop: { [weak self] in await self?.refreshed() }, terms: { [unowned self] in terms }, surroundings: around)
        passes.start()
        return passes
    }

    private func refreshed() { storeRefreshes += 1 }

    func counted(_ steps: [MidgarSignal.PassStepStep]) async -> Bool {
        await eventually { [world] in Set(steps.map { MidgarSignal.passStep(step: $0) }.map { "\($0)" }).isSubset(of: Set(world.signals.map { "\($0)" })) }
    }
}

private func standing(left: Int = 3, owns: Bool = true, _ passes: [MidgarPass] = [], borrowedUntil: Date? = nil) -> MidgarPassStanding {
    MidgarPassStanding(days: 30, count: 3, left: left, owns: owns, passes: passes, borrowedUntil: borrowedUntil)
}

private func pass(_ id: String, _ state: MidgarPass.State, choice: [String] = []) -> MidgarPass {
    MidgarPass(id: id, app: "flaccy", state: state, sentAt: testNow, choice: choice)
}

@Suite("Pass links")
struct PassLinkTests {
    @Test("a pass is read from its page's address and from the app's own scheme, with the giver's name")
    func reads() throws {
        for address in ["https://midgarcorp.cc/pass/flaccy/\(token)#Anna%20K", "https://midgarcorp.cc/pass/flaccy/\(token)/#Anna%20K", "flaccy://pass/\(token)#Anna%20K"] {
            let link = MidgarPassLink(try #require(URL(string: address)), slug: "flaccy")
            #expect(link?.token == token, "\(address)")
            #expect(link?.giver == "Anna K", "\(address)")
        }
        #expect(MidgarPassLink(try #require(URL(string: "flaccy://pass/\(token)")), slug: "flaccy")?.giver == nil)
    }

    @Test("another app's pass, another site and a token of the wrong shape are no passes", arguments: [
        "https://midgarcorp.cc/pass/helia/\(token)", "https://example.com/pass/flaccy/\(token)", "http://midgarcorp.cc/pass/flaccy/\(token)",
        "https://midgarcorp.cc/pass/flaccy/short", "https://midgarcorp.cc/pass/flaccy/\(token.dropLast())!", "flaccy://album/\(token)", "https://midgarcorp.cc/flaccy/"
    ])
    func refuses(_ address: String) throws {
        #expect(MidgarPassLink(try #require(URL(string: address)), slug: "flaccy") == nil)
    }

    @Test("a name survives the way there and back, whatever is in it", arguments: ["Anna", "Åsa Öberg", "李雷", "Mum & Dad #1", "a/b?c=d", "🙂"])
    func namesReturn(_ name: String) throws {
        let link = try #require(URL(string: "https://midgarcorp.cc/pass/flaccy/\(token)"))
        #expect(MidgarPassLink(MidgarPassLink.signed(link, by: name), slug: "flaccy")?.giver == name)
    }

    @Test("a name is one line of at most forty letters, and an empty one is none")
    func namesAreShort() {
        #expect(MidgarPassLink.name("  Anna \n K ") == "Anna K")
        #expect(MidgarPassLink.name(" \n ") == nil)
        #expect(MidgarPassLink.name(String(repeating: "a", count: 90))?.count == 40)
    }
}

@Suite("Passes")
@MainActor
struct PassesTests {
    @Test("a person who owns nothing is never asked about, and neither is an app that lends nothing")
    func asksOnlyOwners() async {
        let phone = Phone(stranger)
        await phone.passes().refresh(force: true)
        let quiet = Phone()
        quiet.terms = nil
        await quiet.passes().refresh(force: true)
        #expect(phone.desk.asked.isEmpty && quiet.desk.asked.isEmpty)
    }

    @Test("an owner has their passes, asked for once in fifteen minutes")
    func owners() async {
        let phone = Phone()
        phone.desk.say(standing())
        let passes = phone.passes()
        await passes.refresh()
        await passes.refresh()
        #expect(passes.standing.left == 3 && passes.standing.isWorthShowing)
        #expect(phone.desk.asked == ["standing"])
        phone.world.pass(16 * 60)
        await passes.refresh()
        #expect(phone.desk.asked.count == 2)
    }

    @Test("who a pass is for and its link stay on the phone over a restart, until a friend opens it")
    func labelsStay() async throws {
        let phone = Phone()
        phone.desk.say(standing())
        let passes = phone.passes()
        await passes.refresh()
        let sent = try await passes.lend(for: " Sam ", signedBy: "Anna")
        #expect(sent.label == "Sam" && sent.link?.absoluteString == "https://midgarcorp.cc/pass/flaccy/\(token)#Anna")
        #expect(passes.standing.left == 2)

        phone.desk.say(standing(left: 2, [pass("pass-new", .sent)]))
        let later = phone.passes()
        await later.refresh()
        #expect(later.standing.passes.first?.label == "Sam" && later.standing.passes.first?.link == sent.link && later.signature == "Anna")

        phone.desk.say(standing(left: 2, [pass("pass-new", .used)]))
        await later.refresh(force: true)
        #expect(later.standing.passes.first?.label == "Sam" && later.standing.passes.first?.link == nil)
        #expect(await phone.counted([.sent]))
    }

    @Test("the last standing is there before the network answers, and after it fails")
    func remembersTheStanding() async {
        let phone = Phone()
        phone.desk.say(standing(left: 1, [pass("pass-1", .bought)]))
        await phone.passes().refresh()
        phone.desk.refuse(.offline)
        let later = phone.passes()
        await later.refresh()
        #expect(later.standing.kept == 1 && later.standing.left == 1)
    }

    @Test("a pass taken back can be given again, and one a friend opened meanwhile is looked at anew")
    func takingBack() async throws {
        let phone = Phone()
        phone.desk.say(standing(left: 2, [pass("pass-1", .sent)]))
        let passes = phone.passes()
        await passes.refresh()
        try await passes.takeBack("pass-1")
        #expect(passes.standing.left == 3 && passes.standing.passes.first?.state == .returned)

        phone.desk.refuse(.alreadyUsed)
        await #expect(throws: MidgarPassProblem.alreadyUsed) { try await passes.takeBack("pass-1") }
        #expect(phone.desk.asked.suffix(2) == ["takeBack pass-1", "standing"])
    }

    @Test("an app picked for a friend is asked of the store at once, and counted")
    func picking() async throws {
        let phone = Phone()
        phone.desk.say(standing(left: 0, [pass("pass-1", .ready, choice: ["helia"])]))
        let passes = phone.passes()
        await passes.refresh()
        #expect(passes.standing.ready.map(\.choice) == [["helia"]])
        try await passes.pick("helia", for: "pass-1")
        #expect(passes.standing.ready.isEmpty && passes.standing.passes.first?.reward == "helia" && phone.storeRefreshes == 1)
        #expect(await phone.counted([.ready, .picked]))
    }

    @Test("a reward that was earned can still be picked after passes were switched off")
    func rewardsOutlastTheSwitch() async {
        let phone = Phone()
        phone.desk.say(standing(left: 2, [pass("pass-1", .bought)]))
        let passes = phone.passes()
        await passes.refresh()
        phone.terms = nil
        phone.desk.say(MidgarPassStanding(owns: true, passes: [pass("pass-1", .ready, choice: ["helia"])]))
        await passes.refresh(force: true)
        #expect(passes.standing.ready.count == 1 && passes.standing.isWorthShowing && !passes.isOn)
    }

    @Test("an invitation waits over a restart, tells its days, and opens the app when it is accepted")
    func accepting() async throws {
        let phone = Phone(stranger)
        #expect(phone.passes().receive(URL(string: "https://midgarcorp.cc/pass/flaccy/\(token)#Anna")!))
        let passes = phone.passes()
        #expect(passes.invitation == MidgarPassInvitation(token: token, giver: "Anna"))
        try await passes.readInvitation()
        #expect(passes.invitation?.days == 30)
        phone.desk.say(standing(left: 0, owns: false, borrowedUntil: testNow.addingTimeInterval(30 * 86_400)))
        try await passes.accept()
        #expect(passes.invitation == nil && phone.storeRefreshes == 1 && passes.standing.borrowedUntil != nil)
        #expect(phone.passes().invitation == nil)
        #expect(await phone.counted([.claimed]))
    }

    @Test("a pass that can never work is put away; one that may work in a minute stays", arguments: MidgarPassProblem.allCases)
    func problems(_ problem: MidgarPassProblem) async {
        let phone = Phone(stranger)
        let passes = phone.passes()
        passes.receive(URL(string: "flaccy://pass/\(token)")!)
        phone.desk.refuse(problem)
        await #expect(throws: problem) { try await passes.accept() }
        #expect((passes.invitation == nil) == [.alreadyUsed, .gone, .own, .otherApp, .alreadyHad].contains(problem))
    }

    @Test("a month that ended is counted, and so is the friend who then buys and has passes of their own")
    func friendBuys() async throws {
        let phone = Phone(stranger)
        let passes = phone.passes()
        passes.receive(URL(string: "flaccy://pass/\(token)")!)
        phone.desk.say(standing(left: 0, owns: false, borrowedUntil: testNow.addingTimeInterval(30 * 86_400)))
        try await passes.accept()
        phone.world.pass(31 * 86_400)
        phone.desk.say(standing(left: 0, owns: false))
        await passes.refresh(force: true)
        #expect(await phone.counted([.used]))

        phone.desk.say(standing())
        phone.world.shop.say(.bought(productID: Goods.regular))
        #expect(await eventually { passes.standing.left == 3 })
        #expect(await phone.counted([.bought]))
    }
}

@Suite("Pass routes")
struct PassRouteTests {
    private final class Till: MidgarPassesShop, @unchecked Sendable {
        let http: MidgarHTTPClient
        let sandbox: Bool

        init(host: String, sandbox: Bool = false) {
            let session = URLSessionConfiguration.ephemeral
            session.protocolClasses = [OffersStub.self]
            http = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(
                baseURL: URL(string: "https://\(host)")!, appID: "flaccy", session: URLSession(configuration: session), userAgent: "Test", testInstall: { false }
            ))
            self.sandbox = sandbox
        }

        func passHTTP() async -> MidgarHTTPClient { http }
        func isSandbox() async -> Bool { sandbox }
        func refresh() async {}
        func offerPerson() async -> MidgarOfferPerson { owner }
        func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? { nil }
        func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { AsyncStream { $0.finish() } }
    }

    private let host = "p\(UUID().uuidString.lowercased().prefix(8)).offers-stub.test"

    @Test("what the service says of a round is read whole, and a state from a later version is left out")
    func readsTheStanding() async throws {
        OffersStub.answers.set("\(host)/v1/offers/passes") { request in
            guard request.url?.query == "environment=Sandbox" else { return (400, "{}") }
            return (200, """
            {"terms":{"days":30,"count":3,"hold":14},"owns":true,"left":1,"borrowed":null,"passes":[
              {"id":"pass-a","app":"flaccy","state":"ready","sentAt":1798279200000,"claimedAt":1798279260000,"endsAt":1800871260000,"boughtAt":1798280000000,"readyAt":1799489600000,"reward":null,"choice":["helia","solar-beam"],"again":false},
              {"id":"pass-b","app":"flaccy","state":"framed","sentAt":1798279200000,"claimedAt":null,"endsAt":null,"boughtAt":null,"readyAt":null,"reward":null,"choice":[],"again":false}]}
            """)
        }
        let standing = try await MidgarPassesClient(slug: "flaccy", shop: Till(host: host, sandbox: true)).standing()
        #expect(standing.days == 30 && standing.count == 3 && standing.left == 1 && standing.owns)
        #expect(standing.passes.map(\.id) == ["pass-a"])
        #expect(standing.ready.first?.choice == ["helia", "solar-beam"] && standing.passes[0].sentAt == testNow)
    }

    @Test("a refusal is told by its code", arguments: [
        (409, "none_left", MidgarPassProblem.noneLeft), (403, "not_yours", .notYours), (409, "not_lending", .notLending), (500, "internal", .trouble), (404, "not_found", .trouble)
    ])
    func refusals(_ status: Int, _ code: String, _ problem: MidgarPassProblem) async {
        OffersStub.answers.set("\(host)/v1/offers/passes") { _ in (status, "{\"error\":{\"code\":\"\(code)\",\"message\":\"m\"}}") }
        await #expect(throws: problem) { _ = try await MidgarPassesClient(slug: "flaccy", shop: Till(host: host)).lend() }
    }

    @Test("a link is good only for this app and while it is open", arguments: [
        ("flaccy", "open", nil), ("helia", "open", MidgarPassProblem.otherApp), ("flaccy", "used", .alreadyUsed), ("flaccy", "gone", .gone)
    ])
    func peeks(_ app: String, _ state: String, _ problem: MidgarPassProblem?) async throws {
        OffersStub.answers.set("\(host)/v1/offers/pass/\(token)") { _ in (200, "{\"app\":\"\(app)\",\"name\":\"X\",\"days\":30,\"state\":\"\(state)\"}") }
        let client = MidgarPassesClient(slug: "flaccy", shop: Till(host: host))
        if let problem {
            await #expect(throws: problem) { _ = try await client.days(of: token) }
        } else {
            #expect(try await client.days(of: token) == 30)
        }
    }
}
