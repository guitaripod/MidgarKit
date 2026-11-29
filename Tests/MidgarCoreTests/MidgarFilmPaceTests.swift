import Foundation
import Testing
@testable import MidgarCore

@Suite struct MidgarFilmPaceTests {
    @Test func aLaunchThatDoesNotAskRunsAtLifeSpeed() {
        #expect(MidgarFilmPace.factor(in: [:]) == 1)
    }

    @Test(arguments: [("2", 2.0), ("4", 4.0), ("16", 16.0)])
    func aWholeNumberOfTimesIsThePace(asked: String, pace: Double) {
        #expect(MidgarFilmPace.factor(in: ["MIDGAR_FILM_SLOW": asked]) == pace)
    }

    @Test(arguments: ["", "0", "1", "-4", "17", "2.5", "four", " 4"])
    func anythingElseIsLifeSpeed(asked: String) {
        #expect(MidgarFilmPace.factor(in: ["MIDGAR_FILM_SLOW": asked]) == 1)
    }

    @Test func theTestRunItselfIsAtLifeSpeed() {
        #expect(MidgarFilmPace.factor == 1)
        #expect(!MidgarFilmPace.isSlowed)
        #expect(MidgarFilmPace.appTime(3) == 3)
        #expect(MidgarFilmPace.stretched(3) == 3)
        #expect(MidgarFilmPace.stretched(Duration.milliseconds(2250)) == .milliseconds(2250))
    }
}
