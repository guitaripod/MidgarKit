import Foundation
import MidgarCore
import Testing
@testable import MidgarIntelligence

@Suite struct FaultTests {
    @Test func aMissingAllowanceOrALimitMapsToQuota() {
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.needsCredits) == .quota)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.rateLimited(retryAfter: 60)) == .quota)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.paymentRequired(code: "insufficient_credits"))) == .quota)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.rateLimited(retryAfter: nil, code: nil))) == .quota)
    }

    @Test func connectivityMapsToOfflineAndTimeout() {
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.offline)) == .offline)
        #expect(MidgarIntelligenceFault.code(for: URLError(.notConnectedToInternet)) == .offline)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.timeout)) == .timeout)
        #expect(MidgarIntelligenceFault.code(for: URLError(.timedOut)) == .timeout)
    }

    @Test func badResponsesMapToServer() {
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.server(status: 500, code: "internal_error", message: "boom"))) == .server)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.decoding("bad"))) == .server)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.emptyResponse) == .server)
    }

    @Test func aServiceThatDeclinesMapsToRefused() {
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.server(status: MidgarModelRegion.refusalStatus, code: nil, message: "region"))) == .refused)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.unauthorized(code: "invalid_token"))) == .refused)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.disabled) == .refused)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudDisabled) == .refused)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.onDeviceRefused) == .refused)
    }

    @Test func cancelledCallsAreNeverFaults() {
        #expect(MidgarIntelligenceFault.code(for: CancellationError()) == nil)
        #expect(MidgarIntelligenceFault.code(for: URLError(.cancelled)) == nil)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.cloudFailed(.cancelled)) == nil)
    }

    @Test func anyOtherFailureIsUnknown() {
        #expect(MidgarIntelligenceFault.code(for: FakeFailure()) == .unknown)
        #expect(MidgarIntelligenceFault.code(for: MidgarIntelligenceError.onDeviceFailed(errorType: "Test")) == .unknown)
    }
}
