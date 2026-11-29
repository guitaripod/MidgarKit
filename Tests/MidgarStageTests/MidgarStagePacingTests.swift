import Testing
@testable import MidgarStage

struct MidgarStagePacingTests {
    @Test func evenFramesAtTheAskedRateAreAllOnTime() {
        var pacing = MidgarStagePacing()
        for frame in 0...120 { pacing.note(timestamp: Double(frame) / 120, rate: 120) }
        #expect(pacing.frames == 121)
        #expect(pacing.lateFrames == 0)
        #expect(pacing.onTimeRun == 120)
        #expect(abs(pacing.framesPerSecond - 120) < 0.01)
    }

    @Test func aDroppedFrameIsLateAndBreaksTheRun() {
        var pacing = MidgarStagePacing()
        let stamps = [0.0, 1.0 / 120, 2.0 / 120, 4.0 / 120, 5.0 / 120]
        for stamp in stamps { pacing.note(timestamp: stamp, rate: 120) }
        #expect(pacing.lateFrames == 1)
        #expect(pacing.onTimeRun == 1)
        #expect(abs(pacing.longestGap - 2.0 / 120) < 1e-9)
        #expect(pacing.lateDetail.count == 1)
    }

    @Test func aDisplaySettledOnEightyCountsEveryOtherFrameLate() {
        var pacing = MidgarStagePacing()
        var time = 0.0
        for frame in 0..<40 {
            pacing.note(timestamp: time, rate: 120)
            time += frame.isMultiple(of: 2) ? 0.0173 : 0.0077
        }
        #expect(pacing.lateFrames >= 19)
        #expect(pacing.framesPerSecond < 100)
    }

    @Test func aRestartForgetsTheGapAcrossIt() {
        var pacing = MidgarStagePacing()
        pacing.note(timestamp: 0, rate: 120)
        pacing.note(timestamp: 1, rate: 120)
        pacing.restart()
        pacing.note(timestamp: 2, rate: 30)
        pacing.note(timestamp: 2 + 1.0 / 30, rate: 30)
        #expect(pacing.lateFrames == 0)
        #expect(pacing.frames == 2)
        #expect(pacing.summary(rate: 30).hasPrefix("30.0 fps of 30 asked"))
    }
}
