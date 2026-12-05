import CoreGraphics
import Foundation
import Testing
@testable import MidgarCommerceUI

@Suite struct PhoneHandoffTests {
    private typealias Schedule = MidgarPhoneHandoffSchedule

    @Test func theWatchReadsStoreKitEveryFewSecondsAndTheLedgerEveryTenthTime() {
        let steps = (0..<20).compactMap { Schedule.step($0) }
        #expect(steps.count == 20)
        #expect(steps.enumerated().filter { $0.element == .full }.map(\.offset) == [9, 19])
        #expect(Schedule.interval == .seconds(3))
    }

    @Test func theWatchEndsAfterTwentyMinutes() {
        let last = Int(Schedule.lifetime / Schedule.interval) - 1
        #expect(Schedule.step(last) != nil)
        #expect(Schedule.step(last + 1) == nil)
        #expect(last + 1 == 400)
    }

    @Test func theCodeIsSquareAndSmallEnoughToReadFromTheSofa() throws {
        let url = try #require(URL(string: "https://midgarcorp.cc/solar-beam/tv/"))
        let code = try #require(MidgarPhoneHandoffPanel.code(for: url))
        #expect(code.width == code.height)
        let modules = code.width - 2
        #expect(modules <= 33)
        #expect(MidgarPhoneHandoffPanel.codeSide / CGFloat(code.width) >= 5)
    }
}
