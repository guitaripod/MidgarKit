#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
import MidgarOffers

/// The offer for the card a Mac app's own sidebar sells its tier on. The card asks for it on each `MidgarOffers.didChange` and draws itself in its words.
@MainActor
public enum MidgarOfferCard {
    /// The offer that has the crown right now.
    public static var offer: MidgarOffer? {
        MidgarOffers.shared?.offer(at: .crown)
    }

    /// The card is on screen with this offer on it.
    public static func didShow(_ offer: MidgarOffer) {
        MidgarOffers.shared?.didShow(offer, at: .crown)
    }

    /// The person pressed the card. A page opens by itself, and everything else is sold on the app's own plans.
    public static func open(_ offer: MidgarOffer, plans: () -> Void) {
        MidgarOffers.shared?.didOpen(offer, at: .crown)
        if !MidgarOfferDoor.opens(offer) {
            plans()
        }
    }

    /// The price, and the regular one struck through after it. Nothing for an offer without a price.
    public static func price(of offer: MidgarOffer, font: NSFont, color: NSColor, quiet: NSColor) -> NSAttributedString? {
        guard let price = offer.price?.displayPrice else {
            return nil
        }
        let line = NSMutableAttributedString(string: price, attributes: [.font: font, .foregroundColor: color])
        if let regular = offer.regular?.displayPrice {
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: quiet]
            line.append(NSAttributedString(string: "  ", attributes: attributes))
            line.append(NSAttributedString(string: regular, attributes: attributes.merging([.strikethroughStyle: NSUnderlineStyle.single.rawValue]) { $1 }))
        }
        return line
    }

    /// What VoiceOver says of the card: the offer's words, its price and the regular one by name.
    public static func spoken(_ offer: MidgarOffer) -> String {
        [offer.title, offer.price?.displayPrice, offer.regular.map { MidgarOffersUIStrings.regularPrice($0.displayPrice) }, offer.action].compactMap { $0 }.joined(separator: ", ")
    }
}
#endif
