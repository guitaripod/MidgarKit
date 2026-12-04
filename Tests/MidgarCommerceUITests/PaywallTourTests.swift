#if os(macOS) || os(iOS)
import MidgarStage
import SwiftUI
import Testing
@testable import MidgarCommerce
@testable import MidgarCommerceUI

@Suite @MainActor struct PaywallTourTests {
    private static let stops = [
        MidgarPaywallFeature(symbol: "photo.stack", title: "Full library, with collections, captions and live status", card: "library"),
        MidgarPaywallFeature(symbol: "square.grid.2x2", title: "A widget", detail: "A new picture every day", card: "widget"),
        MidgarPaywallFeature(symbol: "sparkles", title: "Unlimited AI facts", card: "facts"),
    ]

    private static let stage = MidgarPaywallArtwork.stage(MidgarPaywallStage(look: MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFFC740)], arrangement: .fan)))

    private struct TilesHarness: View {
        let catalog: MidgarPlanCatalog
        let selectedID: String
        @FocusState private var focus: MidgarPaywallFocus?

        var body: some View {
            MidgarPlanTiles(plans: catalog.plans, selectedID: selectedID, isEnabled: true, select: { _ in }, focus: $focus)
                .padding(16)
        }
    }

    private struct BarHarness: View {
        let plan: MidgarPlan?
        @FocusState private var focus: MidgarPaywallFocus?

        var body: some View {
            MidgarPurchaseBar(
                plan: plan, density: .links,
                links: MidgarPaywallLinks(termsOfUse: URL(string: "https://example.com/terms")!, privacyPolicy: URL(string: "https://example.com/privacy")!),
                isPurchasing: false, isRestoring: false, purchase: {}, restore: {}, pricesButton: true, focus: $focus
            )
        }
    }

    private var platform: String {
        #if os(macOS)
        "mac"
        #else
        "ios"
        #endif
    }

    private func check<Content: View>(_ name: String, size: CGSize, _ content: Content) throws {
        let light = try renderPaywallPart(content, size: size, dark: false)
        let dark = try renderPaywallPart(content, size: size, dark: true)
        try PaywallSnapshotSink.write(light, name: "\(platform)-\(name)-light.png")
        try PaywallSnapshotSink.write(dark, name: "\(platform)-\(name)-dark.png")
        #expect(distinctColors(in: light) > 2, "\(name) light rendered blank")
        #expect(distinctColors(in: dark) > 2, "\(name) dark rendered blank")
        #expect(light != dark, "\(name) looks the same in light and dark")
    }

    @Test func aPaywallToursOnlyWhenAStageHeroHasACardForABenefit() {
        let plain = [MidgarPaywallFeature(symbol: "sparkles", title: "Unlimited AI facts")]
        #expect(MidgarPaywallHero(title: "Go Pro", artwork: Self.stage, features: Self.stops).isTour)
        #expect(!MidgarPaywallHero(title: "Go Pro", artwork: Self.stage, features: plain).isTour)
        #expect(!MidgarPaywallHero(title: "Go Pro", artwork: .symbol("sparkles"), features: Self.stops).isTour)
        #expect(MidgarPaywallHero(title: "Go Pro", artwork: Self.stage, features: Self.stops + plain).tourStops == Self.stops)
    }

    @Test func aToursHeroIsTallerOnlyWhereTheWindowHasTheRoom() {
        #expect(MidgarPaywallPitch.stageHeight(isCompact: true, windowHeight: 750, captionsTour: true) == 225)
        #expect(MidgarPaywallPitch.stageHeight(isCompact: true, windowHeight: 750) == 187.5)
        #expect(MidgarPaywallPitch.stageHeight(isCompact: true, windowHeight: 647, captionsTour: true) == MidgarPaywallPitch.stageHeight(isCompact: true, windowHeight: 647))
        #expect(MidgarPaywallPitch.stageHeight(isCompact: true, windowHeight: 1200, captionsTour: true) == 270)
    }

    @Test func thePricedButtonStatesThePriceAndKeepsOnlyALineThatSaysMore() throws {
        let plain = PlanFixtures.catalog(presentations: [:], oneTimeNote: "Yours on every device.")
        let monthly = try #require(plain.plan(id: PlanFixtures.monthly))
        #expect(monthly.pricedButton.title == "Continue · $4.99/month")
        #expect(monthly.pricedButton.offerLine == nil)
        let lifetime = try #require(plain.plan(id: PlanFixtures.lifetime))
        #expect(lifetime.pricedButton.title == "Continue · $79.99")
        #expect(lifetime.pricedButton.offerLine == lifetime.offerLine)
        let trial = try #require(PlanFixtures.catalog().plan(id: PlanFixtures.yearly))
        #expect(trial.pricedButton.title == trial.ctaTitle)
        #expect(trial.pricedButton.offerLine == trial.offerLine)
    }

    @Test func theTilesRenderEveryPlanWithItsPriceAndTheChosenPlansLines() throws {
        let catalog = PlanFixtures.catalog(presentations: [:])
        #expect(catalog.plans.map(\.priceLine) == ["$39.99/year", "$4.99/month", "$79.99"])
        try check("plan-tiles", size: CGSize(width: 375, height: 220), TilesHarness(catalog: catalog, selectedID: PlanFixtures.yearly))
        try check("plan-tiles-lifetime", size: CGSize(width: 375, height: 220), TilesHarness(catalog: catalog, selectedID: PlanFixtures.lifetime))
        try check("plan-tiles-narrow-large-text", size: CGSize(width: 320, height: 260), TilesHarness(catalog: catalog, selectedID: PlanFixtures.monthly).environment(\.dynamicTypeSize, .xxxLarge))
    }

    @Test func thePricedPurchaseBarRendersForAPlainPlanATrialAndAOneTimeProduct() throws {
        let plain = PlanFixtures.catalog(presentations: [:], oneTimeNote: "Yours on every device.")
        try check("priced-bar", size: CGSize(width: 375, height: 200), BarHarness(plan: plain.plan(id: PlanFixtures.yearly)))
        try check("priced-bar-lifetime", size: CGSize(width: 375, height: 240), BarHarness(plan: plain.plan(id: PlanFixtures.lifetime)))
        try check("priced-bar-trial", size: CGSize(width: 375, height: 220), BarHarness(plan: PlanFixtures.catalog().plan(id: PlanFixtures.yearly)))
    }

    @Test func theCaptionNamesTheCardInFrontAndTheRowsMarkIt() throws {
        try check("tour-caption", size: CGSize(width: 375, height: 140), MidgarPaywallTourCaption(features: Self.stops, front: .constant("widget")).padding(16))
        try check("tour-caption-first", size: CGSize(width: 375, height: 140), MidgarPaywallTourCaption(features: Self.stops, front: .constant(nil)).padding(16))
        try check(
            "tour-rows", size: CGSize(width: 375, height: 240),
            MidgarPaywallFeatureRows(features: Self.stops, isCompact: true, front: "facts", pick: { _ in }).padding(16)
        )
    }
}
#endif
