#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// Everything that goes along with a report, readable before it is sent and afterwards, and where all of it goes.
final class BoardMacFactsPage: BoardMacPage {
    /// What went along with a report that was sent; nil shows what would go along now.
    private let sent: MidgarBoardContext?
    private let privacyPolicy: URL?
    private lazy var card = BoardMacCard(theme: theme)
    private var shown: [BoardFact] = []

    init(model: MidgarBoardModel, theme: MidgarTheme, sent: MidgarBoardContext?, privacyPolicy: URL?) {
        self.sent = sent
        self.privacyPolicy = privacyPolicy
        super.init(model: model, theme: theme)
        title = sent == nil ? BoardStrings.whatGoesAlong : BoardStrings.whatWentAlong
        takesWords = false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        refresh()
        model.observe(self) { [weak self] in self?.refresh() }
        if sent == nil {
            Task { [model] in await model.gather() }
        }
    }

    override func takeUpDraft() {}

    private func refresh() {
        let facts = (sent ?? model.alongside).map(BoardVoice.facts) ?? []
        guard facts != shown || pile.pieces.isEmpty else {
            return
        }
        shown = facts
        card.show(facts.map { BoardMacFactRow($0, theme: theme) })
        let audience = model.configuration.audience
        let note = BoardMacText(.make(audience == .everyone ? BoardStrings.goesAlongNote : BoardStrings.comesAlongForGrownUps, .body, theme.nsSecondaryLabel, theme: theme), theme: theme)
        let whereTo = BoardMacText(.make(BoardVoice.whereItGoes(audience, helperReads: model.helper == .on), .body, theme.nsSecondaryLabel, theme: theme), theme: theme)
        var pieces: [(view: BoardMacView, gap: CGFloat)] = [(BoardMacInset(note), 0)]
        pieces += facts.isEmpty ? [] : [(card, 14)]
        pieces += [(BoardMacHeading(BoardStrings.whereItGoes, theme: theme), 24), (BoardMacInset(whereTo), 6)]
        if let privacyPolicy {
            let button = BoardMacButton(BoardStrings.privacyPolicy, symbol: "hand.raised", kind: .plain, theme: theme) { NSWorkspace.shared.open(privacyPolicy) }
            pieces.append((BoardMacInset(BoardMacFlow([button], theme: theme, isCentred: false)), 10))
        }
        pile.show(pieces)
        layOut()
    }
}

/// One fact: its name, and its value at the other edge.
final class BoardMacFactRow: BoardMacView {
    private let name: BoardMacLabel
    private let value: BoardMacLabel

    init(_ fact: BoardFact, theme: MidgarTheme) {
        name = .make(fact.name, .body, theme.nsLabel, theme: theme)
        value = .make(fact.value, .body, theme.nsSecondaryLabel, theme: theme)
        super.init(theme: theme)
        value.alignment = BoardMacDirection.isMirrored ? .left : .right
        for part in [name, value] {
            part.staySilent()
            addSubview(part)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue("\(fact.name): \(fact.value)")
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let edge = theme.spacing.m
        let title = name.size(in: width * 0.45)
        let words = value.size(in: width - edge * 2 - title.width - 14)
        let height = max(title.height, words.height) + 16
        place(name, x: edge, y: 8, size: title, in: width)
        place(value, x: width - edge - words.width, y: 8, size: words, in: width)
        return height
    }
}
#endif
