import Foundation

/// The few words the Kit itself adds to an offer. Everything else on it comes from the campaign and the App Store.
package enum MidgarOffersUIStrings {
    package static func regularPrice(_ price: String) -> String {
        String(localized: "Regular price \(price)", bundle: .module, comment: "Beside an offer's lower price, and read by VoiceOver on a plan an offer sells for less; the placeholder is the price without the offer, which is drawn struck through")
    }

    package static var alreadyHaveIt: String {
        String(localized: "Already have it? Restore", bundle: .module, comment: "Paywall action while an offer lowers the price; in place of Restore Purchases, so whoever bought it before does not pay again")
    }

    package static func saveBadge(_ percent: String) -> String {
        String(localized: "Save \(percent)", bundle: .module, comment: "Badge on a plan card; the placeholder is the localized percentage saved, against paying monthly or against the regular price, e.g. 44%")
    }

    /// The same words cut around the price, so the price alone can be drawn struck through.
    static func aroundRegularPrice(_ price: String) -> (before: String, after: String) {
        let line = regularPrice(price)
        guard let spot = line.range(of: price) else {
            return (line, "")
        }
        return (String(line[..<spot.lowerBound]), String(line[spot.upperBound...]))
    }
}
