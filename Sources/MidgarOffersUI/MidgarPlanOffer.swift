import Foundation
import MidgarOffers
#if canImport(UIKit)
import UIKit
#endif

/// What a paywall takes from an offer: the product that stands in for one of its plans, and what that plan costs without it.
///
/// `MidgarPlanPaywall` reads it by itself. An app that draws its own paywall asks for it, puts ``productID`` in the place of ``insteadOf`` under the plan's own name, shows ``regularDisplay`` struck through beside the price, and offers to restore in the words of ``alreadyHaveIt``.
public struct MidgarPlanOffer: Hashable, Sendable {
    public let productID: String
    public let insteadOf: String
    public let price: Decimal
    /// The price as the App Store writes it.
    public let priceDisplay: String
    public let regular: Decimal
    /// The regular price as the App Store writes it.
    public let regularDisplay: String
    /// The campaign's own line, such as its last day.
    public let detail: String?

    package init(productID: String, insteadOf: String, price: Decimal, priceDisplay: String, regular: Decimal, regularDisplay: String, detail: String?) {
        self.productID = productID
        self.insteadOf = insteadOf
        self.price = price
        self.priceDisplay = priceDisplay
        self.regular = regular
        self.regularDisplay = regularDisplay
        self.detail = detail
    }

    /// Nil when the offer sells none of the paywall's plans.
    public init?(_ offer: MidgarOffer?, among productIDs: [String]) {
        guard let offer, case .shelf(let product, let insteadOf) = offer.deal, productIDs.contains(insteadOf),
              let price = offer.price, let regular = offer.regular else {
            return nil
        }
        self.init(
            productID: product, insteadOf: insteadOf, price: price.price, priceDisplay: price.displayPrice,
            regular: regular.price, regularDisplay: regular.displayPrice, detail: offer.detail
        )
    }

    /// The offer on one of a paywall's plans right now, or nil when they cost what they always do. Ask each time the plans are loaded, and load them again on each `MidgarOffers.didChange`.
    @MainActor
    public static func current(among productIDs: [String], in offers: MidgarOffers? = .shared) -> MidgarPlanOffer? {
        MidgarPlanOffer(offers?.offer(at: .paywall), among: productIDs)
    }

    /// Says that the plan is on screen at this price. A paywall calls it each time it has drawn its plans, and only the first one counts.
    @MainActor
    public func didShow(in offers: MidgarOffers? = .shared) {
        guard let offers, let offer = offers.offer(at: .paywall), MidgarPlanOffer(offer, among: [insteadOf]) == self else {
            return
        }
        offers.didShow(offer, at: .paywall)
    }

    /// The plans in order, the offered one in the place of the plan it stands in for.
    public func order(_ productIDs: [String]) -> [String] {
        productIDs.map { $0 == insteadOf ? productID : $0 }
    }

    /// `SAVE 40%`, a whole percent rounded down so it never says more than is true. Nil when it would say nothing.
    public func savedBadge(locale: Locale = .current) -> String? {
        guard price > 0, regular > price else {
            return nil
        }
        var saved = (regular - price) / regular * 100
        var whole = Decimal()
        NSDecimalRound(&whole, &saved, 0, .down)
        guard whole > 0 else {
            return nil
        }
        return MidgarOffersUIStrings.saveBadge((whole / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale)))
    }

    /// `Regular price $79.99`, for VoiceOver, which cannot hear a line through a price.
    public var spokenRegularPrice: String {
        MidgarOffersUIStrings.regularPrice(regularDisplay)
    }

    #if canImport(UIKit)
    /// The regular price struck through and the plan's own words after it, `$79.99 per year`, for the small line beside the price.
    public func struckRegular(before words: String? = nil, font: UIFont, color: UIColor) -> NSAttributedString {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let line = NSMutableAttributedString(
            string: regularDisplay, attributes: attributes.merging([.strikethroughStyle: NSUnderlineStyle.single.rawValue]) { $1 }
        )
        if let words {
            line.append(NSAttributedString(string: "  \(words)", attributes: attributes))
        }
        return line
    }
    #endif

    /// What Restore Purchases says while an offer lowers a price, so whoever has it does not pay again.
    public static var alreadyHaveIt: String {
        MidgarOffersUIStrings.alreadyHaveIt
    }
}
