import Foundation
import MidgarCore

/// What the resolver says about one campaign.
enum MidgarOfferVerdict: Sendable, Equatable {
    /// It has at least one place right now.
    case fits
    case held(MidgarOfferReason)
    /// Its last day has passed. The service ends it too; this holds a device that has not heard yet.
    case over
    /// The App Store could not be asked for the prices.
    case waiting
}

/// Which offer has which place, and why each of the others has none.
struct MidgarOffersResolution: Sendable, Equatable {
    var shown: [MidgarOfferPlace: MidgarOffer] = [:]
    var verdicts: [String: MidgarOfferVerdict] = [:]
    /// Every offer that is for this person, whether or not it has a place right now. One on screen stays up only while it is here.
    var standing: [String: MidgarOffer] = [:]
    /// Everything on the store's shelves, the first first. A shelf has room for all of them, so nothing is outranked there.
    var stock: [MidgarOffer] = []
    /// The prices this person gets in other apps.
    var elsewhere: [MidgarOwnerPrice] = []

    /// Where a campaign shows right now.
    func places(of campaign: MidgarCampaign) -> [MidgarOfferPlace] {
        MidgarOfferPlace.allCases.filter { place in
            place == .store ? stock.contains { $0.id == campaign.id } : shown[place]?.id == campaign.id
        }
    }
}

/// Decides what this person is offered. It is a pure function of what it is given, so every rule can be shown to hold.
///
/// The rules that protect people come first: whoever may have paid is offered nothing, whoever has the thing never meets a price for it, and an offer that is not cheaper than the regular price is no offer. After them comes whether the campaign is meant for the person, and last which campaign gets a place two of them want.
///
/// The paywall and the store show an offer from the first run on, so nobody pays more than the price on offer. The crown and the ribbon speak first, and they wait until the person knows the app.
struct MidgarOffersResolver {
    /// An app that has not heard from the service for this long offers nothing, since he may have stopped the campaign meanwhile.
    static let longestSilence: TimeInterval = 3 * 86_400

    let app: String
    let person: MidgarOfferPerson
    let device: MidgarOfferDevice
    /// Nil when the App Store could not be asked.
    let quotes: [String: MidgarOfferQuote]?
    let memory: MidgarOffersMemory
    /// Whether this is the first time the person has the app open.
    let isFirstRun: Bool
    /// Whether a ribbon was already out in this run of the app.
    let hadRibbon: Bool
    let now: Date

    func resolve(_ campaigns: [MidgarCampaign], elsewhere: [MidgarElsewhere] = []) -> MidgarOffersResolution {
        var resolution = MidgarOffersResolution()
        resolution.elsewhere = prices(elsewhere)
        for campaign in campaigns.sorted(by: { ($0.order, $0.id) < ($1.order, $1.id) }) {
            switch judge(campaign) {
            case .failure(let verdict):
                resolution.verdicts[campaign.id] = verdict.verdict
            case .success(let offer):
                resolution.standing[campaign.id] = offer
                resolution.verdicts[campaign.id] = place(offer, in: &resolution)
            }
        }
        return resolution
    }

    /// The prices in other apps that are for this person, one for each app. Whoever has bought something lasting in the other app is not told, and neither is anybody of whom it is not known.
    private func prices(_ told: [MidgarElsewhere]) -> [MidgarOwnerPrice] {
        guard person.isKnown, isInTouch, let owned = person.ownedApps else {
            return []
        }
        return told.reduce(into: []) { prices, price in
            let because = price.audience.ownsAny.intersection(owned)
            guard !because.isEmpty, !owned.contains(price.app), price.isUnderstood, price.until.map({ device.day(of: now) <= $0 }) ?? true,
                  whereabouts(price.audience) == nil, price.audience.ownsNone.isDisjoint(with: owned), !prices.contains(where: { $0.app == price.app })
            else {
                return
            }
            prices.append(MidgarOwnerPrice(app: price.app, because: because.sorted()))
        }
    }

    private struct Held: Error {
        let verdict: MidgarOfferVerdict

        init(_ verdict: MidgarOfferVerdict) { self.verdict = verdict }
        init(_ reason: MidgarOfferReason) { verdict = .held(reason) }
    }

    /// Whether the campaign is for this person at all, and what it reads like for them.
    private func judge(_ campaign: MidgarCampaign) -> Result<MidgarOffer, Held> {
        if let until = campaign.until, device.day(of: now) > until {
            return .failure(Held(.over))
        }
        if alreadyHas(campaign) {
            return .failure(Held(.owned))
        }
        guard person.isKnown, isInTouch else {
            return .failure(Held(.notSure))
        }
        guard campaign.isUnderstood, isNewEnough(for: campaign) else {
            return .failure(Held(.oldVersion))
        }
        if let reason = audienceReason(campaign.audience, tier: tier(toward: campaign), id: campaign.id) {
            return .failure(Held(reason))
        }
        return priced(campaign)
    }

    private var isInTouch: Bool {
        memory.heardAt.map { now.timeIntervalSince($0) < Self.longestSilence } ?? false
    }

    /// Whoever has the thing for good has it. Someone who has it through a subscription may still want it for good, but only a campaign written for subscribers says so.
    private func alreadyHas(_ campaign: MidgarCampaign) -> Bool {
        guard case .shelf(let product, _) = campaign.deal, let thing = MidgarShelf.entitlement(of: product) else {
            return false
        }
        return person.owns.contains(thing) || (person.rents.contains(thing) && !campaign.audience.tiers.contains(.subscriber))
    }

    /// How the person stands toward what the campaign sells. Whoever paid for something else in this app has not got this, so it costs them no more than it costs anyone who never paid: they find the price where they look for it themselves, and the crown and the ribbon still leave them in peace.
    private func tier(toward campaign: MidgarCampaign) -> MidgarOfferTier {
        guard person.tier.isLeftInPeace, case .shelf(let product, _) = campaign.deal, let thing = MidgarShelf.entitlement(of: product),
              !person.owns.contains(thing), !person.rents.contains(thing)
        else {
            return person.tier
        }
        return .free
    }

    private func isNewEnough(for campaign: MidgarCampaign) -> Bool {
        guard let wanted = campaign.minVersion else {
            return true
        }
        guard let minimum = MidgarDottedVersion(wanted), let current = MidgarDottedVersion(device.version) else {
            return false
        }
        return current >= minimum
    }

    /// Why the campaign is not meant for this person, or nil when it is.
    private func audienceReason(_ audience: MidgarCampaign.Audience, tier: MidgarOfferTier, id: String) -> MidgarOfferReason? {
        if let reason = whereabouts(audience) {
            return reason
        }
        guard audience.tiers.contains(tier),
              isOldEnough(for: audience.installedBefore),
              memory.draw(for: id) < audience.share
        else {
            return .audience
        }
        guard !audience.ownsAny.isEmpty || !audience.ownsNone.isEmpty else {
            return nil
        }
        guard let owned = person.ownedApps else {
            return .signedOut
        }
        let isMeant = (audience.ownsAny.isEmpty || !audience.ownsAny.isDisjoint(with: owned)) && audience.ownsNone.isDisjoint(with: owned)
        return isMeant ? nil : .audience
    }

    /// Why the audience is somewhere else, speaks another language or holds another device, or nil when this person is among them.
    private func whereabouts(_ audience: MidgarCampaign.Audience) -> MidgarOfferReason? {
        if !audience.countries.isEmpty {
            guard let country = person.country else {
                return .notSure
            }
            guard audience.countries.contains(country) else {
                return .country
            }
        }
        let isMeant = (audience.platforms.isEmpty || audience.platforms.contains(device.platform)) && (audience.languages.isEmpty || audience.languages.contains(where: device.speaks))
        return isMeant ? nil : .audience
    }

    private func isOldEnough(for day: String?) -> Bool {
        guard let day else {
            return true
        }
        return device.installedAt.map { device.day(of: $0) < day } ?? false
    }

    /// The offer with its words and prices, once the App Store has confirmed that it is one.
    private func priced(_ campaign: MidgarCampaign) -> Result<MidgarOffer, Held> {
        var price: MidgarOfferQuote?
        var regular: MidgarOfferQuote?
        if let product = campaign.deal.product {
            guard let quotes else {
                return .failure(Held(.waiting))
            }
            price = quotes[product]
            guard let price else {
                return .failure(Held(.noProduct))
            }
            if case .shelf(_, let insteadOf) = campaign.deal {
                regular = quotes[insteadOf]
                guard let regular else {
                    return .failure(Held(.noProduct))
                }
                guard price.price < regular.price, price.currencyCode == regular.currencyCode else {
                    return .failure(Held(.notCheaper))
                }
            }
        }
        guard let words = device.words(from: campaign.words),
              let offer = MidgarOffer(campaign, words: words, price: price, regular: regular, device: device)
        else {
            return .failure(Held(.noWords))
        }
        return .success(offer)
    }

    /// Gives the offer every place it may have and no better one holds.
    private func place(_ offer: MidgarOffer, in resolution: inout MidgarOffersResolution) -> MidgarOfferVerdict {
        var reasons: Set<MidgarOfferReason> = []
        var hasPlace = false
        for place in MidgarOfferPlace.allCases where offer.campaign.places.contains(place) {
            if let reason = placeReason(place, for: offer.campaign) {
                reasons.insert(reason)
            } else if place == .store {
                resolution.stock.append(offer)
                hasPlace = true
            } else if resolution.shown[place] != nil {
                reasons.insert(.outranked)
            } else {
                resolution.shown[place] = offer
                hasPlace = true
            }
        }
        resolution.shown[.store] = resolution.stock.first
        if hasPlace {
            return .fits
        }
        return .held([.outranked, .newHere, .noMoment, .audience].first(where: reasons.contains) ?? .oldVersion)
    }

    /// Why the offer may not speak up in this place yet, or nil when it may.
    private func placeReason(_ place: MidgarOfferPlace, for campaign: MidgarCampaign) -> MidgarOfferReason? {
        switch place {
        case .paywall, .store:
            return nil
        case .crown:
            return person.tier.isLeftInPeace ? .audience : isFirstRun ? .newHere : nil
        case .ribbon:
            if person.tier.isLeftInPeace {
                return .audience
            }
            return isFirstRun ? .newHere : mayRibbon(campaign) ? nil : .noMoment
        }
    }

    /// One ribbon per run of the app, no more a day and in all than the campaign asks for, and none after it was closed or opened. Whoever is asked because they own another app of his hears of it once.
    private func mayRibbon(_ campaign: MidgarCampaign) -> Bool {
        guard !hadRibbon else {
            return false
        }
        guard let record = memory.record(campaign.id) else {
            return true
        }
        let today = device.day(of: now)
        let inAll = campaign.audience.ownsAny.isEmpty ? campaign.pace.inAll : 1
        return !record.isRibbonOver && record.ribbonDays.count < inAll && record.ribbonDays.filter { $0 == today }.count < campaign.pace.perDay
    }
}
