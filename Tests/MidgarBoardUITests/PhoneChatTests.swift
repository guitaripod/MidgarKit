#if os(iOS)
@testable import MidgarBoard
@testable import MidgarBoardUI
import MidgarUI
import Testing
import UIKit

/// What makes a conversation on the phone a chat: answers to a certain message, reactions, what is new, and the way down.
extension OnPhone {
    @Suite("The chat on iPhone and iPad", .serialized) @MainActor
    struct PhoneChatTests {
        typealias Stage = PhoneTests.Stage

        private func lively() async throws -> Stage {
            try await Stage(.lively, conversation: StageBoard.chatty)
        }

        @Test("a message shows which one it answers, what was put on it, and that it was changed or taken back")
        func marks() async throws {
            let stage = try await lively()
            #expect(stage.views(BoardQuoteView.self).count == 2)
            #expect(stage.views(BoardReactionBadge.self).count == 2)
            #expect(stage.views(BoardUnseenView.self).count == 1)
            let spoken = stage.speakers.compactMap(\.accessibilityLabel)
            #expect(spoken.contains { $0.contains(BoardStrings.edited) })
        }

        @Test("an answer to a certain message carries its number, and the quote goes once it is sent")
        func replies() async throws {
            let stage = try await lively()
            let page = try #require(stage.conversation)
            page.rowReplies(to: 5)
            try await stage.settle()
            #expect(page.composer.draft.replyTo == 5)
            var draft = page.composer.draft
            draft.text = "Thank you"
            page.send(draft)
            await stage.model.finishSending()
            try await stage.settle()
            #expect(await stage.board.letters.last?.replyTo == 5)
            #expect(page.composer.draft.replyTo == nil)
        }

        @Test("a reaction goes to the board, and choosing it again takes it off")
        func reacts() async throws {
            let stage = try await lively()
            let page = try #require(stage.conversation)
            page.rowReacts(.heart, to: 5)
            try await stage.settle()
            #expect(stage.views(BoardReactionBadge.self).count == 3)
            page.rowReacts(nil, to: 5)
            try await stage.settle()
            #expect(await stage.board.reactions == [.heart, nil])
            #expect(stage.views(BoardReactionBadge.self).count == 2)
        }

        @Test("a children's board takes no reactions")
        func kids() async throws {
            let stage = try await Stage(.kids, conversation: StageBoard.coming)
            #expect(stage.conversation?.rowsTakeReactions == false)
        }

        @Test("the way down stands there while the end is out of sight, and counts what came meanwhile")
        func latest() async throws {
            let stage = try await Stage(.long, conversation: StageBoard.longest)
            let page = try #require(stage.conversation)
            #expect(stage.views(BoardLatestButton.self).isEmpty)
            page.scroll.setContentOffset(CGPoint(x: 0, y: page.scroll.contentOffset.y - 700), animated: false)
            try await stage.settle()
            #expect(stage.views(BoardLatestButton.self).count == 1)
            await stage.board.answer("Something new", in: StageBoard.longest)
            try await stage.hear(StageBoard.longest)
            #expect(stage.views(BoardLatestButton.self).first?.count == 1)
        }

        /// Draws the pages for somebody to look at.
        @Test("pictures", arguments: [false, true])
        func draws(isDark: Bool) async throws {
            let look = isDark ? "dark" : "light"
            for (name, scene, conversation) in [("lively", .lively, StageBoard.chatty), ("home", .busy, nil), ("chat", .busy, StageBoard.open)] as [(String, StageBoard.Scene, UUID?)] {
                let stage = try await Stage(scene, conversation: conversation)
                stage.window.overrideUserInterfaceStyle = isDark ? .dark : .light
                if name == "lively" {
                    stage.conversation?.rowReplies(to: 5)
                }
                try await stage.settle()
                try keep(stage.window, "phone-\(name)-\(look)")
            }
            guard !isDark else {
                return
            }
            let mirrored = try await Stage(.lively, conversation: StageBoard.chatty, isMirrored: true)
            try keep(mirrored.window, "phone-lively-mirrored")
            let large = try await Stage(.lively, conversation: StageBoard.chatty, textSize: .accessibilityExtraLarge)
            try keep(large.window, "phone-lively-large")
        }

        @Test("the card holds its words at every text size and width", arguments: [UIContentSizeCategory.small, .large, .accessibilityLarge, PhoneTests.largest])
        func card(textSize: UIContentSizeCategory) async throws {
            let model = StageBoard.model(.lively)
            model.start()
            await model.ready()
            await model.refresh()
            for (name, board) in [("invites", nil), ("answers", model)] as [(String, MidgarBoardModel?)] {
                for (style, look) in [(MidgarBugBoardEntryView.Style.card, "card"), (.compact, "compact")] {
                    for width in [280, 361, 700] as [CGFloat] {
                        let card = MidgarBugBoardEntryView(style: style)
                        card.show(BoardInvitation.invitation(of: board, wording: .bug))
                        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width + 32, height: 900))
                        if #available(iOS 17, *) {
                            window.traitOverrides.preferredContentSizeCategory = textSize
                        }
                        let host = UIViewController()
                        host.view.backgroundColor = .systemGroupedBackground
                        window.rootViewController = host
                        window.isHidden = false
                        host.view.addSubview(card)
                        card.translatesAutoresizingMaskIntoConstraints = false
                        NSLayoutConstraint.activate([
                            card.leadingAnchor.constraint(equalTo: host.view.leadingAnchor, constant: 16),
                            card.widthAnchor.constraint(equalToConstant: width),
                            card.topAnchor.constraint(equalTo: host.view.topAnchor, constant: 16)
                        ])
                        window.layoutIfNeeded()
                        window.layoutIfNeeded()
                        #expect(card.bounds.height >= (style == .card ? 100 : 50) && card.bounds.height < 700)
                        if width == 361 {
                            try keep(window, "phone-\(look)-\(name)-\(textSize.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))", height: card.bounds.height + 32)
                        }
                        window.isHidden = true
                    }
                }
            }
        }

        @Test("the card's title is made from its text style, without which a Japanese title breaks inside a word")
        func titleFont() {
            let font = MidgarBugBoardEntryView.font(.headline, size: 18, weight: .bold, most: 30)
            #expect(font.fontDescriptor.object(forKey: .textStyle) as? String == UIFont.TextStyle.headline.rawValue)
            #expect(font.fontDescriptor.symbolicTraits.contains(.traitBold))
        }

        @Test("a tap does what the app wants instead, and a sidebar's foot holds the small card")
        func opensInstead() {
            var taps = 0
            let card = MidgarBugBoardEntryView(style: .compact) { taps += 1 }
            card.tapped()
            #expect(taps == 1)
            let foot = MidgarBugBoard.sidebarFoot()
            let height = foot.systemLayoutSizeFitting(CGSize(width: 280, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
            #expect(height >= 70 && height < 120)
        }

        private func keep(_ window: UIWindow, _ name: String, height: CGFloat? = nil) throws {
            guard let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty else {
                return
            }
            let size = CGSize(width: window.bounds.width, height: height ?? window.bounds.height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let picture = UIGraphicsImageRenderer(size: size, format: format).pngData { window.layer.render(in: $0.cgContext) }
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try picture.write(to: URL(fileURLWithPath: path).appendingPathComponent("\(name).png"))
        }
    }
}
#endif
