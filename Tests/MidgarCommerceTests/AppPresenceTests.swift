import Foundation
import Testing
@testable import MidgarCommerce

@Suite struct AppPresenceTests {
    private func presence(gates: Bool = true) -> (AppPresence, NotificationCenter) {
        let center = NotificationCenter()
        return (AppPresence(gates: gates, center: center), center)
    }

    @Test func aLaunchTheSystemMadeInTheBackgroundCountsNoFailure() {
        let (presence, _) = presence()
        let mark = presence.mark()
        #expect(!presence.stayedInFront(since: mark))
    }

    @Test func aColdLaunchInFrontCountsAFailureThatArrivesOnceActive() {
        let (presence, center) = presence()
        let mark = presence.mark()
        center.post(name: AppPresence.becameActive, object: nil)
        #expect(presence.stayedInFront(since: mark))
    }

    @Test func leavingTheForegroundMidRequestCountsNoFailure() {
        let (presence, center) = presence()
        center.post(name: AppPresence.becameActive, object: nil)
        let mark = presence.mark()
        center.post(name: AppPresence.resignedActive, object: nil)
        center.post(name: AppPresence.becameActive, object: nil)
        #expect(!presence.stayedInFront(since: mark))
    }

    @Test func aBackgroundWakeBroughtForwardMidRequestCountsNoFailure() {
        let (presence, center) = presence()
        let mark = presence.mark()
        center.post(name: AppPresence.enteringForeground, object: nil)
        center.post(name: AppPresence.becameActive, object: nil)
        #expect(!presence.stayedInFront(since: mark))
        let next = presence.mark()
        #expect(presence.stayedInFront(since: next))
    }

    @Test func aMacCountsEveryFailure() {
        let (presence, center) = presence(gates: false)
        let mark = presence.mark()
        center.post(name: AppPresence.resignedActive, object: nil)
        #expect(presence.stayedInFront(since: mark))
    }
}
