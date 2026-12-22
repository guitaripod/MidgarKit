import Foundation
@testable import MidgarBoard
@testable import MidgarBoardUI
import Testing

@Suite("What a conversation shows")
struct ItemTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Helsinki") ?? .current
        return calendar
    }

    /// Noon of the day the stage's clock stands at, so that a few hours either way stay in it.
    private var noon: Date {
        calendar.startOfDay(for: StageBoard.now).addingTimeInterval(12 * 3_600)
    }

    private func row(_ seq: Int, _ author: MidgarBoardAuthor, minutes: Double) -> MidgarBoardRow {
        MidgarBoardRow(id: .message(seq), content: .bubble(MidgarBoardBubble(author: author, text: "\(seq)", at: noon.addingTimeInterval(minutes * 60))))
    }

    private func items(_ rows: MidgarBoardRow...) -> [BoardItem] {
        BoardItem.items(for: rows, now: noon, calendar: calendar)
    }

    private func places(_ items: [BoardItem]) -> [BoardPlace] {
        items.compactMap { if case .bubble(_, let place) = $0.content { place } else { nil } }
    }

    private func days(_ items: [BoardItem]) -> Int {
        items.filter { if case .day = $0.content { true } else { false } }.count
    }

    @Test("today's conversation needs no day over it")
    func today() {
        #expect(days(items(row(1, .person, minutes: 0), row(2, .marcus, minutes: 60))) == 0)
    }

    @Test("an older one names each day once, and today where it goes on")
    func older() {
        let items = items(row(1, .person, minutes: -3_000), row(2, .helper, minutes: -2_990), row(3, .marcus, minutes: -5), row(4, .person, minutes: 0))
        #expect(days(items) == 2)
        if case .day = items[0].content {} else { Issue.record("the first day is missing") }
        if case .day = items[3].content {} else { Issue.record("today is missing") }
        #expect(items[3].gap == .day)
    }

    @Test("a day goes from its first moment to right before the next one, also on the short day in spring")
    func edges() throws {
        #expect(days(items(row(1, .person, minutes: 719.99), row(2, .marcus, minutes: 720))) == 1)
        #expect(days(items(row(1, .person, minutes: 720), row(2, .marcus, minutes: 2_159.99), row(3, .marcus, minutes: 2_160))) == 2)
        let spring = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        let rows = [0, 22.99, 23, 46.99].enumerated().map { index, hours in
            MidgarBoardRow(id: .message(index), content: .bubble(MidgarBoardBubble(author: .person, text: "", at: spring.addingTimeInterval(hours * 3_600))))
        }
        #expect(days(BoardItem.items(for: rows, now: noon, calendar: calendar)) == 2)
    }

    @Test("a day named a second time, after a clock was put back, is an item of its own")
    func backwards() {
        let items = items(row(1, .person, minutes: -3_000), row(2, .helper, minutes: -1_500), row(3, .marcus, minutes: -3_000), row(4, .person, minutes: -3_000))
        #expect(days(items) == 3)
        #expect(Set(items.map(\.id)).count == items.count)
    }

    @Test("messages in one breath are one run: the first has the name, the last the time")
    func runs() {
        let items = items(row(1, .marcus, minutes: 0), row(2, .marcus, minutes: 4), row(3, .marcus, minutes: 9), row(4, .marcus, minutes: 30))
        #expect(places(items) == [
            BoardPlace(isFirst: true, isLast: false),
            BoardPlace(isFirst: false, isLast: false),
            BoardPlace(isFirst: false, isLast: true),
            BoardPlace(isFirst: true, isLast: true)
        ])
        #expect(items.map(\.gap) == [.row, .run, .run, .row])
    }

    @Test("a run ends where somebody else speaks, a notice stands, or a day ends")
    func ends() {
        let notice = MidgarBoardRow(id: .received, content: .notice(.received, at: noon))
        #expect(places(items(row(1, .person, minutes: 0), notice, row(2, .person, minutes: 1))) == [BoardPlace(), BoardPlace()])
        #expect(places(items(row(1, .person, minutes: 0), row(2, .helper, minutes: 1))) == [BoardPlace(), BoardPlace()])
        #expect(places(items(row(1, .person, minutes: 719), row(2, .person, minutes: 721))) == [BoardPlace(), BoardPlace()])
    }

    // MARK: What a screen reader is told

    private func letter(_ delivery: MidgarBoardDelivery) -> MidgarBoardRow {
        MidgarBoardRow(id: .written(StageBoard.open), content: .bubble(MidgarBoardBubble(author: .person, text: "It crashed", at: noon, delivery: delivery)))
    }

    @Test("a screen reader is told what others say and what can be answered with, not the person's own words")
    func arrivals() {
        let old = items(row(1, .person, minutes: 0))
        let new = items(row(1, .person, minutes: 0), row(2, .marcus, minutes: 1), row(3, .person, minutes: 2), MidgarBoardRow(id: .writing, content: .writing), MidgarBoardRow(id: .choices, content: .choices(["Yes", "Not yet"])))
        let news = BoardItem.news(in: new, since: old)
        #expect(news.hasPrefix(BoardStrings.said(BoardStrings.marcus, "2")))
        #expect(news.hasSuffix(BoardVoice.sentences([BoardStrings.readingYourWords, "Yes", "Not yet"])))
        #expect(!news.contains(BoardStrings.you))
        #expect(BoardItem.news(in: new, since: new).isEmpty)
        #expect(BoardItem.news(in: old, since: new).isEmpty)
        #expect(Set(new.map(\.id)).count == new.count)
    }

    @Test("of the person's own words a screen reader is told what holds them up, each time anew")
    func holdups() {
        let fates: [(MidgarBoardDelivery, String)] = [
            (.sending, ""), (.waiting(.offline), BoardStrings.waitsForConnection), (.waiting(.offline), ""), (.waiting(.unreachable), BoardStrings.waitsForBoard),
            (.sending, ""), (.refused(.unacceptable), BoardStrings.refusedUnacceptable), (.sending, ""), (.refused(.unacceptable), BoardStrings.refusedUnacceptable), (.sent, "")
        ]
        var shown: [BoardItem] = []
        for (fate, words) in fates {
            let new = items(letter(fate))
            #expect(BoardItem.news(in: new, since: shown) == words)
            shown = new
        }
    }
}

@Suite("How much of a conversation is on the page")
struct ReachTests {
    private func items(_ range: ClosedRange<Int>) -> [BoardItem] {
        BoardItem.items(for: range.map { MidgarBoardRow(id: .message($0), content: .bubble(MidgarBoardBubble(author: $0.isMultiple(of: 2) ? .helper : .person, text: "\($0)", at: StageBoard.now))) }, now: StageBoard.now)
    }

    private func numbers(_ reach: BoardReach) -> [Int] {
        reach.shown.compactMap { if case .bubble(let bubble, _) = $0.content { Int(bubble.text) } else { nil } }
    }

    @Test("a short conversation is all there")
    func short() {
        var reach = BoardReach()
        reach.take([])
        #expect(reach.shown.isEmpty && !reach.hasOlder)
        reach.take(items(1...BoardReach.opening))
        #expect(numbers(reach) == Array(1...BoardReach.opening) && !reach.hasOlder)
    }

    @Test("a long one begins with its newest items and goes back to the first, one by one")
    func long() {
        var reach = BoardReach()
        reach.take(items(1...200))
        #expect(numbers(reach) == Array((201 - BoardReach.opening)...200))
        var joined: [BoardItem] = []
        while let item = reach.goBack() {
            #expect(reach.shown.first == item)
            joined.append(item)
        }
        #expect(joined.count == 200 - BoardReach.opening && !reach.hasOlder)
        #expect(numbers(reach) == Array(1...200))
    }

    @Test("what is on the page stays when something new arrives")
    func growing() {
        var reach = BoardReach()
        reach.take(items(1...100))
        _ = reach.goBack()
        let before = numbers(reach)
        #expect(before.count == BoardReach.opening + 1)
        reach.take(items(1...101))
        #expect(numbers(reach) == before + [101])
    }

    @Test("a page that went far back can let go of it again, and one that did not keeps what it has")
    func returning() {
        var reach = BoardReach()
        reach.take(items(1...200))
        while reach.shown.count < BoardReach.most { _ = reach.goBack() }
        #expect(!reach.isTooLong)
        _ = reach.goBack()
        #expect(reach.isTooLong)
        reach.letGo()
        #expect(numbers(reach) == Array((201 - BoardReach.rest)...200) && !reach.isTooLong)
        reach.take(items(1...201))
        #expect(numbers(reach) == Array((201 - BoardReach.rest)...201))
        var short = BoardReach()
        short.take(items(1...200))
        short.letGo()
        #expect(short.shown.count == BoardReach.opening)
    }

    @Test("when the oldest item on the page is gone, the page begins with the newest again")
    func losing() {
        var reach = BoardReach()
        reach.take(items(1...40))
        reach.take(items(60...100))
        #expect(numbers(reach) == Array((101 - BoardReach.opening)...100))
    }
}

@Suite("What every platform decides alike") @MainActor
struct RuleTests {
    private let picture = StageBoard.shot

    @Test("a message takes four pictures, those still being read included")
    func room() async {
        let model = StageBoard.model(.fresh)
        model.start()
        await model.ready()
        #expect(model.room(in: MidgarBoardDraft(), arriving: 0, conversation: nil) == .takes(4))
        #expect(model.room(in: MidgarBoardDraft(pictures: [picture]), arriving: 2, conversation: nil) == .takes(1))
        #expect(model.room(in: MidgarBoardDraft(pictures: [picture, picture]), arriving: 2, conversation: nil) == .full(BoardStrings.fourPicturesAtMost))
    }

    @Test("a chosen beginning alone is enough to send, and never replaces words or pictures")
    func worded() {
        #expect(MidgarBoardDraft(text: " \n", starter: .crash).worded.text == BoardStrings.itCrashed)
        #expect(MidgarBoardDraft(text: "Twice", starter: .crash).worded.text == "Twice")
        #expect(MidgarBoardDraft(text: "", pictures: [picture], starter: .looks).worded.text == "")
        #expect(MidgarBoardDraft().worded == MidgarBoardDraft())
    }

    @Test("someone who comes because of a crash writes about it, and words of an earlier visit stay as they are")
    func crash() {
        #expect(MidgarBoardDraft().about("abc") == MidgarBoardDraft(starter: .crash, crash: "abc"))
        #expect(MidgarBoardDraft(text: "The map", starter: .looks).about("abc") == MidgarBoardDraft(text: "The map", starter: .looks, crash: "abc"))
        #expect(MidgarBoardDraft(pictures: [picture]).about("abc").starter == nil)
        #expect(MidgarBoardDraft(starter: .crash, crash: "abc").worded == MidgarBoardDraft(text: BoardStrings.itCrashed, starter: .crash, crash: "abc"))
    }

    @Test("a full conversation, a closed board and a report that was never taken get no more words")
    func closed() {
        func conversation(_ delivery: MidgarBoardDelivery, opening: Bool = false) -> MidgarBoardConversation {
            let id = UUID()
            return MidgarBoardConversation(id: id, status: .open, rows: [MidgarBoardRow(id: .written(opening ? id : UUID()), content: .bubble(MidgarBoardBubble(author: .person, text: "", at: StageBoard.now, delivery: delivery)))], context: nil, isComplete: true)
        }
        #expect(conversation(.refused(.full)).isClosedToWords)
        #expect(conversation(.refused(.blocked)).isClosedToWords)
        #expect(!conversation(.refused(.unacceptable)).isClosedToWords)
        #expect(conversation(.refused(.unacceptable), opening: true).isClosedToWords)
        #expect(!conversation(.sent, opening: true).isClosedToWords)
    }

    @Test("the helper's switch is not in a children's app")
    func helper() async {
        for (scene, isOffered) in [(StageBoard.Scene.busy, true), (.kids, false)] {
            let model = StageBoard.model(scene)
            model.start()
            await model.ready()
            await model.refresh()
            #expect(model.offersHelper == isOffered)
        }
    }

    @Test("the list says what waits, what is new and what can be done about a known bug")
    func lines() async throws {
        let model = StageBoard.model(.busy)
        model.start()
        await model.ready()
        await model.refresh()
        let conversations = BoardConversationLine.lines(of: model, now: StageBoard.now)
        #expect(conversations.map(\.id) == [StageBoard.open, StageBoard.asking, StageBoard.fixed])
        #expect(conversations.map(\.isUnread) == [true, false, false])
        #expect(conversations[2].standing.tone == .good)
        #expect(conversations[0].spoken.contains(conversations[0].standing.text))
        let known = BoardKnownLine.lines(of: model)
        #expect(known.map(\.takesMeToo) == [true, true, false])
        #expect(known.map(\.isMine) == [true, false, true])
        #expect(known[2].page != nil && known[0].page == nil)
    }

    @Test("a children's board leads nowhere, not even to the App Store, and asks nobody to join in")
    func kids() async {
        for (scene, isLeading) in [(StageBoard.Scene.leading, true), (.kids, false)] {
            let model = StageBoard.model(scene)
            model.start()
            await model.ready()
            await model.refresh()
            #expect(model.leadsOut == isLeading)
            #expect(BoardKnownLine.lines(of: model).contains { $0.page != nil } == isLeading)
            #expect(BoardKnownLine.lines(of: model).contains(where: \.takesMeToo) == isLeading)
            #expect((BoardVoice.knownNote(model.configuration.audience) != nil) == isLeading)
        }
    }
}
