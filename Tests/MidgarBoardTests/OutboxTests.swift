import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

@MainActor
@Suite("What a person writes")
struct OutboxTests {
    @Test("arrives with the facts, how they came and what they bought")
    func arrives() async throws {
        let world = BoardWorld()
        let id = try #require(world.model.send(MidgarBoardDraft(text: "  The clock is wrong \n", starter: .looks, crash: "abc123"), through: .screenshot))
        try await until("the letter arrived") { world.model.record.letters.isEmpty }
        let letter = try #require(await world.board.letters.first)
        #expect(letter.id == id && letter.thread == id)
        #expect(letter.text == "The clock is wrong")
        let context = try #require(letter.context)
        #expect(context.version == "2.4.0" && context.plan == "pro" && context.device == "iPhone18,4")
        #expect(context.starter == .looks && context.from == .screenshot && context.crash == "abc123")
        #expect(world.model.conversations.map(\.id) == [id])
    }

    @Test("can be read as a whole before it is sent, down to the crash it is about and how the person came", arguments: [MidgarBoardConfiguration.Audience.everyone, .grownUps])
    func alongside(audience: MidgarBoardConfiguration.Audience) async throws {
        let world = BoardWorld(audience: audience)
        let draft = MidgarBoardDraft(text: "The clock is wrong", starter: .looks, crash: "abc123")
        #expect(world.model.alongside(draft, through: .crash) == nil)
        await world.model.gather()
        let read = try #require(world.model.alongside(draft, through: .crash))
        world.model.send(draft, through: .crash)
        try await until("the letter arrived") { world.model.record.letters.isEmpty }
        #expect(await world.board.letters.first?.context == read)
        #expect(read.version == "2.4.0" && (read.crash == "abc123") == (audience == .everyone) && (read.from == .crash) == (audience == .everyone))
    }

    @Test("is not sent when there is nothing in it")
    func empty() async throws {
        let world = BoardWorld()
        #expect(world.model.send(MidgarBoardDraft(text: " \n ", starter: .crash)) == nil)
        #expect(world.model.record.letters.isEmpty)
    }

    @Test("is on disk before the first attempt and outlives the app")
    func survives() async throws {
        let world = BoardWorld()
        await world.board.hold("post")
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("the board is asked") { await world.board.isHolding("post") }
        world.killAndRelaunch()
        await world.model.ready()
        #expect(world.model.record.letters.map(\.id) == [id])
        await world.board.release("post")
        try await until("it arrived once") { world.model.record.letters.isEmpty }
        #expect(await world.board.letters.map(\.id) == [id, id])
        #expect(world.rows(id).filter { $0.id == .written(id) }.count == 1)
    }

    @Test("written before the last run was read is not lost, and neither is what waited")
    func early() async throws {
        let world = BoardWorld()
        world.connections.drop()
        await world.board.fail("post", with: .offline)
        let first = try #require(world.model.send(MidgarBoardDraft(text: "First")))
        try await until("the first waits") { world.model.trouble == .offline }
        await world.relaunch()
        let second = try #require(world.model.send(MidgarBoardDraft(text: "Second")))
        try await until("both arrived") { await world.board.letters.count == 2 && world.model.record.letters.isEmpty }
        #expect(await world.board.letters.map(\.id) == [first, second])
        #expect(await world.board.letters.last?.context?.version == "2.4.0")
    }

    @Test("waits without a connection, says so, and leaves when it is back")
    func offline() async throws {
        let world = BoardWorld()
        world.connections.drop()
        await world.board.fail("post", with: .tokenUnavailable(isTransient: true))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it waits") { world.delivery(id, in: id) == .waiting(.offline) }
        #expect(world.model.conversations.first?.last?.text == "It crashed")
        world.connections.comeBack()
        try await until("it arrived") { world.delivery(id, in: id) == .sent }
    }

    @Test("is tried again after longer and longer pauses")
    func pauses() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .timeout, .server(status: 502, code: nil, message: ""), .rateLimited(retryAfter: nil, code: "rate_limited"), .unauthorized(code: "invalid_token"))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        for (attempt, pause) in [5.0, 15, 60, 300].enumerated() {
            try await until("attempt \(attempt + 1) failed") { await world.board.count("post") == attempt + 1 && world.clock.sleeping == 1 }
            #expect(world.delivery(id, in: id) == .waiting(.unreachable))
            #expect(world.clock.pauses.last == .seconds(pause))
            world.clock.pass(pause)
        }
        try await until("it arrived") { world.model.record.letters.isEmpty }
        #expect(world.model.trouble == nil && world.model.failures == 0)
    }

    @Test("over the day's limit waits for tomorrow and holds up only its own conversation")
    func tomorrow() async throws {
        let world = BoardWorld()
        let other = try await world.report("An older one")
        await world.board.fail("post", with: .rateLimited(retryAfter: 7_200, code: "daily_limit_reached"))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "One too many")))
        let more = try #require(world.model.record.letters.first?.id)
        world.model.send(MidgarBoardDraft(text: "And another word"), in: id)
        world.model.send(MidgarBoardDraft(text: "Any news?"), in: other)
        try await until("the others left") { world.model.record.letters.count == 2 && world.model.delivering == nil }
        #expect(world.delivery(more, in: id) == .waiting(.tomorrow))
        #expect(await world.board.letters.map(\.text) == ["An older one", "Any news?"])
        try await until("it comes back by itself") { world.clock.pauses.last == .seconds(7_200) }
        world.clock.pass(7_200)
        try await until("they arrived in order") { world.model.record.letters.isEmpty }
        #expect(await world.board.letters.suffix(2).map(\.text) == ["One too many", "And another word"])
    }

    @Test("without a moment to come back waits for the next day in UTC")
    func midnight() {
        #expect(MidgarBoardModel.untilTomorrow(from: Date(timeIntervalSince1970: 86_400 * 20_000 + 80_000)) == 6_400)
    }

    @Test("that is refused says why and stays", arguments: [
        (MidgarHTTPError.server(status: 410, code: "gone", message: ""), MidgarBoardRefusal.gone),
        (.server(status: 409, code: "conversation_full", message: ""), .full),
        (.server(status: 403, code: "blocked", message: ""), .blocked),
        (.server(status: 413, code: "message_too_long", message: ""), .unacceptable),
        (.tokenUnavailable(isTransient: false), .nameless)
    ])
    func refused(error: MidgarHTTPError, refusal: MidgarBoardRefusal) async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: error)
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it is refused") { world.delivery(id, in: id) == .refused(refusal) }
        #expect(world.model.isBlocked == (refusal == .blocked))
        world.model.retry(id)
        try await until("it arrived after all") { world.model.record.letters.isEmpty }
    }

    @Test("holds its conversation up until it is with Marcus, and no other")
    func holdup() async throws {
        let world = BoardWorld()
        let other = try await world.report("The clock is wrong")
        #expect(world.model.holdup(of: other) == nil)
        await world.board.hold("post")
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("the board is asked") { await world.board.isHolding("post") }
        #expect(world.model.holdup(of: id) == .sending)
        await world.board.release("post")
        try await until("it arrived") { world.model.record.letters.isEmpty }
        #expect(world.model.holdup(of: id) == nil)
        await world.board.fail("post", with: .server(status: 413, code: "message_too_long", message: ""))
        world.model.send(MidgarBoardDraft(text: "Too long"), in: id)
        try await until("it is refused") { world.model.holdup(of: id) == .refused(.unacceptable) }
        #expect(world.model.holdup(of: other) == nil)
        #expect(world.model.holdup(of: UUID()) == nil)
        world.clock.pass(60)
        world.model.send(MidgarBoardDraft(text: "Shorter"), in: id)
        try await until("later words arrived") { world.model.record.letters.count == 1 && world.model.delivering == nil }
        #expect(world.model.holdup(of: id) == nil)
        #expect(try #require(world.model.record.letters.first.flatMap { world.delivery($0.id, in: id) }) == .refused(.unacceptable))
    }

    @Test("after a first message that was refused is refused with it, and is tried with it")
    func refusedBeginning() async throws {
        let world = BoardWorld()
        world.connections.drop()
        await world.board.fail("post", with: .offline)
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it waits") { world.model.trouble == .offline }
        let second = try #require(world.model.record.letters.isEmpty ? nil : world.model.send(MidgarBoardDraft(text: "Twice"), in: id))
        #expect(second == id)
        let later = try #require(world.model.record.letters.last?.id)
        await world.board.fail("post", with: .server(status: 400, code: "invalid_request", message: ""))
        world.connections.comeBack()
        try await until("both are refused") { world.delivery(id, in: id) == .refused(.unacceptable) && world.delivery(later, in: id) == .refused(.unacceptable) }
        world.model.send(MidgarBoardDraft(text: "Still"), in: id)
        #expect(world.model.record.letters.map(\.refusal) == [.unacceptable, .unacceptable, .unacceptable])
        world.model.retry(later)
        try await until("all of them arrived") { world.model.record.letters.isEmpty && world.model.delivering == nil }
        #expect(await world.board.letters.map(\.text) == ["It crashed", "Twice", "Still"])
    }

    @Test("for a conversation that is gone begins a new one with a tap")
    func startsOver() async throws {
        let world = BoardWorld()
        let old = try await world.report()
        await world.board.remove(old)
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: old)
        let letter = try #require(world.model.record.letters.first?.id)
        try await until("it is refused") { world.delivery(letter, in: old) == .refused(.gone) }
        let new = try #require(world.model.startOver(with: letter))
        try await until("it arrived") { world.model.record.letters.isEmpty }
        #expect(new != old)
        #expect(await world.board.letters.last?.isOpening == true)
        #expect(await world.board.letters.last?.context?.version == "2.4.0")
    }

    @Test("for a conversation that is gone takes along what was being written there, and leaves another report alone")
    func startsOverWithDrafts() async throws {
        let world = BoardWorld()
        let old = try await world.report()
        await world.board.remove(old)
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: old)
        let letter = try #require(world.model.record.letters.first?.id)
        try await until("it is refused") { world.delivery(letter, in: old) == .refused(.gone) }
        world.model.keep(MidgarBoardDraft(text: "Every mor"), in: old)
        world.model.keep(MidgarBoardDraft(text: "Another thi"))
        let new = try #require(world.model.startOver(with: letter))
        #expect(world.model.draft(in: new).text == "Every mor" && world.model.draft(in: old).isEmpty)
        #expect(world.model.draft().text == "Another thi")
        await world.relaunch()
        await world.model.ready()
        #expect(world.model.draft(in: new).text == "Every mor" && world.model.draft().text == "Another thi")
    }

    @Test("to a board that is not there yet waits instead of being called gone")
    func notThereYet() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .notFound(code: nil))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it waits") { world.delivery(id, in: id) == .waiting(.unreachable) }
    }

    @Test("counts as arrived when only the answer cannot be read")
    func unreadableAnswer() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .decoding("new shape"))
        world.model.send(MidgarBoardDraft(text: "It crashed"))
        try await until("it left the outbox") { world.model.record.letters.isEmpty && world.model.delivering == nil }
        #expect(await world.board.count("post") == 1)
    }

    @Test("goes before its pictures, which stay on the device until each has arrived")
    func pictures() async throws {
        let world = BoardWorld()
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        await world.board.hold("upload")
        let id = try #require(world.model.send(MidgarBoardDraft(text: "Look", pictures: [picture])))
        try await until("the picture is on its way") { await world.board.isHolding("upload") }
        #expect(await world.board.asked == ["post", "upload"])
        #expect(world.delivery(id, in: id) == .sending)
        #expect(await world.model.store.waitingData(picture.id) != nil)
        await world.board.release("upload")
        try await until("it arrived") { world.delivery(id, in: id) == .sent }
        #expect(await world.board.pictures[picture.id] == Data("picture".utf8))
        #expect(await world.model.store.waitingData(picture.id) == nil)
        #expect(await world.model.picture(picture.id, in: id) == Data("picture".utf8))
        #expect(await world.board.count("picture") == 0)
    }

    @Test("does not wait for pictures the board has no room for")
    func noRoom() async throws {
        let world = BoardWorld()
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        await world.board.fail("upload", with: .server(status: 503, code: "busy", message: ""))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "Look", pictures: [picture])))
        world.model.send(MidgarBoardDraft(text: "And another thing"), in: id)
        try await until("the words arrived") { await world.board.count("post") == 2 && world.model.delivering == nil }
        #expect(world.model.record.letters.map(\.id) == [id])
        try await until("it waits an hour") { world.clock.pauses.last == .seconds(MidgarBoardModel.pictureRest) }
        world.clock.pass(MidgarBoardModel.pictureRest)
        try await until("the picture arrived") { world.model.record.letters.isEmpty }
        #expect(await world.board.pictures.count == 1)
    }

    @Test("lets go of a picture the board will not take")
    func refusedPicture() async throws {
        let world = BoardWorld()
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        await world.board.fail("upload", with: .server(status: 415, code: "unsupported_media_type", message: ""))
        world.model.send(MidgarBoardDraft(text: "Look", pictures: [picture]))
        try await until("it left the outbox") { world.model.record.letters.isEmpty && world.model.delivering == nil }
        #expect(await world.board.count("upload") == 1)
    }

    @Test("is read on the device for a title only when no other model may", arguments: [MidgarBoardHelper.unasked, .off, .on])
    func readOnDevice(helper: MidgarBoardHelper) async throws {
        let facts = MidgarBoardFacts(title: "Clock is wrong", summary: "The clock shows the wrong time.", kind: "report", language: "fi")
        let world = BoardWorld(device: PretendDevice(read: { _ in facts }))
        await world.board.setHelper(to: helper)
        let id = try await world.report("Kello on väärässä")
        if helper == .on {
            try await calm()
            #expect(await world.board.facts.isEmpty)
        } else {
            try await until("the facts arrived") { await world.board.facts[id] == facts }
        }
    }

    @Test("can be taken back while it waits")
    func withdraw() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .offline)
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it waits") { world.model.trouble != nil }
        world.model.withdraw(id)
        #expect(world.model.conversation(id) == nil && world.model.conversations.isEmpty)
        world.connections.comeBack()
        try await calm()
        #expect(await world.board.letters.isEmpty)
    }

    @Test("and taken back while it waits takes along what was written after it and what was only begun")
    func withdrawAll() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .offline)
        let sent = try #require(await world.model.add(Data("sent".utf8)))
        let begun = try #require(await world.model.add(Data("begun".utf8)))
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        world.model.send(MidgarBoardDraft(text: "Look", pictures: [sent]), in: id)
        world.model.keep(MidgarBoardDraft(text: "And ano", pictures: [begun]), in: id)
        try await until("it waits") { world.model.trouble != nil }
        world.model.withdraw(id)
        #expect(world.model.record.letters.isEmpty && world.model.record.drafts.isEmpty)
        for picture in [sent, begun] {
            try await until("its pictures are gone") { await world.model.store.waitingData(picture.id) == nil }
        }
    }

    @Test("and taken back as the last of a conversation that is gone takes along what was only begun there")
    func withdrawLast() async throws {
        let world = BoardWorld()
        let old = try await world.report()
        await world.board.remove(old)
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: old)
        let letter = try #require(world.model.record.letters.first?.id)
        try await until("it is refused") { world.delivery(letter, in: old) == .refused(.gone) }
        world.model.keep(MidgarBoardDraft(text: "Every mor"), in: old)
        world.model.follow(old)
        try await until("the board said so") { world.model.home.threads.isEmpty }
        #expect(world.model.draft(in: old).text == "Every mor")
        world.model.withdraw(letter)
        #expect(world.model.conversation(old) == nil && world.model.record.drafts.isEmpty)
    }

    @Test("and taken back from a conversation that goes on leaves what was only begun there")
    func withdrawOne() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("post", with: .server(status: 422, code: "invalid_text", message: ""))
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: id)
        let letter = try #require(world.model.record.letters.first?.id)
        try await until("it is refused") { world.delivery(letter, in: id) == .refused(.unacceptable) }
        world.model.keep(MidgarBoardDraft(text: "Every mor"), in: id)
        world.model.withdraw(letter)
        #expect(world.model.record.letters.isEmpty && world.model.draft(in: id).text == "Every mor")
    }

    @Test("and taken back while it is on the wire is deleted once it arrived")
    func withdrawOnTheWire() async throws {
        let world = BoardWorld()
        await world.board.hold("post")
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it is on the wire") { await world.board.isHolding("post") }
        world.model.withdraw(id)
        await world.board.release("post")
        try await until("the board deleted it") { await world.board.count("delete") == 1 && world.model.record.deletions.isEmpty }
        #expect(await world.board.has(id) == false)
        #expect(world.model.conversations.isEmpty)
    }
}

@MainActor
@Suite("Deleting a conversation")
struct DeletionTests {
    @Test("takes it away here at once and on the board as soon as it can be reached")
    func deletes() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("delete", with: .offline)
        world.model.delete(id)
        #expect(world.model.conversation(id) == nil && world.model.conversations.isEmpty)
        try await until("it waits") { world.model.trouble != nil }
        await world.relaunch()
        try await until("the board deleted it") { await world.board.has(id) == false }
        try await until("nothing is left to do") { world.model.record.deletions.isEmpty }
    }

    @Test("reaches the board also when the answer to the report was lost")
    func afterLostAnswer() async throws {
        let world = BoardWorld()
        await world.board.loseAnswers(to: "post")
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("the answer was lost") { world.model.trouble != nil }
        world.model.delete(id)
        try await until("the board deleted it") { await world.board.count("delete") == 1 && world.model.record.deletions.isEmpty }
        #expect(await world.board.has(id) == false)
    }

    @Test("is done when the board never had it")
    func neverArrived() async throws {
        let world = BoardWorld()
        await world.board.fail("post", with: .offline)
        let id = try #require(world.model.send(MidgarBoardDraft(text: "It crashed")))
        try await until("it waits") { world.model.trouble != nil }
        world.model.delete(id)
        try await until("nothing is left to do") { world.model.record.deletions.isEmpty }
        #expect(await world.board.letters.isEmpty)
    }

    @Test("is not undone by an answer that was already on its way")
    func lateAnswer() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.hold("home")
        let refresh = Task { await world.model.refresh() }
        try await until("the board is asked") { await world.board.isHolding("home") }
        await world.board.hold("delete")
        world.model.delete(id)
        await world.board.release("home")
        await refresh.value
        #expect(world.model.conversations.isEmpty)
        await world.board.release("delete")
        try await until("nothing is left to do") { world.model.record.deletions.isEmpty }
        #expect(world.model.conversations.isEmpty)
    }

    @Test("forgets its pictures")
    func pictures() async throws {
        let world = BoardWorld()
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        let id = try await world.report("Look", pictures: [picture])
        world.model.delete(id)
        try await until("the picture is gone") { await world.model.store.data(picture.id) == nil }
    }
}

@MainActor
@Suite("The answer about the helper")
struct HelperChoiceTests {
    @Test("counts at once, and a yes lets it read what was just written")
    func yes() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        world.model.follow(id)
        try await until("the question is asked") { world.rows(id).last?.id == .consent }
        await world.board.hold("helper")
        world.model.setHelper(true, in: id)
        #expect(world.model.helper == .on)
        #expect(world.rows(id).last?.id == .writing)
        await world.board.release("helper")
        try await until("the helper writes") { world.model.thread(id)?.isWriting == true }
        #expect(world.model.record.choice == nil)
        #expect(await world.board.asked.contains("helper on here"))
    }

    @Test("no leaves before anything the helper could read")
    func no() async throws {
        let world = BoardWorld()
        await world.board.setHelper(to: .on)
        let id = try await world.report()
        await world.board.fail("post", with: .offline)
        world.model.send(MidgarBoardDraft(text: "Something private"), in: id)
        try await until("it waits") { world.model.trouble != nil }
        world.model.setHelper(false)
        world.connections.comeBack()
        try await until("all left") { world.model.record.letters.isEmpty && world.model.record.choice == nil }
        #expect(await world.board.asked.suffix(2) == ["helper off", "post"])
    }

    @Test("survives a dead spot")
    func survives() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("helper", with: .offline)
        world.model.setHelper(false, in: id)
        try await until("it waits") { world.model.trouble != nil }
        await world.relaunch()
        try await until("it arrived") { await world.board.count("helper off here") == 2 && world.model.helper == .off && world.model.record.choice == nil }
    }

    @Test("counts for the others when its conversation is gone")
    func conversationGone() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("helper", with: .server(status: 410, code: "gone", message: ""))
        world.model.setHelper(true, in: id)
        try await until("it arrived without it") { await world.board.asked.last == "helper on" && world.model.record.choice == nil }
    }

    @Test("ends where there is no helper")
    func noHelper() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("helper", with: .server(status: 403, code: "no_helper", message: ""))
        world.model.setHelper(true, in: id)
        try await until("it ended") { world.model.record.choice == nil }
        #expect(world.model.helper == .unavailable)
    }
}
