import Foundation

/// The few words the Kit itself adds to an offer. Everything else on it comes from the campaign and the App Store.
package enum MidgarOffersUIStrings {
    package static func regularPrice(_ price: String) -> String {
        String(localized: "Regular price \(price)", bundle: .module, comment: "Beside an offer's lower price, and read by VoiceOver on a plan an offer sells for less; the placeholder is the price without the offer, which is drawn struck through")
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
