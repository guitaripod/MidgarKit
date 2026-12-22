#if os(macOS)
import AppKit
import MidgarBoard
import MidgarCore
import MidgarUI

/// The first screen: a friendly question, a few ways to begin, the place to write, and under it what the person wrote before and what is known already.
final class BoardMacHomePage: BoardMacPage {
    var onBegan: ((UUID) -> Void)?
    var onOpen: ((UUID) -> Void)?
    /// Shows what goes along with the report as it is now.
    var onFacts: ((BoardFactsSubject) -> Void)?

    private var entrance: BoardEntrance
    private lazy var meadow = BoardMacMeadow(theme: theme, height: 120)
    private lazy var question = centred(BoardVoice.title(model.configuration.wording), .title, theme.nsLabel, isHeading: true)
    private lazy var intro = centred("", .body, theme.nsSecondaryLabel)
    private lazy var trouble = centred("", .footnote, theme.nsSecondaryLabel)
    private lazy var note = centred(BoardVoice.comesAlong(model.configuration.audience), .footnote, theme.nsSecondaryLabel)
    private lazy var facts = BoardMacFlow([BoardMacButton(BoardStrings.seeWhatGoesAlong, kind: .plain, theme: theme) { [weak self] in self?.showFacts() }], theme: theme)
    private lazy var copying = BoardMacFlow([BoardMacButton(BoardStrings.copyAddress, symbol: "doc.on.doc", kind: .quiet, theme: theme) { [weak self] in self?.copyAddress() }], theme: theme)
    private lazy var starterButtons = MidgarBoardStarter.allCases.map { starter in
        (starter: starter, button: BoardMacButton(BoardVoice.title(starter), symbol: BoardVoice.symbol(starter), kind: .choice(theme.nsSurface), theme: theme) { [weak self] in self?.begin(with: starter) })
    }
    private lazy var starters = BoardMacFlow(starterButtons.map(\.button), theme: theme)
    private lazy var conversationsHeading = BoardMacHeading(BoardStrings.yourConversations, theme: theme)
    private lazy var conversationsCard = BoardMacCard(theme: theme)
    private lazy var knownHeading = BoardMacHeading(BoardStrings.alreadyKnown, note: BoardVoice.knownNote(model.configuration.audience), theme: theme)
    private lazy var knownCard = BoardMacCard(theme: theme)
    private lazy var more = BoardMacFlow([BoardMacButton(BoardStrings.showAll, kind: .plain, theme: theme) { [weak self] in self?.showAll() }], theme: theme)
    private var conversationRows: [UUID: BoardMacConversationRow] = [:]
    private var knownRows: [Int: BoardMacKnownRow] = [:]
    private var showsAll = false
    private var hasAppeared = false

    init(model: MidgarBoardModel, theme: MidgarTheme, entrance: BoardEntrance) {
        self.entrance = entrance
        super.init(model: model, theme: theme)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        refresh()
        draftChanged(composer.draft)
        model.observe(self) { [weak self] in self?.refresh() }
        Task { [model] in await model.refresh() }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard !hasAppeared else {
            return
        }
        hasAppeared = true
        composer.focus()
    }

    /// Puts what the person brought along to the words they left here the last time. That they came about a crash is kept once they write about it.
    override func takeUpDraft() {
        super.takeUpDraft()
        if let crash = entrance.crash {
            composer.show(composer.draft.about(crash))
            draftChanged(composer.draft)
        }
    }

    override func draftChanged(_ draft: MidgarBoardDraft) {
        for (starter, button) in starterButtons {
            button.isChosen = starter == draft.starter
        }
        composer.ask(BoardVoice.prompt(draft.starter, hasPictures: !draft.pictures.isEmpty, takesPictures: composer.takesPictures))
    }

    override func send(_ draft: MidgarBoardDraft) {
        guard let id = model.send(draft.worded, through: entrance.door) else {
            return
        }
        composer.show(MidgarBoardDraft())
        draftChanged(composer.draft)
        onBegan?(id)
    }

    private func centred(_ text: String, _ style: MidgarTextStyle, _ color: NSColor, isHeading: Bool = false) -> BoardMacText {
        BoardMacText(.make(text, style, color, theme: theme), theme: theme, isCentred: true, isHeading: isHeading, widest: 420)
    }

    func showFacts() {
        onFacts?(.draft(composer.draft, through: entrance.door))
    }

    /// Chooses how to begin, or takes the choice back. The field then asks the question that fits.
    private func begin(with starter: MidgarBoardStarter) {
        var draft = composer.draft
        draft.starter = draft.starter == starter ? nil : starter
        set(draft)
        composer.focus()
    }
}

// MARK: - What the board knows

private extension BoardMacHomePage {
    func refresh() {
        let isOpen = !model.isBlocked
        takesWords = isOpen
        intro.text = isOpen ? BoardVoice.intro(model.configuration.audience, app: model.configuration.appName) : BoardStrings.closedHome(MidgarSupport.address)
        let trouble = isOpen ? model.homeTrouble.map(BoardVoice.text) : nil
        self.trouble.text = trouble ?? ""
        let conversations = showConversations()
        let known = showKnown()
        var pieces: [(view: BoardMacView, gap: CGFloat)] = [(meadow, 0)]
        pieces += isOpen ? [(question, 6), (intro, 6)] : [(intro, 10), (copying, 14)]
        pieces += trouble == nil ? [] : [(self.trouble, 10)]
        pieces += isOpen ? [(starters, 16), (note, 14), (facts, 0)] : []
        pieces += conversations ? [(conversationsHeading, 26), (conversationsCard, 8)] : []
        pieces += known ? [(knownHeading, 26), (knownCard, 8)] : []
        pile.show(pieces)
        layOut()
    }

    /// Brings the list of conversations up to date and answers whether there is any.
    func showConversations() -> Bool {
        let all = BoardConversationLine.lines(of: model)
        let lines = showsAll ? all : Array(all.prefix(BoardConversationLine.shownAtFirst))
        conversationRows = conversationRows.filter { row in lines.contains { $0.id == row.key } }
        for line in lines {
            row(for: line.id).show(line)
        }
        conversationsCard.show(lines.compactMap { conversationRows[$0.id] } + (all.count > lines.count ? [more] : []))
        return !lines.isEmpty
    }

    /// Shows the rest of the conversations. The keyboard goes from the button that did it, which is gone, to the first of them.
    func showAll() {
        let first = BoardConversationLine.lines(of: model).dropFirst(BoardConversationLine.shownAtFirst).first?.id
        BoardMacFocus.lead(from: more) {
            showsAll = true
            refresh()
            return first.flatMap { conversationRows[$0]?.button }
        }
    }

    func row(for id: UUID) -> BoardMacConversationRow {
        if let row = conversationRows[id] {
            return row
        }
        let row = BoardMacConversationRow(theme: theme, open: { [weak self] in self?.onOpen?(id) }, delete: { [weak self] in
            self?.confirmDeletion { self?.model.delete(id) }
        })
        conversationRows[id] = row
        return row
    }

    /// Brings the list of known bugs up to date and answers whether there is any.
    func showKnown() -> Bool {
        let lines = BoardKnownLine.lines(of: model)
        knownRows = knownRows.filter { row in lines.contains { $0.id == row.key } }
        for line in lines {
            knownRow(for: line.id).show(line)
        }
        knownCard.show(lines.compactMap { knownRows[$0.id] })
        return !lines.isEmpty
    }

    func knownRow(for id: Int) -> BoardMacKnownRow {
        if let row = knownRows[id] {
            return row
        }
        let row = BoardMacKnownRow(theme: theme) { [weak self] isOn in self?.setMeToo(isOn, bug: id) }
        knownRows[id] = row
        return row
    }

    func copyAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(MidgarSupport.address, forType: .string)
        say(BoardStrings.addressCopied)
    }

    func setMeToo(_ isOn: Bool, bug: Int) {
        Task { [weak self, model] in
            if await !model.setMeToo(isOn, bug: bug) {
                self?.say(BoardStrings.didNotGetThrough)
            }
        }
    }
}
#endif
