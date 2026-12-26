import Testing
@testable import MidgarStage

struct MidgarStageFootingTests {
    private static let beat = 1.0 / 120

    /// What is said of each frame when they follow one another by so many beats.
    private func words(_ gaps: [Double], in footing: inout MidgarStageFooting, from start: Double = 0) -> [MidgarStageFooting.Word] {
        var time = start
        return gaps.map { gap in
            time += gap * Self.beat
            return footing.note(timestamp: time, rate: 120)
        }
    }

    @Test func evenFramesAreLeftAlone() {
        var footing = MidgarStageFooting()
        #expect(words(Array(repeating: 1, count: 600), in: &footing).allSatisfy { $0 == .nothing })
    }

    @Test(arguments: [2.0, 3, 12]) func oneHoldUpIsNoLostStep(length: Double) {
        var footing = MidgarStageFooting()
        let gaps = Array(repeating: 1.0, count: 10) + [length] + Array(repeating: 1, count: 10)
        #expect(words(gaps, in: &footing).allSatisfy { $0 == .nothing })
    }

    @Test(arguments: [(3.0, 0.0), (2, 1), (2.1, 0.9), (2.5, 0.5)]) func twoFramesInThreeBeatsAreToldWithinATenthOfASecond(long: Double, short: Double) throws {
        var footing = MidgarStageFooting()
        let gaps: [Double] = [1, 1] + (0..<16).map { $0.isMultiple(of: 2) ? long : short }
        let first = try #require(words(gaps, in: &footing).firstIndex(of: .touch))
        #expect(gaps[2...first].reduce(0, +) * Self.beat < 0.1)
    }

    @Test func everyLateFrameIsAnotherTryUntilTheStepIsBack() {
        var footing = MidgarStageFooting()
        let said = words([1, 3, 0, 3, 0, 3, 0, 3, 0, 1, 1, 1, 1, 1, 1, 1], in: &footing)
        #expect(said.filter { $0 == .touch }.count == 2)
        let back = said.compactMap { if case .back(let seconds) = $0 { seconds } else { nil } }
        #expect(back.count == 1)
        #expect(abs((back.first ?? 0) - 8 * Self.beat) < 1e-9)
        #expect(said.last == .nothing)
    }

    @Test func aDisplayThatCannotKeepUpIsLeftAloneForAWhile() {
        var footing = MidgarStageFooting()
        let slow = Array(repeating: 2.0, count: 100)
        #expect(words(slow, in: &footing).filter { $0 == .touch }.count == 12)
        #expect(words(slow, in: &footing, from: 5).filter { $0 == .touch }.count == 12)
    }

    @Test func aRestartForgetsTheGapAcrossIt() {
        var footing = MidgarStageFooting()
        _ = words([1, 3, 0, 3, 0], in: &footing)
        footing.restart()
        #expect(words([1, 3, 0, 3, 0, 1], in: &footing, from: 9).allSatisfy { $0 == .nothing })
    }
}
