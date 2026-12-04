import Testing
@testable import MidgarStage

struct MidgarHeroDirectorTests {
    private let look = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF8A3D)], arrangement: .fan)

    private func frame(_ moment: MidgarHeroMoment, look: MidgarHeroLook? = nil) -> MidgarHeroFrame {
        MidgarHeroDirector.frame(look: look ?? self.look, moment: moment, aspect: 1.8)
    }

    @Test func theSameMomentAlwaysGivesTheSameFrame() {
        let moment = MidgarHeroMoment(time: 3.7, cardShapes: [1, 0.7, 1.5], cardsShownAt: 0.2, pulsedAt: 3.5, tiltX: 0.3)
        #expect(frame(moment) == frame(moment))
    }

    @Test func cardsArriveAtTheDisplaysFastestRateAndHangFarthestFirst() {
        let entering = frame(MidgarHeroMoment(time: 1.2, cardShapes: [1, 1, 1, 1, 1], cardsShownAt: 1.0))
        #expect(entering.pace == .full)
        #expect(entering.poses.count == 5)
        #expect(entering.poses.map(\.z) == entering.poses.map(\.z).sorted())
        #expect(entering.focusHalfWidth > 0)
    }

    @Test func everyArrangementHangsOnlyAsManyCardsAsItCanShow() {
        let crowd = MidgarHeroMoment(time: 9, cardShapes: Array(repeating: 1.0, count: 30), cardsShownAt: 0)
        let palette = [MidgarHeroColor(hex: 0xFF8A3D)]
        #expect(frame(crowd, look: MidgarHeroLook(palette: palette, arrangement: .spotlight)).poses.count == 1)
        #expect(frame(crowd, look: MidgarHeroLook(palette: palette, arrangement: .fan)).poses.count == MidgarHeroDirector.mostFanned)
        #expect(frame(crowd, look: MidgarHeroLook(palette: palette, arrangement: .orbit)).poses.count == MidgarHeroDirector.mostOrbiting)
        let wall = frame(crowd, look: MidgarHeroLook(palette: palette, arrangement: .wall(columns: 4))).poses
        #expect(!wall.isEmpty)
        #expect(Set(wall.map(\.card)).isSubset(of: Set(0..<MidgarHeroLook.mostCards)))
    }

    @Test func aStageWithNoCardsAndNothingHappeningRests() {
        let quiet = frame(MidgarHeroMoment(time: 10), look: MidgarHeroLook(palette: [MidgarHeroColor(hex: 0x19E3A1)]))
        #expect(quiet.pace == .rest)
        #expect(quiet.poses.isEmpty)
        #expect(quiet.focusHalfWidth == 0)
        #expect(quiet.fade == 1)
    }

    @Test func musicKeepsTheLightDrifting() {
        let plain = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0x19E3A1)])
        #expect(frame(MidgarHeroMoment(time: 10, energy: 0.5), look: plain).pace == .calm)
        #expect(frame(MidgarHeroMoment(time: 10, energy: 0), look: plain).pace == .rest)
    }

    @Test func aPulseRunsFastWhileItLastsAndThenIsOver() {
        let during = frame(MidgarHeroMoment(time: 5.3, pulsedAt: 5.0))
        #expect(during.pace == .full)
        #expect(abs((during.pulseAge ?? -1) - 0.3) < 1e-9)
        let after = frame(MidgarHeroMoment(time: 5.0 + MidgarHeroDirector.pulseLength + 0.01, pulsedAt: 5.0))
        #expect(after.pulseAge == nil)
    }

    @Test func aCelebrationOutlastsAPulse() {
        let late = frame(MidgarHeroMoment(time: 7.0, pulsedAt: 5.0, celebratedAt: 5.0))
        #expect(late.pulseAge == nil)
        #expect(late.celebrateAge != nil)
        #expect(late.pace == .full)
        #expect(frame(MidgarHeroMoment(time: 5.0 + MidgarHeroDirector.celebrationLength + 0.01, celebratedAt: 5.0)).celebrateAge == nil)
    }

    /// A display that changes its rate can date a frame a little before the one it follows.
    @Test func aPulseDatedJustAheadOfTheClockCountsAsNow() {
        #expect(frame(MidgarHeroMoment(time: 4.95, pulsedAt: 5.0)).pulseAge == 0)
        #expect(frame(MidgarHeroMoment(time: 4.95, pulsedAt: 5.0)).pace == .full)
        #expect(frame(MidgarHeroMoment(time: 5.0 - MidgarHeroDirector.clockSlack - 0.05, pulsedAt: 5.0)).pulseAge == nil)
    }

    @Test func aStillStageNeverMoves() {
        let still = frame(MidgarHeroMoment(time: 5.3, cardShapes: [1, 1], cardsShownAt: 5.2, pulsedAt: 5.0, celebratedAt: 5.1, tiltX: 1, isStill: true))
        #expect(still.pace == .rest)
        #expect(still.pulseAge == nil)
        #expect(still.celebrateAge == nil)
        #expect(still.fade == 1)
        #expect(still.lightTime == MidgarHeroDirector.stillTime)
        let later = frame(MidgarHeroMoment(time: 90, cardShapes: [1, 1], cardsShownAt: 5.2, isStill: true))
        #expect(still.poses == later.poses)
    }

    @Test func lowPowerNeverAsksForTheFastestRate() {
        #expect(frame(MidgarHeroMoment(time: 5.3, pulsedAt: 5.0, savesPower: true)).pace == .calm)
        #expect(frame(MidgarHeroMoment(time: 1.2, cardShapes: [1], cardsShownAt: 1.0, savesPower: true)).pace == .calm)
        #expect(frame(MidgarHeroMoment(time: 40, cardShapes: [1, 1, 1], cardsShownAt: 1.0, savesPower: true)).pace == .rest)
    }

    @Test func aLeanIsWorthTheFastRateOnlyWhileItMoves() {
        let plain = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0x19E3A1)])
        #expect(frame(MidgarHeroMoment(time: 10.1, tiltX: 0.4, tiltMovedAt: 10.0), look: plain).pace == .full)
        #expect(frame(MidgarHeroMoment(time: 10.0 + MidgarHeroDirector.tiltLinger + 0.1, tiltX: 0.4, tiltMovedAt: 10.0), look: plain).pace == .rest)
    }

    // MARK: A hand that can be turned

    private func hand(_ count: Int, at time: Double, turn: MidgarHeroTurn? = nil, isStill: Bool = false) -> MidgarHeroFrame {
        frame(MidgarHeroMoment(time: time, cardShapes: Array(repeating: 0.8, count: count), cardsShownAt: 0, isStill: isStill, turn: turn))
    }

    @Test func twoCardsBothShowAndPassWithoutCrossing() {
        for step in 0..<200 {
            let poses = hand(2, at: 3 + Double(step) * 0.05).poses
            #expect(poses.count == 2)
            #expect(poses.allSatisfy { $0.opacity == 1 })
            let first = poses.first { $0.card == 0 }, second = poses.first { $0.card == 1 }
            #expect((first?.x ?? 1) <= 0)
            #expect((second?.x ?? -1) >= 0)
        }
        let resting = hand(2, at: 5).poses
        #expect(abs((resting.first { $0.card == 1 }?.x ?? 0) - (resting.first { $0.card == 0 }?.x ?? 0)) > 0.2)
    }

    @Test func aLongHandShowsFiveAtOnceAndGivesEveryCardTheFront() {
        var fronts = Set<Int>()
        for step in 0..<400 {
            let frame = hand(9, at: 2 + Double(step) * 0.1)
            #expect(frame.poses.count <= MidgarHeroDirector.mostFanned + 1)
            if let front = frame.front { fronts.insert(front) }
        }
        #expect(fronts == Set(0..<9))
        #expect(hand(9, at: 9.3).poses.count == MidgarHeroDirector.mostFanned)
    }

    @Test func aTurnBringsItsCardToTheFrontAtOnceByTheShorterWayAndThenTheHandMovesOn() throws {
        let asked = 6.0
        let turn = try #require(MidgarHeroDirector.turn(to: 6, of: 7, at: asked, after: nil))
        #expect(turn.from == 1)
        #expect(turn.to == -1)
        #expect(hand(7, at: asked, turn: turn).front == 6)
        let arrived = hand(7, at: asked + MidgarHeroDirector.fanMove + 0.01, turn: turn)
        let nearest = arrived.poses.max { $0.z < $1.z }
        #expect(nearest?.card == 6)
        #expect(abs(nearest?.x ?? 1) < 1e-9)
        let rested = asked + MidgarHeroDirector.fanCycle - 0.05
        #expect(hand(7, at: rested, turn: turn).front == 6)
        #expect(hand(7, at: asked + MidgarHeroDirector.fanMove + MidgarHeroDirector.fanCycle + 0.01, turn: turn).front == 0)
    }

    @Test func aTurnStartsWhereTheHandIsEvenInTheMiddleOfAMove() throws {
        let asked = MidgarHeroDirector.fanCycle - MidgarHeroDirector.fanMove / 2
        let before = MidgarHeroDirector.fanHand(at: asked, turn: nil, isStill: false)
        #expect(before.moving)
        let turn = try #require(MidgarHeroDirector.turn(to: 3, of: 5, at: asked, after: nil))
        #expect(MidgarHeroDirector.fanHand(at: asked, turn: turn, isStill: false).phase == before.phase)
        let landing = MidgarHeroDirector.fanHand(at: asked + MidgarHeroDirector.fanMove, turn: turn, isStill: false)
        #expect(landing.phase == landing.phase.rounded())
        #expect(MidgarHeroDirector.front(of: 5, at: landing.phase) == 3)
        #expect(!landing.moving)
    }

    @Test func aCardThatIsOnItsWayIsNotAskedForTwice() throws {
        #expect(MidgarHeroDirector.turn(to: 1, of: 5, at: 5, after: nil) == nil)
        let turn = try #require(MidgarHeroDirector.turn(to: 4, of: 5, at: 5, after: nil))
        #expect(MidgarHeroDirector.turn(to: 4, of: 5, at: 5.2, after: turn) == nil)
        #expect(MidgarHeroDirector.turn(to: 2, of: 1, at: 5, after: nil) == nil)
        #expect(MidgarHeroDirector.turn(to: 9, of: 5, at: 5, after: nil) == nil)
    }

    @Test func movingAlongGoesOneCardPastTheOneTheHandIsHeadingFor() throws {
        let first = try #require(MidgarHeroDirector.turn(by: 1, of: 4, at: 1, after: nil))
        #expect(first.to == 1)
        let second = try #require(MidgarHeroDirector.turn(by: 1, of: 4, at: 1.1, after: first))
        #expect(second.to == 2)
        #expect(hand(4, at: 1.1, turn: second).front == 2)
        #expect(MidgarHeroDirector.turn(by: 1, of: 1, at: 1, after: nil) == nil)
    }

    @Test func aStillHandShowsTheCardItWasAskedForWithoutTheFlight() throws {
        let turn = try #require(MidgarHeroDirector.turn(to: 3, of: 5, at: 40, after: nil, isStill: true))
        let still = hand(5, at: 40, turn: turn, isStill: true)
        #expect(still.front == 3)
        #expect(still.pace == .rest)
        #expect(still.poses.max { $0.z < $1.z }?.card == 3)
    }

    @Test func oneCardAndAWallNameTheirFrontAsTheyCan() {
        #expect(hand(1, at: 5).front == 0)
        let wall = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF8A3D)], arrangement: .wall(columns: 4))
        let crowd = MidgarHeroMoment(time: 5, cardShapes: Array(repeating: 1.0, count: 12), cardsShownAt: 0)
        #expect(frame(crowd, look: wall).front == nil)
        #expect(frame(MidgarHeroMoment(time: 5)).front == nil)
    }
}

struct MidgarHeroLookTests {
    @Test func aShortPaletteRepeatsToFourColours() {
        let look = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF0000), MidgarHeroColor(hex: 0x0000FF)])
        #expect(look.colours(onDark: true).map(\.red) == [1, 0, 1, 0])
    }

    @Test func aLightSurfaceTakesItsOwnPaletteWhenThereIsOne() {
        let look = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF0000)], paletteOnLight: [MidgarHeroColor(hex: 0x00FF00)])
        #expect(look.colours(onDark: false).first == MidgarHeroColor(hex: 0x00FF00))
        #expect(MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF0000)]).colours(onDark: false).first == MidgarHeroColor(hex: 0xFF0000))
    }

    @Test func anEmptyPaletteIsWhiteAndWildNumbersAreHeldInRange() {
        let look = MidgarHeroLook(palette: [], moteCount: 9000, cardHeight: 4)
        #expect(look.colours(onDark: true) == Array(repeating: MidgarHeroColor(hex: 0xFFFFFF), count: 4))
        #expect(look.moteCount == MidgarHeroLook.mostMotes)
        #expect(look.cardHeight == 0.95)
        #expect(MidgarHeroLook(palette: [], moteCount: -3, cardHeight: 0).moteCount == 0)
    }
}

struct MidgarHeroPlacementTests {
    @Test func aHeroSitsInsideTheSurfaceItsBleedWidens() {
        let placement = MidgarHeroPlacement.framed(width: 360, height: 200, bleedTop: 28, bleedLeft: 24, bleedBottom: 44, bleedRight: 24)
        #expect(abs(placement.scale - 200.0 / 272) < 1e-9)
        #expect(placement.offsetX == 0)
        #expect(abs(placement.offsetY - 16.0 / 272) < 1e-9)
        #expect(placement.aspect == 1.8)
        #expect(abs(placement.fadeTop - 28.0 / 272) < 1e-9)
        #expect(abs(placement.fadeBottom - (44 + 200 * MidgarHeroPlacement.footShare) / 272) < 1e-9)
        #expect(abs(placement.fadeSides - 24.0 / 408) < 1e-9)
    }

    @Test func aRiseGrowsTheSurfaceUpToThePagesTopAndTheFadeStaysAboveIt() {
        let placement = MidgarHeroPlacement.framed(
            width: 360, height: 200, bleedTop: 28, bleedLeft: 24, bleedBottom: 44, bleedRight: 24, rise: 56
        )
        #expect(abs(placement.scale - 200.0 / 328) < 1e-9)
        #expect(abs(placement.offsetY - (44.0 - 84) / 328) < 1e-9)
        #expect(abs(placement.fadeTop - 28.0 / 328) < 1e-9)
        #expect(abs((placement.rise ?? 0) - 0.56) < 1e-9)
        let kept = MidgarHeroPlacement.framed(width: 360, height: 200, bleedTop: 28, bleedLeft: 24, bleedBottom: 44, bleedRight: 24)
        #expect(kept.rise == nil)
        let atTheTop = MidgarHeroPlacement.framed(
            width: 360, height: 200, bleedTop: 28, bleedLeft: 24, bleedBottom: 44, bleedRight: 24, rise: 0
        )
        #expect(atTheTop.rise == 0)
        #expect(atTheTop.scale == kept.scale)
    }

    @Test func aHeroWithNoBleedStillFades() {
        let placement = MidgarHeroPlacement.framed(width: 300, height: 150, bleedTop: 0, bleedLeft: 0, bleedBottom: 0, bleedRight: 0)
        #expect(placement.scale == 1)
        #expect(placement.fadeTop > 0)
        #expect(placement.fadeSides > 0)
    }

    @Test func anUnevenBleedMovesTheHeroOffCentre() {
        let placement = MidgarHeroPlacement.framed(width: 300, height: 150, bleedTop: 10, bleedLeft: 40, bleedBottom: 10, bleedRight: 0)
        #expect(placement.offsetX > 0)
        #expect(placement.offsetY == 0)
    }
}

#if canImport(SwiftUI)
struct MidgarHeroMemoryTests {
    @Test func theFirstPlanToArriveIsNotAChange() {
        let memory = MidgarHeroMemory(pulse: nil, celebration: 0)
        #expect(!memory.takesPulse("yearly"))
        #expect(!memory.takesPulse("yearly"))
        #expect(memory.takesPulse("lifetime"))
        #expect(!memory.takesPulse("lifetime"))
    }

    @Test func aPlanKnownFromTheStartPulsesOnItsFirstChange() {
        let memory = MidgarHeroMemory(pulse: "yearly", celebration: 0)
        #expect(memory.takesPulse("lifetime"))
    }

    @Test func aCardIsBroughtOnlyWhenTheAppNamesAnotherThanTheHeroLastSaid() {
        let memory = MidgarHeroMemory(pulse: nil, celebration: nil)
        #expect(memory.takesFront(nil) == nil)
        #expect(memory.hears(front: "widgets"))
        #expect(!memory.hears(front: "widgets"))
        #expect(memory.takesFront("widgets") == nil)
        #expect(memory.takesFront("wallpaper") == "wallpaper")
        #expect(!memory.hears(front: "wallpaper"))
        #expect(memory.hears(front: "ambient"))
        #expect(memory.takesFront("wallpaper") == "wallpaper")
    }

    @Test func everyNewPurchaseCelebratesOnce() {
        let memory = MidgarHeroMemory(pulse: nil, celebration: 0)
        #expect(!memory.takesCelebration(0))
        #expect(memory.takesCelebration(1))
        #expect(!memory.takesCelebration(1))
        #expect(memory.takesCelebration(2))
    }
}
#endif
