import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

@MainActor
@Suite("An open line")
struct LiveTests {
    /// A world whose board can be listened to, with one conversation on screen.
    private func listening(audience: MidgarBoardConfiguration.Audience = .everyone) async throws -> (BoardWorld, UUID) {
        let world = BoardWorld(audience: audience)
        await world.board.goLive()
        let id = try await world.report()
        world.model.follow(id)
        try await until("it listens") { await world.board.isHeard(in: id) && world.model.line != nil }
        return (world, id)
    }

    private func bubble(_ seq: Int, in id: UUID, of world: BoardWorld) -> MidgarBoardBubble? {
        world.rows(id).lazy.compactMap { row -> MidgarBoardBubble? in
            if case .bubble(let bubble) = row.content { bubble } else { nil }
        }.first { $0.seq == seq }
    }

    @Test("brings an answer without asking, however soon the board wants to be asked")
    func brings() async throws {
        let world = BoardWorld()
        await world.board.goLive()
        let id = try await world.report()
        await world.board.change(id) { $0.pollAfter = 2 }
        world.model.follow(id)
        try await until("it listens") { world.model.line != nil }
        let reads = await world.board.asked.filter { $0.hasPrefix("thread") }.count
        await world.board.say(.marcus, "On it", in: id)
        try await until("it is here") { bubble(2, in: id, of: world)?.text == "On it" }
        try await until("it is seen") { await world.board.seen[id] == 2 }
        world.clock.pass(60)
        try await calm()
        #expect(await world.board.asked.filter { $0.hasPrefix("thread") }.count == reads)
    }

    @Test("shows an edit, a reaction and that he read it, and drops what he took back")
    func changes() async throws {
        let (world, id) = try await listening()
        await world.board.say(.marcus, "On it", in: id)
        await world.board.say(.marcus, "Oops", in: id)
        try await until("both are here") { bubble(3, in: id, of: world) != nil }
        await world.board.rewrite(2, in: id) { MidgarBoardMessage(seq: 2, author: .marcus, text: "On it now", at: $0.at, isEdited: true) }
        await world.board.rewrite(3, in: id) { MidgarBoardMessage(seq: 3, author: .marcus, text: "", at: $0.at, isWithdrawn: true) }
        await world.board.rewrite(1, in: id) { MidgarBoardMessage(seq: 1, id: $0.id, author: .person, text: $0.text, at: $0.at, his: .heart) }
        try await until("all of it arrived") { bubble(1, in: id, of: world)?.his == .heart }
        #expect(bubble(2, in: id, of: world)?.text == "On it now" && bubble(2, in: id, of: world)?.isEdited == true)
        #expect(bubble(3, in: id, of: world) == nil)
        #expect(bubble(1, in: id, of: world)?.isRead == false)
        world.model.send(MidgarBoardDraft(text: "Thank you", replyTo: 2), in: id)
        try await until("it is there") { bubble(4, in: id, of: world) != nil }
        #expect(bubble(4, in: id, of: world)?.quote == MidgarBoardQuote(seq: 2, author: .marcus, text: "On it now"))
        await world.board.change(id) { $0.marcusSeq = 4 }
        try await until("he read it") { bubble(4, in: id, of: world)?.isRead == true }
        #expect(bubble(1, in: id, of: world)?.isRead == false)
    }

    @Test("shows that Marcus is typing, until he wrote or stopped")
    func marcusTyping() async throws {
        let (world, id) = try await listening()
        await world.board.tell(.typing, in: id)
        try await until("he types") { world.rows(id).last?.id == .marcusWriting }
        try await until("the clock knows") { world.clock.sleeping == 1 }
        world.clock.pass(6)
        try await until("he stopped") { world.rows(id).last?.id != .marcusWriting }
        await world.board.tell(.typing, in: id)
        try await until("he types again") { world.rows(id).last?.id == .marcusWriting }
        await world.board.say(.marcus, "Here", in: id)
        try await until("his words are here") { bubble(2, in: id, of: world) != nil }
        #expect(!world.rows(id).contains { $0.id == .marcusWriting })
    }

    @Test("passes the person's typing on now and then, and never in a Kids app")
    func typing() async throws {
        let (world, id) = try await listening()
        world.model.keep(MidgarBoardDraft(text: "I"), in: id)
        world.model.keep(MidgarBoardDraft(text: "I t"), in: id)
        try await until("it was passed on") { await world.board.count("typing") == 1 }
        world.clock.pass(3)
        world.model.keep(MidgarBoardDraft(text: "I th"), in: id)
        try await until("once more") { await world.board.count("typing") == 2 }
        world.model.keep(MidgarBoardDraft(), in: id)
        let (kids, theirs) = try await listening(audience: .grownUps)
        kids.model.keep(MidgarBoardDraft(text: "Hello"), in: theirs)
        try await calm()
        #expect(await kids.board.count("typing") == 0)
        #expect(await world.board.count("typing") == 2)
    }

    @Test("that breaks is tried again, a little later every time, and ends with the screen")
    func breaks() async throws {
        let (world, id) = try await listening()
        await world.board.cutLine(to: id)
        try await until("it waits") { world.clock.sleeping == 1 }
        await world.board.say(.marcus, "Missed", in: id)
        world.clock.pass(2)
        try await until("it listens again and has it") { world.model.line != nil && bubble(2, in: id, of: world) != nil }
        await world.board.cutLine(to: id)
        try await until("it waits longer") { world.clock.pauses.last == .seconds(5) && world.clock.sleeping == 1 }
        world.clock.pass(5)
        try await until("it listens once more") { world.model.line != nil }
        world.model.unfollow(id)
        #expect(world.model.line == nil && world.model.listening == nil)
        world.clock.pass(600)
        try await calm()
        #expect(world.model.listening == nil)
    }

    @Test("rests with the app and comes back with it")
    func rests() async throws {
        let (world, _) = try await listening()
        world.model.rest()
        #expect(world.model.line == nil)
        await world.model.wake()
        try await until("it listens again") { world.model.line != nil }
    }

    @Test("lets a reaction show at once and takes it back when it did not arrive")
    func reacting() async throws {
        let (world, id) = try await listening()
        await world.board.say(.marcus, "Fixed soon", in: id)
        try await until("it is here") { bubble(2, in: id, of: world) != nil }
        world.model.react(.heart, to: 1, in: id)
        #expect(bubble(1, in: id, of: world)?.mine == nil)
        world.model.react(.heart, to: 2, in: id)
        #expect(bubble(2, in: id, of: world)?.mine == .heart)
        try await until("the board has it") { await world.board.count("react heart") == 1 }
        await world.board.fail("react", with: .offline)
        world.model.react(nil, to: 2, in: id)
        #expect(bubble(2, in: id, of: world)?.mine == nil)
        try await until("it is back") { bubble(2, in: id, of: world)?.mine == .heart }
    }

    @Test("marks where the unread messages begin, for as long as the conversation is open")
    func divider() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.say(.marcus, "One", in: id)
        await world.board.say(.marcus, "Two", in: id)
        world.model.follow(id)
        try await until("they are here") { bubble(3, in: id, of: world) != nil }
        let ids = world.rows(id).map(\.id)
        #expect(ids.firstIndex(of: .unseen).map { ids[$0 + 1] } == .message(2))
        world.model.unfollow(id)
        world.model.follow(id)
        try await calm()
        #expect(!world.rows(id).contains { $0.id == .unseen })
    }

    @Test("a conversation kept by an older version is read whole")
    func older() throws {
        let old = #"{"id":"0A000000-0000-4000-8000-00000000000B","number":null,"title":null,"opening":"Hi","status":"open","fixedVersion":null,"unread":0,"createdAt":1,"updatedAt":1,"last":null,"context":{},"messages":[{"seq":1,"id":null,"author":"marcus","event":null,"text":"Hi","translation":null,"choices":[],"pictures":[],"at":1,"mine":"wave"}],"helper":"on","writing":false,"pollAfter":0}"#
        let thread = try JSONDecoder().decode(MidgarBoardThread.self, from: Data(old.utf8))
        #expect(thread.knownTo == 0 && thread.messages.first?.mine == nil && thread.messages.first?.isWithdrawn == false)
    }
}
