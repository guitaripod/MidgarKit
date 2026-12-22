#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

/// Everything that goes along with a report, readable before it is sent and afterwards, and where all of it goes.
final class BoardFactsPage: UIViewController {
    private let model: MidgarBoardModel
    private let theme: MidgarTheme
    /// What went along with a report that was sent; nil shows what would go along now.
    private let sent: MidgarBoardContext?
    private let privacyPolicy: URL?
    private let scroll = UIScrollView()
    private let content = UIStackView.board(.vertical, spacing: 0)
    private lazy var card = BoardCard(theme: theme)
    private var shown: [BoardFact] = []

    init(model: MidgarBoardModel, theme: MidgarTheme, sent: MidgarBoardContext?, privacyPolicy: URL?) {
        self.model = model
        self.theme = theme
        self.sent = sent
        self.privacyPolicy = privacyPolicy
        super.init(nibName: nil, bundle: nil)
        title = sent == nil ? BoardStrings.whatGoesAlong : BoardStrings.whatWentAlong
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        #if os(visionOS)
        view.backgroundColor = .clear
        #else
        view.backgroundColor = theme.uiBackground
        #endif
        view.tintColor = theme.uiAccent
        build()
        refresh()
        model.observe(self) { [weak self] in self?.refresh() }
        if sent == nil {
            Task { [model] in await model.gather() }
        }
    }

    private func refresh() {
        let facts = (sent ?? model.alongside).map(BoardVoice.facts) ?? []
        card.isHidden = facts.isEmpty
        guard facts != shown else {
            return
        }
        shown = facts
        card.show(facts.map { BoardFactRow($0, theme: theme) })
    }

    private func build() {
        let audience = model.configuration.audience
        let note = paragraph(audience == .everyone ? BoardStrings.goesAlongNote : BoardStrings.comesAlongForGrownUps)
        let whereTo = paragraph(BoardVoice.whereItGoes(audience, helperReads: model.helper == .on))
        let heading = BoardHeading(BoardStrings.whereItGoes, theme: theme)
        [note, card, heading, whereTo].forEach(content.addArrangedSubview)
        content.setCustomSpacing(16, after: note)
        content.setCustomSpacing(28, after: card)
        content.setCustomSpacing(6, after: heading)
        if let privacyPolicy {
            let button = BoardButton(BoardStrings.privacyPolicy, symbol: "hand.raised", kind: .plain, theme: theme) { UIApplication.shared.open(privacyPolicy) }
            button.contentHorizontalAlignment = .leading
            content.setCustomSpacing(10, after: whereTo)
            content.addArrangedSubview(button)
        }
        layOut()
    }

    private func paragraph(_ text: String) -> UIView {
        let room = UIView()
        room.fill(with: UILabel.board(text, .subheadline, theme.uiSecondaryLabel, theme: theme), insets: BoardHeading.edge)
        return room
    }

    private func layOut() {
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        let full = content.widthAnchor.constraint(equalTo: scroll.safeAreaLayoutGuide.widthAnchor, constant: -40)
        full.priority = .almostRequired
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
            content.centerXAnchor.constraint(equalTo: scroll.safeAreaLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: BoardPage.widest),
            scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            full
        ])
    }
}

/// One fact: its name, and its value beside it, or under it where the words are large.
final class BoardFactRow: UIView {
    private let row = UIStackView.board(.horizontal, spacing: 16, alignment: .firstBaseline)
    private let value: UILabel

    init(_ fact: BoardFact, theme: MidgarTheme) {
        value = .board(fact.value, .subheadline, theme.uiSecondaryLabel, theme: theme)
        super.init(frame: .zero)
        let name = UILabel.board(fact.name, .subheadline, theme.uiLabel, theme: theme)
        name.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultHigh + 1, for: .horizontal)
        [name, value].forEach(row.addArrangedSubview)
        fill(with: row, insets: NSDirectionalEdgeInsets(top: 12, leading: theme.spacing.l, bottom: 12, trailing: theme.spacing.l))
        isAccessibilityElement = true
        accessibilityLabel = fact.name
        accessibilityValue = fact.value
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        let stacked = traitCollection.isAccessibilitySize
        row.axis = stacked ? .vertical : .horizontal
        row.alignment = stacked ? .fill : .firstBaseline
        row.spacing = stacked ? 2 : 16
        value.textAlignment = stacked ? .natural : (effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right)
        super.layoutSubviews()
    }
}
#endif
