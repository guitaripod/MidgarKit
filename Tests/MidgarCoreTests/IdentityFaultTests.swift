import Foundation
import Testing
@testable import MidgarCore

@Suite struct IdentityFaultTests {
    @Test func connectivityMapsToOfflineAndTimeout() {
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.offline)) == .offline)
        #expect(MidgarIdentity.faultCode(for: URLError(.notConnectedToInternet)) == .offline)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.attestation(.unavailable)) == .offline)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.timeout)) == .timeout)
        #expect(MidgarIdentity.faultCode(for: URLError(.timedOut)) == .timeout)
    }

    @Test func aServiceThatDeclinesMapsToRefused() {
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.unauthorized(code: "invalid_token"))) == .refused)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.tokenUnavailable(isTransient: false))) == .refused)
    }

    @Test func badResponsesMapToServer() {
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.server(status: 500, code: nil, message: "boom"))) == .server)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.http(.decoding("bad"))) == .server)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.malformedResponse) == .server)
    }

    @Test func otherFailuresUseTheClosedSet() {
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.corruptSharedItem) == .corrupt)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.attestation(.unsupported)) == .unsupported)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.keychain(status: -34018)) == .unknown)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityError.credentialPendingSync) == .unknown)
        #expect(MidgarIdentity.faultCode(for: FakeIdentityFailure()) == .unknown)
    }

    @Test func cancellationAndTheGoneSignalAreNeverFaults() {
        #expect(MidgarIdentity.faultCode(for: CancellationError()) == nil)
        #expect(MidgarIdentity.faultCode(for: URLError(.cancelled)) == nil)
        #expect(MidgarIdentity.faultCode(for: MidgarHTTPError.cancelled) == nil)
        #expect(MidgarIdentity.faultCode(for: MidgarIdentityGone()) == nil)
    }
}

private struct FakeIdentityFailure: Error {}
