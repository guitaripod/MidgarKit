#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import MidgarOffers
@testable import MidgarPortal

/// Opens the store in the Mac's portal and each of the pass pages, and writes the pictures to `MIDGAR_SNAPSHOT_DIR` when it is set. The ring draws on the graphics processor, which such a picture leaves out.
@MainActor
final class StoreSnapshotTestsMac: XCTestCase {
    func testTheStoreAndTheWayBack() async throws {
        MidgarPlatform.simulated = .mac
        defer { MidgarPlatform.simulated = nil }
        let stock = try StoreFixtures.fullStock()
        let model = PortalModel(config: MidgarConfig(enableTelemetry: false), hostBundleID: "com.midgarcorp.flaccy", stock: { stock })
        for (name, size) in [("mac", CGSize(width: 780, height: 700)), ("mac-narrow", CGSize(width: 480, height: 700))] {
            let window = stand(NSHostingView(rootView: PortalScreen(model: model)), size)
            defer { window.orderOut(nil) }
            try await Task.sleep(for: .milliseconds(600))
            model.enterStore()
            XCTAssertTrue(model.isInStore)
            try await Task.sleep(for: .seconds(1))
            let text = try picture(of: window, named: "store-\(name)")
            for word in ["Store", "2 passes to give", "Flaccy Pro"] { XCTAssertTrue(text.contains(word), "\(word) missing from: \(text)") }
            model.leaveStore()
            try await Task.sleep(for: .milliseconds(700))
            XCTAssertFalse(try picture(of: window, named: "store-\(name)-left").contains("2 passes to give"))
        }
        model.stop()
    }

    func testEveryPassPage() async throws {
        guard #available(macOS 14.0, *) else { return }
        MidgarPlatform.simulated = .mac
        defer { MidgarPlatform.simulated = nil }
        let round = try await passes("round")
        let friend = try await passes("friend")
        let ready = try XCTUnwrap(round.standing.ready.first)
        let pages: [(String, PassDesk, String)] = [
            ("owner", PassDesk(round, page: .owner), "friends kept it"),
            ("send", PassDesk(round, page: .send), "Who is it for"),
            ("pick", PassDesk(round, page: .pick(ready)), "Solar Beam"),
            ("invitation", PassDesk(friend, page: .invitation(try XCTUnwrap(friend.invitation))), "Anna is lending you")
        ]
        for (name, desk, words) in pages {
            let window = stand(NSHostingView(rootView: PassScreen(desk: desk)), PassScreen.size)
            defer { window.orderOut(nil) }
            try await Task.sleep(for: .seconds(1))
            if name == "pick" {
                desk.chosen = desk.apps.first
                try await Task.sleep(for: .milliseconds(400))
            }
            let text = try picture(of: window, named: "pass-mac-\(name)")
            XCTAssertTrue(text.contains(words), "\(words) missing from: \(text)")
        }
    }

    func testAFriendStartsTheirMonthAndAnOwnerPicksAnApp() async throws {
        guard #available(macOS 14.0, *) else { return }
        let friend = try await passes("friend")
        let letter = PassDesk(friend, page: .invitation(try XCTUnwrap(friend.invitation)))
        letter.accept()
        for _ in 0..<200 where letter.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        guard case .welcome(let until) = letter.page else { return XCTFail("still at \(letter.page)") }
        XCTAssertNotNil(until)

        let round = try await passes("round")
        let desk = PassDesk(round, page: .owner)
        desk.startPicking(try XCTUnwrap(desk.owner.ready))
        for _ in 0..<200 where desk.apps.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        let app = try XCTUnwrap(desk.apps.first)
        desk.take(app)
        for _ in 0..<200 where desk.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(desk.page, .picked(app))
        XCTAssertEqual(desk.laps, 1)
    }

    /// Passes in the state the rehearsal of that name has them in, once they have been read.
    private func passes(_ role: String) async throws -> MidgarPasses {
        let passes = try XCTUnwrap(MidgarPassesRehearsal(slug: "flaccy", environment: [MidgarPassesRehearsal.key: role])).passes
        await passes.refresh(force: true)
        return passes
    }

    private func stand(_ view: NSView, _ size: CGSize) -> NSWindow {
        view.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.setFrameOrigin(CGPoint(x: -6000, y: -6000))
        window.orderFront(nil)
        return window
    }

    private func picture(of window: NSWindow, named name: String) throws -> String {
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
            try data.write(to: URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("\(name).png"))
        }
        return YourMidgarSnapshotFixtures.recognizedText(in: data).joined(separator: "\n")
    }
}
#endif
