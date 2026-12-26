#if os(macOS)
import AppKit
@testable import MidgarBoard
@testable import MidgarBoardUI
import MidgarCore
import MidgarUI
import Testing

/// Walks through the Mac's window as VoiceOver does. The window is never on screen.
@Suite("The board on the Mac", .serialized) @MainActor
struct MacWalkTests {
    private static let theme = MidgarTheme(accent: MidgarColor(lightHex: 0xE8622C, darkHex: 0xFF8A50), fontDesign: .rounded).legible()

    @MainActor
    private final class Stage {
        let board: StageBoard
        let model: MidgarBoardModel
        let controller: BoardMacWindow

        init(_ scene: StageBoard.Scene, conversation: UUID? = nil, size: CGSize = CGSize(width: 480, height: 760), entrance: BoardEntrance = BoardEntrance()) async throws {
            board = StageBoard(scene)
            model = StageBoard.model(scene, board: board)
            model.start()
            await model.ready()
            await model.refresh()
            controller = BoardMacWindow(model: model, theme: MacWalkTests.theme, privacyPolicy: URL(fileURLWithPath: "/"), entrance: entrance, conversation: conversation)
            controller.window?.setFrameAutosaveName("")
            controller.window?.setContentSize(size)
            conversation.map(model.follow)
            try await settle()
        }

        var page: BoardMacPage? {
            controller.pages.last
        }

        func settle() async throws {
            for _ in 0..<12 {
                try await Task.sleep(for: .milliseconds(25))
                controller.window?.contentView?.layoutSubtreeIfNeeded()
            }
        }

        /// What VoiceOver stops at, in the order it goes through them, without the scroll view's own parts.
        var stops: [Stop] {
            page.map { Self.stops(in: $0.view) } ?? []
        }

        private static func stops(in element: Any) -> [Stop] {
            guard let element = element as? NSObject & NSAccessibilityProtocol, (element as? NSView)?.isHiddenOrHasHiddenAncestor != true, !(element is NSScroller) else {
                return []
            }
            let children = NSAccessibility.unignoredChildren(from: element.accessibilityChildren() ?? []).flatMap(stops)
            return element.isAccessibilityElement() && element.accessibilityRole() != .scrollArea ? [Stop(element)] + children : children
        }

        /// Clicks the way back in the toolbar.
        func goBack() {
            let item = controller.window?.toolbar?.items.first { $0.isNavigational }
            item?.action.map { _ = NSApplication.shared.sendAction($0, to: item?.target, from: item) }
        }

        /// The words of every message on the page.
        var words: [BoardMacWords] {
            func all(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
            return page.map { all(in: $0.view).compactMap { $0 as? BoardMacWords } } ?? []
        }

        func button(_ title: String) -> BoardMacButton? {
            stops.lazy.compactMap { $0.view as? BoardMacButton }.first { $0.title == title }
        }
    }

    /// One thing VoiceOver stops at. A control's words may be on the control or on its cell, and VoiceOver finds both.
    @MainActor
    private struct Stop {
        let element: NSObject & NSAccessibilityProtocol
        let view: NSView?
        let role: NSAccessibility.Role?
        let words: String

        init(_ element: NSObject & NSAccessibilityProtocol) {
            self.element = element
            view = element as? NSView ?? (element as? NSCell)?.controlView
            role = element.accessibilityRole()
            let sources: [any NSAccessibilityProtocol] = [element] + [view].compactMap { $0 }
            let found = sources.flatMap { [$0.accessibilityLabel(), $0.accessibilityTitle(), $0.accessibilityValue() as? String] }
            words = found.lazy.compactMap { $0 }.first { !$0.isEmpty } ?? ""
        }
    }

    private nonisolated static let pages: [(StageBoard.Scene, UUID?)] = [
        (.fresh, nil), (.busy, nil), (.kids, nil), (.blocked, nil), (.busy, StageBoard.open), (.busy, StageBoard.fixed), (.busy, StageBoard.asking), (.leading, StageBoard.coming), (.kids, StageBoard.coming), (.lively, StageBoard.chatty)
    ]

    @Test("VoiceOver finds words on everything it stops at, once, and knows what it is", arguments: pages.indices)
    func spoken(index: Int) async throws {
        let stops = try await Stage(Self.pages[index].0, conversation: Self.pages[index].1).stops
        #expect(stops.count >= (Self.pages[index].0 == .blocked ? 1 : 2))
        for stop in stops {
            #expect(!stop.words.isEmpty, "\(type(of: stop.element)) \(stop.role?.rawValue ?? "") says nothing")
            #expect(stop.role != .unknown && stop.role != .group && stop.role != .image, "\(stop.words) is a \(stop.role?.rawValue ?? "")")
        }
        for (one, next) in zip(stops, stops.dropFirst()) {
            #expect(!next.words.hasPrefix(one.words) && !one.words.hasSuffix(next.words), "\(next.words) is said twice")
        }
    }

    @Test("the first screen is read from its question down, and its headings are headings")
    func order() async throws {
        let stops = try await Stage(.busy).stops
        let expected = [BoardStrings.whatIsBuggingYou, BoardStrings.itCrashed, BoardStrings.anIdea, BoardStrings.seeWhatGoesAlong, BoardStrings.yourConversations, BoardStrings.alreadyKnown]
        let places = expected.compactMap { word in stops.firstIndex { $0.words == word } }
        #expect(places.count == expected.count, "\(stops.map(\.words))")
        #expect(places == places.sorted())
        #expect(stops.filter { $0.role == BoardMacText.headingRole }.map(\.words) == [BoardStrings.whatIsBuggingYou, BoardStrings.yourConversations, BoardStrings.alreadyKnown])
    }

    @Test("a message is one stop with all there is to say, and its picture the next")
    func message() async throws {
        let stops = try await Stage(.busy, conversation: StageBoard.open).stops
        let first = try #require(stops.firstIndex { $0.element is BoardMacSpeaker })
        #expect(stops[first].words.hasPrefix(BoardStrings.said(BoardStrings.you, "The clock on the widget is two minutes behind until I open the app. ")))
        #expect(stops[first + 1].words == BoardStrings.picture(1, of: 1))
        #expect(stops[first].element.accessibilityCustomActions()?.map(\.name) == [BoardStrings.reply, BoardStrings.copy])
    }

    @Test("nothing sticks out of a window as small as it gets", arguments: pages.indices)
    func whole(index: Int) async throws {
        let stage = try await Stage(Self.pages[index].0, conversation: Self.pages[index].1, size: CGSize(width: 380, height: 460))
        let page = try #require(stage.page?.view)
        for stop in stage.stops {
            guard let view = stop.view else { continue }
            let frame = view.convert(view.bounds, to: page)
            #expect(frame.minX >= -0.5 && frame.maxX <= 380.5, "\(stop.words) sticks out: \(frame)")
        }
    }

    @Test("a chosen beginning alone is a report, and its conversation opens with it")
    func oneClick() async throws {
        let stage = try await Stage(.fresh)
        try #require(stage.button(BoardStrings.itCrashed)).performClick(nil)
        let home = try #require(stage.page as? BoardMacHomePage)
        #expect(home.composer.draft.starter == .crash)
        home.send(home.composer.draft)
        try await stage.settle()
        let letter = try #require(await stage.board.letters.first)
        #expect(letter.text == BoardStrings.itCrashed && letter.context?.starter == .crash)
        #expect((stage.page as? BoardMacConversationPage)?.id == letter.thread)
    }

    @Test("a verdict settles the conversation, and a deleted one leads back")
    func verdict() async throws {
        let stage = try await Stage(.busy, conversation: StageBoard.fixed)
        try #require(stage.button(BoardStrings.itIsGone)).performClick(nil)
        try await stage.settle()
        #expect(await stage.board.outcomes == [.gone])
        stage.model.delete(StageBoard.fixed)
        try await stage.settle()
        #expect(stage.page is BoardMacHomePage)
    }

    @Test("someone who comes because of a crash reads which one it is before anything is sent")
    func factsBeforehand() async throws {
        let stage = try await Stage(.fresh, entrance: BoardEntrance(door: .crash, crash: "abc123"))
        try #require(stage.button(BoardStrings.seeWhatGoesAlong)).performClick(nil)
        try await stage.settle()
        #expect(stage.stops.contains { $0.words == "\(BoardStrings.factCrash): abc123" })
        #expect(stage.stops.contains { $0.words == "\(BoardStrings.factDoor): \(BoardStrings.doorCrash)" })
        #expect(await stage.board.letters.isEmpty)
    }

    @Test("a children's board leads nowhere else and a closed one takes no words")
    func limits() async throws {
        let kids = try await Stage(.kids)
        (kids.page as? BoardMacHomePage)?.showFacts()
        try await kids.settle()
        #expect(kids.page is BoardMacFactsPage)
        #expect(kids.button(BoardStrings.privacyPolicy) == nil)
        let closed = try await Stage(.blocked)
        #expect(closed.page?.takesWords == false)
    }

    @Test("an address and an update lead out of an app, but never out of a children's app")
    func ways() async throws {
        for (scene, isLeading) in [(StageBoard.Scene.leading, true), (.kids, false)] {
            let stage = try await Stage(scene, conversation: StageBoard.coming)
            let words = stage.words
            #expect(words.contains { $0.string.contains("midgarcorp.cc/flags") })
            #expect(words.contains { !$0.links.isEmpty } == isLeading)
            #expect((stage.button(BoardStrings.update) != nil) == isLeading)
        }
    }

    @Test("a link the app opens itself never leaves it")
    func ownLink() async throws {
        var opened: [URL] = []
        MidgarLinkDoor.open = { opened.append($0); return true }
        defer { MidgarLinkDoor.open = { _ in false } }
        let stage = try await Stage(.leading, conversation: StageBoard.coming)
        let words = try #require(stage.words.first { !$0.links.isEmpty })
        let link = try #require(words.links.first)
        words.clicked(onLink: link, at: 0)
        #expect(opened == [link])
    }

    @Test("going back while a page is still coming leaves the first screen where it was")
    func hurried() async throws {
        let stage = try await Stage(.busy)
        stage.controller.show(StageBoard.open)
        stage.goBack()
        try await stage.settle()
        let page = try #require(stage.page as? BoardMacHomePage)
        #expect(page.view.superview != nil && page.view.alphaValue == 1)
        #expect(!stage.stops.isEmpty)
    }

    @Test("a report that was never taken keeps its words and takes no more")
    func turnedAway() async throws {
        let stage = try await Stage(.fresh)
        await stage.board.turnAway()
        (stage.page as? BoardMacHomePage)?.send(MidgarBoardDraft(text: "The sunrise is late"))
        await stage.model.finishSending()
        try await stage.settle()
        let page = try #require(stage.page as? BoardMacConversationPage)
        #expect(page.takesWords == false)
        #expect(stage.words.map(\.string) == ["The sunrise is late"])
        #expect(stage.button(BoardStrings.tryAgain) != nil)
    }

    @Test("the buttons of a message that was refused stay while the message changes around them")
    func repaired() async throws {
        let stage = try await Stage(.busy, conversation: StageBoard.open)
        await stage.board.fillUp()
        for text in ["It happens again.", "And once more."] {
            stage.model.send(MidgarBoardDraft(text: text), in: StageBoard.open, through: .answer)
            await stage.model.finishSending()
            try await stage.settle()
        }
        let buttons = stage.stops.compactMap { $0.view as? BoardMacButton }.filter { $0.title == BoardStrings.startNewConversation }
        try #require(buttons.count == 2)
        stage.model.send(MidgarBoardDraft(text: "And again."), in: StageBoard.open, through: .answer)
        await stage.model.finishSending()
        try await stage.settle()
        let after = stage.stops.compactMap { $0.view as? BoardMacButton }.filter { $0.title == BoardStrings.startNewConversation }
        #expect(after.count == 3 && zip(buttons, after).allSatisfy { $0 === $1 })
    }

    @Test("a message without words says who sent it, and VoiceOver has a place to stand on")
    func wordless() async throws {
        let stops = try await Stage(.many, conversation: StageBoard.wordless).stops
        let speaker = try #require(stops.first { $0.element is BoardMacSpeaker })
        #expect(speaker.words.hasPrefix(BoardStrings.you))
        #expect(speaker.element.accessibilityFrame().width > 20 && speaker.element.accessibilityFrame().height > 8)
        let pictures = stops.map(\.words).filter { $0.contains(BoardStrings.picture(1, of: 2)) || $0.contains(BoardStrings.picture(2, of: 2)) }
        #expect(pictures == [BoardStrings.picture(1, of: 2), BoardStrings.picture(2, of: 2)])
    }

    @Test("the rest of a long list comes with one click")
    func all() async throws {
        let stage = try await Stage(.many)
        func openings() -> Int { stage.stops.filter { $0.words.hasPrefix("Report ") }.count }
        #expect(openings() == 4)
        try #require(stage.button(BoardStrings.showAll)).performClick(nil)
        try await stage.settle()
        #expect(openings() == 7)
        #expect(stage.button(BoardStrings.showAll) == nil)
    }

    @Test("the keyboard follows when the control it is on goes away, and stays where it was otherwise")
    func followed() throws {
        final class Key: NSView {
            override var acceptsFirstResponder: Bool { true }
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        let root = try #require(window.contentView)
        let (control, next, field) = (Key(), Key(), Key())
        for view in [control, next, field] { root.addSubview(view) }
        window.makeFirstResponder(control)
        BoardMacFocus.lead(from: control) {
            control.removeFromSuperview()
            return next
        }
        #expect(window.firstResponder === next)
        root.addSubview(control)
        window.makeFirstResponder(field)
        BoardMacFocus.lead(from: control) { next }
        #expect(window.firstResponder === field || NSWorkspace.shared.isVoiceOverEnabled)
    }

    @Test("a picture that is taken out leaves the others as they are")
    func removing() async throws {
        let stage = try await Stage(.fresh)
        let page = try #require(stage.page)
        page.set(MidgarBoardDraft(pictures: (0..<3).map { _ in MidgarBoardPicture(id: UUID(), width: 603, height: 1_311) }))
        try await stage.settle()
        func tiles() -> [BoardMacTile] { page.composer.subviews.compactMap { $0 as? BoardMacTile }.sorted { $0.frame.minX < $1.frame.minX } }
        let before = tiles()
        try #require(before.count == 3)
        let remove = try #require(page.composer.subviews.compactMap { $0 as? BoardMacIconButton }.first { $0.name.contains(BoardStrings.picture(2, of: 3)) })
        remove.performClick(nil)
        try await stage.settle()
        #expect(tiles().elementsEqual([before[0], before[2]], by: ===))
        #expect(before[2].name == BoardStrings.picture(2, of: 2))
        #expect(page.composer.draft.pictures.count == 2)
    }

    @Test("somebody who reads old messages goes on at the same words when the window is pulled narrower or wider, and the end stays the end", arguments: [380, 620] as [CGFloat])
    func held(width: CGFloat) async throws {
        let stage = try await Stage(.long, conversation: StageBoard.longest)
        let page = try #require(stage.page)
        page.viewDidAppear()
        let clip = page.scroll.contentView
        func top() throws -> (view: NSView, hidden: CGFloat) {
            let edge = clip.bounds.minY + page.scroll.contentInsets.top - page.pile.frame.minY
            let row = try #require(page.pile.pieces.first { $0.view.frame.maxY > edge }).view
            return (row, (edge - row.frame.minY) / max(1, row.frame.height))
        }
        #expect(page.isAtEnd)
        stage.controller.window?.setContentSize(CGSize(width: width, height: 700))
        try await stage.settle()
        #expect(page.isAtEnd)
        clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY - 2_345))
        let before = try top()
        for next in [480, width, 440] as [CGFloat] {
            stage.controller.window?.setContentSize(CGSize(width: next, height: 640))
            try await stage.settle()
            let after = try top()
            #expect(after.view === before.view && abs(after.hidden - before.hidden) < 0.05, "\(before.hidden) of the row was above the edge, now \(after.hidden) at \(next)")
        }
    }

    @Test("the words of a message take the same room however often they are measured")
    func measured() {
        let words = BoardMacWords.make()
        let font = Self.theme.nsFont(.body)
        for text in ["Only the large one", "Only the large one that goes on and on over more than one line of the bubble, as people do when they mean well", "123"] {
            words.show(.plain(text, leadsOut: false), font: font, color: .black, link: .black)
            let first = words.size(in: 349)
            words.frame = CGRect(origin: .zero, size: first)
            #expect(words.size(in: 349) == first)
            #expect(first.width < 349)
        }
    }
}
#endif
