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

        /// Lays `card` out `width` points wide on a page, and hands it over while it stands there.
        private func stand(_ card: UIView, width: CGFloat, textSize: UIContentSizeCategory = .large, isDark: Bool = false, look: (UIWindow) throws -> Void) rethrows {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width + 32, height: 900))
            window.overrideUserInterfaceStyle = isDark ? .dark : .light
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
            try look(window)
            window.isHidden = true
        }

        private func labels(in view: UIView) -> [UILabel] {
            ((view as? UILabel).map { [$0] } ?? []) + view.subviews.flatMap(labels)
        }

        private func answering() async -> MidgarBoardModel {
            let model = StageBoard.model(.lively)
            model.start()
            await model.ready()
            await model.refresh()
            return model
        }

        @Test("the card holds its words at every text size and width", arguments: [UIContentSizeCategory.small, .large, .accessibilityLarge, PhoneTests.largest])
        func card(textSize: UIContentSizeCategory) async throws {
            let model = await answering()
            for (name, board) in [("invites", nil), ("answers", model)] as [(String, MidgarBoardModel?)] {
                for (style, look) in [(MidgarBugBoardEntryView.Style.card, "card"), (.compact, "compact")] {
                    for width in [280, 361, 700] as [CGFloat] {
                        let card = MidgarBugBoardEntryView(style: style)
                        card.show(BoardInvitation.invitation(of: board, wording: .bug))
                        try stand(card, width: width, textSize: textSize) { window in
                            #expect(card.bounds.height >= 50 && card.bounds.height < 160)
                            if width == 361 {
                                try keep(window, "phone-\(look)-\(name)-\(textSize.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))", height: card.bounds.height + 32)
                            }
                        }
                    }
                }
            }
        }

        @Test("the two cards share a row evenly and low, and stand under each other at the accessibility sizes", arguments: [UIContentSizeCategory.small, .large, .extraExtraExtraLarge, .accessibilityLarge, PhoneTests.largest])
        func pair(textSize: UIContentSizeCategory) async throws {
            let model = await answering()
            for (name, board) in [("invites", nil), ("answers", model)] as [(String, MidgarBoardModel?)] {
                for width in [288, 343, 361, 700] as [CGFloat] {
                    let pair = MidgarFeedbackView(appStoreID: "6705124497")
                    pair.board.show(BoardInvitation.invitation(of: board, wording: .bug))
                    let isPlain = textSize == .large && board == nil && width >= 343
                    let limit: CGFloat = isPlain ? 60 : 150
                    try stand(pair, width: width, textSize: textSize) { window in
                        let (one, other) = (pair.board.frame, pair.rating.frame)
                        if textSize.isAccessibilityCategory {
                            #expect(one.width == width && other.width == width && other.minY >= one.maxY + 11)
                        } else {
                            #expect(abs(one.width - other.width) < 1 && one.height == other.height && other.minX >= one.maxX + 11)
                            #expect(pair.bounds.height <= limit, "\(pair.bounds.height) high at \(width)")
                        }
                        if width == 343 || width == 700 {
                            try keep(window, "phone-pair-\(name)-\(Int(width))-\(textSize.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))", height: pair.bounds.height + 32)
                        }
                    }
                }
            }
            guard textSize == .large else {
                return
            }
            let pair = MidgarFeedbackView(appStoreID: "6705124497")
            try stand(pair, width: 361, isDark: true) { try keep($0, "phone-pair-dark", height: pair.bounds.height + 32) }
        }

        @Test("no title on the narrow card is broken inside a word, in any language, on the narrowest phone")
        func titlesKeepTheirWords() throws {
            for key in ["Report a Bug", "Report a Problem", "Rate the App", "Marcus answered"] {
                for (language, title) in try StringsTests.translations(of: key) where !["ja", "ko", "th", "zh-Hans", "zh-Hant"].contains(language) {
                    let tile = MidgarBugBoardEntryView()
                    tile.say(title, "App Store")
                    stand(tile, width: (343 - 12) / 2) { _ in
                        guard let label = labels(in: tile).first(where: { $0.text == title }) else {
                            Issue.record("no title")
                            return
                        }
                        let longest = title.split(separator: " ").map { (String($0) as NSString).size(withAttributes: [.font: label.font as Any]).width }.max() ?? 0
                        #expect(longest <= label.superview!.superview!.bounds.width - 66, "\(language): \(title)")
                    }
                }
            }
        }

        @Test("the rating goes to the App Store's review sheet, or where the app says instead")
        func rating() {
            var taps = 0
            let pair = MidgarFeedbackView(appStoreID: "6705124497", openBoard: { taps += 1 }, openRating: { taps += 10 })
            pair.board.tapped()
            pair.rating.tapped()
            #expect(taps == 11)
            #expect(pair.rating.accessibilityLabel?.contains("App Store") == true && pair.board.accessibilityHint?.isEmpty == false)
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

        @Test("a list keeps going behind the glass at a sidebar's foot, ends by the card's lower edge and rests above it")
        func listRunsBehindTheFoot() throws {
            let sidebar = UIView()
            let list = UIScrollView()
            let foot = MidgarBugBoard.sidebarFoot(over: list)
            for part in [list, foot] {
                part.translatesAutoresizingMaskIntoConstraints = false
                sidebar.addSubview(part)
                NSLayoutConstraint.activate([part.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor), part.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor)])
            }
            NSLayoutConstraint.activate([list.topAnchor.constraint(equalTo: sidebar.topAnchor), foot.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor)])
            sidebar.frame = CGRect(x: 0, y: 0, width: 320, height: 700)
            sidebar.layoutIfNeeded()
            #expect(list.frame.maxY == 690 && foot.frame.height >= 70)
            #expect(list.contentInset.bottom == foot.frame.height - 10)
            #expect(sidebar.hitTest(CGPoint(x: 4, y: 660), with: nil) === list)
            #expect(sidebar.hitTest(CGPoint(x: 160, y: 660), with: nil) is MidgarBugBoardEntryView)
        }

        @Test("the rows of a sidebar that the system lays out end at a line over the card, whose words stay readable")
        func systemRowsEndAtTheFoot() {
            guard #available(iOS 26, *) else {
                return
            }
            let sidebar = UIView(frame: CGRect(x: 0, y: 0, width: 280, height: 700))
            let list = UIScrollView(frame: sidebar.bounds)
            let holder = UIView(frame: CGRect(x: 0, y: 620, width: 280, height: 80))
            let foot = MidgarBugBoard.sidebarFoot()
            holder.addSubview(foot)
            sidebar.addSubview(list)
            sidebar.addSubview(holder)
            let window = UIWindow(frame: sidebar.bounds)
            for _ in 0..<2 {
                window.addSubview(sidebar)
                let edges = foot.interactions.compactMap { $0 as? UIScrollEdgeElementContainerInteraction }
                #expect(edges.count == 1 && edges.first?.scrollView === list && edges.first?.edge == .bottom)
                #expect(list.bottomEdgeEffect.style == .hard)
                sidebar.removeFromSuperview()
            }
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
