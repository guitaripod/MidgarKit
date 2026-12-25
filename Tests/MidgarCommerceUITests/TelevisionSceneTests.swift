import CoreGraphics
import Foundation
import Testing
@testable import MidgarCommerce
@testable import MidgarCommerceUI

/// What the television's scene layout says on a plan's button, and how it breaks its row of benefits.
@Suite struct TelevisionSceneTests {
    private func plan(_ id: String, presentations: [String: MidgarTrialPresentation] = [:]) throws -> MidgarPlan {
        try #require(PlanFixtures.catalog(presentations: presentations).plan(id: id))
    }

    @Test func eachPlanHasOneLineUnderItsPrice() throws {
        #expect(try plan(PlanFixtures.yearly).sceneLine.contains("$3.33"))
        #expect(try plan(PlanFixtures.monthly).sceneLine == MidgarCommerceUIStrings.cancelAnytime)
        #expect(try plan(PlanFixtures.lifetime).sceneLine == MidgarCommerceUIStrings.payOnceKeepForever)
    }

    @Test func anIntroductoryOfferIsWhatThePlansLineStates() throws {
        let trial = PlanFixtures.trial(PlanFixtures.yearly)
        #expect(try plan(PlanFixtures.yearly, presentations: [PlanFixtures.yearly: trial]).sceneLine == trial.summary)
    }

    @Test func familySharingIsSaidOnlyWhenEveryPlanCoversTheFamily() {
        #expect(!PlanFixtures.catalog().isFamilyShareable)
        #expect(PlanFixtures.catalog(products: [PlanFixtures.lifetimeProduct]).isFamilyShareable)
        #expect(!PlanFixtures.catalog(products: []).isFamilyShareable)
    }

    @Test func phrasesThatFitStandInOneRow() {
        #expect(MidgarWrappingRows.balancedRows(widths: [100, 100, 100], spacing: 10, limit: 320) == [[0, 1, 2]])
        #expect(MidgarWrappingRows.balancedRows(widths: [], spacing: 10, limit: 320).isEmpty)
    }

    @Test func aRowThatRunsOverIsSharedOutInsteadOfLeavingOnePhraseAlone() {
        #expect(MidgarWrappingRows.rows(widths: [100, 100, 100, 100, 100], spacing: 10, limit: 450) == [[0, 1, 2, 3], [4]])
        #expect(MidgarWrappingRows.balancedRows(widths: [100, 100, 100, 100, 100], spacing: 10, limit: 450) == [[0, 1, 2], [3, 4]])
    }

    @Test func aPhraseWiderThanTheScreenKeepsARowOfItsOwn() {
        #expect(MidgarWrappingRows.balancedRows(widths: [500, 100], spacing: 10, limit: 300) == [[0], [1]])
    }
}
