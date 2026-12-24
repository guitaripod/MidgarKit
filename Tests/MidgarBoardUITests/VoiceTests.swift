import Foundation
@testable import MidgarBoard
@testable import MidgarBoardUI
import MidgarCore
import Testing

@Suite("What the board says")
struct VoiceTests {
    private let now = StageBoard.now

    private func bubble(_ author: MidgarBoardAuthor = .person, _ text: String = "It crashed", translation: String? = nil, delivery: MidgarBoardDelivery = .sent) -> MidgarBoardBubble {
        MidgarBoardBubble(author: author, text: text, translation: translation, at: now, delivery: delivery)
    }

    private func conversation(_ status: MidgarBoardStatus, _ bubbles: MidgarBoardBubble...) -> MidgarBoardConversation {
        MidgarBoardConversation(
            id: UUID(),
            status: status,
            rows: bubbles.enumerated().map { MidgarBoardRow(id: .message($0.offset), content: .bubble($0.element)) },
            context: nil,
            isComplete: true
        )
    }

    private func summary(_ status: MidgarBoardStatus, last: MidgarBoardSummary.Last? = nil) -> MidgarBoardSummary {
        MidgarBoardSummary(id: UUID(), status: status, opening: "It crashed", last: last, createdAt: now, updatedAt: now)
    }

    // MARK: Long texts

    @Test("a long text is cut into whole sentences, each short enough for the screen")
    func parts() {
        let sentence = "The clock on the widget is two minutes behind until I open the app."
        let text = Array(repeating: sentence, count: 20).joined(separator: " ")
        let parts = BoardVoice.parts(of: text)
        #expect(parts.count > 1)
        #expect(parts.allSatisfy { $0.count <= 420 && $0.hasPrefix("The clock") && $0.hasSuffix("the app.") })
        #expect(parts.joined(separator: " ") == text)
    }

    @Test("a text without sentences is cut between its words, and a word that is longer still inside")
    func partsOfWords() {
        let words = Array(repeating: "ladybug", count: 200).joined(separator: " ")
        let parts = BoardVoice.parts(of: words, limit: 100)
        #expect(parts.allSatisfy { $0.count <= 100 && $0.split(separator: " ").allSatisfy { $0 == "ladybug" } })
        #expect(parts.joined(separator: " ") == words)
        let long = String(repeating: "x", count: 250)
        #expect(BoardVoice.parts(of: long, limit: 100).joined() == long)
    }

    @Test("a short text stays whole and an empty one has no parts")
    func fewParts() {
        #expect(BoardVoice.parts(of: "It crashed.\nTwice.") == ["It crashed.\nTwice."])
        #expect(BoardVoice.parts(of: "").isEmpty)
    }

    @Test("a line in a list has no breaks and ends after a whole word")
    func oneLine() {
        #expect(BoardVoice.oneLine("It crashed.\n\n  Twice.") == "It crashed. Twice.")
        let long = BoardVoice.oneLine(Array(repeating: "ladybug,", count: 60).joined(separator: " "), limit: 50)
        #expect(long.hasSuffix("ladybug…"))
        #expect(long.count <= 51)
        #expect(BoardVoice.oneLine(String(repeating: "虫", count: 60), limit: 50) == String(repeating: "虫", count: 50) + "…")
    }

    // MARK: What the field asks

    @Test("the field asks what fits how the person began, and for a picture only where one can be added")
    func prompts() {
        #expect(BoardVoice.prompt(nil, pictures: 0) == BoardStrings.whatHappened)
        #expect(BoardVoice.prompt(.crash, pictures: 1) == BoardStrings.whatWereYouDoing)
        #expect(BoardVoice.prompt(.looks, pictures: 0) == BoardStrings.whatLooksWrong)
        #expect(BoardVoice.prompt(.looks, pictures: 1) == BoardStrings.whatIsWrongInThePicture)
        #expect(BoardVoice.prompt(.looks, pictures: 0, takesPictures: false) == BoardStrings.whatHappened)
        #expect(BoardVoice.prompt(nil, pictures: 1) == BoardStrings.whatIsWrongInThePicture)
        #expect(BoardVoice.prompt(nil, pictures: 2) == BoardStrings.whatHappened)
        #expect(BoardVoice.prompt(.looks, pictures: 2) == BoardStrings.whatHappened)
    }

    @Test("in a conversation the field asks for an answer only after a question, or when I am stuck")
    func promptsInConversation() {
        let question = bubble(.helper, "That should not happen. Does it close every time?")
        #expect(BoardVoice.prompt(in: conversation(.open, bubble())) == BoardStrings.writeMore)
        #expect(BoardVoice.prompt(in: conversation(.open, bubble(), question)) == BoardStrings.yourAnswer)
        #expect(BoardVoice.prompt(in: conversation(.open, bubble(), question, bubble(.person, "Every time?"))) == BoardStrings.writeMore)
        #expect(BoardVoice.prompt(in: conversation(.open, bubble(), question, bubble(.helper, "That helps."))) == BoardStrings.writeMore)
        #expect(BoardVoice.prompt(in: conversation(.working, bubble(), bubble(.marcus, "どのiOSですか？教えてください。"))) == BoardStrings.yourAnswer)
        #expect(BoardVoice.prompt(in: conversation(.stuck, bubble())) == BoardStrings.yourAnswer)
        #expect(BoardVoice.prompt(in: conversation(.fixed, bubble(), bubble(.marcus, "Is it gone?"))) == BoardStrings.anythingElse)
        #expect(BoardVoice.prompt(in: conversation(.open)) == BoardStrings.writeMore)
    }

    // MARK: Where things stand

    @Test("words that never left the device come before everything else a list could say")
    func standing() {
        #expect(BoardVoice.standing(summary(.working), holdup: .refused(.full), fix: .here(version: nil)).tone == .attention)
        #expect(BoardVoice.standing(summary(.working), holdup: .waiting(.offline), fix: .here(version: nil)).text == BoardStrings.statusOnItsWay)
        #expect(BoardVoice.standing(summary(.working), holdup: nil, fix: .here(version: nil)).text == BoardStrings.statusWorking)
        #expect(BoardVoice.standing(summary(.fixed), holdup: nil, fix: .here(version: "2.4.0")).text == BoardStrings.statusFixedIn("2.4.0"))
        #expect(BoardVoice.standing(summary(.fixed), holdup: nil, fix: .coming(version: "2.5.0")).text == BoardStrings.statusFixedSoon("2.5.0"))
        #expect(BoardVoice.standing(summary(.fixed), holdup: nil, fix: .here(version: nil)).tone == .good)
    }

    @Test("a list shows what somebody else said last, and otherwise where the conversation stands")
    func preview() {
        let answered = summary(.open, last: .init(author: .marcus, text: "Found\nit.", at: now))
        let standing = BoardVoice.standing(answered, holdup: nil, fix: .here(version: nil))
        #expect(BoardVoice.preview(answered, standing: standing, holdup: nil) == BoardStrings.said(BoardStrings.marcus, "Found it."))
        #expect(BoardVoice.preview(answered, standing: standing, holdup: .sending) == standing.text)
        let own = summary(.open, last: .init(author: .person, text: "It crashed", at: now))
        #expect(BoardVoice.preview(own, standing: standing, holdup: nil) == standing.text)
    }

    @Test("every status, fate and notice has words and a symbol")
    func complete() {
        for status in [MidgarBoardStatus.open, .working, .fixed, .known, .stuck, .declined, .solved, .unknown] {
            let standing = BoardVoice.standing(summary(status), holdup: nil, fix: .here(version: nil))
            #expect(!standing.text.isEmpty && !standing.symbol.isEmpty)
        }
        for refusal in [MidgarBoardRefusal.gone, .blocked, .unacceptable, .nameless, .full] {
            #expect(BoardVoice.text(.refused(refusal))?.isEmpty == false)
        }
        for starter in MidgarBoardStarter.allCases {
            #expect(!BoardVoice.title(starter).isEmpty)
        }
        #expect(BoardVoice.text(MidgarBoardDelivery.sent) == nil)
    }

    // MARK: Messages

    @Test("VoiceOver hears who said it, the words, and what became of them")
    func spoken() {
        let refused = BoardVoice.spoken(bubble(delivery: .refused(.full)), now: now)
        #expect(refused == "\(BoardStrings.said(BoardStrings.you, "It crashed")). \(BoardStrings.refusedFull)")
        let translated = bubble(.marcus, "Found it.", translation: "Gefunden.")
        #expect(BoardVoice.spoken(translated, now: now).contains("Gefunden."))
        #expect(BoardVoice.spoken(translated, showingOriginal: true, now: now).contains("Found it."))
        #expect(BoardVoice.spoken(bubble(.person, ""), now: now).hasPrefix("\(BoardStrings.you). "))
    }

    @Test("a picture is named by its place, and by who sent it where no words do that")
    func pictures() {
        let shots = [StageBoard.shot, MidgarBoardPicture(id: UUID(), width: 603, height: 1_311, stored: true)]
        let wordless = MidgarBoardBubble(author: .person, text: "", pictures: shots, at: now)
        #expect(BoardVoice.picture(1, of: wordless) == BoardStrings.said(BoardStrings.you, BoardStrings.picture(1, of: 2)))
        #expect(BoardVoice.picture(2, of: wordless) == BoardStrings.picture(2, of: 2))
        #expect(BoardVoice.picture(1, of: MidgarBoardBubble(author: .person, text: "Look", pictures: shots, at: now)) == BoardStrings.picture(1, of: 2))
    }

    @Test("a message on its way holds nothing up")
    func holdup() {
        #expect(BoardVoice.holdup(.sent) == nil && BoardVoice.holdup(.sending) == nil)
        #expect(BoardVoice.holdup(.waiting(.tomorrow)) == BoardStrings.waitsForTomorrow)
        #expect(BoardVoice.holdup(.refused(.blocked)) == BoardStrings.refusedBlocked)
    }

    @Test("a voice pauses between two parts, once")
    func sentences() {
        #expect(BoardVoice.sentences(["It crashed.", "Twice", nil, "", "Really?", "2:54"]) == "It crashed. Twice. Really? 2:54")
        #expect(BoardVoice.sentences([]).isEmpty)
    }

    @Test("a translation says that it is one, until the original is shown")
    func foot() {
        let translated = bubble(.marcus, "Found it.", translation: "Gefunden.")
        #expect(BoardVoice.foot(translated).hasSuffix(BoardStrings.translated))
        #expect(BoardVoice.foot(translated, showingOriginal: true) == BoardVoice.hour(now))
        #expect(BoardVoice.foot(bubble(delivery: .waiting(.tomorrow))) == BoardStrings.waitsForTomorrow)
    }

    @Test("news about a fix quote how the person's report began, an answer quotes the answer")
    func headline() {
        func news(_ kind: MidgarBoardNews.Kind) -> BoardHeadline {
            BoardVoice.headline(MidgarBoardNews(conversation: UUID(), kind: kind, text: "Found it.", opening: "It crashed"))
        }
        #expect(news(.marcus) == BoardHeadline(title: BoardStrings.marcusAnswered, message: "Found it.", isGoodNews: false))
        #expect(news(.fixed(.here(version: "2.4.0"))) == BoardHeadline(title: BoardStrings.newsFixedHere, message: BoardStrings.youWrote("It crashed"), isGoodNews: true))
        #expect(news(.stuck).isGoodNews == false)
        let wordless = BoardVoice.headline(MidgarBoardNews(conversation: UUID(), kind: .known, text: "", opening: " "))
        #expect(!wordless.message.isEmpty && wordless.message != BoardStrings.youWrote(" "))
    }

    @Test("the quick action invites in the app's own wording, with an emoji that stays beside the last word")
    func invitation() {
        let bug = BoardQuickAction.invitation(.bug)
        #expect(bug.title == "\(BoardStrings.reportBug)\u{A0}🐞")
        #expect(bug.subtitle == BoardStrings.whatIsBuggingYou)
        let problem = BoardQuickAction.invitation(.problem)
        #expect(problem.title == "\(BoardStrings.reportProblem)\u{A0}🛟")
        #expect(problem.subtitle == BoardStrings.whatWentWrong)
    }

    @Test("the quick action says who answered, and never what")
    func answerOnTheHomeScreen() {
        func title(_ author: MidgarBoardAuthor, _ status: MidgarBoardStatus = .open) -> String {
            let action = BoardQuickAction.answer(in: summary(status, last: .init(author: author, text: "Found it.", at: now)), .bug)
            #expect(action.subtitle == BoardStrings.reportBug)
            #expect(!action.title.contains("Found it."))
            return action.title
        }
        #expect(title(.marcus) == "\(BoardStrings.marcusAnswered)\u{A0}💌")
        #expect(title(.marcus, .fixed) == title(.marcus))
        #expect(title(.helper) == "\(BoardStrings.helperAnswered)\u{A0}💌")
        #expect(title(.board, .fixed) == "\(BoardStrings.statusFixed)\u{A0}🎉")
    }

    @Test("a day begins with a capital, also where a sentence would not give it one", arguments: ["fr", "it", "sv", "fi", "is"])
    func days(language: String) throws {
        let today = BoardVoice.day(Date(), locale: Locale(identifier: language))
        #expect(try #require(today.first).isUppercase, "\(today)")
    }

    @Test("a day is written for the region and the time zone it is asked for, by a formatter that is made once, until the person changes how the device writes the time")
    func dates() throws {
        let english = Locale(identifier: "en_US")
        let helsinki = try #require(TimeZone(identifier: "Europe/Helsinki"))
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        let night = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(BoardDates.formatter(english, zone: helsinki).string(from: night) == "Nov 15, 2023")
        #expect(BoardDates.formatter(english, zone: newYork).string(from: night) == "Nov 14, 2023")
        #expect(BoardDates.formatter(english, zone: newYork, hasHour: true).string(from: night).contains("5:13"))
        #expect(BoardDates.formatter(Locale(identifier: "fi_FI"), zone: helsinki).string(from: night) == "15.11.2023")
        let made = BoardDates.formatter(english, zone: helsinki)
        #expect(BoardDates.formatter(english, zone: helsinki) === made)
        NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        #expect(BoardDates.formatter(english, zone: helsinki) !== made)
    }

    // MARK: Names

    @Test("an app goes by what it calls itself, or else by the name under its icon")
    func appName() {
        let client = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(appID: "app-of-the-dead", tokenProvider: nil))
        let named = MidgarBoardConfiguration(client: client, name: "App of the Dead")
        #expect(named.appName == "App of the Dead")
        #expect(BoardVoice.intro(.everyone, app: named.appName).contains("App of the Dead"))
        #expect(MidgarBoardConfiguration(client: client).appName == BoardVoice.nameUnderIcon && !BoardVoice.nameUnderIcon.isEmpty)
    }

    // MARK: What goes along

    @Test("only what the device told is listed, and in words")
    func facts() {
        #expect(BoardVoice.facts(MidgarBoardContext()).isEmpty)
        let facts = BoardVoice.facts(StageBoard.context)
        #expect(facts.first == BoardFact(name: BoardStrings.factApp, value: "2.4.0 (88)"))
        #expect(facts.contains { $0.name == BoardStrings.factAccessibility && $0.value.contains(BoardStrings.assistReduceMotion) })
        #expect(!facts.contains { $0.name == BoardStrings.factCrash || $0.name == BoardStrings.factLowPower })
        let thrifty = BoardVoice.facts(MidgarBoardContext(connection: "cellular-low-data", lowPower: true))
        #expect(thrifty.map(\.value) == [BoardStrings.lowData(BoardStrings.connectionCellular), BoardStrings.on])
        #expect(Set(facts.map(\.id)).count == facts.count)
    }

    @Test("everything that is sent is listed, whatever it is")
    func everyFact() {
        let context = MidgarBoardContext(
            version: "2.4.0", build: "88", channel: .testFlight, system: "iOS 27.2", device: "iPhone18,4", language: "en", textSize: "XL", assists: ["voiceover"],
            connection: "wifi", lowPower: true, plan: "pro", crash: "abc123", starter: .slow, from: .crash
        )
        let sent = Mirror(reflecting: context).children.filter { child in Mirror(reflecting: child.value).children.first != nil }
        let facts = BoardVoice.facts(context)
        #expect(sent.count == Mirror(reflecting: context).children.count, "a new fact is missing in this test")
        #expect(facts.count == sent.count - 1, "the version and the build are one line, everything else has its own")
        #expect(facts.contains(BoardFact(name: BoardStrings.factStarter, value: BoardStrings.itIsSlow)))
        #expect(facts.contains(BoardFact(name: BoardStrings.factDoor, value: BoardStrings.doorCrash)))
        #expect(facts.last == BoardFact(name: BoardStrings.factCrash, value: "abc123"))
    }

    @Test("every way to the board has a name of its own")
    func doors() {
        let doors: [MidgarBoardDoor] = [.settings, .screenshot, .crash, .shortcut, .menu, .answer]
        #expect(Set(doors.flatMap { BoardVoice.facts(MidgarBoardContext(from: $0)) }.map(\.value)).count == doors.count)
        #expect(BoardVoice.facts(MidgarBoardContext(starter: .unknown, from: .unknown)).isEmpty)
    }

    @Test("a children's app names neither GitHub nor the helper")
    func whereItGoes() {
        #expect(BoardVoice.whereItGoes(.everyone, helperReads: true).hasSuffix(BoardStrings.helperReadsToo))
        #expect(BoardVoice.whereItGoes(.everyone, helperReads: false) == BoardStrings.whereItGoesNote)
        #expect(BoardVoice.whereItGoes(.grownUps, helperReads: true) == BoardStrings.whereItGoesForGrownUps)
    }
}
