import Foundation
import MidgarOffers
import MidgarStage

/// What the giver's page says, worked out from their gifts and the offer alone, so UIKit and AppKit say the same.
struct GiftPage: Equatable {
    struct Row: Equatable, Identifiable {
        let id: String
        let name: String
        let line: String
        /// The link, while the gift can be sent again.
        let link: URL?
    }

    let headline: String
    let body: String
    let note: String?
    /// The words of the button that starts a gift, or nil while none is sold.
    let action: String?
    /// The words of the button that pays for it.
    let pay: String?
    let given: [Row]
    /// Over the gifts they gave, when there is something else to tell them from and the headline does not say it.
    let givenTitle: String?
    let received: [Row]
    let ring: MidgarRingLook

    /// - Parameters:
    ///   - offer: The gift a campaign sells now, or nil to look after the ones that were given.
    init(_ standing: MidgarGiftStanding, offer: MidgarOffer?, own: MidgarHeroColor, locale: Locale = .autoupdatingCurrent) {
        headline = offer?.title ?? GiftStrings.youGave
        body = offer?.body ?? Self.summary(standing)
        note = offer?.detail
        action = offer?.action
        pay = offer?.price.map { GiftStrings.give(for: $0.displayPrice) }
        given = standing.given.map { gift in
            Row(id: gift.id, name: gift.label ?? PassStrings.aFriend, line: Self.line(gift, locale), link: gift.state == .waiting ? gift.link : nil)
        }
        received = standing.received.map { gift in
            Row(id: "received \(gift.entitlement)", name: gift.giver.map(GiftStrings.from) ?? GiftStrings.fromAFriend, line: GiftStrings.isYours(since: PassPage.day(gift.at, locale)), link: nil)
        }
        givenTitle = offer == nil || standing.received.isEmpty ? nil : GiftStrings.youGave
        ring = Self.ring(standing, own: own, hasRoom: offer != nil || standing.waiting > 0)
    }

    /// The giver's strand and one for each friend who opened a gift, the first friend first.
    static func ring(_ standing: MidgarGiftStanding, own: MidgarHeroColor, hasRoom: Bool) -> MidgarRingLook {
        let colors = MidgarRingLook.friendColors
        return MidgarRingLook(own: own, friends: (0..<min(standing.opened, colors.count)).map { colors[$0] }, hasRoom: hasRoom)
    }

    /// The gifts somebody gave in one line.
    static func summary(_ standing: MidgarGiftStanding) -> String {
        if standing.waiting > 0 { return GiftStrings.notOpened(standing.waiting) }
        return standing.opened > 0 ? GiftStrings.allOpened : ""
    }

    private static func line(_ gift: MidgarGift, _ locale: Locale) -> String {
        switch gift.state {
        case .waiting: GiftStrings.isWaiting
        case .opened: gift.openedAt.map { GiftStrings.isOpened(on: PassPage.day($0, locale)) } ?? ""
        case .refunded: GiftStrings.isRefunded
        }
    }
}
