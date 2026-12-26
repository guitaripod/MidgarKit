import Foundation
import MidgarCore
import Testing
@testable import MidgarOffers

private let token = "AbCdEfGhIjKlMnOpQrStUv"
private let owner = MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"])
private let subscriber = MidgarOfferPerson(tier: .subscriber, isKnown: true, rents: ["pro"])
private let stranger = MidgarOfferPerson(tier: .free, isKnown: true)
private let product = "com.midgarcorp.flaccy.gift.pro"

/// The service as a test wants it: a payment turns into a gift after so many looks.
private final class Desk: MidgarGiftsService, @unchecked Sendable {
    private let lock = NSLock()
    private var state = MidgarGiftStanding()
    private var hidden: [MidgarGift] = []
    private var looksToGo = 0
    private var refusal: MidgarGiftProblem?
    private var log: [String] = []

    var asked: [String] { lock.withLock { log } }

    func has(_ standing: MidgarGiftStanding) { lock.withLock { state = standing } }
    func refuse(_ problem: MidgarGiftProblem?) { lock.withLock { refusal = problem } }

    /// The ledger hears of the payment, and the service shows its gift from the `looks`th look on.
    func hear(of number: String, after looks: Int) {
        lock.withLock {
            hidden = [MidgarGift(id: "gift-\(number)", entitlement: "pro", state: .waiting, madeAt: testNow, link: URL(string: "https://midgarcorp.cc/gift/flaccy/\(token)"))]
            looksToGo = looks
        }
    }

    private func note(_ line: String) throws(MidgarGiftProblem) {
        let refusal = lock.withLock {
            log.append(line)
            return self.refusal
        }
        if let refusal { throw refusal }
    }

    func standing() async throws(MidgarGiftProblem) -> MidgarGiftStanding {
        try note("standing")
        return lock.withLock {
            looksToGo -= 1
            if looksToGo <= 0 {
                state.given = hidden + state.given
                hidden = []
            }
            return state
        }
    }

    func entitlement(of token: String) async throws(MidgarGiftProblem) -> String {
        try note("peek \(token)")
        return "pro"
    }

    func claim(_ token: String) async throws(MidgarGiftProblem) -> String {
        try note("claim \(token)")
        lock.withLock { state.received = [MidgarGiftReceived(entitlement: "pro", at: testNow)] }
        return "pro"
    }
}

/// One phone that gives or is given the app.
@MainActor
private final class Phone {
    let desk = Desk()
    let world: World
    var payment = MidgarGiftPayment.paid(transactionID: "2000000001")
    private(set) var paidFor: [String] = []
    private(set) var storeRefreshes = 0

    init(_ person: MidgarOfferPerson = owner) {
        world = World(shop: FakeShop(person))
        world.settle()
    }

    func gifts() -> MidgarGifts {
        var around = MidgarOffers.Surroundings()
        around.now = { [world] in world.now }
        around.sleep = { _ in }
        around.directory = world.directory
        around.logger = { _ in }
        return MidgarGifts(slug: "flaccy", service: desk, shop: world.shop, pay: { [weak self] in await self?.pay($0) ?? .failed }, refreshShop: { [weak self] in await self?.refreshed() }, surroundings: around)
    }

    private func pay(_ product: String) -> MidgarGiftPayment {
        paidFor.append(product)
        return payment
    }

    private func refreshed() { storeRefreshes += 1 }
}

private func link(_ name: String = "#Anna") throws -> URL {
    try #require(URL(string: "https://midgarcorp.cc/gift/flaccy/\(token)\(name)"))
}

@MainActor
private func problem(_ job: @MainActor () async throws(MidgarGiftProblem) -> Void) async -> MidgarGiftProblem? {
    do throws(MidgarGiftProblem) {
        try await job()
        return nil
    } catch {
        return error
    }
}

@Suite("Gifts")
@MainActor
struct GiftsTests {
    @Test("a gift's link is no pass, and a pass's is no gift")
    func linksDiffer() throws {
        for address in ["https://midgarcorp.cc/gift/flaccy/\(token)#Anna", "flaccy://gift/\(token)#Anna"] {
            let url = try #require(URL(string: address))
            #expect(MidgarPassLink(url, slug: "flaccy", kind: .gift)?.giver == "Anna")
            #expect(MidgarPassLink(url, slug: "flaccy") == nil)
            #expect(MidgarPassLink(url, slug: "helia", kind: .gift) == nil || address.hasPrefix("flaccy"))
        }
    }

    @Test("only someone it can concern is asked about, and not twice in a quarter of an hour")
    func asksSparingly() async {
        let nobody = Phone(stranger)
        await nobody.gifts().refresh(force: true)
        #expect(nobody.desk.asked.isEmpty)
        for person in [owner, subscriber] {
            let phone = Phone(person)
            let gifts = phone.gifts()
            await gifts.refresh()
            await gifts.refresh()
            #expect(phone.desk.asked == ["standing"])
        }
    }

    @Test("a payment becomes a signed link once the ledger knows of it", arguments: [1, 3])
    func gives(after looks: Int) async throws {
        let phone = Phone()
        phone.desk.hear(of: "2000000001", after: looks)
        let gifts = phone.gifts()
        let gift = try await gifts.give(product, for: "  Sam ", signedBy: "Anna")
        #expect(phone.paidFor == [product])
        #expect(gift.label == "Sam")
        #expect(gift.link?.absoluteString == "https://midgarcorp.cc/gift/flaccy/\(token)#Anna")
        #expect(phone.desk.asked.count == looks)
        #expect(gifts.standing.waiting == 1)
    }

    @Test("a gift whose link is late keeps its name, and shows up by itself, on the next launch too")
    func isLate() async throws {
        let phone = Phone(stranger)
        let said = await problem { () async throws(MidgarGiftProblem) in _ = try await phone.gifts().give(product, for: "Sam", signedBy: nil) }
        #expect(said == .isOnItsWay)
        phone.desk.hear(of: "2000000001", after: 0)
        let next = phone.gifts()
        await next.refresh()
        #expect(next.standing.given.map(\.label) == ["Sam"])
        #expect(next.standing.given.first?.link?.fragment == nil)
    }

    @Test("a payment that did not go through says so and asks nothing", arguments: [
        (MidgarGiftPayment.cancelled, MidgarGiftProblem.cancelled), (.waiting, .waitsForApproval), (.failed, .trouble)
    ])
    func isNotPaid(_ payment: MidgarGiftPayment, _ expected: MidgarGiftProblem) async {
        let phone = Phone()
        phone.payment = payment
        let said = await problem { () async throws(MidgarGiftProblem) in _ = try await phone.gifts().give(product, for: nil, signedBy: nil) }
        #expect(said == expected)
        #expect(phone.desk.asked.isEmpty)
    }

    @Test("a friend opens a gift, has the app, and reads who gave it")
    func isGiven() async throws {
        let phone = Phone(stranger)
        let gifts = phone.gifts()
        #expect(gifts.receive(try link()))
        try await gifts.readInvitation()
        #expect(gifts.invitation == MidgarGiftInvitation(token: token, giver: "Anna"))
        try await gifts.accept()
        #expect(phone.desk.asked == ["peek \(token)", "claim \(token)", "standing"])
        #expect(phone.storeRefreshes == 1)
        #expect(gifts.invitation == nil)
        #expect(gifts.standing.received.map(\.giver) == ["Anna"])
        #expect(phone.gifts().standing.received.map(\.giver) == ["Anna"])
    }

    @Test("someone who pays by the month is told, and someone who owns it keeps the gift whole")
    func fitsThePerson() async throws {
        let monthly = Phone(subscriber).gifts()
        monthly.receive(try link())
        try await monthly.readInvitation()
        #expect(monthly.invitation?.isSubscribed == true)
        let goesOn = try await monthly.accept()
        #expect(goesOn)

        let phone = Phone(owner)
        let owning = phone.gifts()
        owning.receive(try link())
        let said = await problem { () async throws(MidgarGiftProblem) in try await owning.readInvitation() }
        #expect(said == .alreadyHad)
        #expect(owning.invitation == nil)
        #expect(phone.desk.asked == ["peek \(token)"])
    }

    @Test("a giver who taps their own link is told whose it is, and nobody opens it")
    func isTheirOwn() async throws {
        let phone = Phone(stranger)
        phone.desk.hear(of: "2000000001", after: 0)
        let gifts = phone.gifts()
        _ = try await gifts.give(product, for: nil, signedBy: "Anna")
        gifts.receive(try link())
        let said = await problem { () async throws(MidgarGiftProblem) in try await gifts.readInvitation() }
        #expect(said == .own)
        #expect(!phone.desk.asked.contains("peek \(token)"))
    }

    @Test("a friend who taps the link again reads that it is theirs")
    func isOpenedTwice() async throws {
        let phone = Phone(stranger)
        let gifts = phone.gifts()
        gifts.receive(try link())
        try await gifts.accept()
        phone.desk.refuse(.alreadyUsed)
        gifts.receive(try link())
        let said = await problem { () async throws(MidgarGiftProblem) in try await gifts.readInvitation() }
        #expect(said == .isTheirs)
        #expect(gifts.invitation == nil)
    }

    @Test("an invitation outlives the app, a lost network keeps it and a used one puts it away", arguments: [
        (MidgarGiftProblem.offline, true), (.trouble, true), (.alreadyUsed, false), (.gone, false), (.otherApp, false)
    ])
    func keepsTheInvitation(_ refusal: MidgarGiftProblem, _ stays: Bool) async throws {
        let phone = Phone(stranger)
        phone.gifts().receive(try link())
        let gifts = phone.gifts()
        #expect(gifts.invitation?.giver == "Anna")
        phone.desk.refuse(refusal)
        let said = await problem { () async throws(MidgarGiftProblem) in try await gifts.accept() }
        #expect(said == refusal)
        #expect((gifts.invitation != nil) == stays)
        #expect(phone.storeRefreshes == 0)
    }

    @Test("every refusal of the service has words of its own", arguments: [
        ("already_used", MidgarGiftProblem.alreadyUsed), ("no_gift", .gone), ("taken_back", .gone), ("own_gift", .own), ("other_app", .otherApp),
        ("other_environment", .otherApp), ("already_had", .alreadyHad), ("something_new", .trouble)
    ])
    func readsRefusals(_ code: String, _ expected: MidgarGiftProblem) {
        #expect(MidgarGiftProblem(.server(status: 409, code: code, message: "")) == expected)
    }
}

@Suite("Gift routes")
struct GiftRouteTests {
    private let host = "g\(UUID().uuidString.lowercased().prefix(8)).offers-stub.test"

    @Test("what was given and received is read whole, and a state from a later version is left out")
    func readsTheStanding() async throws {
        OffersStub.answers.set("\(host)/v1/offers/gifts") { request in
            guard request.url?.query == "environment=Sandbox" else { return (400, "{}") }
            return (200, """
            {"given":[
              {"id":"gift-1","app":"flaccy","entitlement":"pro","state":"waiting","madeAt":1798279200000,"openedAt":null,"link":"https://midgarcorp.cc/gift/flaccy/\(token)"},
              {"id":"gift-2","app":"flaccy","entitlement":"pro","state":"opened","madeAt":1798279200000,"openedAt":1798279260000,"link":null},
              {"id":"gift-3","app":"flaccy","entitlement":"pro","state":"framed","madeAt":1798279200000,"openedAt":null,"link":null}],
             "received":[{"entitlement":"pro","at":1798279200000}]}
            """)
        }
        let standing = try await MidgarGiftsClient(slug: "flaccy", shop: Till(host: host, sandbox: true)).standing()
        #expect(standing.given.map(\.id) == ["gift-1", "gift-2"])
        #expect(standing.waiting == 1 && standing.opened == 1)
        #expect(standing.given[0].madeAt == testNow && standing.given[1].openedAt == testNow.addingTimeInterval(60))
        #expect(standing.received == [MidgarGiftReceived(entitlement: "pro", at: testNow)])
    }

    @Test("a link is good only for this app and while it is open", arguments: [
        ("flaccy", "open", nil), ("helia", "open", MidgarGiftProblem.otherApp), ("flaccy", "used", .alreadyUsed), ("flaccy", "gone", .gone)
    ])
    func peeks(_ app: String, _ state: String, _ problem: MidgarGiftProblem?) async throws {
        OffersStub.answers.set("\(host)/v1/offers/gift/\(token)") { _ in (200, "{\"app\":\"\(app)\",\"name\":\"X\",\"entitlement\":\"pro\",\"state\":\"\(state)\"}") }
        let client = MidgarGiftsClient(slug: "flaccy", shop: Till(host: host))
        if let problem {
            await #expect(throws: problem) { _ = try await client.entitlement(of: token) }
        } else {
            #expect(try await client.entitlement(of: token) == "pro")
        }
    }

    @Test("a claim says what is theirs now")
    func claims() async throws {
        OffersStub.answers.set("\(host)/v1/offers/gifts/claim") { _ in (200, "{\"gift\":{\"entitlement\":\"pro\",\"at\":1798279200000}}") }
        #expect(try await MidgarGiftsClient(slug: "flaccy", shop: Till(host: host)).claim(token) == "pro")
    }
}
