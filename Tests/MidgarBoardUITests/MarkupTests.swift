import Foundation
@testable import MidgarBoard
@testable import MidgarBoardUI
import Testing

@Suite("Light Markdown in an answer")
struct MarkupTests {
    private func read(_ text: String, leadsOut: Bool = true) -> BoardMarkup {
        BoardMarkup.read(text, leadsOut: leadsOut)
    }

    @Test("bold, italic, code and struck out words lose their signs and nothing else")
    func styles() {
        let markup = read("Try **this**, _then_ `that` and ~~not this~~.")
        #expect(markup.words == "Try this, then that and not this.")
        #expect(markup.runs.map(\.style) == [.bold, .italic, .code, .struck])
        let words = markup.words as NSString
        #expect(markup.runs.map { words.substring(with: $0.range) } == ["this", "then", "that", "not this"])
    }

    @Test("lists, lines, stars and brackets that are no Markdown stay as they were written", arguments: [
        "- one\n- two\n\n1. three", "2 * 3 * 4", "a_b_c", "[x] done", "# Not a heading", "It is 5 > 3 & 2 < 4", "", "**", "Hei 👩‍🚀 *"
    ])
    func untouched(text: String) {
        #expect(read(text).words == text)
        #expect(read(text).runs.isEmpty)
    }

    @Test("a link behind words and an address written out both lead somewhere, once")
    func links() {
        let markup = read("See [my page](https://midgarcorp.cc/flags) or https://midgarcorp.cc now.")
        #expect(markup.words == "See my page or https://midgarcorp.cc now.")
        #expect(markup.links.map(\.url.absoluteString) == ["https://midgarcorp.cc/flags", "https://midgarcorp.cc"])
        #expect(read("[a](https://midgarcorp.cc)", leadsOut: false).links.isEmpty)
        #expect(read("[a](javascript:alert(1))").links.isEmpty)
        #expect(read("[a](tel:112)").links.isEmpty)
    }

    @Test("what a person wrote is never read as Markdown")
    func plain() {
        #expect(BoardMarkup.plain("**hi**", leadsOut: true).words == "**hi**")
    }
}

@Suite("The way in") @MainActor
struct InvitationTests {
    private func model(_ scene: StageBoard.Scene) async -> MidgarBoardModel {
        let model = StageBoard.model(scene)
        model.start()
        await model.ready()
        await model.refresh()
        return model
    }

    @Test("it asks while nothing waits, without the word bug in an app about insects")
    func asks() async {
        for board in [nil, await model(.fresh)] {
            let words = BoardInvitation.invitation(of: board, wording: .bug)
            #expect(words.title == BoardStrings.cardBug && words.detail == BoardStrings.cardOffer && words.action == BoardStrings.writeToMe && !words.isAnswer)
            #expect(BoardInvitation.invitation(of: board, wording: .problem).title == BoardStrings.cardProblem)
        }
    }

    @Test("it says so when I answered, with the beginning of the answer and none of its signs")
    func answers() async {
        let words = BoardInvitation.invitation(of: await model(.busy), wording: .bug)
        #expect(words.title == BoardStrings.marcusAnswered && words.action == BoardStrings.readAnswer && words.unread == 1)
        #expect(words.detail.hasPrefix("Found it"))
        #expect(!words.spoken.isEmpty)
    }
}
