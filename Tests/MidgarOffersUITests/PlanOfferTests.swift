import Foundation
import MidgarCore
import Testing
@testable import MidgarOffers
@testable import MidgarOffersUI

/// An app's own paywall asking for the plan a campaign sells for less.
@MainActor
@Suite struct PlanOfferTests {
    private static let plans = ["cc.midgarcorp.flaccy.pro.yearly", Goods.regular]

    private func ready(_ world: World) async -> MidgarOffers {
        let app = world.app()
        app.startOver()
        _ = await eventually { app.memory.heardAt != nil && !app.reports.isEmpty && app.offer(at: .paywall) != nil }
        await app.evaluate()
        return app
    }

    @Test func thePlanOnOfferComesWithBothPrices() async {
        let world = World()
        world.serve([campaignJSON()])
        let offered = MidgarPlanOffer.current(among: Self.plans, in: await ready(world))
        #expect(offered?.productID == Goods.shelf)
        #expect(offered?.insteadOf == Goods.regular)
        #expect(offered?.priceDisplay == "€2")
        #expect(offered?.regularDisplay == "€3")
    }

    @Test func aPaywallThatDoesNotSellThePlanStaysAsItIs() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        #expect(MidgarPlanOffer.current(among: ["another"], in: app) == nil)
        #expect(MidgarPlanOffer.current(among: Self.plans, in: nil) == nil)
    }

    @Test func aCampaignHeStoppedIsNotSold() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        world.serve([], version: 2)
        await app.refresh(force: true)
        #expect(MidgarPlanOffer.current(among: Self.plans, in: app) == nil)
    }

    @Test func aPlanDrawnTwiceIsCountedOnce() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let offered = MidgarPlanOffer.current(among: Self.plans, in: app)
        offered?.didShow(in: app)
        offered?.didShow(in: app)
        let isView: (MidgarSignal) -> Bool = { if case .offerView = $0 { true } else { false } }
        #expect(await eventually { world.signals.contains(where: isView) })
        #expect(world.signals.filter(isView).count == 1)
    }
}
