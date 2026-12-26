import Foundation
import Testing
@testable import MidgarOffers

@Suite struct ResolverTests {
    private func verdict(_ campaign: MidgarCampaign, _ resolver: MidgarOffersResolver = resolver()) -> MidgarOfferVerdict? {
        resolver.resolve([campaign]).verdicts[campaign.id]
    }

    @Test func anOfferForMeHasEveryPlaceItAskedForAndItsBlanksFilled() throws {
        let resolution = resolver().resolve([try campaign()])
        #expect(Set(resolution.shown.keys) == [.crown, .ribbon, .paywall, .store])
        #expect(resolution.verdicts == ["winter": .fits])
        let offer = try #require(resolution.shown[.paywall])
        #expect(offer.title == "Flaccy for €2")
        #expect(offer.body == "It was €3.")
        #expect(offer.detail == nil)
    }

    /// Everyone who could stand in front of a phone, against every campaign that sells the thing they may have.
    @Test func nobodyWhoMayHavePaidEverMeetsAPrice() throws {
        let campaigns = try [
            campaign(), campaign("subscribers", who(["tiers": ["subscriber"]])), campaign("owners", who(["tiers": ["owner"]])),
            campaign("everyone", who(["tiers": ["free", "trial", "lapsed", "subscriber", "owner"]]))
        ]
        var met = 0
        for tier in MidgarOfferTier.allCases {
            for isKnown in [true, false] {
                for owns in [Set<String>(), ["pro"], ["other"]] {
                    for rents in [Set<String>(), ["pro"]] {
                        for heard in [nil, testNow.addingTimeInterval(-4 * 86_400), testNow.addingTimeInterval(-60)] {
                            for isFirstRun in [true, false] {
                                let person = MidgarOfferPerson(tier: tier, isKnown: isKnown, owns: owns, rents: rents, country: "FI")
                                let memory = memoryInTouch { $0.heardAt = heard }
                                let resolution = resolver(person, memory: memory, isFirstRun: isFirstRun).resolve(campaigns)
                                let isSure = isKnown && heard == testNow.addingTimeInterval(-60)
                                for (place, offer) in resolution.shown {
                                    met += 1
                                    #expect(isSure)
                                    #expect(!owns.contains("pro"))
                                    #expect(!rents.contains("pro") || offer.campaign.audience.tiers.contains(.subscriber))
                                    #expect(place == .paywall || place == .store || !(tier == .subscriber || tier == .owner))
                                    #expect(place == .paywall || place == .store || !isFirstRun)
                                }
                                if owns.contains("pro") {
                                    #expect(resolution.verdicts.values.allSatisfy { $0 == .held(.owned) })
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(met > 0)
    }

    @Test(arguments: [
        (Goods.prices.filter { $0.key != Goods.shelf }, MidgarOfferVerdict.held(.noProduct)),
        (Goods.prices.filter { $0.key != Goods.regular }, .held(.noProduct)),
        ([Goods.shelf: Goods.quote(Goods.shelf, 3), Goods.regular: Goods.quote(Goods.regular, 3)], .held(.notCheaper)),
        ([Goods.shelf: Goods.quote(Goods.shelf, 4), Goods.regular: Goods.quote(Goods.regular, 3)], .held(.notCheaper)),
        ([Goods.shelf: Goods.quote(Goods.shelf, 2, currency: "USD"), Goods.regular: Goods.quote(Goods.regular, 3)], .held(.notCheaper))
    ])
    func onlyTheAppStoreMakesItAnOffer(quotes: [String: MidgarOfferQuote], expected: MidgarOfferVerdict) throws {
        #expect(verdict(try campaign(), resolver(quotes: quotes)) == expected)
    }

    @Test func anAppStoreThatCannotBeAskedIsWaitedFor() throws {
        #expect(verdict(try campaign(), resolver(quotes: nil)) == .waiting)
        #expect(verdict(try campaign("link", ["deal": ["kind": "link", "url": "https://midgarcorp.cc/x"], "words": ["en": ["title": "a", "body": "b", "action": "c"]]]), resolver(quotes: nil)) == .fits)
    }

    @Test func theAudienceIsWhoTheCampaignNames() throws {
        let owner = MidgarOfferPerson(tier: .free, isKnown: true, ownedApps: ["embr"], country: "FI")
        let cases: [([String: Any], MidgarOfferPerson?, MidgarOfferVerdict)] = [
            (["countries": ["FI", "SE"]], nil, .fits),
            (["countries": ["US"]], nil, .held(.country)),
            (["countries": ["US"]], MidgarOfferPerson(tier: .free, isKnown: true), .held(.notSure)),
            (["tiers": ["trial"]], nil, .held(.audience)),
            (["platforms": ["macos"]], nil, .held(.audience)),
            (["platforms": ["ios"]], nil, .fits),
            (["languages": ["fi"]], nil, .held(.audience)),
            (["installedBefore": "2026-12-01"], nil, .fits),
            (["installedBefore": "2026-11-16"], nil, .held(.audience)),
            (["ownsAny": ["embr"]], nil, .held(.signedOut)),
            (["ownsNone": ["embr"]], nil, .held(.signedOut)),
            (["ownsAny": ["embr", "helia"]], owner, .fits),
            (["ownsAny": ["helia"]], owner, .held(.audience)),
            (["ownsNone": ["embr"]], owner, .held(.audience)),
            (["ownsNone": ["helia"]], owner, .fits)
        ]
        for (audience, person, expected) in cases {
            let resolver = person.map { resolver($0) } ?? resolver()
            #expect(verdict(try campaign("winter", who(audience)), resolver) == expected, "\(audience)")
        }
    }

    @Test func aQuestionThisVersionDoesNotKnowKeepsTheOfferHidden() throws {
        #expect(verdict(try campaign("winter", who(["mood": "good"]))) == .held(.oldVersion))
        #expect(verdict(try campaign("winter", who(["tiers": ["free", "royalty"]]))) == .held(.oldVersion))
        #expect(verdict(try campaign("winter", ["deal": ["kind": "swap", "for": "tea"]])) == .held(.oldVersion))
        #expect(verdict(try campaign("winter", ["minVersion": "2.10.0"])) == .held(.oldVersion))
        #expect(verdict(try campaign("winter", ["minVersion": "2.7"])) == .fits)
        #expect(verdict(try campaign("winter", ["where": ["dream"]])) == .held(.oldVersion))
    }

    @Test func theLastDayIsTheWholeDayWhereThePersonIs() throws {
        #expect(verdict(try campaign("winter", ["until": testDay])) == .fits)
        #expect(verdict(try campaign("winter", ["until": "2026-12-25"])) == .over)
        let words = ["words": ["en": ["title": "Until {until}", "body": "b", "action": "c"]], "until": "2026-12-31"] as [String: Any]
        #expect(resolver().resolve([try campaign("winter", words)]).shown[.store]?.title == "Until December 31")
    }

    @Test func theLowerNumberGetsThePlaceAndTheOtherWhatIsLeft() throws {
        let first = try campaign("first", ["order": 1, "where": ["ribbon"]])
        let second = try campaign("second", ["order": 2, "where": ["ribbon", "store"]])
        let third = try campaign("third", ["order": 3, "where": ["ribbon"]])
        let resolution = resolver().resolve([third, second, first])
        #expect(resolution.shown.mapValues(\.id) == [.ribbon: "first", .store: "second"])
        #expect(resolution.verdicts == ["first": .fits, "second": .fits, "third": .held(.outranked)])
        #expect(resolution.standing.count == 3)
    }

    @Test func aShelfHasRoomForEveryOffer() throws {
        let campaigns = try [campaign("third", ["order": 3, "where": ["store"]]), campaign("first", ["order": 1]), campaign("second", ["order": 2, "where": ["store", "paywall"]])]
        let resolution = resolver().resolve(campaigns)
        #expect(resolution.stock.map(\.id) == ["first", "second", "third"])
        #expect(resolution.verdicts.values.allSatisfy { $0 == .fits })
        #expect(resolution.places(of: campaigns[2]) == [.store] && resolution.places(of: campaigns[1]).count == 4)
        #expect(resolver(MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"])).resolve(campaigns).stock.isEmpty)
    }

    /// The store of one app about a price in another: said to whoever earned it, and to nobody the other app would turn away or of whom it is not known.
    @Test func aPriceElsewhereIsToldToWhoeverEarnedIt() throws {
        func told(_ who: [String: Any] = [:], until: String? = nil) throws -> MidgarElsewhere {
            let json: [String: Any] = ["app": "embr", "campaign": "owners", "until": until ?? NSNull(), "who": ["ownsAny": ["flaccy", "helia"], "ownsNone": ["psywave"]].merging(who) { $1 }]
            return try JSONDecoder().decode(MidgarElsewhere.self, from: JSONSerialization.data(withJSONObject: json))
        }
        func person(_ apps: Set<String>?, isKnown: Bool = true, country: String? = "FI") -> MidgarOfferPerson {
            MidgarOfferPerson(tier: .owner, isKnown: isKnown, owns: ["pro"], ownedApps: apps, country: country)
        }
        func prices(_ price: MidgarElsewhere, _ person: MidgarOfferPerson, _ memory: MidgarOffersMemory = memoryInTouch()) -> [MidgarOwnerPrice] {
            resolver(person, memory: memory).resolve([], elsewhere: [price, price]).elsewhere
        }
        let price = try told()
        #expect(prices(price, person(["flaccy", "helia", "pay-day"])) == [MidgarOwnerPrice(app: "embr", because: ["flaccy", "helia"])])
        #expect(prices(try told(["countries": ["FI"], "languages": ["en"], "platforms": ["ios"]], until: testDay), person(["flaccy"])).count == 1)
        for stranger in [person(nil), person([]), person(["pay-day"]), person(["flaccy", "embr"]), person(["flaccy", "psywave"]), person(["flaccy"], isKnown: false)] {
            #expect(prices(price, stranger).isEmpty)
        }
        #expect(prices(price, person(["flaccy"]), memoryInTouch { $0.heardAt = testNow.addingTimeInterval(-4 * 86_400) }).isEmpty)
        for (who, until) in [(["countries": ["US"]], nil), (["languages": ["fi"]], nil), (["platforms": ["macos"]], nil), (["mood": "good"], nil), ([:], "2026-12-25")] as [([String: Any], String?)] {
            #expect(prices(try told(who, until: until), person(["flaccy"])).isEmpty, "\(who)")
        }
        #expect(prices(try told(["countries": ["FI"]]), person(["flaccy"], country: nil)).isEmpty)
    }

    @Test func aHeldOfferLeavesItsPlaceToTheNext() throws {
        let first = try campaign("first", ["order": 1].merging(who(["countries": ["US"]])) { $1 })
        #expect(resolver().resolve([first, try campaign("second")]).shown[.ribbon]?.id == "second")
    }

    @Test func aFirstRunHidesTheRibbonAndTheCrownAndNeverThePrice() throws {
        #expect(Set(resolver(isFirstRun: true).resolve([try campaign()]).shown.keys) == [.paywall, .store])
        #expect(verdict(try campaign("winter", ["where": ["ribbon"]]), resolver(isFirstRun: true)) == .held(.newHere))
    }

    @Test func theRibbonKeepsItsPace() throws {
        let ribbon = try campaign("winter", ["where": ["ribbon"], "pace": ["perDay": 2, "inAll": 3]])
        func after(_ days: [String], over: Bool = false) -> MidgarOfferVerdict? {
            verdict(ribbon, resolver(memory: memoryInTouch { $0.note("winter", at: testNow) { $0.ribbonDays = days; $0.isRibbonOver = over } }))
        }
        #expect(after([]) == .fits)
        #expect(after([testDay]) == .fits)
        #expect(after([testDay, testDay]) == .held(.noMoment))
        #expect(after(["2026-12-24", "2026-12-25"]) == .fits)
        #expect(after(["2026-12-23", "2026-12-24", "2026-12-25"]) == .held(.noMoment))
        #expect(after([], over: true) == .held(.noMoment))
        #expect(verdict(ribbon, resolver(hadRibbon: true)) == .held(.noMoment))
    }

    @Test func someoneAskedAsTheOwnerOfAnotherAppHearsOfItOnce() throws {
        let person = MidgarOfferPerson(tier: .free, isKnown: true, ownedApps: ["embr"], country: "FI")
        let crossing = try campaign("winter", who(["ownsAny": ["embr"]]).merging(["where": ["ribbon"]]) { $1 })
        let memory = memoryInTouch { $0.note("winter", at: testNow) { $0.ribbonDays = ["2026-12-01"] } }
        #expect(verdict(crossing, resolver(person)) == .fits)
        #expect(verdict(crossing, resolver(person, memory: memory)) == .held(.noMoment))
    }

    @Test func wordsComeInMyLanguageElseInEnglishElseNotAtAll() throws {
        func title(_ language: String, _ words: [String: String]) throws -> String? {
            var device = testDevice
            device.languages = [language, "sv"]
            let all = words.mapValues { ["title": $0, "body": "b", "action": "c"] }
            return resolver(device: device).resolve([try campaign("winter", ["words": all])]).shown[.store]?.title
        }
        #expect(try title("pt-BR", ["en": "Hi", "pt-BR": "Oi", "pt": "Olá"]) == "Oi")
        #expect(try title("pt-PT", ["en": "Hi", "pt-BR": "Oi", "pt": "Olá"]) == "Olá")
        #expect(try title("fi", ["en": "Hi", "sv": "Hej"]) == "Hi")
        #expect(try title("fi", ["sv": "Hej"]) == nil)
        #expect(try title("en", ["en": "Now {mystery}"]) == nil)
    }

    @Test func aShareTakesAboutThatManyAndAlwaysTheSame() throws {
        let half = try campaign("half", who(["share": 0.3]))
        func isIn(_ seed: Int) -> Bool {
            verdict(half, resolver(memory: memoryInTouch { $0.seed = "install-\(seed)" })) == .fits
        }
        let picked = (0..<4000).filter(isIn)
        #expect((1080...1320).contains(picked.count), "\(picked.count) of 4000")
        #expect(picked.allSatisfy(isIn))
    }

    @Test(arguments: [MidgarOfferTier.owner, .subscriber])
    func whoeverPaidForSomethingElsePaysNoMoreThanAnyoneAndIsNotSpokenTo(tier: MidgarOfferTier) throws {
        let person = MidgarOfferPerson(tier: tier, isKnown: true, owns: tier == .owner ? ["badge"] : [], rents: tier == .subscriber ? ["badge"] : [], country: "FI")
        #expect(Set(resolver(person).resolve([try campaign()]).shown.keys) == [.paywall, .store])
        let newcomers = try campaign("lapsed", who(["tiers": ["lapsed"]]))
        #expect(verdict(newcomers, resolver(person)) == .held(.audience))
    }

    @Test func aGiftIsForWhoeverTheCampaignNamesEvenOwners() throws {
        let gift = try campaign("gift", who(["tiers": ["owner"]]).merging(["deal": ["kind": "gift", "product": Goods.gift], "where": ["store", "ribbon"], "words": ["en": ["title": "A gift for {price}", "body": "b", "action": "c"]]]) { $1 })
        let owner = MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI")
        #expect(resolver(owner).resolve([gift]).shown.keys.map(\.rawValue) == ["store"])
    }
}

@Suite struct ShelfTests {
    @Test(arguments: [
        ("cc.midgarcorp.flaccy.shelf.pro.winter", "pro"),
        ("cc.midgarcorp.flaccy.shelf.pro.plus.winter_26", "pro.plus"),
        ("cc.midgarcorp.flaccy.pro.lifetime", nil),
        ("cc.midgarcorp.flaccy.shelf.pro", nil),
        ("cc.midgarcorp.flaccy.shelf.pro.", nil),
        ("cc.midgarcorp.flaccy.shelf..winter", nil),
        ("cc.midgarcorp.flaccy.shelf.Pro.winter", nil),
        (".shelf.pro.winter", nil)
    ])
    func aShelfSaysItselfWhatItUnlocks(product: String, entitlement: String?) {
        #expect(MidgarShelf.entitlement(of: product) == entitlement)
    }

    @Test(arguments: [
        ("cc.midgarcorp.flaccy.gift.pro", "pro"), ("cc.midgarcorp.flaccy.gift.pro.plus", "pro.plus"),
        ("cc.midgarcorp.flaccy.gift.", nil), ("cc.midgarcorp.flaccy.gift.pro.", nil), ("cc.midgarcorp.flaccy.pro", nil)
    ])
    func aGiftSaysWhatItUnlocksForAFriend(product: String, entitlement: String?) {
        #expect(MidgarShelf.gift(of: product) == entitlement)
        #expect(MidgarShelf.entitlement(of: product) == nil)
    }
}
