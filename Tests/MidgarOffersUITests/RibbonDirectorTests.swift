import Foundation
import MidgarUI
import Testing
@testable import MidgarOffers
@testable import MidgarOffersUI

/// The ribbon's moments, on a screen a test plays.
@MainActor
@Suite struct RibbonDirectorTests {
    /// A screen that notes what the director does with it.
    @MainActor
    final class Screen {
        var isClear = true
        var ends: [@MainActor (MidgarBanner.End) -> Void] = []
        var out: [String] = []
        var prepared: [String] = []
        /// What happens on the screen while the ribbon is made ready.
        var meanwhile: @MainActor () -> Void = {}
        var opened: [String] = []

        func director(_ offers: MidgarOffers) -> MidgarOfferRibbonDirector {
            MidgarOfferRibbonDirector(
                stage: MidgarOfferRibbonDirector.Stage(
                    isClear: { self.isClear },
                    prepare: {
                        self.prepared.append($0.title)
                        self.meanwhile()
                        await Task.yield()
                    },
                    present: { offer, end in
                        self.out.append(offer.title)
                        self.ends.append(end)
                    },
                    withdraw: { self.end(.withdrawn) },
                    openPlans: { self.opened.append($0.id) }
                ),
                offers: { offers },
                sleep: { _ in try await Task.sleep(for: .milliseconds(5)) }
            )
        }

        func end(_ how: MidgarBanner.End) {
            ends.last?(how)
        }
    }

    private func ready(_ world: World) async -> MidgarOffers {
        let app = world.app()
        app.startOver()
        _ = await eventually { app.memory.heardAt != nil && !app.reports.isEmpty && app.offer(at: .paywall) != nil }
        await app.evaluate()
        return app
    }

    @Test func comesOutOnceAndOpensThePlans() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        let director = screen.director(app)
        director.appeared()
        #expect(await eventually { screen.out == ["Flaccy for €2"] })
        screen.end(.acted)
        #expect(screen.opened == ["winter"])
        #expect(director.showing == nil)
        director.left()
        director.appeared()
        try? await Task.sleep(for: .milliseconds(80))
        #expect(screen.out.count == 1)
        #expect(app.offer(at: .paywall) != nil)
    }

    @Test func waitsUntilNothingLiesOverTheScreen() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        screen.isClear = false
        let director = screen.director(app)
        director.appeared()
        try? await Task.sleep(for: .milliseconds(80))
        #expect(screen.out.isEmpty)
        screen.isClear = true
        #expect(await eventually { screen.out.count == 1 })
        director.left()
    }

    @Test func isReadyBeforeItComesOutAndWaitsAgainForAScreenThatWasCoveredMeanwhile() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        screen.meanwhile = {
            #expect(screen.out.isEmpty)
            screen.isClear = false
        }
        let director = screen.director(app)
        director.appeared()
        #expect(await eventually { screen.prepared.count == 1 })
        try? await Task.sleep(for: .milliseconds(80))
        #expect(screen.out.isEmpty)
        screen.isClear = true
        #expect(await eventually { screen.out == ["Flaccy for €2"] })
        #expect(screen.prepared.count == 1)
        director.left()
    }

    @Test func aScreenThatLeavesWhileItIsMadeReadyGetsNone() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        let director = screen.director(app)
        screen.meanwhile = { director.left() }
        director.appeared()
        #expect(await eventually { screen.prepared.count == 1 })
        try? await Task.sleep(for: .milliseconds(80))
        #expect(screen.out.isEmpty && director.showing == nil)
    }

    @Test func aScreenThatLeftGetsNoRibbonAndTakesItsOwnAlong() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        let director = screen.director(app)
        director.appeared()
        director.left()
        try? await Task.sleep(for: .milliseconds(80))
        #expect(screen.out.isEmpty)
        director.appeared()
        #expect(await eventually { screen.out.count == 1 })
        director.left()
        #expect(director.showing == nil)
    }

    @Test func aStoppedCampaignIsTakenDownWithoutAWord() async {
        let world = World()
        world.serve([campaignJSON()])
        let app = await ready(world)
        let screen = Screen()
        let director = screen.director(app)
        director.appeared()
        #expect(await eventually { director.showing != nil })
        world.serve([], version: 2)
        await app.refresh(force: true)
        #expect(await eventually { director.showing == nil })
        #expect(screen.opened.isEmpty)
        director.left()
    }

    @Test func theInspectorSaysWhatShowsAndWhyNot() async {
        let world = World()
        world.isTestInstall = true
        world.serve([campaignJSON(), campaignJSON("later", ["order": 200, "where": ["crown", "ribbon", "paywall"]]), campaignJSON("swedes", ["who": ["tiers": ["free"], "countries": ["SE"]]])])
        let app = await ready(world)
        #expect(app.isInspectable)
        #expect(app.reports.map(\.id) == ["swedes", "winter", "later"])
        #expect(app.reports.map(\.verdict) == ["country", "fits", "outranked"])
        let winner = app.reports[1]
        #expect(winner.price == "€2" && winner.regular == "€3" && winner.places == winner.asked)
        #expect(MidgarOffersInspectorText.lines(winner).contains("€2 instead of €3"))
    }

    @Test func theRegularPriceIsCutOutOfItsSentence() {
        let around = MidgarOffersUIStrings.aroundRegularPrice("€9.99")
        #expect(around.before + "€9.99" + around.after == MidgarOffersUIStrings.regularPrice("€9.99"))
    }
}
