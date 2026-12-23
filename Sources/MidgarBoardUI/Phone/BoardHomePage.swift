#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import UIKit

/// The first screen: a friendly question, a few ways to begin, the place to write, and under it what the person wrote before and what is known already.
final class BoardHomePage: BoardPage {
    var onBegan: ((UUID) -> Void)?
    var onOpen: ((UUID) -> Void)?
    /// Shows what goes along with the report as it is now.
    var onFacts: ((BoardFactsSubject) -> Void)?

    private var entrance: BoardEntrance
    private let meadow = BoardMeadowView(height: 150)
    private lazy var question = BoardBalancedLabel(BoardVoice.title(model.configuration.wording), .title, theme.uiLabel, theme: theme)
    private lazy var intro = BoardBalancedLabel(BoardVoice.intro(model.configuration.audience, app: model.configuration.appName), .body, theme.uiSecondaryLabel, theme: theme)
    private lazy var trouble = BoardBalancedLabel("", .footnote, theme.uiSecondaryLabel, theme: theme)
    private lazy var starters = BoardStartersView(theme: theme)
    private lazy var note = BoardBalancedLabel(BoardVoice.comesAlong(model.configuration.audience), .footnote, theme.uiSecondaryLabel, theme: theme)
    private lazy var factsButton = BoardButton(BoardStrings.seeWhatGoesAlong, kind: .plain, theme: theme) { [weak self] in self?.showFacts() }
    private lazy var facts = UIStackView.board(.vertical, spacing: 0, [note, factsButton])
    private lazy var copying = UIStackView.board(.vertical, spacing: 0, alignment: .center, [
        BoardButton(BoardStrings.copyAddress, symbol: "doc.on.doc", kind: .choice(theme.uiSurface), theme: theme) { [weak self] in self?.copyAddress() }
    ])
    private lazy var conversationsHeading = BoardHeading(BoardStrings.yourConversations, theme: theme)
    private lazy var conversationsCard = BoardCard(theme: theme)
    private lazy var knownHeading = BoardHeading(BoardStrings.alreadyKnown, note: BoardVoice.knownNote(model.configuration.audience), theme: theme)
    private lazy var knownCard = BoardCard(theme: theme)

    private var conversationRows: [UUID: BoardConversationRow] = [:]
    private var knownRows: [Int: BoardKnownRow] = [:]
    private var shownConversations: [UUID] = []
    private var shownKnown: [Int] = []
    private lazy var moreRow = makeMoreRow()
    private var showsAll = false
    private var hasAppeared = false

    override var companion: UIView? {
        starters
    }

    init(model: MidgarBoardModel, theme: MidgarTheme, entrance: BoardEntrance) {
        self.entrance = entrance
        super.init(model: model, theme: theme)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        build()
        refresh()
        draftChanged(composer.draft)
        model.observe(self) { [weak self] in self?.refresh() }
        Task { [model] in await model.refresh() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasAppeared else {
            return
        }
        hasAppeared = true
        if entrance.isInAHurry, takesWords, !UIAccessibility.isVoiceOverRunning {
            composer.focus()
        } else {
            BoardFocus.move(to: question.label, on: .screenChanged)
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let isLarge = traitCollection.isAccessibilitySize
        meadow.isHidden = isLarge || traitCollection.verticalSizeClass == .compact
        factsButton.contentHorizontalAlignment = isLarge ? .leading : .center
    }

    /// Puts what the person brought along to the words they left here the last time. That they came about a crash is kept once they write about it.
    override func takeUpDraft() {
        super.takeUpDraft()
        if let crash = entrance.crash {
            composer.show(composer.draft.about(crash))
            draftChanged(composer.draft)
        }
        if let picture = entrance.picture {
            entrance.picture = nil
            Task { await take(picture) }
        }
    }

    override func draftChanged(_ draft: MidgarBoardDraft) {
        starters.show(draft.starter)
        composer.ask(BoardVoice.prompt(draft.starter, pictures: draft.pictures.count, takesPictures: composer.takesPictures))
    }

    override func send(_ draft: MidgarBoardDraft) {
        guard let id = model.send(draft.worded, through: entrance.door) else {
            return
        }
        MidgarHaptics.shared.play(.impact(.light))
        composer.show(MidgarBoardDraft())
        draftChanged(composer.draft)
        view.endEditing(true)
        onBegan?(id)
    }

    func showFacts() {
        onFacts?(.draft(composer.draft, through: entrance.door))
    }
}

// MARK: - Layout

private extension BoardHomePage {
    func build() {
        question.label.accessibilityTraits = .header
        starters.onChoose = { [weak self] in self?.begin(with: $0) }
        for view in [meadow, question, intro, trouble, starters, facts, copying, conversationsHeading, conversationsCard, knownHeading, knownCard] {
            content.addArrangedSubview(view)
        }
        content.setCustomSpacing(2, after: meadow)
        content.setCustomSpacing(8, after: question)
        content.setCustomSpacing(14, after: intro)
        content.setCustomSpacing(14, after: trouble)
        content.setCustomSpacing(18, after: starters)
        content.setCustomSpacing(30, after: facts)
        content.setCustomSpacing(30, after: copying)
        content.setCustomSpacing(10, after: conversationsHeading)
        content.setCustomSpacing(28, after: conversationsCard)
        content.setCustomSpacing(10, after: knownHeading)
    }

    /// Chooses how to begin. The field then asks the question that fits, and the keyboard is up.
    func begin(with starter: MidgarBoardStarter?) {
        var draft = composer.draft
        draft.starter = starter
        set(draft)
        if starter != nil {
            composer.focus()
        }
    }
}

// MARK: - What the board knows

private extension BoardHomePage {
    func refresh() {
        rearrange { showWhatIsKnown() }
    }

    func rearrange(_ change: () -> Void) {
        hasAppeared ? BoardMotion.rearrange([content, conversationsCard.stack, knownCard.stack], in: view, scroll: scroll, change) : change()
    }

    func showWhatIsKnown() {
        let isOpen = !model.isBlocked
        takesWords = isOpen
        question.isHidden = !isOpen
        starters.isHidden = !isOpen
        facts.isHidden = !isOpen
        copying.isHidden = isOpen
        intro.text = isOpen ? BoardVoice.intro(model.configuration.audience, app: model.configuration.appName) : BoardStrings.closedHome(MidgarSupport.address)
        trouble.text = model.homeTrouble.map(BoardVoice.text)
        trouble.isHidden = trouble.text == nil || !isOpen
        showConversations()
        showKnown()
    }

    func showConversations() {
        let all = BoardConversationLine.lines(of: model)
        let lines = showsAll ? all : Array(all.prefix(BoardConversationLine.shownAtFirst))
        conversationsHeading.isHidden = lines.isEmpty
        conversationsCard.isHidden = lines.isEmpty
        for line in lines {
            row(for: line.id).show(line)
        }
        let ids = lines.map(\.id)
        let hasMore = all.count > lines.count
        guard ids != shownConversations || hasMore == (moreRow.superview == nil) else {
            return
        }
        shownConversations = ids
        conversationRows = conversationRows.filter { ids.contains($0.key) }
        conversationsCard.show(ids.compactMap { conversationRows[$0] } + (hasMore ? [moreRow] : []))
    }

    /// The last row of a long list, which brings the rest.
    func makeMoreRow() -> UIView {
        let button = BoardButton(BoardStrings.showAll, kind: .plain, theme: theme, insets: NSDirectionalEdgeInsets(top: 14, leading: theme.spacing.l, bottom: 14, trailing: theme.spacing.l)) { [weak self] in
            self?.showAll()
        }
        button.contentHorizontalAlignment = .leading
        return button
    }

    /// Shows the rest of the conversations, and leads a screen reader to the first of them, since the button it was on is gone.
    func showAll() {
        let shown = Set(shownConversations)
        showsAll = true
        rearrange { showConversations() }
        BoardFocus.move(to: shownConversations.first { !shown.contains($0) }.flatMap { conversationRows[$0] })
    }

    func row(for id: UUID) -> BoardConversationRow {
        if let row = conversationRows[id] {
            return row
        }
        let row = BoardConversationRow(theme: theme)
        row.onOpen = { [weak self] in self?.onOpen?(id) }
        row.onDelete = { [weak self] in self?.confirmDeletion { self?.model.delete(id) } }
        conversationRows[id] = row
        return row
    }

    func showKnown() {
        let lines = BoardKnownLine.lines(of: model)
        knownHeading.isHidden = lines.isEmpty
        knownCard.isHidden = lines.isEmpty
        for line in lines {
            knownRow(for: line.id).show(line)
        }
        let ids = lines.map(\.id)
        guard ids != shownKnown else {
            return
        }
        shownKnown = ids
        knownRows = knownRows.filter { ids.contains($0.key) }
        knownCard.show(ids.compactMap { knownRows[$0] })
    }

    func knownRow(for id: Int) -> BoardKnownRow {
        if let row = knownRows[id] {
            return row
        }
        let row = BoardKnownRow(theme: theme)
        row.onMeToo = { [weak self] isOn in self?.setMeToo(isOn, bug: id) }
        row.onUpdate = { UIApplication.shared.open($0) }
        knownRows[id] = row
        return row
    }

    func copyAddress() {
        UIPasteboard.general.string = MidgarSupport.address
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
