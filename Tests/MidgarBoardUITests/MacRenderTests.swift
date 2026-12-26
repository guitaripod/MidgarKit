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

    private func labels(in view: NSView) -> [BoardMacLabel] {
        ((view as? BoardMacLabel).map { [$0] } ?? []) + view.subviews.flatMap(labels)
    }

    @Test("the two cards share a row evenly, low, and hold their words")
    func drawsTheWayIn() async throws {
        let model = StageBoard.model(.lively)
        model.start()
        await model.ready()
        await model.refresh()
        for (name, board) in [("invites", nil), ("answers", model)] as [(String, MidgarBoardModel?)] {
            for width in [320, 440, 620] as [CGFloat] {
                for isDark in [false, true] {
                    let pair = MidgarFeedbackView(appStoreID: "6705124497")
                    pair.board.show(BoardInvitation.invitation(of: board, wording: .bug))
                    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: pair.height(in: width)), styleMask: .borderless, backing: .buffered, defer: true)
                    window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
                    window.contentView = pair
                    pair.layoutSubtreeIfNeeded()
                    #expect(pair.bounds.height < 80 && pair.board.frame.size == pair.rating.frame.size && pair.rating.frame.minX >= pair.board.frame.maxX + 11)
                    for card in [pair.board, pair.rating] as [MidgarEntryTile] {
                        #expect(card.accessibilityLabel()?.isEmpty == false)
                        #expect(labels(in: card).allSatisfy { card.bounds.contains(card.convert($0.bounds, from: $0)) })
                    }
                    try keep(pair, "card-\(name)-\(Int(width))-\(isDark ? "dark" : "light")")
                }
            }
        }
        #expect(MidgarRatingEntryView.inTheStore(MidgarSettingsRow.writeReviewURL(appStoreID: "67")).absoluteString == "macappstore://apps.apple.com/app/id67?action=write-review")
    }

    @Test("a title wider than a sidebar takes a second line on the small card, and one that fits keeps to a single one", arguments: [170, 208, 260] as [CGFloat])
    func wrapsTheSmallTitle(width: CGFloat) throws {
        for (words, wraps) in [("Сообщить об ошибке", width < 208), ("Report", false)] {
            let card = MidgarBugBoardEntryView(style: .compact)
            card.show(BoardInvitation(title: words, detail: "Write to me", brief: "", offer: nil, unread: 1))
            card.frame = CGRect(x: 0, y: 0, width: width, height: card.height(in: width))
            card.layoutSubtreeIfNeeded()
            let title = try #require(labels(in: card).first { $0.stringValue == words })
            let wish = title.attributedStringValue.boundingRect(with: CGSize(width: title.frame.width - 4, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin)
            #expect(title.frame.height + 1 >= wish.height)
            #expect((title.frame.height > 24) == wraps, "\(words) at \(width) is \(title.frame.height) high")
            #expect(card.bounds.insetBy(dx: -1, dy: -1).contains(title.frame))
        }
    }

    @Test("a list keeps going behind the glass at a sidebar's foot, ends by the card's lower edge and rests above it")
    func listRunsBehindTheFoot() {
        let sidebar = NSView(frame: CGRect(x: 0, y: 0, width: 240, height: 600))
        let list = NSScrollView()
        let foot = MidgarBugBoard.sidebarFoot(over: list)
        for part in [list, foot] {
            part.translatesAutoresizingMaskIntoConstraints = false
            sidebar.addSubview(part)
            NSLayoutConstraint.activate([part.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor), part.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor)])
        }
        NSLayoutConstraint.activate([list.topAnchor.constraint(equalTo: sidebar.topAnchor), foot.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor)])
        let window = NSWindow(contentRect: sidebar.frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = sidebar
        sidebar.layoutSubtreeIfNeeded()
        #expect(list.frame.minY == 10 && list.frame.maxY == 600)
        #expect(foot.frame.height >= 68 && list.contentInsets.bottom == foot.frame.height - 10)
    }
}
#endif
