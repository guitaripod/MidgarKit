import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

@Suite("The rows of a conversation")
struct CompositionTests {
    private let id = UUID()
    private let day = Date(timeIntervalSince1970: 1_790_000_000)

    private func message(_ seq: Int, _ author: MidgarBoardAuthor, _ text: String = "", event: MidgarBoardEvent? = nil, choices: [String] = [], id: UUID? = nil, pictures: [MidgarBoardPicture] = []) -> MidgarBoardMessage {
        MidgarBoardMessage(seq: seq, id: id, author: author, event: event, text: text, choices: choices, pictures: pictures, at: day.addingTimeInterval(Double(seq)))
    }

    private func thread(_ messages: [MidgarBoardMessage], status: MidgarBoardStatus = .open, fixed: String? = nil, isWriting: Bool = false) -> MidgarBoardThread {
        MidgarBoardThread(summary: MidgarBoardSummary(id: id, status: status, fixedVersion: fixed, opening: "The clock", createdAt: day, updatedAt: day), messages: messages, isWriting: isWriting)
    }

    private func letter(_ text: String, change: (inout MidgarBoardLetter) -> Void = { _ in }) -> MidgarBoardLetter {
        var letter = MidgarBoardLetter(id: UUID(), thread: id, text: text, pictures: [], context: nil, writtenAt: day.addingTimeInterval(1_000))
        change(&letter)
        return letter
    }

    private func conversation(
        _ thread: MidgarBoardThread?,
        letters: [MidgarBoardLetter] = [],
        helper: MidgarBoardHelper = .on,
        awaitsHelper: Bool = false,
        sending: UUID? = nil,
        trouble: MidgarBoardTrouble? = nil,
        running: String? = "2.4.0",
        listing: MidgarAppStoreLookup.Listing? = nil
    ) -> MidgarBoardConversation {
        MidgarBoardComposition(id: id, thread: thread, isListed: thread != nil, letters: letters, helper: helper, awaitsHelper: awaitsHelper, translations: [:], sending: sending, trouble: trouble, running: running, listing: listing).conversation
    }

    private var opening: MidgarBoardMessage {
        message(1, .person, "The clock is wrong", id: id)
    }

    @Test("begin with the report and the word that it arrived")
    func received() {
        let rows = conversation(thread([opening])).rows
        #expect(rows.map(\.id) == [.written(id), .received])
        #expect(rows[1].content == .notice(.received, at: day.addingTimeInterval(1)))
    }

    @Test("ask about the helper only someone who has not answered, and only after their words arrived")
    func consent() {
        #expect(conversation(thread([opening]), helper: .unasked).rows.last?.id == .consent)
        #expect(conversation(thread([opening]), helper: .off).rows.last?.id == .received)
        #expect(conversation(thread([opening]), helper: .unavailable).rows.last?.id == .received)
        #expect(conversation(thread([opening]), letters: [letter("More")], helper: .unasked).rows.contains { $0.id == .consent } == false)
        #expect(conversation(thread([opening, message(2, .marcus, "On it")]), helper: .unasked).rows.last?.id == .message(2))
    }

    @Test("show that the helper writes, also right after a yes")
    func writing() {
        #expect(conversation(thread([opening], isWriting: true)).rows.last?.id == .writing)
        #expect(conversation(thread([opening]), awaitsHelper: true).rows.last?.id == .writing)
    }

    @Test("offer the helper's answers until one is on its way")
    func choices() {
        let asked = thread([opening, message(2, .helper, "Which one?", choices: ["This", "That"])])
        #expect(conversation(asked).rows.last?.content == .choices(["This", "That"]))
        #expect(conversation(asked, letters: [letter("This")]).rows.contains { $0.id == .choices } == false)
        let answered = thread([opening, message(2, .helper, "Which one?", choices: ["This", "That"]), message(3, .person, "This", id: UUID())])
        #expect(conversation(answered).rows.contains { $0.id == .choices } == false)
    }

    @Test("still ask when a message was refused, since that one goes nowhere")
    func askAfterRefusal() {
        let asked = thread([opening, message(2, .helper, "Which one?", choices: ["This", "That"])])
        for (refusal, isAsked) in [(MidgarBoardRefusal.unacceptable, true), (.full, true), (.blocked, false), (.nameless, false), (.gone, false)] {
            #expect(conversation(asked, letters: [letter("Too long") { $0.refusal = refusal }]).rows.contains { $0.id == .choices } == isAsked)
        }
        #expect(conversation(asked, letters: [letter("Too long") { $0.refusal = .unacceptable }, letter("This")]).rows.contains { $0.id == .choices } == false)
    }

    @Test("ask whether it is gone once the person has the fix, not before")
    func verdict() throws {
        let fixed = thread([opening, message(2, .board, "2.5.0", event: .fixed)], status: .fixed, fixed: "2.5.0")
        let page = try #require(URL(string: "https://apps.apple.com/app/id1"))
        let coming = conversation(fixed).rows
        #expect(coming.last?.content == .notice(.fixed(.coming(version: "2.5.0")), at: day.addingTimeInterval(2)))
        let offered = conversation(fixed, listing: .init(version: "2.5.1", page: page)).rows
        #expect(offered.last?.content == .notice(.fixed(.onTheStore(version: "2.5.0", page: page)), at: day.addingTimeInterval(2)))
        let here = conversation(fixed, running: "2.10.0").rows
        #expect(here.map(\.id) == [.written(id), .received, .message(2), .verdict])
        #expect(conversation(thread([opening, message(2, .board, event: .fixed)], status: .fixed)).rows.last?.id == .verdict)
    }

    @Test("say how far each message got")
    func delivery() {
        let waiting = letter("Waiting")
        let sent = letter("On the wire")
        let refused = letter("Refused") { $0.refusal = .full }
        let later = letter("Later") { $0.notBefore = day.addingTimeInterval(90_000) }
        let rows = conversation(thread([opening]), letters: [sent, waiting, refused, later], sending: sent.id, trouble: .offline).rows
        let deliveries = rows.compactMap { row -> MidgarBoardDelivery? in
            if case .bubble(let bubble) = row.content {
                return bubble.delivery
            }
            return nil
        }
        #expect(deliveries == [.sent, .sending, .waiting(.offline), .refused(.full), .waiting(.tomorrow)])
    }

    @Test("keep a message in its place while its pictures still travel")
    func picturesTravel() {
        let picture = MidgarBoardPicture(id: UUID(), width: 1, height: 1)
        var letter = MidgarBoardLetter(id: id, thread: id, text: "Look", pictures: [picture], context: nil, writtenAt: day)
        letter.isPosted = true
        let rows = conversation(thread([message(1, .person, "Look", id: id, pictures: [picture])]), letters: [letter]).rows
        #expect(rows.map(\.id) == [.written(id), .received])
        guard case .bubble(let bubble) = rows[0].content else {
            Issue.record("no bubble")
            return
        }
        #expect(bubble.delivery == .sending)
    }

    @Test("leave out what this version does not know")
    func unknown() {
        let rows = conversation(thread([opening, message(2, .board, event: .unknown), message(3, .unknown, "?")])).rows
        #expect(rows.map(\.id) == [.written(id), .received])
    }

    @Test("are there before the board was read for a report that has just been written")
    func justWritten() {
        let first = MidgarBoardLetter(id: id, thread: id, text: "The clock", pictures: [], context: MidgarBoardContext(version: "2.4.0"), writtenAt: day)
        let written = conversation(nil, letters: [first])
        #expect(written.rows.map(\.id) == [.written(id)] && written.isComplete)
        #expect(written.context?.version == "2.4.0")
    }
}
