import Foundation
import MidgarCore
@testable import MidgarOffers
import Testing
@testable import MidgarCommerce

/// An owner installs the app anew and opens it, two hundred times, while a campaign sells what they have for less. The App Store answers after a while, the ledger at once, late or never, and half of them bought under another Apple Account, so only the ledger knows. No price may ever be drawn for them, not for a moment.
@MainActor
@Suite struct OwnerColdStartTests {
    private static let shelf = "app.midgar.test.shelf.pro.winter"
    private static let campaign = """
        {"id":"winter","who":{"tiers":["free","lapsed"],"share":1},"until":null,"minVersion":null,"order":100,
         "deal":{"kind":"shelf","product":"\(shelf)","insteadOf":"\(Products.pro)"},"where":["crown","ribbon","paywall","store"],
         "look":{"tint":"#F59E0B","symbol":"sparkles","atmosphere":"aurora","art":[]},
         "words":{"en":{"title":"{app} for {price}","body":"It was {was}.","action":"Look","detail":""}},"pace":{"perDay":1,"inAll":3}}
        """

    private enum Network: CaseIterable { case quick, slow, cut }

    @Test func anOwnerNeverMeetsAPriceForWhatTheyHave() async {
        let starts = (0..<200).map { index in
            Task { await Self.coldStart(owns: true, boughtHere: index.isMultiple(of: 2), network: Network.allCases[index % 3], seed: UInt64(index)) }
        }
        for (index, start) in starts.enumerated() {
            #expect(await start.value == 0, "start \(index) drew a price")
        }
    }

    @Test func aStrangerMeetsItOnceTheLedgerSpoke() async {
        for network in Network.allCases {
            let drawn = await Self.coldStart(owns: false, boughtHere: false, network: network, seed: 7)
            #expect((drawn > 0) == (network != .cut), "\(network)")
        }
    }

    /// One first run, and how often a place had an offer to draw while the answers came in.
    private static func coldStart(owns: Bool, boughtHere: Bool, network: Network, seed: UInt64) async -> Int {
        var dice = Dice(state: seed &* 0x9E37_79B9_7F4A_7C15 | 1)
        let h = StoreHarness()
        let known = owns ? [FakeLedger.entry(app: "app-test", entitlement: "pro", productId: Products.pro, kind: "non_consumable")] : []
        h.storeKit.setCatalog([(shelf, 2), (Products.pro, 3)].map { StoreProduct(id: $0.0, displayName: "Pro", description: "", displayPrice: "€\($0.1)", price: Decimal($0.1), currencyCode: "EUR") })
        h.storeKit.answerAfter(.milliseconds(dice.roll(30)))
        if owns, boughtHere { h.storeKit.setCurrent([.verified(h.transaction(id: 1))]) }
        if network == .quick { h.ledger.serve(midgarId: FakeIdentity.first, known) }

        let offers = offers(from: h.store)
        let storeLeads = dice.roll(2) == 0
        if storeLeads { Task { await h.store.refresh() } }
        try? await Task.sleep(for: .milliseconds(dice.roll(10)))
        offers.start()
        if !storeLeads { Task { await h.store.refresh() } }

        var drawn = 0
        let returnsAt = 20 + dice.roll(60)
        for tick in 0..<120 {
            if tick == returnsAt, network == .slow {
                h.ledger.serve(midgarId: FakeIdentity.first, known)
                Task { await h.store.refresh() }
            }
            drawn += MidgarOfferPlace.allCases.count { offers.offer(at: $0) != nil }
            try? await Task.sleep(for: .milliseconds(1))
        }
        for _ in 0..<500 where network != .cut {
            if await h.store.offerPerson().isKnown { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        await offers.evaluate()
        drawn += MidgarOfferPlace.allCases.count { offers.offer(at: $0) != nil }
        offers.stop()
        return drawn
    }

    private static func offers(from store: MidgarStore) -> MidgarOffers {
        let host = "\(UUID().uuidString.lowercased())\(CommerceStubProtocol.hostSuffix)"
        let payload = Data(#"{"app":"app-test","version":1,"issuedAt":1,"campaigns":[\#(campaign)],"passes":null,"off":[]}"#.utf8).base64EncodedString()
        StubRoutes.shared.install({ _ in .json(200, #"{"offers":"\#(payload)"}"#) }, for: host)
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [CommerceStubProtocol.self]
        let http = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(baseURL: URL(string: "https://\(host)")!, appID: "app-test", session: URLSession(configuration: session), userAgent: "Test"))
        var around = MidgarOffers.Surroundings()
        around.device = { MidgarOfferDevice(languages: ["en"], platform: "ios", version: "2.7.0", installedAt: Date(), appName: "Test", locale: Locale(identifier: "en_US"), timeZone: .gmt) }
        around.signal = { _ in }
        around.isTestInstall = { false }
        around.open = { Data(base64Encoded: $0) ?? Data() }
        around.directory = FileManager.default.temporaryDirectory.appendingPathComponent("cold-\(UUID().uuidString)")
        around.suite = "cold-\(UUID().uuidString)"
        around.logger = { _ in }
        around.followsForeground = false
        return MidgarOffers(slug: "app-test", http: http, shop: store, surroundings: around)
    }
}

/// The same dice in every run of the tests, so a start that fails can be led again.
private struct Dice {
    var state: UInt64

    mutating func roll(_ sides: Int) -> Int {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Int(state % UInt64(sides))
    }
}
