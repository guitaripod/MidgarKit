import Foundation
import Testing
@testable import MidgarCore

/// The folders and defaults of an Apple TV app as `MidgarStateFile` sees them: a file stands where Application Support would be, so anything written below it fails as it does there.
private struct AppleTV {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("state-\(UUID().uuidString)", isDirectory: true)
    let suite = "state-\(UUID().uuidString)"

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data().write(to: refused)
    }

    var refused: URL { root.appendingPathComponent("Application Support") }
    var caches: URL { root.appendingPathComponent("Caches", isDirectory: true) }
    var defaults: UserDefaults { UserDefaults(suiteName: suite) ?? .standard }

    func file(_ path: String) -> MidgarStateFile {
        MidgarStateFile(refused.appendingPathComponent(path), refusing: refused, caches: caches, suite: suite)
    }

    func cached(_ path: String) -> Data? {
        try? Data(contentsOf: caches.appendingPathComponent(path))
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }
}

@Suite struct MidgarStateFileTests {
    private let path = "Midgar/signals-consent-solar-beam.json"

    @Test func onAnAppleTVStateLivesInTheDefaultsBecauseItsFolderIsRefused() throws {
        let tv = try AppleTV()
        defer { tv.cleanUp() }
        #expect(tv.file(path).read() == nil)
        #expect(throws: (any Error).self) { try Data().write(to: tv.refused.appendingPathComponent(path)) }

        #expect(tv.file(path).write(Data("off".utf8)))

        #expect(tv.file(path).read() == Data("off".utf8))
        #expect(tv.defaults.data(forKey: path) == Data("off".utf8))
        #expect(tv.cached(path) == nil)
        #expect(tv.file("Midgar/signals-consent-crucible.json").read() == nil)

        tv.file(path).remove()
        #expect(tv.file(path).read() == nil)
    }

    @Test func stateTooLargeForTheDefaultsGoesToTheCachesAndComesBackWhenItShrinks() throws {
        let tv = try AppleTV()
        defer { tv.cleanUp() }
        let small = Data(repeating: 1, count: MidgarStateFile.largestDefault)
        let large = Data(repeating: 2, count: MidgarStateFile.largestDefault + 1)

        for data in [small, large, small] {
            #expect(tv.file(path).write(data))
            #expect(tv.file(path).read() == data)
            #expect((tv.defaults.data(forKey: path) != nil) == (data == small))
            #expect((tv.cached(path) != nil) == (data == large))
        }

        #expect(tv.file(path).write(large))
        tv.file(path).remove()
        #expect(tv.file(path).read() == nil)
        #expect(tv.cached(path) == nil)
    }

    @Test func stateTheCachesRefuseLeavesWhatWasThere() throws {
        let tv = try AppleTV()
        defer { tv.cleanUp() }
        #expect(tv.file(path).write(Data("before".utf8)))
        try Data().write(to: tv.caches)

        #expect(!tv.file(path).write(Data(repeating: 2, count: MidgarStateFile.largestDefault + 1)))

        #expect(tv.file(path).read() == Data("before".utf8))
    }

    @Test func aFileOutsideTheRefusedFolderStaysAFile() throws {
        let tv = try AppleTV()
        defer { tv.cleanUp() }
        let url = tv.root.appendingPathComponent("Chosen/state.json")
        let file = MidgarStateFile(url, refusing: tv.refused, caches: tv.caches, suite: tv.suite)

        #expect(file.write(Data("here".utf8)))

        #expect(try Data(contentsOf: url) == Data("here".utf8))
        #expect(file.read() == Data("here".utf8))
        file.remove()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func everyOtherPlatformWritesTheFileAndSaysWhenTheDiskRefused() throws {
        let tv = try AppleTV()
        defer { tv.cleanUp() }
        let url = tv.root.appendingPathComponent("a/b/state.json")

        #expect(MidgarStateFile(url).save(["a": 1]))
        #expect(MidgarStateFile(url).load([String: Int].self) == ["a": 1])
        #expect(MidgarStateFile(url).load([String].self) == nil)
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(!MidgarStateFile(tv.refused.appendingPathComponent(path)).save(["a": 1]))
    }

    @Test func anAppIdCannotLeaveTheFolder() {
        #expect(MidgarStateFile.safeName("dream-eater") == "dream-eater")
        #expect(MidgarStateFile.safeName("../../etc/pässword.x") == "______etc_p_ssword_x")
    }

    #if os(tvOS)
    @Test func theChoiceToSendNothingOutlivesTheRunOnAnAppleTV() {
        let store = MidgarSignalsStore(directory: nil, appID: "state-\(UUID().uuidString)")
        let consent = MidgarSignalsConsent(store: store)
        #expect(consent.isEnabled)
        _ = consent.update(false)
        consent.persist()
        defer { MidgarStateFile(store.sibling("consent")).remove() }

        #expect(!MidgarSignalsConsent(store: store).isEnabled)
        #expect(!FileManager.default.fileExists(atPath: store.sibling("consent").path))
        #expect(UserDefaults.standard.data(forKey: "Midgar/\(store.sibling("consent").lastPathComponent)") != nil)
    }
    #endif
}
