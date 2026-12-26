import Foundation

/// An offer that is for the person looking at it: every blank filled in, every price from the App Store.
public struct MidgarOffer: Sendable, Equatable, Identifiable {
    public let campaign: MidgarCampaign
    public let title: String
    public let body: String
    public let action: String
    /// A last quiet line, or nil when there is none.
    public let detail: String?
    /// What it costs, or nil for a link.
    public let price: MidgarOfferQuote?
    /// What it costs without the offer, or nil when the deal has no such price.
    public let regular: MidgarOfferQuote?

    public var id: String { campaign.id }
    public var deal: MidgarOfferDeal { campaign.deal }
    public var look: MidgarOfferLook { campaign.look }
}

extension MidgarOffer {
    /// Fills in the words' blanks. Nil when a blank stays empty, since a sentence with a hole in it is never shown.
    init?(_ campaign: MidgarCampaign, words: MidgarOfferWords, price: MidgarOfferQuote?, regular: MidgarOfferQuote?, device: MidgarOfferDevice) {
        let blanks = [
            "price": price?.displayPrice,
            "was": regular?.displayPrice,
            "app": device.appName,
            "until": campaign.until.flatMap(device.spokenDay)
        ].compactMapValues { $0 }
        func fill(_ line: String) -> String? {
            let filled = blanks.reduce(line) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
            return filled.contains("{") ? nil : filled
        }
        guard let title = fill(words.title), let body = fill(words.body), let action = fill(words.action), let detail = fill(words.detail ?? "") else {
            return nil
        }
        self.campaign = campaign
        self.title = title
        self.body = body
        self.action = action
        self.detail = detail.isEmpty ? nil : detail
        self.price = price
        self.regular = regular
    }
}
