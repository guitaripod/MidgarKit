#if os(iOS)
@testable import MidgarBoard
@testable import MidgarBoardUI
import MidgarCore
import MidgarUI
import Testing
import UIKit

/// Walks through the phone's pages in a window that is never on screen.
/// What is tested on an iPhone and an iPad, one test after another: they share the window, the screen reader and the board that is installed.
@Suite("On iPhone and iPad", .serialized) enum OnPhone {}

extension OnPhone {
    @Suite("The board on iPhone and iPad", .serialized) @MainActor
    struct PhoneTests {
        private static let theme = MidgarTheme(accent: MidgarColor(lightHex: 0xE8622C, darkHex: 0xFF8A50), fontDesign: .rounded).legible()

        /// A page to walk through: the home of a scene or one of its conversations, with a message in it that was refused if asked for.
        struct Page {
            let scene: StageBoard.Scene
            var conversation: UUID?
            var isRefused = false
        }

        /// A board that is open on a device of the given size.
        @MainActor
        final class Stage {
            let board: StageBoard
            let model: MidgarBoardModel
            let sheet: BoardSheet
            let window: UIWindow

            init(_ scene: StageBoard.Scene, conversation: UUID? = nil, size: CGSize = CGSize(width: 393, height: 852), textSize: UIContentSizeCategory = .large, isMirrored: Bool = false, entrance: BoardEntrance = BoardEntrance()) async throws {
                board = StageBoard(scene)
                model = StageBoard.model(scene, board: board)
                model.start()
                await model.ready()
                await model.refresh()
                sheet = BoardSheet(model: model, theme: PhoneTests.theme, privacyPolicy: URL(fileURLWithPath: "/"), entrance: entrance, conversation: conversation)
                window = UIWindow(frame: CGRect(origin: .zero, size: size))
                if #available(iOS 17, *) {
                    window.traitOverrides.preferredContentSizeCategory = textSize
                    window.traitOverrides.layoutDirection = isMirrored ? .rightToLeft : .leftToRight
                }
                window.rootViewController = sheet
                window.isHidden = false
                try await settle()
            }

            deinit {
                MainActor.assumeIsolated { window.isHidden = true }
            }

            var home: BoardHomePage? {
                sheet.viewControllers.first as? BoardHomePage
            }

            var conversation: BoardConversationPage? {
                sheet.topViewController as? BoardConversationPage
            }

            var page: UIView {
                sheet.topViewController?.view ?? UIView()
            }

            convenience init(_ page: Page, size: CGSize = CGSize(width: 393, height: 852), textSize: UIContentSizeCategory = .large, isMirrored: Bool = false) async throws {
                try await self.init(page.scene, conversation: page.conversation, size: size, textSize: textSize, isMirrored: isMirrored)
                if page.isRefused {
                    await board.fillUp()
                    model.send(MidgarBoardDraft(text: "It happens again, and now the small one is late too."), in: page.conversation, through: .settings)
                    await model.finishSending()
                    try await settle()
                }
            }

            /// Gives the page time to fetch what it shows, and lays it out.
            func settle() async throws {
                for _ in 0..<10 {
                    try await Task.sleep(for: .milliseconds(30))
                    window.layoutIfNeeded()
                }
            }

            /// Has the page ask the board for what is new in its conversation.
            func hear(_ conversation: UUID) async throws {
                model.unfollow(conversation)
                model.follow(conversation)
                try await settle()
            }

            func views<View: UIView>(_ kind: View.Type) -> [View] {
                all(in: page).compactMap { $0 as? View }
            }

            func view(_ identifier: String) -> UIView? {
                all(in: page).first { $0.accessibilityIdentifier == identifier }
            }

            /// Everything on the page that can be seen.
            private func all(in view: UIView) -> [UIView] {
                view.isHidden || view.alpha == 0 ? [] : [view] + view.subviews.flatMap(all)
            }

            /// The button with this title, or with this one and a number.
            func button(_ title: String) -> UIButton? {
                views(UIButton.self).first { $0.configuration?.title?.hasPrefix(title) == true }
            }

            /// The views that describe themselves to a screen reader. Labels and buttons are not among them here, because the system adds those only in an app.
            var speakers: [UIView] {
                all(in: page).filter(\.isAccessibilityElement)
            }
        }

        nonisolated static let largest = UIContentSizeCategory.accessibilityExtraExtraExtraLarge
        private nonisolated static let pages = [
            Page(scene: .fresh), Page(scene: .busy), Page(scene: .kids), Page(scene: .blocked),
            Page(scene: .busy, conversation: StageBoard.open), Page(scene: .busy, conversation: StageBoard.fixed), Page(scene: .busy, conversation: StageBoard.asking),
            Page(scene: .busy, conversation: StageBoard.open, isRefused: true),
            Page(scene: .leading, conversation: StageBoard.coming), Page(scene: .kids, conversation: StageBoard.coming),
            Page(scene: .lively, conversation: StageBoard.chatty)
        ]

        @Test("everything that speaks for itself and every button has words, and each screen begins with a heading", arguments: pages.indices)
        func spoken(index: Int) async throws {
            let page = Self.pages[index]
            let stage = try await Stage(page)
            for view in stage.speakers {
                #expect(view.accessibilityLabel?.isEmpty == false, "\(type(of: view)) says nothing")
            }
            for button in stage.views(UIButton.self) {
                #expect(!Self.words(button).isEmpty, "a button at \(button.frame) says nothing")
            }
            if page.conversation == nil, page.scene != .blocked {
                #expect(stage.views(UILabel.self).first { $0.text?.isEmpty == false }?.accessibilityTraits.contains(.header) == true)
            }
        }

        private static func words(_ button: UIButton) -> String {
            button.accessibilityLabel ?? button.configuration?.title ?? ""
        }

        @Test("every button has room for a finger, whatever the size of the words", arguments: pages.indices)
        func reachable(index: Int) async throws {
            for textSize in [UIContentSizeCategory.extraSmall, Self.largest] {
                let stage = try await Stage(Self.pages[index], textSize: textSize)
                for button in stage.views(UIButton.self) {
                    #expect(button.bounds.width >= 43.5 && button.bounds.height >= 43.5, "\(Self.words(button)) is \(button.bounds.size) at \(textSize.rawValue)")
                }
            }
        }

        @Test("no word is cut off and nothing sticks out, however large the words and however small the screen", arguments: pages.indices)
        func whole(index: Int) async throws {
            for (size, textSize, isMirrored) in [(CGSize(width: 320, height: 568), Self.largest, false), (CGSize(width: 393, height: 852), Self.largest, false), (CGSize(width: 393, height: 852), .extraExtraExtraLarge, true), (CGSize(width: 744, height: 1_133), .large, false)] {
                let stage = try await Stage(Self.pages[index], size: size, textSize: textSize, isMirrored: isMirrored)
                for label in stage.views(UILabel.self) where label.text?.isEmpty == false {
                    let needed = label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude))
                    #expect(label.numberOfLines != 0 || needed.height <= label.bounds.height + 1, "\(label.text ?? "") is cut off at \(size) and \(textSize.rawValue)")
                    let frame = label.convert(label.bounds, to: stage.page)
                    #expect(frame.minX >= -0.5 && frame.maxX <= size.width + 0.5, "\(label.text ?? "") sticks out at \(size)")
                    for word in (label.text ?? "").split(whereSeparator: \.isWhitespace) where !word.contains("/") {
                        let length = (String(word) as NSString).size(withAttributes: [.font: label.font as Any]).width
                        #expect(length <= label.bounds.width + 1 || length > size.width - 80, "\(word) is broken in two at \(size) and \(textSize.rawValue)")
                    }
                }
            }
        }

        /// The contrast of a word's colour with what is behind it, or nil where that is glass or a button's own ground.
        private static func contrast(of color: UIColor?, in view: UIView) -> Double? {
            guard let color, sequence(first: view, next: \.superview).allSatisfy({ !($0 is UIButton || $0 is UIVisualEffectView) }),
                  let ground = sequence(first: view, next: \.superview).lazy.compactMap({ $0.backgroundColor?.resolvedColor(with: view.traitCollection) }).first(where: { $0.cgColor.alpha == 1 }) else {
                return nil
            }
            func parts(_ color: UIColor) -> MidgarColor.RGBA { MidgarColor(color.resolvedColor(with: view.traitCollection)).light }
            let (ink, back) = (parts(color), parts(ground))
            func over(_ one: Double, _ other: Double) -> Double { one * ink.alpha + other * (1 - ink.alpha) }
            return MidgarColor.contrast(MidgarColor.RGBA(red: over(ink.red, back.red), green: over(ink.green, back.green), blue: over(ink.blue, back.blue)), back)
        }

        @Test("every word stands out from what is behind it, by day and by night", arguments: pages.indices)
        func readable(index: Int) async throws {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let stage = try await Stage(Self.pages[index])
                stage.window.overrideUserInterfaceStyle = style
                try await stage.settle()
                var measured = 0
                let words = stage.views(UILabel.self).map { ($0 as UIView, $0.text, $0.textColor) } + stage.views(UITextView.self).map { ($0 as UIView, $0.text, $0.textColor) }
                for (view, text, color) in words where text?.isEmpty == false {
                    guard let contrast = Self.contrast(of: color, in: view) else {
                        continue
                    }
                    measured += 1
                    #expect(contrast >= 4.5, "\(text ?? "") has a contrast of \(contrast) in \(style == .dark ? "dark" : "light")")
                }
                #expect(measured > 0)
            }
        }

        @available(iOS 17, *)
        @Test("words grow at once when the text size changes while the board is open")
        func growing() async throws {
            let stage = try await Stage(.busy)
            let starter = try #require(stage.view("board.starter.crash") as? BoardButton)
            let before = try #require(starter.titleLabel?.font.pointSize)
            #expect(starter.configuration?.image != nil)
            stage.window.traitOverrides.preferredContentSizeCategory = Self.largest
            try await stage.settle()
            #expect(try #require(starter.titleLabel?.font.pointSize) > before * 2)
            #expect(starter.configuration?.image == nil)
            stage.window.traitOverrides.preferredContentSizeCategory = .large
            try await stage.settle()
            #expect(starter.titleLabel?.font.pointSize == before)
            #expect(starter.configuration?.image != nil)
        }

        @Test("no button cuts into its own words, however many lines they take", arguments: pages.indices)
        func roundedOff(index: Int) async throws {
            let stage = try await Stage(Self.pages[index], size: CGSize(width: 320, height: 568), textSize: Self.largest)
            for button in stage.views(UIButton.self) {
                guard let look = button.configuration, look.title?.isEmpty == false else {
                    continue
                }
                let label = try #require(button.titleLabel)
                #expect(label.bounds.height > 0, "\(Self.words(button)) is not drawn yet")
                let shape = button.bounds.inset(by: UIEdgeInsets(top: look.background.backgroundInsets.top, left: 0, bottom: look.background.backgroundInsets.bottom, right: 0))
                let radius = look.cornerStyle == .capsule ? shape.height / 2 : look.background.cornerRadius
                let outline = UIBezierPath(roundedRect: shape, cornerRadius: min(radius, shape.height / 2))
                let words = label.convert(label.bounds, to: button).insetBy(dx: 1, dy: 1)
                for corner in [CGPoint(x: words.minX, y: words.minY), CGPoint(x: words.maxX, y: words.minY), CGPoint(x: words.minX, y: words.maxY), CGPoint(x: words.maxX, y: words.maxY)] {
                    #expect(outline.contains(corner), "\(Self.words(button)) is cut at \(corner) of \(button.bounds.size)")
                }
            }
        }

        @Test("a chosen beginning alone is a report, and its conversation opens with it")
        func oneTap() async throws {
            let stage = try await Stage(.fresh)
            (stage.view("board.starter.crash") as? UIButton)?.sendActions(for: .primaryActionTriggered)
            let send = try #require(stage.view("board.send") as? UIButton)
            #expect(send.isEnabled)
            send.sendActions(for: .primaryActionTriggered)
            try await stage.settle()
            let letter = try #require(await stage.board.letters.first)
            #expect(letter.text == BoardStrings.itCrashed && letter.context?.starter == .crash)
            #expect(stage.conversation?.id == letter.thread)
            #expect(stage.model.draft(in: nil).isEmpty)
        }

        @Test("an answer of one tap leaves what the person had begun to write")
        func choices() async throws {
            let stage = try await Stage(.busy, conversation: StageBoard.asking)
            let page = try #require(stage.conversation)
            page.set(MidgarBoardDraft(text: "Also, "))
            let choice = try #require(stage.views(UIButton.self).first { $0.configuration?.title == "Recordings of my own" })
            choice.sendActions(for: .primaryActionTriggered)
            try await stage.settle()
            #expect(await stage.board.letters.last?.text == "Recordings of my own")
            #expect(page.composer.draft.text == "Also, ")
            #expect(stage.model.draft(in: StageBoard.asking).text == "Also, ")
            #expect(!stage.views(UIButton.self).contains { $0.configuration?.title == "Both of them" })
        }

        @Test("a verdict is asked once and settles the conversation")
        func verdict() async throws {
            let stage = try await Stage(.busy, conversation: StageBoard.fixed)
            let gone = try #require(stage.views(UIButton.self).first { $0.configuration?.title == BoardStrings.itIsGone })
            gone.sendActions(for: .primaryActionTriggered)
            try await stage.settle()
            #expect(await stage.board.outcomes == [.gone])
            #expect(stage.model.conversation(StageBoard.fixed)?.status == .solved)
            #expect(!stage.views(UIButton.self).contains { $0.configuration?.title == BoardStrings.itIsGone })
        }

        @Test("a row that stays is the same view after something new arrived")
        func calm() async throws {
            let stage = try await Stage(.busy, conversation: StageBoard.open)
            let page = try #require(stage.conversation)
            let before = stage.views(BoardBubbleView.self)
            page.send(MidgarBoardDraft(text: "Thank you!"))
            try await stage.settle()
            let after = stage.views(BoardBubbleView.self)
            #expect(after.count == before.count + 1)
            #expect(zip(before, after).allSatisfy { $0 === $1 })
        }

        @Test("a long conversation opens at its end with a few messages on the page; older ones join one a frame as the person goes up, and nothing jumps")
        func long() async throws {
            let stage = try await Stage(.long, conversation: StageBoard.longest)
            let page = try #require(stage.conversation)
            #expect(page.isAtEnd)
            #expect(stage.views(BoardBubbleView.self).count < 60)
            page.pace.stop()
            func top() -> CGFloat { -page.scroll.adjustedContentInset.top }
            func place(_ view: UIView) -> CGFloat { view.convert(view.bounds, to: stage.window).minY }
            var frames = 0
            while stage.views(BoardBubbleView.self).count < 200, frames < 3_000 {
                page.scroll.contentOffset.y = max(top(), page.scroll.contentOffset.y - 400)
                for _ in 0..<12 {
                    let before = stage.views(BoardBubbleView.self)
                    let looksAt = try #require(before.first { place($0) > 100 })
                    let was = place(looksAt)
                    page.pace.tick()
                    #expect(abs(place(looksAt) - was) < 1, "the page jumped by \(place(looksAt) - was) in frame \(frames)")
                    #expect(stage.views(BoardBubbleView.self).count <= before.count + 1)
                    frames += 1
                }
                page.pace.stop()
            }
            #expect(stage.views(BoardBubbleView.self).count == 200)
            page.scroll.contentOffset.y = top()
            let pile = try #require(stage.views(BoardPile.self).first)
            #expect(pile.subviews.allSatisfy { pile.bounds.insetBy(dx: -0.01, dy: -0.01).contains($0.frame) }, "a screen reader finds nothing outside of a view's bounds")
            #expect(stage.views(BoardWords.self).first?.accessibilityLabel?.contains("1") == true)
            page.scrollToEnd(animated: false)
            let last = try #require(stage.views(BoardBubbleView.self).last)
            let was = place(last)
            page.send(MidgarBoardDraft(text: "Thank you!"))
            #expect(abs(place(last) - was) < 1, "the last message moved by \(place(last) - was)")
            try await stage.settle()
            #expect(stage.views(BoardBubbleView.self).count < 60)
        }

        @Test("a page has two screens of older messages ready soon after it opened, and no more")
        func ready() async throws {
            let stage = try await Stage(.long, conversation: StageBoard.longest)
            let page = try #require(stage.conversation)
            for _ in 0..<40 where page.pace.isRunning { try await stage.settle() }
            #expect(!page.pace.isRunning)
            let above = page.scroll.contentOffset.y + page.scroll.adjustedContentInset.top
            #expect(above >= page.scroll.bounds.height * 2 && above < page.scroll.bounds.height * 2.5)
        }

        @Test("a conversation read from the board is there all at once, and only what comes later comes in one by one")
        func readAtOnce() async throws {
            let stage = try await Stage(.long, conversation: StageBoard.longest)
            let page = try #require(stage.conversation)
            let rows = stage.views(BoardBubbleView.self)
            #expect(Set(rows.compactMap { $0.layer.animation(forKey: "opacity")?.beginTime }).count <= 1)
            page.send(MidgarBoardDraft(text: "Thank you!"))
            try await stage.settle()
            #expect(stage.views(BoardWords.self).filter { $0.accessibilityLabel?.contains("Thank you!") == true }.count == 1)
            #expect(stage.views(BoardWords.self).last?.accessibilityLabel?.contains("Thank you!") == true)
        }

        @Test("the board goes back to its first screen when a conversation is deleted")
        func deleted() async throws {
            let stage = try await Stage(.busy, conversation: StageBoard.open)
            #expect(stage.conversation != nil)
            stage.model.delete(StageBoard.open)
            try await stage.settle()
            #expect(stage.sheet.topViewController === stage.home)
            #expect(!stage.model.conversations.contains { $0.id == StageBoard.open })
        }

        @Test("a children's board takes words only and leads nowhere else")
        func kids() async throws {
            let stage = try await Stage(.kids)
            #expect(stage.view("board.text") != nil)
            #expect(stage.view("board.addPicture") == nil)
            #expect(stage.button(BoardStrings.meToo) == nil)
            stage.home?.showFacts()
            try await stage.settle()
            #expect(stage.sheet.topViewController is BoardFactsPage)
            #expect(stage.button(BoardStrings.privacyPolicy) == nil)
        }

        @Test("everything that scrolls follows a finger that rested on a button first")
        func slowFinger() async throws {
            let stage = try await Stage(.busy)
            stage.home?.set(MidgarBoardDraft(pictures: [StageBoard.shot]))
            try await stage.settle()
            let home = stage.views(UIScrollView.self).filter { !($0 is UITextView) }
            stage.home?.showFacts()
            try await stage.settle()
            let all = home + stage.views(UIScrollView.self)
            #expect(home.count == 2 && all.count == 3)
            #expect(all.allSatisfy { $0.touchesShouldCancel(in: UIButton()) && $0.touchesShouldCancel(in: BoardConversationRow(theme: Self.theme)) })
        }

        @Test("someone who comes because of a crash reads which one it is before anything is sent")
        func factsBeforehand() async throws {
            let stage = try await Stage(.fresh, entrance: BoardEntrance(door: .crash, crash: "abc123"))
            try #require(stage.button(BoardStrings.seeWhatGoesAlong)).sendActions(for: .primaryActionTriggered)
            try await stage.settle()
            let listed = stage.views(BoardFactRow.self).map { [$0.accessibilityLabel, $0.accessibilityValue] }
            #expect(listed.contains([BoardStrings.factCrash, "abc123"]))
            #expect(listed.contains([BoardStrings.factDoor, BoardStrings.doorCrash]))
            #expect(listed.contains([BoardStrings.factStarter, BoardStrings.itCrashed]))
            #expect(await stage.board.letters.isEmpty)
        }

        @Test("an address and an update lead out of an app, but never out of a children's app")
        func ways() async throws {
            for (scene, isLeading) in [(StageBoard.Scene.leading, true), (.kids, false)] {
                let stage = try await Stage(scene, conversation: StageBoard.coming)
                #expect(stage.views(BoardWords.self).count == 2)
                #expect(stage.views(BoardWords.self).contains { !$0.links.isEmpty } == isLeading)
                #expect(stage.views(UITextView.self).contains { $0.text.contains("midgarcorp.cc/flags") } == isLeading)
                #expect(stage.views(UIButton.self).contains { $0.configuration?.title == BoardStrings.update } == isLeading)
            }
        }

        @Test("a link the app opens itself never leaves it")
        func ownLink() async throws {
            var opened: [URL] = []
            MidgarLinkDoor.open = { opened.append($0); return true }
            defer { MidgarLinkDoor.open = { _ in false } }
            let stage = try await Stage(.leading, conversation: StageBoard.coming)
            let words = try #require(stage.views(BoardWords.self).first { !$0.links.isEmpty })
            let link = try #require(words.links.first)
            words.onOpen?(link)
            #expect(opened == [link])
        }

        @Test("a report that was never taken keeps its words and takes no more")
        func turnedAway() async throws {
            let stage = try await Stage(.fresh)
            await stage.board.turnAway()
            stage.home?.send(MidgarBoardDraft(text: "The sunrise is late"))
            await stage.model.finishSending()
            try await stage.settle()
            #expect(stage.conversation != nil)
            #expect(stage.view("board.text") == nil)
            #expect(stage.views(BoardWords.self).count == 1)
            #expect(stage.views(UIButton.self).contains { $0.configuration?.title == BoardStrings.tryAgain })
        }

        @Test("what the empty field asks can be read whole, however it began, on every screen and in the largest words", arguments: MidgarBoardStarter.allCases)
        func asked(starter: MidgarBoardStarter) async throws {
            for (size, textSize) in [(CGSize(width: 320, height: 568), Self.largest), (CGSize(width: 393, height: 852), Self.largest), (CGSize(width: 852, height: 393), .extraExtraExtraLarge), (CGSize(width: 852, height: 393), .large)] {
                let stage = try await Stage(.fresh, size: size, textSize: textSize)
                stage.home?.set(MidgarBoardDraft(starter: starter))
                try await stage.settle()
                let field = try #require(stage.view("board.text"))
                let question = try #require(stage.views(UILabel.self).first { $0.superview === field.superview && $0.text?.isEmpty == false })
                let needed = question.sizeThatFits(CGSize(width: question.bounds.width, height: .greatestFiniteMagnitude))
                #expect(needed.height <= question.bounds.height + 1, "\(question.text ?? "") is cut off at \(size) and \(textSize.rawValue)")
                #expect(field.bounds.height >= question.frame.maxY, "\(question.text ?? "") sticks out of the field at \(size) and \(textSize.rawValue)")
            }
        }

        @Test("someone who only looks after a crash leaves no draft behind, and what they write is about it")
        func crash() async throws {
            let stage = try await Stage(.fresh, entrance: BoardEntrance(door: .crash, crash: "abc"))
            #expect(stage.home?.composer.draft.crash == "abc")
            #expect(stage.model.draft(in: nil) == MidgarBoardDraft())
            stage.home?.set(MidgarBoardDraft(text: "I turned the phone", starter: .crash, crash: "abc"))
            let again = BoardHomePage(model: stage.model, theme: Self.theme, entrance: BoardEntrance())
            again.loadViewIfNeeded()
            try await stage.settle()
            again.send(again.composer.draft)
            try await stage.settle()
            #expect(await stage.board.letters.first?.context?.crash == "abc")
        }

        @Test("someone who was shut out reads so and finds no field")
        func blocked() async throws {
            let stage = try await Stage(.blocked)
            #expect(stage.view("board.text") == nil)
            #expect(stage.views(UIButton.self).compactMap(\.configuration?.title) == [])
        }

        @Test("a crash and a picture brought along are in the first message")
        func entrances() async throws {
            let stage = try await Stage(.fresh, entrance: BoardEntrance(door: .crash, crash: "abc", picture: StageBoard.picture()))
            let home = try #require(stage.home)
            #expect(home.composer.draft.starter == .crash)
            #expect(home.composer.draft.pictures.count == 1)
            home.send(home.composer.draft)
            try await stage.settle()
            let letter = try #require(await stage.board.letters.first)
            #expect(letter.context?.crash == "abc" && letter.context?.from == .crash && letter.pictures.count == 1)
        }

        @Test("words the app brings stand under those of the last visit, once, and wait to be sent")
        func broughtWords() async throws {
            let stage = try await Stage(.fresh, entrance: BoardEntrance(words: "Code 7"))
            #expect(stage.home?.composer.draft.text == "Code 7")
            #expect(await stage.board.letters.isEmpty)
            let entrance = BoardEntrance(words: "Code 7")
            #expect(entrance.joined(to: MidgarBoardDraft(text: "Hi")).text == "Hi\n\nCode 7")
            #expect(entrance.joined(to: MidgarBoardDraft(text: "Hi\n\nCode 7")).text == "Hi\n\nCode 7")
        }

        @Test("the words of the last visit are still there")
        func draft() async throws {
            let stage = try await Stage(.fresh)
            stage.home?.set(MidgarBoardDraft(text: "The sunrise is", starter: .looks))
            let again = BoardHomePage(model: stage.model, theme: Self.theme, entrance: BoardEntrance())
            again.loadViewIfNeeded()
            try await stage.settle()
            #expect(again.composer.draft == MidgarBoardDraft(text: "The sunrise is", starter: .looks))
        }

        /// A finger on a view.
        private final class Finger: UITouch {
            private let place: UIView

            init(on place: UIView) {
                self.place = place
                super.init()
            }

            override var view: UIView? {
                place
            }
        }

        @Test("a tap beside the field puts the keyboard away, and one on a button or a row only does what that is for", arguments: [nil, StageBoard.open])
        func tapAway(conversation: UUID?) async throws {
            let stage = try await Stage(.busy, conversation: conversation)
            let page = try #require(stage.sheet.topViewController as? BoardPage)
            let tap = try #require(page.scroll.gestureRecognizers?.first { $0 is UITapGestureRecognizer && $0.delegate === page })
            let words = try #require(stage.views(UILabel.self).first { $0.isDescendant(of: page.content) && !sequence(first: $0 as UIView, next: \.superview).contains { $0 is UIControl } })
            #expect(!page.gestureRecognizer(tap, shouldReceive: Finger(on: words)), "there is no keyboard to put away")
            page.composer.focus()
            #expect(page.composer.isWriting)
            #expect(page.gestureRecognizer(tap, shouldReceive: Finger(on: words)) && page.gestureRecognizer(tap, shouldReceive: Finger(on: page.scroll)))
            #expect(!tap.cancelsTouchesInView)
            if conversation == nil {
                let row = try #require(stage.views(BoardConversationRow.self).first)
                let starter = try #require(stage.view("board.starter.crash"))
                #expect(!page.gestureRecognizer(tap, shouldReceive: Finger(on: row)) && !page.gestureRecognizer(tap, shouldReceive: Finger(on: starter)))
            }
            page.perform(NSSelectorFromString("tapped"))
            #expect(!page.composer.isWriting)
        }

        @Test("pulling the board down while the keyboard is up puts the keyboard away, and only the next pull closes the board")
        func pull() async throws {
            let stage = try await Stage(.busy)
            let page = try #require(stage.home)
            let presentation = try #require(stage.sheet.presentationController)
            func mayClose() -> Bool {
                presentation.delegate?.presentationControllerShouldDismiss?(presentation) == true
            }
            #expect(mayClose())
            page.composer.focus()
            #expect(!mayClose())
            presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
            #expect(!page.composer.isWriting && mayClose())
        }

        @Test("what is new on the first screen is in its place at once, and what was there moves on from where it was")
        func rearranged() async throws {
            let stage = try await Stage(.many)
            let page = try #require(stage.home)
            let known = try #require(stage.views(BoardKnownRow.self).first)
            let before = stage.views(BoardConversationRow.self)
            page.viewDidAppear(false)
            let place = known.convert(known.bounds, to: page.content).minY
            stage.button(BoardStrings.showAll)?.sendActions(for: .primaryActionTriggered)
            let rows = stage.views(BoardConversationRow.self)
            #expect(rows.count > before.count && rows.allSatisfy { $0.bounds.width == before[0].bounds.width && $0.bounds.height > 0 })
            #expect(zip(rows, rows.dropFirst()).allSatisfy { $0.frame.maxY <= $1.frame.minY })
            #expect(known.convert(known.bounds, to: page.content).minY > place)
            #expect(rows.flatMap { $0.layer.animationKeys() ?? [] }.filter { $0.contains("position") || $0.contains("bounds") }.isEmpty)
        }

        @Test("every page can be closed where it is")
        func closing() async throws {
            let stage = try await Stage(.busy, conversation: StageBoard.open)
            func isClosable() -> Bool {
                stage.sheet.topViewController?.navigationItem.rightBarButtonItems?.contains { $0.accessibilityIdentifier == "board.close" } == true
            }
            #expect(isClosable())
            stage.sheet.popToRootViewController(animated: false)
            try await stage.settle()
            #expect(isClosable())
            stage.home?.showFacts()
            try await stage.settle()
            #expect(stage.sheet.topViewController is BoardFactsPage && isClosable())
        }

        @Test("every page can be left with a swipe, also a conversation just begun, since nobody stands in the way of the system's own")
        func swipedBack() async throws {
            let stage = try await Stage(.busy)
            func isInTheWay() -> Bool {
                stage.sheet.delegate?.responds(to: #selector(UINavigationControllerDelegate.navigationController(_:animationControllerFor:from:to:))) == true
            }
            #expect(!isInTheWay())
            stage.home?.onBegan?(StageBoard.open)
            try await Task.sleep(for: .milliseconds(600))
            try await stage.settle()
            #expect(stage.conversation != nil)
            #expect(!isInTheWay())
            #expect(stage.sheet.interactivePopGestureRecognizer?.isEnabled == true)
        }

        @Test("someone who turns the phone while writing goes on writing")
        func turned() async throws {
            guard #available(iOS 17, *) else {
                return
            }
            let stage = try await Stage(.busy)
            let composer = try #require(stage.home?.composer)
            composer.show(MidgarBoardDraft(text: "The clock is late"))
            composer.focus()
            for shape in [UIUserInterfaceSizeClass.compact, .regular] {
                stage.window.traitOverrides.verticalSizeClass = shape
                try await stage.settle()
                #expect(composer.isWriting && composer.draft.text == "The clock is late")
            }
        }
    }
}
#endif
