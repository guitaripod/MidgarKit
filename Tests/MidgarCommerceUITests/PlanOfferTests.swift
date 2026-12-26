import MidgarCommerce
import MidgarOffers
@testable import MidgarOffersUI
import SwiftUI
import Testing
@testable import MidgarCommerceUI

/// A plan paywall while an offer sells one of its plans for less.
@MainActor @Suite struct PlanOfferTests {
    private static let shelf = "app.midgar.test.shelf.pro.winter"
    private static let shelfProduct = PlanFixtures.product(shelf, name: "Pro (winter)", price: 59.99, display: "$59.99", family: true)
    private static let offer = MidgarPlanOffer(productID: shelf, insteadOf: PlanFixtures.lifetime, price: 59.99, priceDisplay: "$59.99", regular: 79.99, regularDisplay: "$79.99", detail: "Until December 31")

    private func catalog(sold: Bool = true, names: [String: String] = [:]) -> MidgarPlanCatalog {
        MidgarPlanCatalog.make(
            products: [PlanFixtures.yearlyProduct, PlanFixtures.monthlyProduct, PlanFixtures.lifetimeProduct] + (sold ? [Self.shelfProduct] : []),
            terms: [PlanFixtures.yearlyTerms, PlanFixtures.monthlyTerms],
            presentations: [:],
            order: [PlanFixtures.yearly, PlanFixtures.monthly, PlanFixtures.lifetime],
            featuredID: PlanFixtures.yearly,
            names: names,
            offer: Self.offer,
            locale: PlanFixtures.english
        )
    }

    @Test func theOfferedPlanTakesTheRegularOnesPlaceNameAndSelection() throws {
        let catalog = catalog()
        #expect(catalog.plans.map(\.id) == [PlanFixtures.yearly, PlanFixtures.monthly, Self.shelf])
        #expect(catalog.preselectedID == Self.shelf)
        let plan = try #require(catalog.plan(id: Self.shelf))
        #expect(plan.name == "Lifetime")
        #expect(plan.displayPrice == "$59.99")
        #expect(plan.regularPrice == "$79.99")
        #expect(plan.badge == "Save 25%")
        #expect(plan.detailLines.first == "Until December 31")
        #expect(catalog.plans.filter { $0.regularPrice != nil }.count == 1)
    }

    @Test func theAppsOwnNameForThePlanStays() {
        #expect(catalog(names: [PlanFixtures.lifetime: "Forever"]).plan(id: Self.shelf)?.name == "Forever")
    }

    @Test func anOfferTheAppStoreDoesNotSellChangesNothing() {
        let catalog = catalog(sold: false)
        #expect(catalog.plans.map(\.id) == [PlanFixtures.yearly, PlanFixtures.monthly, PlanFixtures.lifetime])
        #expect(catalog.preselectedID == PlanFixtures.yearly)
        #expect(catalog.plans.allSatisfy { $0.regularPrice == nil })
    }

    @Test(arguments: [(2, 3, "Save 33%"), (59.99, 79.99, "Save 25%"), (2.99, 3, nil), (3, 3, nil), (4, 3, nil), (0, 3, nil)] as [(Decimal, Decimal, String?)])
    func theBadgeNeverSaysMoreThanIsSaved(price: Decimal, regular: Decimal, badge: String?) {
        let offer = MidgarPlanOffer(productID: Self.shelf, insteadOf: PlanFixtures.lifetime, price: price, priceDisplay: "", regular: regular, regularDisplay: "", detail: nil)
        #expect(offer.savedBadge(locale: PlanFixtures.english) == badge)
    }

    #if os(macOS) || os(iOS)
    private struct Harness: View {
        let catalog: MidgarPlanCatalog
        @FocusState private var focus: MidgarPaywallFocus?

        var body: some View {
            VStack(spacing: 28) {
                MidgarPlanTiles(plans: catalog.plans, selectedID: catalog.preselectedID, isEnabled: true, select: { _ in }, focus: $focus)
                MidgarPlanPicker(plans: catalog.plans, selectedID: catalog.preselectedID, isEnabled: true, select: { _ in }, focus: $focus)
            }
            .padding(16)
        }
    }

    @Test func bothPlanListsDrawTheRegularPriceBesideTheOffer() throws {
        for dark in [false, true] {
            let png = try renderPaywallPart(Harness(catalog: catalog()), size: CGSize(width: 393, height: 620), dark: dark)
            try PaywallSnapshotSink.write(png, name: "plan-offer-\(dark ? "dark" : "light").png")
            #expect(distinctColors(in: png) > 4)
        }
    }
    #endif
}
