import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

@MainActor
@Suite("A conversation on screen")
struct ConversationTests {
    @Test("is only ever asked for what is new, also after the app started again")
    func reading() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        for number in 1...9 {
            await world.board.say(.marcus, "Word \(number)", in: id)
        }
        await world.board.change(id) { $0.pollAfter = 30 }
        await world.relaunch()
        try await until("the disk is read") { world.model.thread(id) != nil }
        let first = try #require(world.model.thread(id)?.knownTo)
        world.model.follow(id)
        try await until("all of it is here") { world.model.thread(id)?.messages.count == 10 }
        let second = try #require(world.model.thread(id)?.knownTo)
        try await until("it waits") { world.clock.sleeping == 1 }
        await world.board.say(.marcus, "And one more", in: id)
        world.clock.pass(30)
        try await until("the new one is here") { world.model.thread(id)?.messages.count == 11 }
        #expect(first > 0 && second > first)
        #expect(await world.board.asked.filter { $0.hasPrefix("thread") } == ["thread \(first)", "thread \(second)"])
    }

    @Test("is asked for no longer than the board expects something, and not after it left the screen")
    func stops() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        world.model.follow(id)
        try await until("it was read") { await world.board.asked.contains { $0.hasPrefix("thread") } && world.model.following?.isCancelled == false }
        try await calm()
        #expect(world.clock.sleeping == 0)
        await world.board.change(id) { $0.pollAfter = 30 }
        world.model.unfollow(id)
        world.model.follow(id)
        try await until("it waits") { world.clock.sleeping == 1 }
        world.model.unfollow(id)
        world.clock.pass(60)
        try await calm()
        #expect(world.clock.sleeping == 0)
    }

    @Test("counts what arrives as seen, once")
    func seen() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.say(.marcus, "On it", in: id)
        await world.model.refresh()
        #expect(world.model.unread == 1)
        await world.board.hold("home")
        let stale = Task { await world.model.refresh() }
        try await until("the board is asked") { await world.board.isHolding("home") }
        world.model.follow(id)
        try await until("the board knows") { await world.board.seen[id] == 2 }
        #expect(world.model.unread == 0)
        world.model.unfollow(id)
        await world.board.release("home")
        await stale.value
        #expect(world.model.unread == 0)
        #expect(await world.board.count("seen") == 1)
    }

    @Test("stays seen when the board did not hear of it, and the board hears of it later")
    func seenAgain() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.say(.marcus, "On it", in: id)
        await world.model.refresh()
        await world.board.fail("seen", with: .offline)
        world.model.follow(id)
        try await until("the board was told in vain") { await world.board.count("seen") == 1 }
        world.model.unfollow(id)
        await world.relaunch()
        await world.model.refresh()
        #expect(world.model.unread == 0)
        try await until("the board knows") { await world.board.seen[id] == 2 }
        await world.model.refresh()
        #expect(world.model.unread == 0)
        #expect(await world.board.count("seen") == 2)
        await world.board.say(.marcus, "Fixed", in: id)
        world.clock.pass(1)
        await world.board.say(.marcus, "Really", in: id)
        await world.model.refresh()
        #expect(world.model.unread == 1)
    }

    @Test("is not turned back by an older answer that arrives late")
    func order() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        world.clock.pass(60)
        await world.board.say(.board, event: .fixed, in: id)
        await world.board.change(id) { $0.summary.status = .fixed }
        await world.board.hold("thread")
        world.model.follow(id)
        try await until("the board is asked") { await world.board.isHolding("thread") }
        world.clock.pass(5)
        #expect(await world.model.settle(id, .gone))
        #expect(world.model.conversation(id)?.status == .solved)
        await world.board.release("thread")
        try await calm()
        #expect(world.model.conversation(id)?.status == .solved)
        #expect(world.model.thread(id)?.messages.map(\.seq) == [1, 2, 3])
        #expect(await world.board.outcomes == ["gone 2.4.0"])
    }

    @Test("says when its verdict did not arrive")
    func verdictFails() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.fail("settle", with: .offline)
        #expect(await world.model.settle(id, .still) == false)
        #expect(world.model.conversation(id)?.status == .open)
    }

    @Test("that was being answered as the person left is looked at again")
    func glances() async throws {
        let world = BoardWorld()
        await world.board.setHelper(to: .on)
        let id = try await world.report()
        await world.board.change(id) { ($0.isWriting, $0.pollAfter) = (true, 2) }
        world.model.follow(id)
        try await until("the helper writes") { world.model.thread(id)?.isWriting == true }
        world.model.unfollow(id)
        try await until("a glance is due") { world.clock.pauses.last == .seconds(15) }
        world.clock.pass(1)
        await world.board.say(.helper, "Which phone is it?", in: id)
        world.clock.pass(15)
        try await until("there is news") { world.model.unread == 1 }
        #expect(world.model.takeNews()?.kind == .helper)
        try await calm()
        #expect(world.clock.sleeping == 0)
    }

    @Test("deleted on another device goes, but words that never arrived stay")
    func deletedElsewhere() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        let other = try await world.report("Another one")
        await world.board.fail("post", with: .offline)
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: id)
        try await until("it waits") { world.model.trouble != nil }
        await world.board.remove(id)
        await world.board.remove(other)
        world.model.follow(other)
        try await until("it is gone") { world.model.conversation(other) == nil }
        world.model.unfollow(other)
        world.model.follow(id)
        try await until("the board said so") { world.model.home.threads.isEmpty }
        #expect(world.rows(id).count == 1 && world.model.conversation(id)?.isComplete == true)
        #expect(world.model.conversations.map(\.opening) == ["It still happens"])
    }

    @Test("deleted on another device takes along what was only begun, unless words of it still wait")
    func draftsOfADeletedOne() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        let other = try await world.report("Another one")
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        world.model.keep(MidgarBoardDraft(text: "And ano", pictures: [picture]), in: other)
        await world.board.fail("post", with: .offline)
        world.model.send(MidgarBoardDraft(text: "It still happens"), in: id)
        try await until("it waits") { world.model.trouble != nil }
        world.model.keep(MidgarBoardDraft(text: "Every mor"), in: id)
        await world.board.remove(id)
        await world.board.remove(other)
        world.model.follow(other)
        try await until("it is gone") { world.model.conversation(other) == nil }
        world.model.unfollow(other)
        world.model.follow(id)
        try await until("the board said so") { world.model.home.threads.isEmpty }
        #expect(world.model.draft(in: other).isEmpty)
        #expect(world.model.draft(in: id).text == "Every mor")
        try await until("its picture is gone too") { await world.model.store.waitingData(picture.id) == nil }
    }

    @Test("that cannot be read says so and comes when the connection is back")
    func unreadable() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.relaunch()
        await world.model.ready()
        world.model.record.threads = []
        world.connections.drop()
        await world.board.fail("thread", with: .offline)
        world.model.follow(id)
        try await until("it says so") { world.model.readingTrouble(of: id) == .offline }
        #expect(world.model.conversation(id)?.isComplete == false)
        world.connections.comeBack()
        try await until("it is here") { world.model.conversation(id)?.isComplete == true }
        #expect(world.model.readingTrouble(of: id) == nil)
    }

    @Test("shows Marcus's words in the person's language where the board did not")
    func translation() async throws {
        let device = PretendDevice(translate: { text, language in text == "Kiitos" ? nil : "\(language): \(text)" })
        let world = BoardWorld(device: device)
        let id = try await world.report()
        await world.board.say(.marcus, "Thank you", in: id)
        await world.board.say(.marcus, "Kiitos", in: id)
        await world.board.say(.marcus, "Hello", translation: "Hei", in: id)
        await world.board.say(.helper, "Hi", in: id)
        world.model.follow(id)
        try await until("it is translated") { world.model.translations[id]?.count == 2 }
        let shown = world.rows(id).compactMap { row -> String? in
            guard case .bubble(let bubble) = row.content else {
                return nil
            }
            return bubble.translation ?? bubble.text
        }
        #expect(shown == ["The clock is wrong", "fi: Thank you", "Kiitos", "Hei", "Hi"])
    }

    @Test("takes four pictures at a time and twelve in all")
    func pictures() async throws {
        let world = BoardWorld()
        #expect(world.model.hasRoom(for: 4, in: nil) && !world.model.hasRoom(for: 5, in: nil))
        let pictures = (0..<10).map { _ in MidgarBoardPicture(id: UUID(), width: 1, height: 1) }
        let id = try await world.report("Look", pictures: Array(pictures.prefix(4)))
        world.model.send(MidgarBoardDraft(text: "More", pictures: Array(pictures[4..<8])), in: id)
        #expect(world.model.hasRoom(for: 4, in: id))
        world.model.send(MidgarBoardDraft(text: "Even more", pictures: Array(pictures[8..<10])), in: id)
        #expect(world.model.hasRoom(for: 2, in: id) && !world.model.hasRoom(for: 3, in: id))
    }

    @Test("fetches a picture once, however many rows ask for it")
    func fetching() async throws {
        let world = BoardWorld()
        let picture = try #require(await world.model.add(Data("picture".utf8)))
        let id = try await world.report("Look", pictures: [picture])
        await world.model.store.forget([picture.id])
        async let first = world.model.picture(picture.id, in: id)
        async let second = world.model.picture(picture.id, in: id)
        #expect(await [first, second] == [Data("picture".utf8), Data("picture".utf8)])
        _ = await world.model.picture(picture.id, in: id)
        #expect(await world.board.count("picture") == 1)
    }

    @Test("does not ask while the app is off the screen")
    func resting() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.board.change(id) { $0.pollAfter = 30 }
        world.model.follow(id)
        try await until("it waits") { world.clock.sleeping == 1 }
        world.model.rest()
        world.clock.pass(60)
        try await calm()
        #expect(await world.board.asked.filter { $0.hasPrefix("thread") }.count == 1)
        await world.model.wake()
        try await until("it asked again") { await world.board.asked.filter { $0.hasPrefix("thread") }.count == 2 }
    }
}

@MainActor
@Suite("The first screen")
struct HomeTests {
    @Test("lists what the board has and what is still on its way, the latest first")
    func lists() async throws {
        let world = BoardWorld()
        let first = try await world.report("First")
        world.clock.pass(60)
        let second = try await world.report("Second")
        world.clock.pass(60)
        await world.board.fail("post", with: .offline)
        world.model.send(MidgarBoardDraft(text: "More about the first"), in: first)
        let third = try #require(world.model.send(MidgarBoardDraft(text: "Third")))
        world.clock.pass(1)
        #expect(Set(world.model.conversations.prefix(2).map(\.id)) == [first, third])
        #expect(world.model.conversations.last?.id == second)
        #expect(world.model.conversations.first { $0.id == first }?.last?.text == "More about the first")
    }

    @Test("keeps a conversation that began after the board was asked")
    func newborn() async throws {
        let world = BoardWorld()
        await world.board.hold("home")
        let stale = Task { await world.model.refresh() }
        try await until("the board is asked") { await world.board.isHolding("home") }
        let id = try await world.report()
        await world.board.release("home")
        await stale.value
        #expect(world.model.home.threads.map(\.id) == [id])
    }

    @Test("drops what is no longer on the board")
    func drops() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        world.clock.pass(60)
        await world.board.remove(id)
        await world.model.refresh()
        #expect(world.model.conversations.isEmpty && world.model.record.threads.isEmpty)
    }

    @Test("is asked for once at a time")
    func once() async throws {
        let world = BoardWorld()
        await world.board.hold("home")
        async let first: Void = world.model.refresh()
        async let second: Void = world.model.refresh()
        try await until("the board is asked") { await world.board.isHolding("home") }
        await world.board.release("home")
        _ = await (first, second)
        #expect(await world.board.count("home") == 1)
    }

    @Test("says what kept it from being brought up to date and shows what it had")
    func trouble() async throws {
        let world = BoardWorld()
        await world.board.publish([MidgarBoardKnownBug(id: 1, title: "The clock", people: 3, mine: false)])
        await world.model.refresh()
        try await until("it is written") { await world.model.store.open().home?.known.count == 1 }
        await world.relaunch()
        await world.board.fail("home", with: .timeout)
        await world.model.refresh()
        #expect(world.model.homeTrouble == .unreachable)
        #expect(world.model.home.known.map(\.title) == ["The clock"])
    }

    @Test("costs the board nothing for people who never wrote")
    func quiet() async throws {
        let world = BoardWorld()
        await world.model.wake()
        world.clock.pass(86_400)
        await world.model.wake()
        #expect(await world.board.asked.isEmpty)
    }

    @Test("looks for answers when one can be expected, but not at every launch")
    func looks() async throws {
        let world = BoardWorld()
        let id = try await world.report()
        await world.model.wake()
        await world.model.wake()
        #expect(await world.board.count("home") == 1)
        world.clock.pass(MidgarBoardModel.restBetweenLooks)
        await world.model.wake()
        #expect(await world.board.count("home") == 2)
        await world.board.change(id) { $0.summary.status = .solved }
        await world.model.refresh()
        world.clock.pass(MidgarBoardModel.lateHope)
        await world.model.wake()
        #expect(await world.board.count("home") == 3)
    }

    @Test("counts a me too at once and takes it back when it did not arrive")
    func meToo() async throws {
        let world = BoardWorld()
        await world.board.publish([MidgarBoardKnownBug(id: 7, title: "The clock", people: 3, mine: false)])
        await world.model.refresh()
        await world.board.hold("me too")
        let tap = Task { await world.model.setMeToo(true, bug: 7) }
        try await until("it counts at once") { world.model.home.known.first?.people == 4 && world.model.home.known.first?.mine == true }
        await world.board.release("me too")
        #expect(await tap.value)
        await world.board.fail("me too", with: .offline)
        #expect(await world.model.setMeToo(false, bug: 7) == false)
        #expect(world.model.home.known.first?.people == 4 && world.model.home.known.first?.mine == true)
        #expect(await world.board.languages == ["fi", "fi", "fi"])
    }

    @Test("takes back only the me too that did not arrive")
    func twoMeToos() async throws {
        let world = BoardWorld()
        await world.board.publish([MidgarBoardKnownBug(id: 7, title: "The clock", people: 3, mine: false), MidgarBoardKnownBug(id: 8, title: "The moon", people: 1, mine: false)])
        await world.model.refresh()
        await world.board.loseAnswers(to: "me too")
        await world.board.hold("me too")
        let lost = Task { await world.model.setMeToo(true, bug: 7) }
        try await until("the first is on its way") { await world.board.isHolding("me too") }
        world.model.changeHome { $0.known = $0.known.map { $0.id == 8 ? $0.counting(true) : $0 } }
        await world.board.release("me too")
        #expect(await lost.value == false)
        #expect(world.model.home.known.map(\.mine) == [false, true])
        #expect(world.model.home.known.map(\.people) == [3, 2])
    }

    @Test("asks the App Store only when a fix may be there, and at most once an hour")
    func store() async throws {
        let page = try #require(URL(string: "https://apps.apple.com/app/id1"))
        let looked = Counter()
        let world = BoardWorld(device: PretendDevice(listing: {
            looked.count()
            return MidgarAppStoreLookup.Listing(version: "2.5.0", page: page)
        }))
        let id = try await world.report()
        await world.model.refresh()
        #expect(looked.value == 0)
        await world.board.change(id) { ($0.summary.status, $0.summary.fixedVersion) = (.fixed, "2.5.0") }
        await world.model.refresh()
        await world.model.refresh()
        #expect(looked.value == 1)
        #expect(world.model.fix(in: "2.5.0") == .onTheStore(version: "2.5.0", page: page))
        world.clock.pass(3_600)
        await world.model.refresh()
        #expect(looked.value == 2)
    }
}

@MainActor
@Suite("News outside the board")
struct NewsTests {
    @Test("is told once, the newest of all")
    func once() async throws {
        let world = BoardWorld()
        let first = try await world.report("First")
        let second = try await world.report("Second")
        #expect(world.model.takeNews() == nil)
        world.clock.pass(60)
        await world.board.say(.marcus, "Found it", in: first)
        world.clock.pass(60)
        await world.board.say(.board, event: .fixed, in: second)
        await world.board.change(second) { ($0.summary.status, $0.summary.fixedVersion) = (.fixed, "2.4.0") }
        await world.model.refresh()
        #expect(world.model.takeNews() == MidgarBoardNews(conversation: second, kind: .fixed(.here(version: "2.4.0")), text: "", opening: "Second"))
        #expect(world.model.takeNews() == nil)
        #expect(world.model.unread == 2)
        try await until("it is written") { await world.model.store.open().announced.count == 2 }
        await world.relaunch()
        await world.model.ready()
        #expect(world.model.takeNews() == nil)
        world.clock.pass(60)
        await world.board.say(.marcus, "One more thing", in: first)
        await world.model.refresh()
        #expect(world.model.takeNews()?.text == "One more thing")
    }

    @Test("waits while a conversation is on screen")
    func onScreen() async throws {
        let world = BoardWorld()
        let first = try await world.report("First")
        let second = try await world.report("Second")
        world.model.follow(first)
        await world.board.say(.marcus, "Found it", in: second)
        await world.model.refresh()
        #expect(world.model.takeNews() == nil)
        world.model.unfollow(first)
        #expect(world.model.takeNews()?.conversation == second)
    }
}

@MainActor
@Suite("A board for grown-ups in a Kids app")
struct KidsTests {
    @Test("sends the version and the system and nothing else")
    func context() async throws {
        let world = BoardWorld(audience: .grownUps, device: PretendDevice(read: { _ in MidgarBoardFacts(title: "x", summary: "", kind: "report", language: nil) }))
        world.model.send(MidgarBoardDraft(text: "The flag is wrong", starter: .looks, crash: "abc"), through: .settings)
        try await until("it arrived") { world.model.record.letters.isEmpty && world.model.delivering == nil }
        #expect(await world.board.letters.first?.context == MidgarBoardContext(version: "2.4.0", build: "88", channel: .appStore, system: "iOS 27.1"))
        await world.model.refresh()
        #expect(await world.board.languages == [nil])
        try await calm()
        #expect(await world.board.facts.isEmpty)
    }

    @Test("takes no pictures, never speaks up and never asks about screenshots")
    func quiet() async throws {
        let world = BoardWorld(audience: .grownUps)
        await world.model.ready()
        #expect(await world.model.add(Data("picture".utf8)) == nil)
        #expect(!world.model.mayAskAboutScreenshot)
        let id = try await world.report()
        await world.board.say(.marcus, "Fixed", in: id)
        await world.model.refresh()
        #expect(world.model.unread == 1 && world.model.takeNews() == nil)
    }
}

@MainActor
@Suite("What the board remembers")
struct MemoryTests {
    @Test("a draft survives a closed app, and an empty one is forgotten")
    func drafts() async throws {
        let world = BoardWorld()
        await world.model.ready()
        world.model.keep(MidgarBoardDraft(text: "The clo"))
        world.model.keep(MidgarBoardDraft(text: "The clock", starter: .looks))
        try await until("the pause is over soon") { world.clock.sleeping == 1 }
        world.clock.pass(1)
        try await until("it is written") { await world.model.store.open().drafts[""]?.text == "The clock" }
        await world.relaunch()
        await world.model.ready()
        #expect(world.model.draft() == MidgarBoardDraft(text: "The clock", starter: .looks))
        world.model.keep(MidgarBoardDraft())
        #expect(world.model.record.drafts.isEmpty)
    }

    @Test("goes with the Midgar ID, except when it may speak up again")
    func erased() async throws {
        let world = BoardWorld(app: "pay-day")
        let id = try await world.report()
        world.model.askedAboutScreenshot()
        NotificationCenter.default.post(name: MidgarIdentity.didDeleteNotification, object: "embr")
        try await calm()
        #expect(world.model.conversations.map(\.id) == [id])
        NotificationCenter.default.post(name: MidgarIdentity.didDeleteNotification, object: "pay-day")
        try await until("it forgot") { world.model.conversations.isEmpty && world.model.home == MidgarBoardHome() }
        #expect(!world.model.mayAskAboutScreenshot)
        try await until("the disk forgot") { await world.model.store.open().home == nil }
    }

    @Test("does not come back with an answer that was on its way as the Midgar ID was deleted")
    func erasedMeanwhile() async throws {
        let world = BoardWorld(app: "psybeam")
        let id = try await world.report()
        await world.board.hold("home")
        await world.board.hold("thread")
        let refresh = Task { await world.model.refresh() }
        world.model.follow(id)
        try await until("the board is asked for both") {
            let isHome = await world.board.isHolding("home")
            let isThread = await world.board.isHolding("thread")
            return isHome && isThread
        }
        NotificationCenter.default.post(name: MidgarIdentity.didDeleteNotification, object: "psybeam")
        try await until("it forgot") { world.model.conversations.isEmpty }
        await world.board.release("home")
        await world.board.release("thread")
        await refresh.value
        try await calm()
        #expect(world.model.conversations.isEmpty)
        #expect(world.model.record.threads.isEmpty)
        await world.model.refresh()
        #expect(world.model.conversations.map(\.id) == [id])
    }

    @Test("does not come back with a verdict that was on its way as the Midgar ID was deleted")
    func verdictErasedMeanwhile() async throws {
        let world = BoardWorld(app: "psywave")
        let id = try await world.report()
        await world.board.hold("settle")
        let verdict = Task { await world.model.settle(id, .gone) }
        try await until("the board is told") { await world.board.isHolding("settle") }
        NotificationCenter.default.post(name: MidgarIdentity.didDeleteNotification, object: "psywave")
        try await until("it forgot") { world.model.conversations.isEmpty }
        await world.board.release("settle")
        #expect(await verdict.value)
        try await calm()
        #expect(world.model.conversations.isEmpty && world.model.record.threads.isEmpty)
    }

    @Test("lets words leave that were written while the ones before them were called off with the Midgar ID")
    func writtenMeanwhile() async throws {
        let world = BoardWorld(app: "helia")
        await world.model.ready()
        await world.board.hold("post")
        let first = try #require(world.model.send(MidgarBoardDraft(text: "The clock is wrong")))
        try await until("it is on the wire") { await world.board.isHolding("post") }
        NotificationCenter.default.post(name: MidgarIdentity.didDeleteNotification, object: "helia")
        try await until("it forgot") { world.model.conversation(first) == nil }
        let second = try #require(world.model.send(MidgarBoardDraft(text: "The moon is late")))
        await world.board.loseAnswers(to: "post")
        await world.board.release("post")
        try await until("the later words arrived") { world.model.record.letters.isEmpty && world.model.delivering == nil }
        #expect(world.model.conversations.map(\.id) == [second])
        #expect(world.model.trouble == nil)
        #expect(await world.board.letters.map(\.text) == ["The clock is wrong", "The moon is late"])
    }

    @Test("tells its screens about several changes once, for as long as they live")
    func observers() async throws {
        let world = BoardWorld()
        await world.model.ready()
        try await calm()
        let told = Counter()
        var owner: NSObject? = NSObject()
        world.model.observe(try #require(owner)) { told.count() }
        for _ in 0..<5 {
            world.model.changed()
        }
        try await until("it was told") { told.value == 1 }
        owner = nil
        world.model.changed()
        try await calm()
        #expect(told.value == 1)
    }

    @Test("tells its screens that a new day began, since they name days")
    func newDay() async throws {
        let world = BoardWorld()
        await world.model.ready()
        try await calm()
        let told = Counter()
        let owner = NSObject()
        world.model.observe(owner) { told.count() }
        world.days.fire()
        try await until("it was told") { told.value == 1 }
    }

    @Test("asks about a screenshot rarely, and hardly ever after two refusals")
    func nudges() async throws {
        let world = BoardWorld()
        #expect(!world.model.mayAskAboutScreenshot)
        await world.model.ready()
        #expect(world.model.mayAskAboutScreenshot)
        for _ in 0..<2 {
            world.model.askedAboutScreenshot()
            world.model.screenshotQuestionEnded(.turnedDown)
            #expect(!world.model.mayAskAboutScreenshot)
            world.clock.pass(14 * 86_400)
        }
        #expect(!world.model.mayAskAboutScreenshot)
        world.clock.pass(76 * 86_400)
        #expect(world.model.mayAskAboutScreenshot)
        world.model.askedAboutScreenshot()
        world.model.screenshotQuestionEnded(.turnedDown)
        world.clock.pass(14 * 86_400)
        #expect(world.model.mayAskAboutScreenshot)
    }
}

/// Counts from wherever it is told to; the lock guards the number, which is what the unchecked conformance rests on.
final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var number = 0

    var value: Int {
        lock.withLock { number }
    }

    func count() {
        lock.withLock { number += 1 }
    }
}
