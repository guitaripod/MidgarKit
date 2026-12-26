import Foundation
import MidgarCore
import Testing
@testable import MidgarOffers

@MainActor
@Suite struct OffersTests {
    private func ready(_ world: World) async -> MidgarOffers {
        let app = world.app()
        _ = await eventually { app.memory.heardAt != nil && !app.resolution.verdicts.isEmpty }
        return app
    }

    @Test func aPressReachesThePhoneAndEveryStepIsCountedOnce() async throws {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let offer = try #require(app.offer(at: .ribbon))

        app.didShow(offer, at: .ribbon)
        app.didShow(offer, at: .ribbon)
        #expect(app.offer(at: .ribbon) == nil)
        #expect(app.stands(offer))
        app.didOpen(offer, at: .ribbon)
        app.didShow(offer, at: .paywall)
        world.shop.say(.asked(productID: Goods.shelf))
        world.shop.say(.bought(productID: Goods.shelf))
        world.shop.become(MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI"))

        #expect(await eventually { !app.stands(offer) })
        let expected: [MidgarSignal] = [
            .offerStep(campaign: "winter", step: .reached), .offerStep(campaign: "winter", step: .fits), .offerStep(campaign: "winter", step: .seen),
            .offerStep(campaign: "winter", step: .opened), .offerStep(campaign: "winter", step: .pressed), .offerStep(campaign: "winter", step: .bought),
            .offerView(campaign: "winter", place: .ribbon), .offerView(campaign: "winter", place: .paywall), .offerOpen(campaign: "winter", place: .ribbon),
            .offerStory(place: .ribbon, showingsBefore: .two, since: .sameDay)
        ]
        #expect(await eventually { world.signals.count >= expected.count })
        #expect(world.signals.count == expected.count)
        for signal in expected {
            #expect(world.signals.contains(signal), "\(signal)")
        }
    }

    @Test func aStoppedCampaignLeavesTheScreen() async throws {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let offer = try #require(app.offer(at: .paywall))
        let changes = app.changes()
        world.serve([], version: 2)
        await app.refresh(force: true)
        #expect(!app.stands(offer))
        #expect(app.offer(at: .paywall) == nil)
        var heard = changes.makeAsyncIterator()
        #expect(await heard.next() != nil)
    }

    @Test func anOlderOrForeignDocumentChangesNothing() async {
        let world = World()
        world.serve([campaignJSON()], version: 5)
        let app = await ready(world)
        world.serve([], version: 4)
        await app.refresh(force: true)
        #expect(app.offer(at: .store) != nil)
        world.serve([], version: 9, app: "embr")
        await app.refresh(force: true)
        #expect(app.offer(at: .store) != nil)
    }

    @Test func anAppThatHearsNothingForThreeDaysOffersNothing() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        for status in [404, 503] {
            world.goSilent(status)
            world.pass(86_400)
            await app.refresh(force: true)
            #expect(app.offer(at: .store) != nil)
        }
        world.pass(86_400)
        await app.refresh(force: true)
        #expect(app.offer(at: .store) == nil)
        #expect(app.resolution.verdicts["winter"] == .held(.notSure))
        world.serve([campaignJSON()])
        await app.refresh(force: true)
        #expect(app.offer(at: .store) != nil)
    }

    @Test func whatHappenedIsRememberedAcrossRuns() async throws {
        let world = World()
        world.serve([campaignJSON("winter", ["pace": ["perDay": 3, "inAll": 2]])])
        let first = await ready(world)
        first.didShow(try #require(first.offer(at: .ribbon)), at: .ribbon)
        let notebook = MidgarOffersNotebook(directory: world.directory, slug: "flaccy")
        for _ in 0..<300 where await notebook.read().records["winter"]?.ribbonDays.count != 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        world.goSilent()
        let second = world.app()
        #expect(await eventually { second.offer(at: .ribbon) != nil })
        #expect(second.memory.runs == 2)
        second.didClose(try #require(second.offer(at: .ribbon)), at: .ribbon)
        #expect(second.offer(at: .ribbon) == nil)
        #expect(second.offer(at: .crown) != nil)
    }

    @Test func notKnowingWhoSomeoneIsCountsOnlyOnceTheStoreHadTime() async {
        let world = World(shop: FakeShop(MidgarOfferPerson(tier: .free, isKnown: false)))
        world.serve([campaignJSON()])
        let app = await ready(world)
        #expect(app.offer(at: .paywall) == nil)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!world.signals.contains(.offerHeld(campaign: "winter", reason: .notSure)))
        world.settle()
        #expect(await eventually { world.signals.contains(.offerHeld(campaign: "winter", reason: .notSure)) })
    }

    @Test func aPriceShownToSomeoneWhoHadItAllAlongIsCountedByItsOwnName() async throws {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        app.didShow(try #require(app.offer(at: .crown)), at: .crown)
        world.shop.become(MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI"))
        #expect(await eventually { world.signals.contains(.offerHeld(campaign: "winter", reason: .ownedLate)) })
    }

    @Test func buyingTheRegularProductAfterSeeingAnOfferIsNoAlarm() async throws {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        app.didShow(try #require(app.offer(at: .crown)), at: .crown)
        world.shop.say(.bought(productID: Goods.regular))
        world.shop.become(MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI"))
        #expect(await eventually { app.resolution.verdicts["winter"] == .held(.owned) })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!world.signals.contains { $0.name == "offer.held" })
        #expect(!world.signals.contains(.offerStep(campaign: "winter", step: .bought)))
    }

    @Test(arguments: [(["pro"], true, .owner), ([], true, .free), (nil, false, .free)] as [(Set<String>?, Bool, MidgarOfferTier)])
    func whoeverPaidBeforeTheAppHadAStoreIsAnOwner(verdict: Set<String>?, isKnown: Bool, tier: MidgarOfferTier) async {
        let person = await MidgarOffersWiderShop(store: FakeShop(), alsoOwns: { verdict }).offerPerson()
        #expect(person.isKnown == isKnown)
        #expect(person.tier == tier)
        #expect(person.owns == verdict ?? [])
        #expect((resolver(person).resolve([try! campaign()]).shown[.paywall] != nil) == (verdict == []))
    }

    @Test func aStoreThatIsNotSureStaysNotSure() async {
        let unsure = FakeShop(MidgarOfferPerson(tier: .free, isKnown: false))
        #expect(await MidgarOffersWiderShop(store: unsure, alsoOwns: { [] }).offerPerson().isKnown == false)
    }

    @Test func draftsShowOnlyOnATestInstallThatAskedAndAreNeverCounted() async throws {
        let world = World()
        world.serve([])
        world.serve([campaignJSON("secret", ["draft": true])], version: 7, path: "flaccy/test")
        let customer = world.app()
        await customer.showDrafts(true)
        #expect(customer.offer(at: .store) == nil)

        world.isTestInstall = true
        let tester = world.app()
        #expect(await eventually { tester.offer(at: .store)?.id == "secret" })
        tester.didShow(try #require(tester.offer(at: .store)), at: .store)
        await tester.showDrafts(false)
        #expect(tester.offer(at: .store) == nil)
        #expect(world.signals.isEmpty)
    }

    @Test func aDiscountOfTheAppsOwnCodeCanBeSwitchedOff() async {
        let world = World()
        world.serve([campaignJSON()], off: ["welcome-back"])
        let app = await ready(world)
        #expect(app.isOff("welcome-back"))
        #expect(!app.isOff("second-look"))
    }

    @Test func aNewInstallIsLeftAloneAndAnUpdatedOneIsNot() async {
        let world = World()
        world.serve([campaignJSON()])
        world.device.installedAt = world.now.addingTimeInterval(-300)
        let app = await ready(world)
        #expect(app.offer(at: .crown) == nil)
        #expect(app.offer(at: .paywall) != nil)

        let updated = World()
        updated.serve([campaignJSON()])
        #expect(await ready(updated).offer(at: .crown) != nil)
    }
}

@Suite struct ContractTests {
    private static let service = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("../../services/offers").standardized

    /// `services/offers/test/contract.test.ts` holds the same file to what the service really serves.
    @Test(.enabled(if: FileManager.default.fileExists(atPath: service.path)))
    func whatTheServiceServesIsWhatTheAppReads() throws {
        let data = try Data(contentsOf: Self.service.appendingPathComponent("test/served.json"))
        let document = try JSONDecoder().decode(MidgarOffersDocument.self, from: data)
        #expect(document.app == "flaccy")
        #expect(document.campaigns.map(\.id) == ["winter", "pass-it-on", "embr-friends"])
        #expect(document.campaigns.filter(\.isUnderstood).count == 3)
        #expect(document.passes == MidgarPassTerms(days: 30, count: 3, rewards: ["embr"], hold: 14))
        #expect(document.off == ["welcome-back"])
        let owners = MidgarCampaign.Audience(ownsAny: ["flaccy"], ownsNone: ["helia"], countries: ["FI"], languages: ["en"], platforms: ["ios"])
        #expect(document.elsewhere == [MidgarElsewhere(app: "embr", until: "2026-12-31", audience: owners, isUnderstood: true)])
        let winter = document.campaigns[0]
        #expect(winter.audience == .init(tiers: [.free, .trial], ownsAny: ["embr"], ownsNone: ["helia"], installedBefore: "2026-12-01", countries: ["FI"], languages: ["en", "fi"], platforms: ["ios"], share: 0.5))
        #expect(winter.places == [.ribbon, .paywall])
        #expect(winter.look.art.count == 1)
        #expect(winter.pace == .init(perDay: 2, inAll: 4))
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: service.path)))
    func theKeyInTheAppIsTheOneTheServiceSignsWith() throws {
        struct JWK: Decodable { let kid: String, x: String, y: String }
        let jwk = try JSONDecoder().decode(JWK.self, from: Data(contentsOf: Self.service.appendingPathComponent("keys/public.jwk")))
        #expect(MidgarOffersKeys.production == MidgarConfigKey(kid: jwk.kid, x: jwk.x, y: jwk.y))
    }

    @Test func storefrontsHaveTwoLetters() {
        #expect(MidgarStorefrontCountry.alpha2(ofStorefront: "FIN") == "FI")
        #expect(MidgarStorefrontCountry.alpha2(ofStorefront: "GBR") == "GB")
        #expect(MidgarStorefrontCountry.alpha2(ofStorefront: "XKS") == "XK")
        #expect(MidgarStorefrontCountry.alpha2(ofStorefront: "ZZZ") == nil)
    }
}
