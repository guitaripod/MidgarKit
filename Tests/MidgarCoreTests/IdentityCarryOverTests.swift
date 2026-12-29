import Foundation
import Testing
@testable import MidgarCore

private let session = StoredSession(refreshToken: "refresh-old", keyId: "key-device", midgarId: "id-shared")

/// The access token of one run of the app in the next.
@Suite struct IdentityCarryOverTests {
    private let first = freshToken("app_attest")
    private let second = freshToken("development")

    /// An app that has asked for its token once.
    private func run() async throws -> IdentityHarness {
        let harness = try IdentityHarness(attested: true, session: session)
        harness.enqueue(.json(200, sessionJSON(midgarId: "id-merged", accessToken: first, refreshToken: "refresh-1")))
        #expect(try await harness.identity.accessToken() == first)
        harness.enqueue(.json(200, sessionJSON(midgarId: "id-merged", accessToken: second, refreshToken: "refresh-2")))
        return harness
    }

    @Test func aRunWithinTheHourAsksForNothingAndSignsNothing() async throws {
        let harness = try await run()
        harness.clock.advance(3600 - 61)
        let next = harness.restarted()

        #expect(try await next.accessToken() == first)
        #expect(try await next.tier == .appAttest)
        #expect(try await next.midgarId == "id-merged")
        #expect(harness.paths == ["POST /v1/identity/refresh"])
        #expect(harness.attestation.assertions.count == 1)
    }

    @Test func aRunInTheTokensLastMinuteRefreshes() async throws {
        let harness = try await run()
        harness.clock.advance(3600 - 60)

        #expect(try await harness.restarted().accessToken() == second)
        #expect(try harness.storedSession()?.refreshToken == "refresh-2")
        #expect(try harness.storedAccess() == StoredAccess(
            token: second, issuedAt: harness.clock.now, expiresAt: harness.clock.now.addingTimeInterval(3600)
        ))
    }

    @Test func aRunAfterTheClockWasSetBackRefreshes() async throws {
        let harness = try await run()
        harness.clock.advance(-1)

        #expect(try await harness.restarted().accessToken() == second)
    }

    @Test func aCarriedTokenTheServiceRefusesIsNotTakenFromTheKeychainAgain() async throws {
        let harness = try await run()
        let next = harness.restarted()
        #expect(try await next.accessToken() == first)

        await next.invalidateAccessToken(ifRejected: first)

        #expect(try await next.accessToken() == second)
        #expect(harness.paths == ["POST /v1/identity/refresh", "POST /v1/identity/refresh"])
    }

    @Test func aDeletionThatWaitsForItsAnswerCarriesNothingOver() async throws {
        let harness = try await run()
        var stored = try #require(try harness.store.readSession())
        stored.deleteSentAt = harness.clock.now
        try harness.store.writeSession(stored)

        #expect(try await harness.restarted().accessToken() == second)
    }

    @Test func aSessionAnOlderBuildStoredIsReadAndRefreshed() async throws {
        let harness = try IdentityHarness(attested: true)
        let old = #"{"refreshToken":"refresh-old","keyId":"key-device","midgarId":"id-shared"}"#
        try harness.keychain.write(Data(old.utf8), to: .session(appID: IdentityHarness.appID))
        harness.enqueue(.json(200, sessionJSON(midgarId: "id-shared", accessToken: first, refreshToken: "refresh-1")))

        #expect(try await harness.identity.accessToken() == first)
        #expect(try harness.storedAccess()?.token == first)
    }
}
