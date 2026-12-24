#if os(iOS)
import Foundation
@testable import MidgarBoardUI
import Testing
import UIKit

@Suite("The Home Screen quick action") @MainActor
struct QuickActionTests {
    private func folder(_ path: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("quick-action-\(UUID().uuidString)/\(path)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func putPicture(into kit: URL) throws {
        let pictures = kit.appendingPathComponent("QuickAction", isDirectory: true)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try Data([1]).write(to: pictures.appendingPathComponent("Ladybug@3x.png"))
    }

    @Test("the kit brings the ladybug in both sizes, 35 points wide")
    func pictures() throws {
        let kit = BoardQuickActionArt.home
        for scale in [2, 3] {
            let file = try #require(kit.url(forResource: "QuickAction/Ladybug@\(scale)x", withExtension: "png"))
            let picture = try #require(UIImage(contentsOfFile: file.path))
            #expect(picture.size == CGSize(width: 35, height: 35))
            #expect(picture.scale == CGFloat(scale))
        }
    }

    @Test("the picture's name leads from the app's bundle into the kit's, without an ending")
    func name() throws {
        let app = try folder("Embr.app")
        let kit = app.appendingPathComponent("MidgarKit_MidgarBoardUI.bundle", isDirectory: true)
        try putPicture(into: kit)
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        #expect(BoardQuickActionArt.name(in: try #require(Bundle(url: kit)), of: try #require(Bundle(url: app))) == "MidgarKit_MidgarBoardUI.bundle/QuickAction/Ladybug")
    }

    @Test("a kit that lies outside the app, or has no picture, gets the plain symbol")
    func fallback() throws {
        let app = try folder("Embr.app")
        let outside = try folder("MidgarKit_MidgarBoardUI.bundle")
        let bare = app.appendingPathComponent("MidgarKit_MidgarBoardUI.bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: bare, withIntermediateDirectories: true)
        try putPicture(into: outside)
        defer { [app, outside].forEach { try? FileManager.default.removeItem(at: $0.deletingLastPathComponent()) } }
        #expect(BoardQuickActionArt.name(in: try #require(Bundle(url: outside)), of: try #require(Bundle(url: app))) == nil)
        #expect(BoardQuickActionArt.name(in: try #require(Bundle(url: bare)), of: try #require(Bundle(url: app))) == nil)
    }

    @Test("the board knows its own action from the app's, and the app's stay the app's")
    func recognised() {
        let mine = MidgarBugBoard.quickActionItem()
        #expect(MidgarBugBoard.isQuickAction(mine))
        #expect(mine.icon != nil && mine.localizedSubtitle?.isEmpty == false)
        let other = UIApplicationShortcutItem(type: "com.example.play", localizedTitle: "Play")
        #expect(!MidgarBugBoard.isQuickAction(other))
        #expect(!MidgarBugBoard.handle(other))
    }
}
#endif
