import Foundation
import Testing
@testable import MidgarCore

private let appUUID = "5F8A2C1E-0B7D-4E11-9A3C-2D6F4B8E7A10"
private let systemUUID = "0C4D9E22-7A61-4B5F-8E0D-91B3C5A7F2E4"
private let binaries: Set<String> = ["Flaccy", "FlaccyKit"]

private func frame(_ binary: String, _ uuid: String, _ offset: Int, samples: Int = 1, sub: [String] = []) -> String {
    #"{"binaryUUID":"\#(uuid)","offsetIntoBinaryTextSegment":\#(offset),"sampleCount":\#(samples),"binaryName":"\#(binary)","address":4096,"subFrames":[\#(sub.joined(separator: ","))]}"#
}

private func crash(
    meta: String = #""exceptionType":1,"signal":11,"terminationReason":"Namespace SIGNAL, Code 11 Segmentation fault: 11","appVersion":"2.1.3","appBuildVersion":"412","osVersion":"iPhone OS 27.1 (25B80)","deviceType":"iPhone17,3","bundleIdentifier":"com.midgarcorp.flaccy","virtualMemoryRegionInfo":"0 is not in any region. Bytes before following region: 4000""#,
    root: String? = nil
) -> String {
    let chain = root ?? frame("libswiftCore.dylib", systemUUID, 9_912, sub: [frame("Flaccy", appUUID.lowercased(), 482_112, sub: [frame("FlaccyKit", appUUID, 77_120, sub: [frame("UIKitCore", systemUUID, 5)])])])
    return #"{"callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":false,"callStackRootFrames":[\#(frame("libsystem_kernel.dylib", systemUUID, 1))]},{"threadAttributed":true,"callStackRootFrames":[\#(chain)]}]},"diagnosticMetaData":{\#(meta)}}"#
}

private func payload(crashes: [String] = [], hangs: [String] = [], extra: String = "", window: String? = nil) -> Data {
    Data(#"{"version":"1.0.0","timeStampBegin":"\#(window ?? "2026-11-20 00:00:00 +0000")","timeStampEnd":"\#(window ?? "2026-11-21 00:00:00 +0000")","crashDiagnostics":[\#(crashes.joined(separator: ","))],"hangDiagnostics":[\#(hangs.joined(separator: ","))]\#(extra)}"#.utf8)
}

private func cards(_ data: Data, trail: MidgarTrailSnapshot? = nil) -> [MidgarCrashCard] {
    MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: binaries, trail: trail)
}

private func day(_ text: String) -> Date {
    let formatter = ISO8601DateFormatter()
    return formatter.date(from: text) ?? Date(timeIntervalSince1970: 0)
}

@Suite struct CrashCardTests {
    @Test func aCrashBecomesACardOfNamesAddressesAndWhereItRan() throws {
        let card = try #require(cards(payload(crashes: [crash()])).first)
        #expect(card.kind == .crash)
        #expect(card.type == "EXC_BAD_ACCESS")
        #expect(card.signal == "SIGSEGV")
        #expect(card.code == "Namespace SIGNAL, Code 11 Segmentation fault: 11")
        #expect(card.version == "2.1.3")
        #expect(card.build == "412")
        #expect(card.os == "27.1")
        #expect(card.device == "iPhone17,3")
        #expect(card.trail == nil)
        #expect(card.frames == [
            MidgarCrashFrame(binary: "libswiftCore.dylib", uuid: systemUUID, offset: 9_912, inApp: false),
            MidgarCrashFrame(binary: "Flaccy", uuid: appUUID, offset: 482_112, inApp: true),
            MidgarCrashFrame(binary: "FlaccyKit", uuid: appUUID, offset: 77_120, inApp: true),
            MidgarCrashFrame(binary: "UIKitCore", uuid: systemUUID, offset: 5, inApp: false)
        ])
    }

    @Test func itIsSentInTheShapeTheServerChecks() throws {
        let card = try #require(cards(payload(crashes: [crash()])).first)
        let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(card)) as? [String: Any])
        #expect(Set(object.keys) == ["kind", "type", "signal", "code", "frames", "version", "build", "os", "device"])
        let frames = try #require(object["frames"] as? [[Any]])
        #expect(frames[1][0] as? String == "Flaccy")
        #expect(frames[1][1] as? String == appUUID)
        #expect(frames[1][2] as? Int == 482_112)
        #expect(frames[1][3] as? Int == 1)
        #expect(frames[0][3] as? Int == 0)
        #expect(try JSONDecoder().decode(MidgarCrashCard.self, from: JSONEncoder().encode(card)) == card)
    }

    @Test func nothingOfTheMemoryMapTheBundleOrTheExceptionMessageIsKept() throws {
        let meta = #""exceptionType":"10","signal":"6","objectiveCexceptionReason":{"composedMessage":"index 5 beyond bounds for marcus@example.com","formatString":"index %lu beyond bounds for %@","arguments":["5","marcus@example.com"],"exceptionType":"NSException","className":"NSArray","exceptionName":"NSRangeException"},"virtualMemoryRegionInfo":"secret","bundleIdentifier":"com.midgarcorp.flaccy","regionFormat":"FI""#
        let card = try #require(cards(payload(crashes: [crash(meta: meta)])).first)
        #expect(card.type == "EXC_CRASH")
        #expect(card.signal == "SIGABRT")
        #expect(card.objcName == "NSRangeException")
        #expect(card.objcClass == "NSArray")
        let text = String(decoding: try JSONEncoder().encode(card), as: UTF8.self)
        for leak in ["marcus", "beyond bounds", "secret", "com.midgarcorp", "FI\""] {
            #expect(!text.contains(leak))
        }
    }

    @Test func textThatIsNotWhatItShouldBeIsLeftOut() throws {
        let meta = #""exceptionType":99,"signal":77,"terminationReason":"<RBSTerminateContext| domain:10 code:0x8BADF00D /Users/marcus/x ä>","appVersion":"2.1 beta","appBuildVersion":"1.2.3","osVersion":"unknown","deviceType":"my phone","objectiveCexceptionReason":{"exceptionName":"bad name!","className":"9Class"}"#
        let card = try #require(cards(payload(crashes: [crash(meta: meta)])).first)
        #expect(card.type == "EXC_99")
        #expect(card.signal == "SIG77")
        #expect(card.code == "<RBSTerminateContext domain:10 code:0x8BADF00D Usersmarcusx >")
        #expect(card.version == nil)
        #expect(card.build == nil)
        #expect(card.os == nil)
        #expect(card.device == nil)
        #expect(card.objcName == nil)
        #expect(card.objcClass == nil)
    }

    @Test(arguments: [
        (
            #"<RBSTerminateContext| domain:10 code:0x8BADF00D explanation:[app<com.marcusziade.knowtheflag>:1133] Failed to terminate gracefully after 5.0s\nProcessVisibility: Unknown\nProcessState: Running\nWatchdogEvent: process-exit\nWatchdogVisibility: Background\nWatchdogCPUStatistics: (\n\"Elapsed total CPU time (seconds): 10.500 (user 7.060, system 3.440), 52% CPU\",\n\"Elapsed application CPU time (seconds): 4.980, 25% CPU\"\n) reportType:CrashLog maxTerminationResistance:Interactive>"#,
            "0x8BADF00D Failed to terminate gracefully after 5.0s, Background, app CPU 4.980s, all CPU 10.500s"
        ),
        (
            #"<RBSTerminateContext| domain:10 code:0x8BADF00D explanation:scene-create watchdog transgression: app<com.guitaripod.helia((null))>:23568 exhausted real (wall clock) time allowance of 20.05 seconds\nProcessVisibility: Foreground\nProcessState: Running\nWatchdogEvent: scene-create\nWatchdogCPUStatistics: (\n\"Elapsed total CPU time (seconds): 300.700 (user 172.340, system 128.360), 83% CPU\",\n\"Elapsed application CPU time (seconds): 0.246, 0% CPU\"\n) reportType:CrashLog>"#,
            "0x8BADF00D scene-create watchdog transgression, Foreground, app CPU 0.246s, all CPU 300.700s"
        ),
        (
            "<RBSTerminateContext| domain:10 code:0x8BADF00D explanation:app<com.guitaripod.crucible>:13333 Failed to terminate gracefully after 5.0s",
            "0x8BADF00D Failed to terminate gracefully after 5.0s"
        )
    ])
    func aWatchdogReasonKeepsWhatItTimedAndTheProcessorTimeUsed(reason: String, kept: String) throws {
        let card = try #require(cards(payload(crashes: [crash(meta: "\"exceptionType\":10,\"signal\":9,\"terminationReason\":\"\(reason)\"")])).first)
        #expect(card.code == kept)
        #expect(kept.wholeMatch(of: /[A-Za-z0-9 _,.:()<>x-]{1,120}/) != nil)
    }

    @Test func aBuildNumberWrittenAsADateIsKept() throws {
        let card = try #require(cards(payload(crashes: [crash(meta: #""appBuildVersion":"202611280637""#)])).first)
        #expect(card.build == "202611280637")
    }

    @Test func atMostSixteenFramesNearestTheFaultAreKept() throws {
        let deep = (0..<40).reversed().reduce("") { inner, index in frame("Flaccy", appUUID, index, sub: inner.isEmpty ? [] : [inner]) }
        let card = try #require(cards(payload(crashes: [crash(root: deep)])).first)
        #expect(card.frames.count == 16)
        #expect(card.frames.map(\.offset) == Array(0..<16))
    }

    @Test func anAbortDeepInsideTheSystemStillCarriesTheAppsOwnFrames() throws {
        let app = frame("Flaccy", appUUID, 2, sub: [frame("FlaccyKit", appUUID, 1)])
        let root = (0..<16).reversed().reduce(app) { inner, index in frame("UIKitCore", systemUUID, 1_000 + index, sub: [inner]) }
        let card = try #require(cards(payload(crashes: [crash(root: root)])).first)
        #expect(card.frames.count == 18)
        #expect(card.frames.prefix(16).allSatisfy { !$0.inApp })
        #expect(card.frames.suffix(2) == [
            MidgarCrashFrame(binary: "Flaccy", uuid: appUUID, offset: 2, inApp: true),
            MidgarCrashFrame(binary: "FlaccyKit", uuid: appUUID, offset: 1, inApp: true)
        ])
        #expect(card.key == "crash|EXC_BAD_ACCESS||\(appUUID):2|\(appUUID):1")
    }

    @Test func atMostEightOfTheAppsFramesAreCarriedBeyondTheFaultsChain() throws {
        let app = (0..<12).reversed().reduce(frame("Flaccy", appUUID, 12)) { inner, index in frame("Flaccy", appUUID, index, sub: [inner]) }
        let root = (0..<16).reversed().reduce(app) { inner, index in frame("UIKitCore", systemUUID, 1_000 + index, sub: [inner]) }
        let card = try #require(cards(payload(crashes: [crash(root: root)])).first)
        #expect(card.frames.count == 24)
        #expect(card.frames.suffix(8).map(\.offset) == Array(0..<8))
    }

    @Test func aFrameWithoutAUUIDOrOffsetIsSkippedAndACardWithNoFrameIsNotMade() {
        let broken = frame("Flaccy", "not-a-uuid", 1, sub: [frame("Flaccy", appUUID, -4)])
        #expect(cards(payload(crashes: [crash(root: broken)])).isEmpty)
        let mixed = frame("Flaccy", "not-a-uuid", 1, sub: [frame("Flaccy/../x~", appUUID, 8)])
        #expect(cards(payload(crashes: [crash(root: mixed)])).map(\.frames) == [[MidgarCrashFrame(binary: "Flaccy..x", uuid: appUUID, offset: 8, inApp: false)]])
    }

    @Test func aSampledTreeIsReadAlongItsHeaviestPathFromTheLeaf() throws {
        let tree = frame("Flaccy", appUUID, 1, samples: 20, sub: [
            frame("Flaccy", appUUID, 2, samples: 3, sub: [frame("Flaccy", appUUID, 4, samples: 3)]),
            frame("Flaccy", appUUID, 3, samples: 17, sub: [frame("libsystem_kernel.dylib", systemUUID, 5, samples: 17)])
        ])
        let hang = #"{"callStackTree":{"callStackPerThread":false,"callStacks":[{"callStackRootFrames":[\#(tree)]}]},"diagnosticMetaData":{"hangDuration":"20 sec","osVersion":"macOS 27.3 (26D5)","deviceType":"Mac16,1"}}"#
        let card = try #require(cards(payload(hangs: [hang])).first)
        #expect(card.kind == .hang)
        #expect(card.type == nil)
        #expect(card.os == "27.3")
        #expect(card.frames.map(\.offset) == [5, 3, 1])
    }

    @Test(arguments: [true, false])
    func aHangsCardHoldsTheMainThreadAndNotTheOneMarkedAsAttributed(aWorkerIsMarked: Bool) throws {
        let worker = frame("libsystem_pthread.dylib", systemUUID, 100, samples: 40, sub: [frame("Metal", systemUUID, 101, samples: 40)])
        let main = frame("dyld", systemUUID, 200, samples: 40, sub: [frame("Flaccy", appUUID, 201, samples: 40, sub: [frame("libsystem_kernel.dylib", systemUUID, 202, samples: 40)])])
        let stacks = [
            #"{"threadAttributed":\#(aWorkerIsMarked),"callStackRootFrames":[\#(worker)]}"#,
            #"{"threadAttributed":false,"callStackRootFrames":[\#(main)]}"#
        ].joined(separator: ",")
        let hang = #"{"callStackTree":{"callStackPerThread":true,"callStacks":[\#(stacks)]},"diagnosticMetaData":{}}"#
        let card = try #require(cards(payload(hangs: [hang])).first)
        #expect(card.frames.map(\.offset) == [202, 201, 200])
    }

    @Test func aLaunchTreeMarkedPerThreadIsStillReadFromTheLeaf() throws {
        let tree = frame("libsystem_pthread.dylib", systemUUID, 1, samples: 9, sub: [
            frame("UIKitCore", systemUUID, 2, samples: 9, sub: [frame("Flaccy", appUUID, 3, samples: 9)])
        ])
        let launch = #"{"callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":true,"callStackRootFrames":[\#(tree)]}]},"diagnosticMetaData":{}}"#
        let card = try #require(cards(payload(extra: #","appLaunchDiagnostics":[\#(launch)]"#)).first)
        #expect(card.kind == .launch)
        #expect(card.frames.map(\.offset) == [3, 2, 1])
    }

    @Test func everyKindOfDiagnosticGivesItsOwnCardCrashesFirst() {
        let other = #"{"callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":true,"callStackRootFrames":[\#(frame("Flaccy", appUUID, 9))]}]},"diagnosticMetaData":{}}"#
        let data = payload(crashes: [crash()], hangs: [other], extra: #","cpuExceptionDiagnostics":[\#(other)],"diskWriteExceptionDiagnostics":[\#(other)],"appLaunchDiagnostics":[\#(other)]"#)
        #expect(cards(data).map(\.kind) == [.crash, .launch, .hang, .cpu, .disk])
    }

    @Test func aPayloadThatIsNotOneGivesNothing() {
        #expect(cards(Data("not json".utf8)).isEmpty)
        #expect(cards(Data("{}".utf8)).isEmpty)
        #expect(cards(Data(#"{"crashDiagnostics":[{"diagnosticMetaData":{}}]}"#.utf8)).isEmpty)
    }

    @Test func theKeyRestsOnTheAppsOwnFramesAndNotOnWhereItRan() throws {
        let one = try #require(cards(payload(crashes: [crash()])).first)
        let elsewhere = try #require(cards(payload(crashes: [crash(meta: #""exceptionType":1,"osVersion":"iPhone OS 26.0","deviceType":"iPad14,1""#)])).first)
        let other = try #require(cards(payload(crashes: [crash(root: frame("Flaccy", appUUID, 1))])).first)
        #expect(one.key == elsewhere.key)
        #expect(one.key != other.key)
        #expect(one.key == "crash|EXC_BAD_ACCESS||\(appUUID):482112|\(appUUID):77120")
    }
}

@Suite struct CrashTrailTests {
    private let snapshot = MidgarTrailSnapshot(screens: ["library", "album", "Player!", "player"], at: day("2026-11-20T18:30:00Z"))

    @Test func aCrashCarriesTheTrailOfTheRunItEnded() throws {
        let card = try #require(cards(payload(crashes: [crash()]), trail: snapshot).first)
        #expect(card.trail == ["library", "album", "player"])
    }

    @Test func aTrailFromOutsideThePayloadsWindowIsNotPutOnIt() throws {
        var stale = snapshot
        stale.at = day("2026-11-18T10:00:00Z")
        #expect(try #require(cards(payload(crashes: [crash()]), trail: stale).first).trail == nil)
        var edge = snapshot
        edge.at = day("2026-11-21T00:30:00Z")
        #expect(try #require(cards(payload(crashes: [crash()]), trail: edge).first).trail != nil)
    }

    @Test func onlyACrashCarriesATrailAndOnlyTheLastTwentyScreens() throws {
        let other = #"{"callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":true,"callStackRootFrames":[\#(frame("Flaccy", appUUID, 9))]}]},"diagnosticMetaData":{}}"#
        let long = MidgarTrailSnapshot(screens: (0..<30).map { "screen_\($0)" }, at: snapshot.at)
        let made = cards(payload(crashes: [crash()], hangs: [other]), trail: long)
        #expect(made.first?.trail == (10..<30).map { "screen_\($0)" })
        #expect(made.last?.trail == nil)
    }

    @Test func theStoreKeepsTheLastTwentyAndLeavesThemForTheNextRun() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("trail-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let first = MidgarTrailStore(fileURL: file, started: day("2026-11-20T18:00:00Z"))
        #expect(first.previous == nil)
        for index in 0..<25 {
            first.mark("screen_\(index)", at: day("2026-11-20T18:30:00Z"))
        }
        first.waitForWrites()
        #expect(first.current == (5..<25).map { "screen_\($0)" })

        let next = MidgarTrailStore(fileURL: file)
        #expect(next.previous == MidgarTrailSnapshot(screens: (5..<25).map { "screen_\($0)" }, at: day("2026-11-20T18:30:00Z"), started: day("2026-11-20T18:00:00Z")))
        #expect(next.current.isEmpty)
        next.clear()
        next.waitForWrites()
        #expect(MidgarTrailStore(fileURL: file).previous == nil)
    }

    @Test func aRealPayloadsZonelessLocalTimesFindTheTrail() throws {
        let helsinki = try #require(TimeZone(identifier: "Europe/Helsinki"))
        let real = Data(#"{"timeStampBegin":"2026-11-24 20:33:00","timeStampEnd":"2026-11-24 20:33:00","crashDiagnostics":[\#(crash())]}"#.utf8)
        let run = MidgarTrailSnapshot(screens: ["library", "player"], at: day("2026-11-24T18:32:40Z"), started: day("2026-11-24T18:20:00Z"))
        let card = try #require(MidgarCrashCards.cards(fromDiagnosticJSON: real, appBinaries: binaries, trail: run, timeZone: helsinki).first)
        #expect(card.trail == ["library", "player"])
    }

    @Test func aStampedRunCarriesItsTrailHoweverLongItsLastScreenStayedOn() throws {
        let crashed = payload(crashes: [crash()], window: "2026-11-24 23:00:00 +0000")
        let listening = MidgarTrailSnapshot(screens: ["player"], at: day("2026-11-24T18:00:00Z"), started: day("2026-11-24T17:55:00Z"))
        #expect(try #require(cards(crashed, trail: listening).first).trail == ["player"])
    }

    @Test func aRunThatBeganAfterTheCrashLendsItNoTrail() throws {
        let crashed = payload(crashes: [crash()], window: "2026-11-24 18:00:00 +0000")
        let later = MidgarTrailSnapshot(screens: ["player"], at: day("2026-11-24T18:10:00Z"), started: day("2026-11-24T18:05:00Z"))
        #expect(try #require(cards(crashed, trail: later).first).trail == nil)
        let markedAfter = MidgarTrailSnapshot(screens: ["player"], at: day("2026-11-24T18:03:00Z"), started: day("2026-11-24T17:00:00Z"))
        #expect(try #require(cards(crashed, trail: markedAfter).first).trail == nil)
        let sameMinute = MidgarTrailSnapshot(screens: ["player"], at: day("2026-11-24T18:00:40Z"), started: day("2026-11-24T17:00:00Z"))
        #expect(try #require(cards(crashed, trail: sameMinute).first).trail == ["player"])
    }

    @Test func beginningARunStampsTheFileSoAnOlderRunsScreensAreGone() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("trail-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"screens":["album"],"at":785000000}"#.utf8).write(to: file)
        let old = MidgarTrailStore(fileURL: file, started: day("2026-11-24T18:00:00Z"))
        #expect(old.previous == MidgarTrailSnapshot(screens: ["album"], at: Date(timeIntervalSinceReferenceDate: 785_000_000), started: nil))
        old.begin()
        old.waitForWrites()
        let next = MidgarTrailStore(fileURL: file)
        #expect(next.previous == MidgarTrailSnapshot(screens: [], at: day("2026-11-24T18:00:00Z"), started: day("2026-11-24T18:00:00Z")))
    }

    @Test func aScreenIsAShortLowercaseId() {
        for good in ["player", "album_detail", "s2", "a", String(repeating: "a", count: 40)] {
            #expect(MidgarTrail.isScreenID(good))
        }
        for bad in ["", "Player", "my screen", "2fast", "_private", "pl\u{E4}yer", "now-playing", String(repeating: "a", count: 41), "marcus@example.com"] {
            #expect(!MidgarTrail.isScreenID(bad))
        }
    }
}

@Suite struct CrashCardSendingTests {
    private func diagnostics(_ harness: SignalsHarness) -> [CapturedRequest] {
        harness.host.requests.filter { $0.url.path.hasSuffix("/signals/diagnostics") }
    }

    private func sentCards(_ request: CapturedRequest) -> [[String: Any]] {
        guard let body = request.body, let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return []
        }
        return object["cards"] as? [[String: Any]] ?? []
    }

    private var stateFile: (SignalsHarness) -> URL {
        { MidgarSignalsStore(directory: $0.directory, appID: $0.appID).sibling("diagnostics") }
    }

    /// The cards on disk that the server has not answered, sent or not.
    private func waiting(_ harness: SignalsHarness) -> Int {
        let state = MidgarDiagnosticsStore(fileURL: stateFile(harness)).load()
        return state.pending.count + state.sent.reduce(0) { $0 + $1.cards.count }
    }

    /// A payload of one crash at that place in the app.
    private func fault(_ offset: Int) -> Data {
        payload(crashes: [crash(root: frame("Flaccy", appUUID, offset))])
    }

    /// Leaves one card for each of these places in the app, the way earlier runs without a network do.
    private func leave(_ offsets: ClosedRange<Int>, in harness: SignalsHarness) {
        MidgarDiagnosticsStore(fileURL: stateFile(harness)).save(MidgarDiagnosticsState(pending: offsets.flatMap { cards(fault($0)) }))
    }

    /// Where in the app the cards of each request crashed.
    private func sentOffsets(_ harness: SignalsHarness) -> [[Int]] {
        diagnostics(harness).map { sentCards($0).compactMap { ($0["frames"] as? [[Any]])?.first?[2] as? Int } }
    }

    @Test func aPayloadIsSentAsCardsWithThePlatformAndVersionAndNoIdentity() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([acceptedReply])
        let signals = harness.makeSignals()

        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)

        let request = try #require(diagnostics(harness).first)
        #expect(request.method == "POST")
        #expect(request.headers["X-Platform"] == "ios")
        #expect(request.headers["X-App-Version"] == "2.1")
        #expect(request.headers["X-App-ID"] == "dream-eater")
        #expect(request.headers["Authorization"] == nil)
        #expect(sentCards(request).count == 1)
        #expect(sentCards(request).first?["type"] as? String == "EXC_BAD_ACCESS")
        #expect(waiting(harness) == 0)
    }

    @Test func theSameFaultIsTakenOnceADayAndAgainTheNextDay() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([acceptedReply, acceptedReply])
        let signals = harness.makeSignals()

        await signals.recordDiagnosticJSON(payload(crashes: [crash(), crash()]), appBinaries: binaries, trail: nil)
        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(diagnostics(harness).count == 1)
        #expect(sentCards(diagnostics(harness)[0]).count == 1)

        harness.clock.advance(by: 86_400)
        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(diagnostics(harness).count == 2)
    }

    @Test func atMostFiveFaultsAreTakenInADay() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([acceptedReply, acceptedReply])
        let signals = harness.makeSignals()
        let many = (1...8).map { crash(root: frame("Flaccy", appUUID, $0)) }

        await signals.recordDiagnosticJSON(payload(crashes: many), appBinaries: binaries, trail: nil)

        #expect(diagnostics(harness).count == 1)
        #expect(sentCards(diagnostics(harness)[0]).count == 5)
        #expect(waiting(harness) == 0)
    }

    @Test func cardsThatCannotBeSentWaitOnDiskForTheNextLaunch() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([.json(503, "{}")])
        let signals = harness.makeSignals()

        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(waiting(harness) == 1)

        harness.host.enqueue([acceptedReply])
        let relaunched = harness.makeSignals()
        await relaunched.sendPendingCards()
        #expect(diagnostics(harness).count == 2)
        #expect(waiting(harness) == 0)
    }

    @Test func aRequestWhoseAnswerIsLostKeepsItsNumberAndItsCardsAfterARelaunch() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([.failing(.timedOut), .failing(.notConnectedToInternet), acceptedReply])
        await harness.makeSignals().recordDiagnosticJSON(fault(1), appBinaries: binaries, trail: nil)
        await harness.makeSignals().sendPendingCards()
        await harness.makeSignals().sendPendingCards()

        let requests = diagnostics(harness)
        let numbers = requests.compactMap(SignalsHarness.batchNumber(in:))
        #expect(numbers.count == 3)
        #expect(Set(numbers).count == 1)
        #expect(UUID(uuidString: try #require(numbers.first)) != nil)
        #expect(requests.map { sentCards($0).count } == [1, 1, 1])
        #expect(waiting(harness) == 0)
    }

    @Test func aNewCardNeverWaitsBehindOnesWhoseAnswersGetLostAndTheyTakeTurns() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue(Array(repeating: .failing(.timedOut), count: 5))
        let signals = harness.makeSignals()
        for offset in 1...3 {
            await signals.recordDiagnosticJSON(fault(offset), appBinaries: binaries, trail: nil)
        }
        await signals.sendPendingCards()
        await signals.sendPendingCards()

        #expect(sentOffsets(harness) == [[1], [2], [3], [1], [2]])
        #expect(waiting(harness) == 3)

        harness.host.enqueue(Array(repeating: acceptedReply, count: 3))
        await signals.sendPendingCards()
        #expect(Set(diagnostics(harness).compactMap(SignalsHarness.batchNumber(in:))).count == 3)
        #expect(waiting(harness) == 0)
    }

    @Test func aCardThatComesWhileOthersAreOnTheirWayGoesOutUnderOneNumberToo() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        leave(1...6, in: harness)
        harness.host.enqueue([acceptedReply.delayed(by: 0.3), .failing(.timedOut), acceptedReply, acceptedReply])
        let signals = harness.makeSignals()

        let sending = Task { await signals.sendPendingCards() }
        #expect(await eventually { harness.host.requests.count == 1 })
        await signals.recordDiagnosticJSON(fault(7), appBinaries: binaries, trail: nil)
        await sending.value
        await signals.sendPendingCards()

        let numbers = diagnostics(harness).compactMap(SignalsHarness.batchNumber(in:))
        let batches = Dictionary(zip(numbers, sentOffsets(harness)), uniquingKeysWith: { first, _ in first })
        #expect(batches.values.flatMap { $0 }.sorted() == Array(1...7))
        #expect(waiting(harness) == 0)
    }

    @Test func aCardWaitsUntilTheDiskKeepsTheNumberItGoesOutUnder() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        leave(1...2, in: harness)
        let signals = harness.makeSignals()

        try harness.disk(refuses: true)
        await signals.sendPendingCards()
        #expect(harness.host.requests.isEmpty)

        try harness.disk(refuses: false)
        harness.host.enqueue([acceptedReply])
        await signals.sendPendingCards()
        #expect(sentOffsets(harness) == [[1, 2]])
        #expect(waiting(harness) == 0)
    }

    @Test func aNetworkThatSwallowsEveryAnswerLeavesTenRequestsAtMost() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.answer { _ in .failing(.timedOut) }
        let signals = harness.makeSignals()
        for offset in 1...14 {
            harness.clock.advance(by: 86_400)
            await signals.recordDiagnosticJSON(fault(offset), appBinaries: binaries, trail: nil)
        }
        #expect(waiting(harness) == MidgarDiagnosticsState.maximumSent)
        #expect(diagnostics(harness).count == 14)
    }

    @Test func cardsTheServerRefusesForGoodAreForgotten() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([.json(400, #"{"error":{"code":"invalid_request","message":"no"}}"#)])
        let signals = harness.makeSignals()

        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)

        #expect(diagnostics(harness).count == 1)
        #expect(waiting(harness) == 0)
    }

    @Test func nothingIsKeptOrSentWhileUsageCountsAreOffKilledOrFromATestInstall() async throws {
        let off = SignalsHarness()
        defer { off.cleanUp() }
        let silenced = off.makeSignals()
        silenced.setEnabled(false)
        await silenced.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(off.host.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: stateFile(off).path))

        let killed = SignalsHarness()
        defer { killed.cleanUp() }
        killed.config.value = try killedSignalsConfig()
        await killed.makeSignals().recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(killed.host.requests.isEmpty)

        let test = SignalsHarness()
        defer { test.cleanUp() }
        await test.makeSignals(isTestInstall: { true }).recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)
        #expect(test.host.requests.isEmpty)
        #expect(waiting(test) == 0)
    }

    @Test func cardsAnEarlierRunLeftAreNeverSentFromATestInstall() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let card = try #require(cards(payload(crashes: [crash()])).first)
        let file = stateFile(harness)
        MidgarDiagnosticsStore(fileURL: file).save(MidgarDiagnosticsState(day: "", taken: [], pending: [card]))
        let signals = harness.makeSignals(isTestInstall: { true })

        await signals.sendPendingCards()

        #expect(harness.host.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aTestInstallNeverQueuesACard() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals(isTestInstall: { true })

        await signals.recordDiagnosticJSON(payload(crashes: [crash()]), appBinaries: binaries, trail: nil)

        #expect(harness.host.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: stateFile(harness).path))
    }

    @Test func aPayloadWithNoUsableDiagnosticSendsNothing() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        await harness.makeSignals().recordDiagnosticJSON(Data("{}".utf8), appBinaries: binaries, trail: nil)
        #expect(harness.host.requests.isEmpty)
    }

    @Test func theHashOfAKeyIsTheSameInEveryLaunch() {
        #expect(MidgarSignals.stableHash("crash|EXC_BAD_ACCESS") == MidgarSignals.stableHash("crash|EXC_BAD_ACCESS"))
        #expect(MidgarSignals.stableHash("") == "cbf29ce484222325")
        #expect(MidgarSignals.stableHash("a") == "af63dc4c8601ec8c")
        #expect(MidgarSignals.dayKey(Date(timeIntervalSince1970: 1_795_219_200)) == "2026-11-21")
    }
}

@Suite struct HealthSignalTests {
    private struct Metrics: MidgarMetricPayload {
        var coldLaunchMedianMilliseconds: Double?
        var hangSecondsPerHour: Double?
        var cumulativeForegroundSeconds: Double?
        var peakMemoryMegabytes: Double?
        var exits: MidgarExitCounts?
    }

    private struct Diagnostics: MidgarDiagnosticPayload {
        var crashCount = 0
        var hangCount = 0
        var diskWriteCount = 0
        var cpuExceptionCount = 0
    }

    @Test func exitCountsBecomeOneEventAndADayWithAMemoryOrWatchdogEndIsMarked() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()

        await signals.recordDailyMetrics(Metrics(exits: MidgarExitCounts(foregroundMemory: 2, foregroundWatchdog: 1, foregroundAbnormal: 0, backgroundMemory: 7)))
        let sent = await harness.drain(signals)

        #expect(sent.map(\.name) == ["metrics.daily", "metrics.exits", "health.crashed", "health.crashed"])
        #expect(sent[1].props as? [String: Int] == ["foregroundMemory": 2, "foregroundWatchdog": 1, "foregroundAbnormal": 0, "backgroundMemory": 7])
        #expect(sent.suffix(2).compactMap { $0.props["kind"] as? String } == ["memory", "watchdog"])
    }

    @Test func aPayloadWithoutExitCountsSendsOnlyTheDailyEvent() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        await signals.recordDailyMetrics(Metrics(coldLaunchMedianMilliseconds: 400))
        #expect(await harness.drain(signals).map(\.name) == ["metrics.daily"])
    }

    @Test func aDayWithACrashOrAFreezeIsMarkedOncePerKind() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()

        await signals.recordDiagnostics(Diagnostics(crashCount: 3, hangCount: 1))
        await signals.recordDiagnostics(Diagnostics(crashCount: 1))
        let sent = await harness.drain(signals)

        #expect(sent.filter { $0.name == "health.crashed" }.compactMap { $0.props["kind"] as? String } == ["crash", "hang"])
        #expect(sent.filter { $0.name == "metrics.diagnostics" }.count == 2)
    }

    @Test func aFailureIsCountedOnceADayByWhatFailedAndWhy() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()

        await signals.send(.errorHit(domain: .purchase, code: .offline))
        await signals.send(.errorHit(domain: .purchase, code: .offline))
        await signals.send(.errorHit(domain: .import, code: .corrupt))
        let sent = await harness.drain(signals)

        #expect(sent.map(\.name) == ["error.hit", "error.hit"])
        #expect(sent.compactMap { $0.props["code"] as? String } == ["offline", "corrupt"])
    }
}

private let abortMeta = #""exceptionType":10,"signal":6,"terminationReason":"Namespace SIGNAL, Code 0x6","appBuildVersion":"281","osVersion":"iPhone OS 27.2.1 (24B156)","deviceType":"iPhone18,2""#
private let abortChain = frame("libsystem_kernel.dylib", systemUUID, 45_564, sub: [frame("libobjc.A.dylib", systemUUID, 249_060, sub: [frame("CoreAutoLayout", systemUUID, 10_492, sub: [frame("UIKitCore", systemUUID, 463_400)])])])
private let throwSite = [
    MidgarCrashFrame(binary: "CoreFoundation", uuid: systemUUID, offset: 1_200, inApp: false),
    MidgarCrashFrame(binary: "libobjc.A.dylib", uuid: systemUUID, offset: 88_000, inApp: false),
    MidgarCrashFrame(binary: "UIKitCore", uuid: systemUUID, offset: 7_700, inApp: false),
    MidgarCrashFrame(binary: "Flaccy", uuid: appUUID, offset: 482_112, inApp: true)
]

private func thrown(at text: String = "2026-11-20T12:00:00Z", name: String? = "NSGenericException") -> MidgarThrowSnapshot {
    MidgarThrowSnapshot(name: name, frames: throwSite, at: day(text))
}

@Suite struct CrashThrowSiteTests {
    @Test func anAbortTakesTheFramesItsExceptionWasThrownFrom() throws {
        let data = payload(crashes: [crash(meta: abortMeta, root: abortChain)])
        let card = try #require(MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: binaries, trail: nil, thrown: thrown()).first)
        #expect(card.type == "EXC_CRASH")
        #expect(card.signal == "SIGABRT")
        #expect(card.objcName == "NSGenericException")
        #expect(card.frames == throwSite)
    }

    @Test func withoutAThrowTheAbortKeepsTheStackTheSystemReported() throws {
        let data = payload(crashes: [crash(meta: abortMeta, root: abortChain)])
        let card = try #require(cards(data).first)
        #expect(card.objcName == nil)
        #expect(card.frames.first?.binary == "libsystem_kernel.dylib")
    }

    @Test func aThrowFromAnotherTimeIsNotPutOnTheAbort() throws {
        let data = payload(crashes: [crash(meta: abortMeta, root: abortChain)])
        let card = try #require(MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: binaries, trail: nil, thrown: thrown(at: "2026-11-23T12:00:00Z")).first)
        #expect(card.objcName == nil)
        #expect(card.frames.first?.binary == "libsystem_kernel.dylib")
    }

    @Test func onlyAnAbortTakesTheThrowAndOnlyTheFirst() throws {
        let data = payload(crashes: [crash(), crash(meta: abortMeta, root: abortChain), crash(meta: abortMeta, root: abortChain)])
        let made = MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: binaries, trail: nil, thrown: thrown())
        #expect(made.count == 3)
        #expect(made[0].signal == "SIGSEGV")
        #expect(made[0].frames.first?.binary == "libswiftCore.dylib")
        #expect(made[1].frames == throwSite)
        #expect(made[2].frames.first?.binary == "libsystem_kernel.dylib")
    }

    @Test func theSystemsOwnExceptionNameWins() throws {
        let meta = abortMeta + #","objectiveCexceptionReason":{"exceptionName":"NSInternalInconsistencyException","className":"NSException","composedMessage":"secret"}"#
        let data = payload(crashes: [crash(meta: meta, root: abortChain)])
        let card = try #require(MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: binaries, trail: nil, thrown: thrown()).first)
        #expect(card.objcName == "NSInternalInconsistencyException")
        #expect(card.frames == throwSite)
    }

    @Test func aThrowsNameIsKeptOnlyWhenItIsAnIdentifier() {
        #expect(MidgarThrow.cleanName("NSInternalInconsistencyException") == "NSInternalInconsistencyException")
        #expect(MidgarThrow.cleanName("user typed: hello") == nil)
        #expect(MidgarThrow.cleanName("") == nil)
    }

    #if canImport(Darwin)
    @Test func anAddressBecomesItsBinaryItsUUIDAndItsDistanceFromTheHeader() throws {
        let symbol = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "strlen"))
        let address = UInt(bitPattern: symbol)
        var info = Dl_info()
        #expect(dladdr(symbol, &info) != 0)
        let binary = URL(fileURLWithPath: String(cString: try #require(info.dli_fname))).lastPathComponent
        let frame = try #require(MidgarThrow.frames(of: [address, 0], appBinaries: [binary]).first)
        #expect(MidgarThrow.frames(of: [address, 0], appBinaries: []).count == 1)
        #expect(frame.binary == binary)
        #expect(frame.inApp)
        #expect(frame.uuid.range(of: #"^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$"#, options: .regularExpression) != nil)
        #expect(UInt(bitPattern: try #require(info.dli_fbase)) + UInt(frame.offset) == address)
    }
    #endif

    @Test func theFileOfAThrowIsReadByTheNextRunForAWeek() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("throw-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let snapshot = thrown()
        MidgarThrowStore(fileURL: url).write(snapshot)
        let next = MidgarThrowStore(fileURL: url)
        #expect(next.previous(now: day("2026-11-26T12:00:00Z")) == snapshot)
        #expect(next.previous(now: day("2026-11-28T12:00:00Z")) == nil)
        next.clear()
        #expect(MidgarThrowStore(fileURL: url).previous(now: day("2026-11-20T12:00:00Z")) == nil)
    }
}
