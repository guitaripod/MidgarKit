#if os(iOS)
@testable import MidgarBoard
@testable import MidgarBoardUI
import MidgarUI
import Testing
import UIKit

/// Stands in for a screen reader: it rests on something, and it hears where the pages lead it and what they have it say.
@MainActor
final class BoardListener {
    /// What it rests on.
    var focus: UIView?
    private(set) var said: [String] = []
    private(set) var stops: [(notification: UIAccessibility.Notification, view: UIView?)] = []
    private let before = (current: BoardFocus.current, post: BoardFocus.post)

    init() {
        BoardFocus.current = { [weak self] in self?.focus }
        BoardFocus.post = { [weak self] in self?.hear($0, $1) }
    }

    /// Lets the pages talk to the system again.
    func leave() {
        (BoardFocus.current, BoardFocus.post) = before
    }

    private func hear(_ notification: UIAccessibility.Notification, _ argument: Any?) {
        if notification == .announcement {
            said.append(argument as? String ?? "")
        } else {
            stops.append((notification, argument as? UIView))
        }
    }
}

/// What happens around somebody who has the board read to them, and where a page stays while everything on it changes.
extension OnPhone.PhoneTests {
    @Test("whatever goes away under a screen reader leads it on, and what became of the words is said")
    func led() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.fresh)
        await stage.board.turnAway()
        stage.home?.send(MidgarBoardDraft(text: "The sunrise is late"))
        await stage.model.finishSending()
        try await stage.settle()
        let words = try #require(stage.views(BoardWords.self).first)
        #expect(listener.stops.last?.notification == .screenChanged && listener.stops.last?.view === words, "the page of a report that was just sent begins somewhere else")
        let again = try #require(stage.button(BoardStrings.tryAgain))
        listener.focus = again
        again.sendActions(for: .primaryActionTriggered)
        await stage.model.finishSending()
        try await stage.settle()
        #expect(listener.stops.last?.notification == .layoutChanged && listener.stops.last?.view === words)
        #expect(listener.said.last == BoardStrings.refusedUnacceptable)
        #expect(stage.button(BoardStrings.tryAgain) != nil)
    }

    @Test("a tapped answer leads a screen reader to what came in its place")
    func answered() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.busy, conversation: StageBoard.asking)
        let choice = try #require(stage.button("Recordings of my own"))
        listener.focus = choice
        choice.sendActions(for: .primaryActionTriggered)
        try await stage.settle()
        let stop = try #require(listener.stops.last?.view)
        #expect(stop.isDescendant(of: stage.page) && !stop.isDescendant(of: choice))
        let last = try #require(stage.views(BoardPile.self).first?.subviews.max { $0.frame.maxY < $1.frame.maxY })
        #expect(stop.isDescendant(of: last))
        #expect(stop.accessibilityLabel?.isEmpty == false)
    }

    @Test("what arrives while somebody reads is said, and they stay where they are")
    func arriving() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.busy, conversation: StageBoard.open)
        listener.focus = stage.views(BoardWords.self).first
        let stops = listener.stops.count
        await stage.board.answer("It is in 2.5.0.", in: StageBoard.open)
        try await stage.hear(StageBoard.open)
        #expect(listener.said.last?.hasPrefix(BoardStrings.said(BoardStrings.marcus, "It is in 2.5.0.")) == true)
        #expect(listener.stops.count == stops)
    }

    @Test("somebody who waits for the helper is led to its words, and what can be answered comes after them")
    func replied() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.busy, conversation: StageBoard.open)
        await stage.board.think(in: StageBoard.open)
        try await stage.hear(StageBoard.open)
        listener.focus = try #require(stage.views(BoardWritingView.self).first)
        await stage.board.answer("Which one is it?", by: .helper, choices: ["The small one", "The large one"], in: StageBoard.open)
        try await stage.hear(StageBoard.open)
        #expect(stage.views(BoardWritingView.self).isEmpty && stage.button("The small one") != nil)
        #expect(listener.stops.last?.view?.accessibilityLabel?.hasPrefix(BoardStrings.said(BoardStrings.helperName, "Which one is it?")) == true)
    }

    @Test("somebody who rests on an old message the page lets go of is led on to what is new")
    func letGo() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.long, conversation: StageBoard.longest)
        let page = try #require(stage.conversation)
        for _ in 0..<400 where stage.views(BoardBubbleView.self).count <= BoardReach.most {
            page.scroll.contentOffset.y = -page.scroll.adjustedContentInset.top
            page.pace.tick()
        }
        page.pace.stop()
        listener.focus = try #require(stage.views(BoardWords.self).first)
        page.scrollToEnd(animated: false)
        await stage.board.answer("It is in 2.5.0.", in: StageBoard.longest)
        try await stage.hear(StageBoard.longest)
        #expect(stage.views(BoardBubbleView.self).count <= BoardReach.rest + 1)
        #expect(listener.stops.last?.view?.accessibilityLabel?.hasPrefix(BoardStrings.said(BoardStrings.marcus, "It is in 2.5.0.")) == true)
    }

    @Test("the rest of a long list begins where the button for it was")
    func all() async throws {
        let listener = BoardListener()
        defer { listener.leave() }
        let stage = try await Stage(.many)
        #expect(stage.views(BoardConversationRow.self).count == 5)
        let button = try #require(stage.button(BoardStrings.showAll))
        listener.focus = button
        button.sendActions(for: .primaryActionTriggered)
        try await stage.settle()
        let rows = stage.views(BoardConversationRow.self)
        #expect(rows.count == 8)
        #expect(listener.stops.last?.view === rows[5])
        #expect(stage.button(BoardStrings.showAll) == nil)
    }

    @Test("pictures without words say who sent them")
    func wordless() async throws {
        let stage = try await Stage(.many, conversation: StageBoard.wordless)
        let names = stage.views(UIButton.self).compactMap(\.accessibilityLabel).filter { $0.contains(BoardStrings.picture(1, of: 2)) || $0.contains(BoardStrings.picture(2, of: 2)) }
        #expect(names == [BoardStrings.said(BoardStrings.you, BoardStrings.picture(1, of: 2)), BoardStrings.picture(2, of: 2)])
        #expect(stage.speakers.contains { $0.accessibilityLabel?.hasPrefix(BoardStrings.you) == true })
    }

    @Test("the buttons of a message that was refused stay while the message changes around them")
    func repaired() async throws {
        let stage = try await Stage(Page(scene: .busy, conversation: StageBoard.open, isRefused: true))
        let button = try #require(stage.button(BoardStrings.startNewConversation))
        stage.model.send(MidgarBoardDraft(text: "And once more."), in: StageBoard.open, through: .answer)
        await stage.model.finishSending()
        try await stage.settle()
        let buttons = stage.views(UIButton.self).filter { $0.configuration?.title == BoardStrings.startNewConversation }
        #expect(buttons.count == 2 && buttons.first === button)
    }

    @Test("a day is called something else once it is over, in the same place")
    func day() {
        let view = BoardDayView(theme: MidgarTheme(accent: MidgarColor(hex: 0xE8622C)))
        for name in ["Today", "Yesterday"] {
            view.show(name)
            #expect(BoardFocus.first(in: view)?.accessibilityLabel ?? view.accessibilityLabel ?? view.subviews.lazy.compactMap { ($0 as? UILabel)?.text }.first == name)
        }
    }

    // MARK: Another size

    /// The row at the top of what can be seen, and how much of it is above that.
    private func top(_ stage: Stage, _ page: BoardConversationPage) throws -> (row: BoardBubbleView, hidden: CGFloat) {
        let edge = page.scroll.convert(CGPoint(x: 0, y: page.scroll.bounds.minY + page.scroll.adjustedContentInset.top), to: stage.window).y
        let row = try #require(stage.views(BoardBubbleView.self).first { $0.convert($0.bounds, to: stage.window).maxY > edge })
        let frame = row.convert(row.bounds, to: stage.window)
        return (row, (edge - frame.minY) / frame.height)
    }

    @Test("somebody who reads old messages goes on at the same words when the phone is turned, the window is pulled, or the letters grow", arguments: [
        (CGSize(width: 852, height: 393), UIContentSizeCategory.large), (CGSize(width: 320, height: 568), .large), (CGSize(width: 744, height: 1_133), .large), (CGSize(width: 393, height: 852), .accessibilityLarge), (CGSize(width: 393, height: 852), .extraSmall)
    ])
    func held(size: CGSize, letters: UIContentSizeCategory) async throws {
        guard #available(iOS 17, *) else {
            return
        }
        let stage = try await Stage(.long, conversation: StageBoard.longest)
        let page = try #require(stage.conversation)
        page.scroll.contentOffset.y -= 940
        try await stage.settle()
        let before = try top(stage, page)
        stage.window.frame.size = size
        stage.window.traitOverrides.preferredContentSizeCategory = letters
        try await stage.settle()
        let after = try top(stage, page)
        #expect(after.row === before.row)
        #expect(abs(after.hidden - before.hidden) < 0.08, "\(before.hidden) of the row was above the edge, now \(after.hidden)")
        #expect(!page.isAtEnd)
    }

    @Test("a page at its end stays there, whatever its size", arguments: [CGSize(width: 852, height: 393), CGSize(width: 320, height: 568), CGSize(width: 744, height: 1_133)])
    func ended(size: CGSize) async throws {
        let stage = try await Stage(.long, conversation: StageBoard.longest)
        let page = try #require(stage.conversation)
        stage.window.frame.size = size
        try await stage.settle()
        #expect(page.isAtEnd)
        let last = try #require(stage.views(BoardBubbleView.self).last)
        #expect(last.convert(last.bounds, to: stage.page).maxY <= page.composer.convert(page.composer.bounds, to: stage.page).minY + 1)
    }
}
#endif
