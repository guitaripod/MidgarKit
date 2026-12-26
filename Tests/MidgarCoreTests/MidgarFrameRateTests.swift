import Testing
@testable import MidgarCore
#if canImport(QuartzCore) && !os(watchOS)
import QuartzCore
#endif

struct MidgarFrameRateTests {
    @Test func motionTakesAllTheDisplayHas() {
        for fastest: Float in [60, 90, 120] {
            #expect(MidgarFrameRate.motion.hertz(fastest: fastest) == fastest)
        }
    }

    @Test func noTierAsksForMoreThanTheDisplayHas() {
        for rate in MidgarFrameRate.allCases {
            for fastest: Float in [24, 60, 90, 120] {
                #expect(rate.hertz(fastest: fastest) <= fastest)
            }
        }
    }

    /// A rate that does not divide the display's is delivered as a lower one or an uneven one: a single 40 arrives as 30.
    @Test func everyCalmTierDividesTheDisplaysOwnRate() {
        for rate in [MidgarFrameRate.drift, .ambient, .meter] {
            for fastest: Float in [60, 120] {
                #expect(fastest.truncatingRemainder(dividingBy: rate.hertz(fastest: fastest)) == 0)
            }
        }
    }

    #if canImport(QuartzCore) && !os(watchOS)
    @Test func everyRangeIsOneRate() {
        for rate in MidgarFrameRate.allCases where rate != .follow {
            let range = rate.range(fastest: 120)
            #expect(range.minimum == range.maximum)
            #expect(range.preferred == range.maximum)
        }
    }

    @Test func followLeavesTheChoiceToTheDisplay() {
        #expect(MidgarFrameRate.follow.range(fastest: 120) == .default)
    }

    @MainActor @Test func aViewWithoutAWindowUsesTheMainDisplay() {
        #expect(MidgarFrameRate.motion.range(on: MidgarFrameRateView()) == MidgarFrameRate.motion.range())
        #expect(MidgarFrameRate.ambient.framesPerSecond() == 30)
    }
    #endif
}
