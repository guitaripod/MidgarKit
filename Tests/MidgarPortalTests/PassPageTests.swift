import Foundation
@testable import MidgarOffers
import MidgarStage
import Testing
#if os(iOS)
import UIKit
#endif
@testable import MidgarPortal

private let own = MidgarHeroColor(hex: 0x4F7BFF)
private let english = Locale(identifier: "en_US")
private let facts = PassAppFacts(CatalogService.bundledApps())

private func pass(_ id: String, _ state: MidgarPass.State, reward: String? = nil, label: String? = nil, link: URL? = nil) -> MidgarPass {
    let day = Date(timeIntervalSince1970: 1_798_279_200)
    return MidgarPass(id: id, app: "flaccy", state: state, sentAt: day, claimedAt: day, endsAt: day, boughtAt: day, readyAt: day, reward: reward, label: label, link: link)
}

private func page(left: Int = 3, _ passes: [MidgarPass] = [], days: Int = 30, isAfterPurchase: Bool = false) -> PassPage {
    PassPage(MidgarPassStanding(days: days, count: 3, left: left, owns: true, passes: passes), app: "Flaccy", own: own, isAfterPurchase: isAfterPurchase, facts: facts, locale: english)
}

@Suite("The owner's page of passes")
struct PassPageTests {
    @Test("a buyer reads what came with the app, an owner what is left, and both how it works")
    func headlines() {
        #expect(page(isAfterPurchase: true).headline == "It comes with 3 passes")
        #expect(page().headline == "3 passes to give" && page(left: 1).headline == "1 pass to give")
        #expect(page(left: 0, [pass("a", .sent)], isAfterPurchase: true).headline == "Your passes are all out")
        #expect(page().body == "A friend gets Flaccy for 30 days, with everything open. If they keep it, you pick one of my apps to keep.")
        #expect(page(left: 0, days: 0).body.isEmpty)
    }

    @Test("every state has words of its own, and only a waiting pass can be sent again")
    func lines() {
        let link = URL(string: "https://midgarcorp.cc/pass/flaccy/x")!
        let rows = page(MidgarPass.State.allCases.map { pass($0.rawValue, $0, reward: $0 == .picked ? "helia" : nil, link: link) }).rows
        #expect(Set(rows.map(\.line)).count == MidgarPass.State.allCases.count)
        #expect(rows.allSatisfy { !$0.line.isEmpty && $0.name == "A friend" })
        #expect(rows.filter { $0.link != nil }.map(\.id) == ["sent"] && rows.filter(\.isWaiting).map(\.id) == ["sent"])
        #expect(rows.first { $0.id == "picked" }?.line == "They kept it. You picked Helia")
    }

    @Test("an app that waits to be picked comes first")
    func picking() {
        let page = page(left: 1, [pass("a", .used), pass("b", .ready, label: "Mum")])
        #expect(page.ready == "b" && page.canSend && page.rows[1].name == "Mum")
        #expect(page.headline == "1 friend kept it" && page.note == "1 pass to give")
    }

    @Test("friends who kept the app are the headline once the passes are out, and a line under what is left before")
    func news() {
        let all = page(left: 0, [pass("a", .bought), pass("b", .picked, reward: "helia"), pass("c", .sent)])
        #expect(all.headline == "2 friends kept it" && all.note == "Your passes are all out")
        let some = page(left: 2, [pass("a", .bought)])
        #expect(some.headline == "2 passes to give" && some.note == "1 friend kept it")
        #expect(page(left: 1).note == nil)
    }

    @Test("the ring has a strand for every friend who kept the app, in the colour of the app it brought, and room while a pass is left")
    func rings() {
        let ring = page([pass("new", .bought), pass("sent", .sent), pass("old", .picked, reward: "helia")]).ring
        #expect(ring.friends.count == 2 && ring.hasRoom && ring.own == own)
        #expect(ring.friends[0] == facts.color("helia") && ring.friends[1] == MidgarRingLook.friendColors[1])
        #expect(!page(left: 0).ring.hasRoom)
    }

    @Test("every app a reward may be has a name, a colour and an icon in the package")
    func factsAreComplete() {
        for slug in ["app-of-the-dead", "crucible", "double-kick", "dream-eater", "embr", "flaccy", "helia", "living-dex", "master-of-inventory", "pay-day", "psywave", "solar-beam", "tailscode"] {
            #expect(facts.name(slug)?.isEmpty == false, "\(slug)")
            #expect(facts.color(slug) != nil, "\(slug)")
        }
    }

    @Test("every problem can be told, and no two alike")
    func problems() {
        let words = MidgarPassProblem.allCases.map { PassStrings.problem($0, app: "Flaccy") }
        #expect(words.allSatisfy { !$0.isEmpty } && Set(words).count == words.count)
    }
}

#if os(iOS)
@Suite("Words on lines of one length")
@MainActor
struct PassBalancedLabelTests {
    @Test("the lines get shorter and never more, also for a label's own text, which says to cut lines off", arguments: [CGFloat(240), 330, 361, 402])
    func balance(width: CGFloat) throws {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .systemFont(ofSize: 16)
        label.text = "A friend gets Flaccy for 30 days, with everything open. If they keep it, you pick one of my apps to keep."
        let height = { (width: CGFloat) in label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height }
        let balanced = PassBalancedLabel.width(of: label.attributedText, within: width)
        #expect(balanced <= width && balanced > width / 2)
        #expect(height(balanced) == height(width))
        let untouched = PassBalancedLabel.width(of: nil, within: width)
        #expect(untouched == width)
    }

    @Test("words that fit on one line are never broken")
    func oneLine() {
        let label = UILabel()
        label.font = .systemFont(ofSize: 28, weight: .bold)
        label.text = "2 friends kept it"
        let balanced = PassBalancedLabel.width(of: label.attributedText, within: 361)
        #expect(balanced >= label.intrinsicContentSize.width.rounded(.down) && balanced <= 361)
    }
}
#endif

#if os(iOS)
@Suite("A pass that goes along with a picture", .serialized)
@MainActor
struct PassCompanionTests {
    private func hold(_ role: String) async throws -> MidgarPasses {
        let passes = try #require(MidgarPassesRehearsal(slug: "flaccy", environment: [MidgarPassesRehearsal.key: role])).passes
        await passes.refresh(force: true)
        MidgarPasses.shared = passes
        return passes
    }

    @Test("only an owner with a pass left has the switch")
    func words() async throws {
        defer { MidgarPasses.shared = nil }
        #expect(MidgarPassCompanion.words == nil)
        _ = try await hold("owner")
        #expect(MidgarPassCompanion.words?.title == "Include a pass" && MidgarPassCompanion.words?.detail.contains("30 days") == true)
        for role in ["none", "round", "friend"] {
            _ = try await hold(role)
            #expect(MidgarPassCompanion.words == nil, "\(role) has nothing to send along")
        }
    }

    @Test("it leaves the owner's passes when it is made and comes back when the picture stays")
    func made() async throws {
        defer { MidgarPasses.shared = nil }
        let passes = try await hold("owner")
        let companion = try await MidgarPassCompanion.make()
        #expect(passes.standing.left == 2 && passes.standing.passes.first?.state == .sent)
        let sheet = UIActivityViewController(activityItems: [], applicationActivities: nil)
        #expect((companion.item.activityViewController(sheet, itemForActivityType: nil) as? URL)?.path().hasPrefix("/pass/") == true)
        await companion.takeBack()
        #expect(passes.standing.left == 3 && passes.standing.passes.first?.state == .returned)
    }

    @Test("a refusal is told in words for the person")
    func refused() async {
        do {
            _ = try await MidgarPassCompanion.make()
            Issue.record("there is nobody to make one")
        } catch {
            #expect(error.localizedDescription == "You seem to be offline. Try again when you are connected.")
        }
    }
}
#endif
