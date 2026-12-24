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
        try keep(content.superview ?? content, name)
    }

    private func keep(_ view: NSView, _ name: String) throws {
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
            try draw(try await window(.lively, conversation: StageBoard.chatty, isDark: isDark), "lively-\(isDark ? "dark" : "light")")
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
        try draw(try await window(.lively, conversation: StageBoard.chatty), "lively-mirrored")
    }

    @Test("the card grows with its words, in every language's length, and holds them")
    func drawsTheWayIn() async throws {
        let model = StageBoard.model(.lively)
        model.start()
        await model.ready()
        await model.refresh()
        for (name, board) in [("invites", nil), ("answers", model)] as [(String, MidgarBoardModel?)] {
            for width in [240, 360, 620] as [CGFloat] {
                for isDark in [false, true] {
                    let card = MidgarBugBoardEntryView()
                    card.show(BoardInvitation.invitation(of: board, wording: .bug))
                    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: card.height(in: width)), styleMask: .borderless, backing: .buffered, defer: true)
                    window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
                    window.contentView = card
                    card.layoutSubtreeIfNeeded()
                    #expect(card.accessibilityLabel()?.isEmpty == false)
                    #expect(card.subviews.allSatisfy { $0 is BoardMacStage || card.bounds.insetBy(dx: -1, dy: -1).contains($0.frame) })
                    try keep(card, "card-\(name)-\(Int(width))-\(isDark ? "dark" : "light")")
                }
            }
        }
    }

    @Test("a title wider than a sidebar takes a second line on the small card, and one that fits keeps to a single one", arguments: [170, 208, 260] as [CGFloat])
    func wrapsTheSmallTitle(width: CGFloat) throws {
        for (words, wraps) in [("Сообщить об ошибке", width < 208), ("Report", false)] {
            let card = MidgarBugBoardEntryView(style: .compact)
            card.show(BoardInvitation(title: words, detail: "Write to me", action: "", unread: 1))
            card.frame = CGRect(x: 0, y: 0, width: width, height: card.height(in: width))
            card.layoutSubtreeIfNeeded()
            let title = try #require(card.subviews.compactMap { $0 as? BoardMacLabel }.first { $0.stringValue == words })
            let wish = title.attributedStringValue.boundingRect(with: CGSize(width: title.frame.width - 4, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin)
            #expect(title.frame.height + 1 >= wish.height)
            #expect((title.frame.height > 24) == wraps, "\(words) at \(width) is \(title.frame.height) high")
            #expect(card.bounds.insetBy(dx: -1, dy: -1).contains(title.frame))
        }
    }
}
#endif
