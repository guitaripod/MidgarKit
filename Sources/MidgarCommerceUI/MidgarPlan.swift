import Foundation
import MidgarCommerce
import MidgarOffers
import MidgarOffersUI

/// One choice of the plan picker: an auto-renewable subscription or a one-time product, with every line the picker states for it.
struct MidgarPlan: Identifiable, Equatable {
    enum Kind: Equatable {
        case subscription(MidgarSubscriptionTerms)
        case oneTime
    }

    let id: String
    let name: String
    let displayPrice: String
    let kind: Kind
    /// The lines under the name, in order: the offer or the billing, the monthly equivalent, Family Sharing.
    let detailLines: [String]
    let badge: String?
    /// The introductory offer StoreKit lets this customer use, nil when there is none.
    let trial: MidgarTrialPresentation?
    /// The line above the purchase button.
    let offerLine: String
    let ctaTitle: String
    /// What the plan costs with how often, e.g. `$19.99/year`, or the price of a one-time product.
    let priceLine: String
    /// What a plan longer than a month works out to per month.
    var equivalentLine: String?
    /// Whether the App Store lets the customer's family use the purchase.
    var isFamilyShareable = false
    /// The regular price, struck through beside the price, while an offer sells the plan for less.
    var regularPrice: String?

    /// The purchase button's title with the price in it, and the line that is still worth stating above it. A
    /// plan with an introductory offer keeps its title and its offer line, since the offer is what both say.
    var pricedButton: (title: String, offerLine: String?) {
        if trial != nil {
            return (ctaTitle, offerLine)
        }
        return (ctaTitle + " · " + priceLine, offerLine == priceLine ? nil : offerLine)
    }

    var isSubscription: Bool {
        if case .subscription = kind {
            return true
        }
        return false
    }

    /// Name, price, badge, then the detail lines, for VoiceOver.
    var accessibilityLabel: String {
        ([name, displayPrice] + (regularPrice.map { [MidgarOffersUIStrings.regularPrice($0)] } ?? []) + (badge.map { [$0] } ?? []) + detailLines).joined(separator: ", ")
    }

    /// The same plan while `offer` sells it: the regular price beside it, what is saved as the badge, and the offer's own line, such as its last day, right under the name.
    func offered(_ offer: MidgarPlanOffer, locale: Locale) -> MidgarPlan {
        MidgarPlan(
            id: id,
            name: name,
            displayPrice: displayPrice,
            kind: kind,
            detailLines: (offer.detail.map { [$0] } ?? []) + detailLines,
            badge: MidgarPlanCaptions.savedPercent(price: offer.price, regular: offer.regular).map { MidgarCommerceUIStrings.saveBadge(MidgarPlanCaptions.formatPercent($0, locale: locale)) },
            trial: trial,
            offerLine: offerLine,
            ctaTitle: ctaTitle,
            priceLine: priceLine,
            equivalentLine: equivalentLine,
            isFamilyShareable: isFamilyShareable,
            regularPrice: offer.regularDisplay
        )
    }
}

/// What a plan paywall takes from an offer: the product that stands in for one of its plans, and what that plan costs without it.
struct MidgarPlanOffer: Equatable {
    let productID: String
    let insteadOf: String
    let price: Decimal
    let regular: Decimal
    let regularDisplay: String
    let detail: String?

    /// The plans in order, the offered one in the place of the plan it stands in for.
    func order(_ productIDs: [String]) -> [String] {
        productIDs.map { $0 == insteadOf ? productID : $0 }
    }
}

extension MidgarPlanOffer {
    /// Nil when the offer sells none of the paywall's plans.
    init?(_ offer: MidgarOffer?, among productIDs: [String]) {
        guard let offer, case .shelf(let product, let insteadOf) = offer.deal, productIDs.contains(insteadOf),
              let price = offer.price, let regular = offer.regular else {
            return nil
        }
        self.productID = product
        self.insteadOf = insteadOf
        self.price = price.price
        self.regular = regular.price
        regularDisplay = regular.displayPrice
        detail = offer.detail
    }
}

/// The plans of a paywall in display order, the caption that compares the one-time product with the yearly plan, and which plan opens selected.
struct MidgarPlanCatalog: Equatable {
    var plans: [MidgarPlan]
    var lifetimeAnchor: String?
    var preselectedID: String?

    static let empty = MidgarPlanCatalog(plans: [], lifetimeAnchor: nil, preselectedID: nil)

    func plan(id: String?) -> MidgarPlan? {
        plans.first { $0.id == id }
    }

    /// Builds the catalog from what StoreKit reports.
    ///
    /// - Parameters:
    ///   - products: The store's products with their prices. A product the store does not sell is skipped.
    ///   - terms: The subscription terms of the products that are subscriptions. A product without terms is a one-time product.
    ///   - presentations: The introductory offers this customer may use, by product id.
    ///   - order: The product ids in display order.
    ///   - featuredID: The plan that opens selected. Without one, the first plan with a free trial, else the first subscription, else the first plan.
    ///   - names: The names to show in place of the store's display names, by product id.
    ///   - oneTimeNote: A sentence added to the offer line of the one-time product.
    ///   - offer: The offer that sells one of the plans for less. Its product takes that plan's place and name, and opens selected.
    static func make(
        products: [StoreProduct],
        terms: [MidgarSubscriptionTerms],
        presentations: [String: MidgarTrialPresentation],
        order: [String],
        featuredID: String? = nil,
        names: [String: String] = [:],
        oneTimeNote: String? = nil,
        offer: MidgarPlanOffer? = nil,
        locale: Locale = .current
    ) -> MidgarPlanCatalog {
        let productsByID = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let termsByID = Dictionary(terms.map { ($0.productID, $0) }, uniquingKeysWith: { first, _ in first })
        let offer = offer.flatMap { productsByID[$0.productID] == nil ? nil : $0 }
        let ordered = (offer?.order(order) ?? order).compactMap { productsByID[$0] }.map { product in
            guard let offer, product.id == offer.productID else {
                return product.named(names[product.id])
            }
            return product.named(names[offer.insteadOf] ?? productsByID[offer.insteadOf]?.displayName)
        }
        let monthly = ordered.first { termsByID[$0.id]?.period.isMonth == true }
        let annual = ordered.first { termsByID[$0.id]?.period.isYear == true }
        let plans = ordered.map { product in
            let plan = makePlan(product, terms: termsByID[product.id], presentation: presentations[product.id], monthly: monthly, oneTimeNote: oneTimeNote, locale: locale)
            return offer.flatMap { $0.productID == plan.id ? plan.offered($0, locale: locale) : nil } ?? plan
        }
        let oneTime = ordered.first { termsByID[$0.id] == nil }
        return MidgarPlanCatalog(
            plans: plans,
            lifetimeAnchor: lifetimeAnchor(oneTime: oneTime, annual: annual, locale: locale),
            preselectedID: preselectedID(in: plans, featuredID: offer?.productID ?? featuredID)
        )
    }

    private static func preselectedID(in plans: [MidgarPlan], featuredID: String?) -> String? {
        if let featuredID, plans.contains(where: { $0.id == featuredID }) {
            return featuredID
        }
        return (plans.first { $0.trial?.isFreeTrial == true } ?? plans.first { $0.isSubscription } ?? plans.first)?.id
    }

    private static func makePlan(
        _ product: StoreProduct,
        terms: MidgarSubscriptionTerms?,
        presentation: MidgarTrialPresentation?,
        monthly: StoreProduct?,
        oneTimeNote: String?,
        locale: Locale
    ) -> MidgarPlan {
        guard let terms else {
            return makeOneTimePlan(product, note: oneTimeNote)
        }
        let renewal = terms.renewalDescription(locale: locale)
        let months = terms.period.wholeMonths
        let percent = months.flatMap { months in
            monthly.flatMap { MidgarPlanCaptions.savingsPercent(price: product.price, months: months, monthlyPrice: $0.price) }
        }
        let badge = percent.map { MidgarCommerceUIStrings.saveBadge(MidgarPlanCaptions.formatPercent($0, locale: locale)) }
            ?? presentation?.badge
            ?? ((months ?? 0) > 1 ? MidgarCommerceUIStrings.bestValue : nil)
        let summary = presentation?.summary
        let equivalent = equivalentLine(product, terms: terms, locale: locale)
        let lines = [summary ?? MidgarCommerceUIStrings.cancelAnytime(renewal), equivalent]
        return MidgarPlan(
            id: product.id,
            name: product.displayName,
            displayPrice: product.displayPrice,
            kind: .subscription(terms),
            detailLines: lines.compactMap { $0 } + familyLine(product),
            badge: badge,
            trial: presentation,
            offerLine: summary ?? renewal,
            ctaTitle: ctaTitle(for: presentation),
            priceLine: renewal,
            equivalentLine: equivalent,
            isFamilyShareable: product.isFamilyShareable
        )
    }

    /// "Try 1 week free" for a free trial the customer may use, "Continue" otherwise.
    private static func ctaTitle(for presentation: MidgarTrialPresentation?) -> String {
        guard let presentation, presentation.isFreeTrial, let offer = presentation.badge else {
            return MidgarCommerceUIStrings.continueButton
        }
        return MidgarCommerceUIStrings.tryFree(offer)
    }

    private static func makeOneTimePlan(_ product: StoreProduct, note: String?) -> MidgarPlan {
        MidgarPlan(
            id: product.id,
            name: product.displayName,
            displayPrice: product.displayPrice,
            kind: .oneTime,
            detailLines: [MidgarCommerceUIStrings.payOnceKeepForever] + familyLine(product),
            badge: nil,
            trial: nil,
            offerLine: ([MidgarCommerceUIStrings.oneTimeOffer(product.displayPrice)] + (note.map { [$0] } ?? [])).joined(separator: " "),
            ctaTitle: MidgarCommerceUIStrings.continueButton,
            priceLine: product.displayPrice,
            isFamilyShareable: product.isFamilyShareable
        )
    }

    private static func familyLine(_ product: StoreProduct) -> [String] {
        product.isFamilyShareable ? [MidgarCommerceUIStrings.familySharingIncluded] : []
    }

    /// What a plan longer than a month works out to per month, which is what makes it comparable with the monthly plan at a glance.
    private static func equivalentLine(_ product: StoreProduct, terms: MidgarSubscriptionTerms, locale: Locale) -> String? {
        guard let months = terms.period.wholeMonths, months > 1,
              let equivalent = MidgarPlanCaptions.monthlyEquivalent(price: product.price, months: months),
              let text = MidgarPlanCaptions.format(equivalent, currencyCode: product.currencyCode, locale: product.priceLocale ?? locale) else {
            return nil
        }
        return terms.period.isYear ? MidgarCommerceUIStrings.perMonthBilledYearly(text) : MidgarCommerceUIStrings.perMonth(text)
    }

    private static func lifetimeAnchor(oneTime: StoreProduct?, annual: StoreProduct?, locale: Locale) -> String? {
        guard let oneTime, let annual,
              let years = MidgarPlanCaptions.lifetimeYears(lifetimePrice: oneTime.price, annualPrice: annual.price),
              let total = MidgarPlanCaptions.format(MidgarPlanCaptions.rounded(annual.price * years, scale: 2), currencyCode: annual.currencyCode, locale: annual.priceLocale ?? locale) else {
            return nil
        }
        return MidgarCommerceUIStrings.lifetimeAnchor(
            years: years,
            yearsText: MidgarPlanCaptions.formatYears(years, locale: locale),
            annualName: annual.displayName,
            total: total,
            lifetimeName: oneTime.displayName,
            lifetimePrice: oneTime.displayPrice
        )
    }
}

/// Which plan of a catalog is selected. A choice survives a reload while its plan is still sold, falls back to the catalog's preselection when it is not, and cannot change while a purchase or restore runs.
struct MidgarPlanSelection: Equatable {
    private(set) var selectedID: String?

    /// Keeps the current choice when `catalog` still sells it, else takes the catalog's preselection.
    mutating func reconcile(with catalog: MidgarPlanCatalog) {
        if catalog.plan(id: selectedID) == nil {
            selectedID = catalog.preselectedID
        }
    }

    /// Selects `id` when the catalog sells it and nothing is in flight. Returns whether the selection changed hands.
    @discardableResult
    mutating func select(_ id: String, in catalog: MidgarPlanCatalog, isBusy: Bool) -> Bool {
        guard !isBusy, catalog.plan(id: id) != nil else {
            return false
        }
        selectedID = id
        return true
    }
}

extension StoreProduct {
    /// The same product under another display name, or itself when `name` is nil.
    func named(_ name: String?) -> StoreProduct {
        guard let name else {
            return self
        }
        return StoreProduct(
            id: id,
            displayName: name,
            description: description,
            displayPrice: displayPrice,
            price: price,
            isFamilyShareable: isFamilyShareable,
            currencyCode: currencyCode,
            priceLocale: priceLocale
        )
    }
}
