#if os(macOS)
import AppKit
import Foundation
import MidgarBoard
@testable import MidgarBoardUI
import MidgarUI
import Testing

/// Draws the Mac's pages without putting a window on screen. Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects.
@Suite(.serialized) @MainActor struct MacRenderTests {
    private static let theme = MidgarTheme(accent: MidgarColor(lightHex: 0xE8622C, darkHex: 0xFF8A50), fontDesign: .rounded).legible()

    private func window(_ scene: StageBoard.Scene, entrance: BoardEntrance = BoardEntrance(), conversation: UUID? = nil, size: CGSize = CGSize(width: 480, height: 760), isDark: Bool = false) async throws -> BoardMacWindow {
        let model = StageBoard.model(scene)
        model.start()
        await model.ready()
        await model.refresh()
        let controller = BoardMacWindow(model: model, theme: Self.theme, privacyPolicy: URL(fileURLWithPath: "/"), entrance: entrance, conversation: conversation)
        let window = try #require(controller.window)
        window.setFrameAutosaveName("")
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.setContentSize(size)
        if let conversation {
            model.follow(conversation)
        }
        try await settle(controller)
        return controller
    }

    /// Waits until everything that was asked for has arrived, and lays the page out.
    private func settle(_ controller: BoardMacWindow) async throws {
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(25))
            controller.window?.contentView?.layoutSubtreeIfNeeded()
        }
    }

    private func draw(_ controller: BoardMacWindow, _ name: String) throws {
        let content = try #require(controller.window?.contentView)
        let view = content.superview ?? content
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        #expect(picture.pixelsWide > 0)
        guard let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty else {
            return
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(picture.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("mac-\(name).png"))
    }

    @Test func drawsTheFirstScreen() async throws {
        for isDark in [false, true] {
            try draw(try await window(.busy, isDark: isDark), "home-\(isDark ? "dark" : "light")")
        }
        try draw(try await window(.fresh), "home-fresh")
        try draw(try await window(.blocked), "home-blocked")
        try draw(try await window(.kids, size: CGSize(width: 390, height: 640)), "home-kids")
    }

    @Test func drawsConversations() async throws {
        for isDark in [false, true] {
            try draw(try await window(.busy, conversation: StageBoard.open, isDark: isDark), "chat-\(isDark ? "dark" : "light")")
        }
        try draw(try await window(.busy, conversation: StageBoard.fixed), "chat-fixed")
        try draw(try await window(.busy, conversation: StageBoard.asking), "chat-asking")
    }

    @Test func drawsWhatGoesAlongAndRightToLeft() async throws {
        let facts = try await window(.busy)
        (facts.pages.first as? BoardMacHomePage)?.showFacts()
        try await settle(facts)
        try draw(facts, "facts")
        BoardMacDirection.override = true
        defer { BoardMacDirection.override = nil }
        try draw(try await window(.busy), "home-mirrored")
        try draw(try await window(.busy, conversation: StageBoard.open), "chat-mirrored")
    }
}
#endif
