import Foundation
@testable import MidgarOffers
import MidgarStage
import Testing
@testable import MidgarPortal

private let own = MidgarHeroColor(hex: 0x4F7BFF)
private let english = Locale(identifier: "en_US")
private let day = Date(timeIntervalSince1970: 1_798_279_200)
private let link = URL(string: "https://midgarcorp.cc/gift/flaccy/x")!

private func gift(_ id: String, _ state: MidgarGift.State, label: String? = nil) -> MidgarGift {
    MidgarGift(id: id, entitlement: "pro", state: state, madeAt: day, openedAt: state == .opened ? day : nil, label: label, link: link)
}

private func page(_ given: [MidgarGift] = [], _ received: [MidgarGiftReceived] = [], offer: MidgarOffer? = nil) -> GiftPage {
    GiftPage(MidgarGiftStanding(given: given, received: received), offer: offer, own: own, locale: english)
}

@Suite("The giver's page of gifts")
struct GiftPageTests {
    @Test("the campaign's words sell the gift, and only its button tells the price")
    @MainActor
    func selling() throws {
        let offers = try StoreFixtures.fullStock().offers
        let offer = try #require(offers.first { $0.isGift })
        let sale = page(offer: offer)
        #expect(sale.headline == "Give Flaccy Pro" && sale.action == "Give It" && sale.pay == "Give for €24.99")
        #expect(sale.ring.hasRoom && sale.ring.friends.isEmpty)
    }

    @Test("while none is sold the page looks after the ones that were given, and offers no button")
    func after() {
        let looked = page([gift("a", .waiting), gift("b", .waiting), gift("c", .opened)])
        #expect(looked.headline == "Gifts you gave" && looked.body == "2 not opened yet")
        #expect(looked.action == nil && looked.pay == nil)
        #expect(page([gift("c", .opened)]).body == "All of them were opened")
        #expect(page([gift("d", .refunded)]).body.isEmpty)
    }

    @Test("every state has words of its own, and only a gift nobody opened can be sent again")
    func lines() {
        let rows = page([gift("a", .waiting, label: "Sara"), gift("b", .opened), gift("c", .refunded)]).given
        #expect(rows.map(\.name) == ["Sara", "A friend", "A friend"])
        #expect(rows.map(\.line) == ["Waiting to be opened", "Opened on \(PassPage.day(day, english))", "Paid back to you"])
        #expect(rows.map { $0.link != nil } == [true, false, false])
    }

    @Test("a gift the person got says who it came from")
    func received() {
        let rows = page([], [MidgarGiftReceived(entitlement: "pro", at: day, giver: "Marcus"), MidgarGiftReceived(entitlement: "studio", at: day)]).received
        #expect(rows.map(\.name) == ["From Marcus", "From a friend"])
        #expect(page([gift("a", .opened)], [MidgarGiftReceived(entitlement: "pro", at: day)]).givenTitle == nil)
        #expect(Set(rows.map(\.id)).count == 2 && rows[0].line == "Yours since \(PassPage.day(day, english))")
    }

    @Test("each friend who opened one is a strand in the ring, as long as there are colours")
    func ring() {
        let many = (0..<20).map { gift("\($0)", .opened) }
        #expect(page([gift("a", .opened), gift("b", .waiting)]).ring.friends.count == 1)
        #expect(page(many).ring.friends.count == MidgarRingLook.friendColors.count && !page(many).ring.hasRoom)
    }

    @Test("every way it can go wrong says so in words, but a cancelled payment says nothing")
    func problems() {
        let all: [MidgarGiftProblem] = [.waitsForApproval, .isOnItsWay, .alreadyUsed, .gone, .own, .isTheirs, .otherApp, .alreadyHad, .offline, .trouble]
        #expect(Set(all.map { GiftStrings.problem($0, app: "Flaccy") }).count == all.count)
        #expect(GiftStrings.problem(.cancelled, app: "Flaccy").isEmpty)
        #expect(GiftStrings.problem(.alreadyHad, app: "Flaccy") == "You have Flaccy for good already, so this gift stays good for someone else.")
    }
}
