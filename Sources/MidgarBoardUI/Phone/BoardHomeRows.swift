#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

/// The ways to begin, each a small button that also says what the empty field asks next. The chosen one is filled.
final class BoardStartersView: UIView {
    var onChoose: ((MidgarBoardStarter?) -> Void)?
    private let theme: MidgarTheme
    private var chosen: MidgarBoardStarter?
    private var buttons: [(starter: MidgarBoardStarter, button: UIButton)] = []

    init(theme: MidgarTheme) {
        self.theme = theme
        super.init(frame: .zero)
        buttons = MidgarBoardStarter.allCases.map { ($0, make($0)) }
        fill(with: BoardFlowView(buttons.map(\.button), spacing: theme.spacing.s))
        show(nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ starter: MidgarBoardStarter?) {
        chosen = starter
        for (offered, button) in buttons {
            button.isSelected = offered == starter
        }
    }

    private func make(_ starter: MidgarBoardStarter) -> UIButton {
        let button = BoardButton(BoardVoice.title(starter), symbol: BoardVoice.symbol(starter), kind: .choice(theme.uiSurface), theme: theme, insets: NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 18)) { [weak self] in
            guard let self else { return }
            MidgarHaptics.shared.play(.selection)
            onChoose?(chosen == starter ? nil : starter)
        }
        button.accessibilityIdentifier = "board.starter.\(starter.rawValue)"
        return button
    }
}

extension BoardStanding {
    @MainActor
    func color(_ theme: MidgarTheme) -> UIColor {
        switch tone {
        case .plain: theme.uiSecondaryLabel
        case .good: theme.uiSuccess
        case .attention: theme.uiWarning
        }
    }
}

/// One of the person's conversations in the list: how it began, what was said last or where it stands, and a dot while there is something new in it.
final class BoardConversationRow: UIControl {
    var onOpen: (() -> Void)?
    var onDelete: (() -> Void)?
    private let theme: MidgarTheme
    private let symbol = UIImageView()
    private let opening: UILabel
    private let preview: UILabel
    private let time: UILabel
    private let dot = UIView()
    private let words = UIStackView.board(.vertical, spacing: 2)
    private lazy var side = UIStackView.board(.vertical, spacing: 8, alignment: .trailing, [time, dot])
    private let row = UIStackView.board(.horizontal, spacing: 12, alignment: .top)
    private lazy var wide = words.widthAnchor.constraint(equalTo: row.widthAnchor)

    init(theme: MidgarTheme) {
        self.theme = theme
        opening = .board("", .body, theme.uiLabel, theme: theme, lines: 2)
        preview = .board("", .subheadline, theme.uiSecondaryLabel, theme: theme, lines: 2)
        time = .board("", .footnote, theme.uiSecondaryLabel, theme: theme, lines: 1)
        super.init(frame: .zero)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isHighlighted: Bool {
        didSet {
            let ground = isHighlighted ? theme.uiSecondaryLabel.withAlphaComponent(0.12) : .clear
            UIView.animate(withDuration: isHighlighted ? 0.05 : 0.3, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.backgroundColor = ground }
        }
    }

    func show(_ line: BoardConversationLine) {
        symbol.image = UIImage(systemName: line.standing.symbol)
        symbol.tintColor = line.standing.color(theme)
        opening.text = line.opening
        opening.font = theme.uiFont(.body, weight: line.isUnread ? .semibold : .regular)
        preview.text = line.preview
        time.text = line.time
        dot.isHidden = !line.isUnread
        accessibilityLabel = line.spoken
        accessibilityUserInputLabels = [line.opening]
        accessibilityValue = line.isUnread ? BoardStrings.unread : nil
    }

    /// Large words get the whole width and the time goes under them. Beside it a line would hold a word or less.
    override func layoutSubviews() {
        let stacked = traitCollection.isAccessibilitySize
        opening.numberOfLines = stacked ? 5 : 2
        preview.numberOfLines = stacked ? 3 : 2
        symbol.isHidden = stacked
        row.axis = stacked ? .vertical : .horizontal
        row.alignment = stacked ? .leading : .top
        row.spacing = stacked ? 6 : 12
        side.axis = stacked ? .horizontal : .vertical
        side.alignment = stacked ? .center : .trailing
        wide.isActive = stacked
        super.layoutSubviews()
    }

    private func build() {
        symbol.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
        symbol.contentMode = .center
        symbol.setContentHuggingPriority(.required, for: .horizontal)
        symbol.setContentCompressionResistancePriority(.required, for: .horizontal)
        symbol.widthAnchor.constraint(greaterThanOrEqualToConstant: 26).isActive = true
        time.setContentHuggingPriority(.required, for: .horizontal)
        time.setContentCompressionResistancePriority(.required, for: .horizontal)
        dot.backgroundColor = theme.uiAccent
        dot.layer.cornerRadius = 5
        dot.widthAnchor.constraint(equalToConstant: 10).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 10).isActive = true
        [opening, preview].forEach(words.addArrangedSubview)
        [symbol, words, side].forEach(row.addArrangedSubview)
        row.isUserInteractionEnabled = false
        fill(with: row, insets: NSDirectionalEdgeInsets(top: 13, leading: theme.spacing.l, bottom: 13, trailing: theme.spacing.l))
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: BoardStrings.deleteConversation) { [weak self] _ in
            self?.onDelete?()
            return true
        }]
        addAction(UIAction { [weak self] _ in self?.onOpen?() }, for: .touchUpInside)
        addInteraction(UIContextMenuInteraction(delegate: self))
        #if os(iOS)
        addInteraction(UIPointerInteraction())
        #endif
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(actionProvider: { [weak self] _ in
            UIMenu(children: [UIAction(title: BoardStrings.deleteConversation, image: UIImage(systemName: "trash"), attributes: .destructive) { _ in self?.onDelete?() }])
        })
    }
}

extension BoardConversationRow {
    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        .board(self, corner: theme.radius.card, ground: theme.uiSurface)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        .board(self, corner: theme.radius.card, ground: theme.uiSurface)
    }
}

/// A bug that is known already, with a button to say one has it too, which is all the report it needs.
final class BoardKnownRow: UIView {
    var onMeToo: ((Bool) -> Void)?
    var onUpdate: ((URL) -> Void)?
    private let theme: MidgarTheme
    private let title: UILabel
    private let standing: UILabel
    private let words = UIStackView.board(.vertical, spacing: 3)
    private let row = UIStackView.board(.horizontal, spacing: 12, alignment: .center)
    private lazy var wide = words.widthAnchor.constraint(equalTo: row.widthAnchor)
    private var line: BoardKnownLine?
    private lazy var meToo = makeMeToo()
    private lazy var update = makeUpdate()

    init(theme: MidgarTheme) {
        self.theme = theme
        title = .board("", .body, theme.uiLabel, theme: theme)
        standing = .board("", .footnote, theme.uiSecondaryLabel, theme: theme)
        super.init(frame: .zero)
        [title, standing].forEach(words.addArrangedSubview)
        [words, meToo, update].forEach(row.addArrangedSubview)
        for button in [meToo, update] {
            button.setContentHuggingPriority(.required, for: .horizontal)
        }
        fill(with: row, insets: NSDirectionalEdgeInsets(top: 10, leading: theme.spacing.l, bottom: 10, trailing: theme.spacing.m))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ line: BoardKnownLine) {
        self.line = line
        title.text = line.title
        standing.text = line.standing.text
        standing.textColor = line.standing.color(theme)
        standing.isHidden = line.standing.text == BoardStrings.statusKnown
        meToo.isHidden = !line.takesMeToo
        meToo.isSelected = line.isMine
        meToo.symbol = line.isMine ? "hand.raised.fill" : "hand.raised"
        meToo.words = line.people > 0 ? "\(BoardStrings.meToo) · \(line.people.formatted())" : BoardStrings.meToo
        meToo.accessibilityLabel = BoardStrings.meTooAbout(line.title)
        meToo.accessibilityUserInputLabels = [BoardStrings.meToo, line.title]
        meToo.accessibilityValue = line.people > 0 ? line.people.formatted() : nil
        update.isHidden = line.page == nil
        update.accessibilityLabel = "\(BoardStrings.update), \(line.title)"
        update.accessibilityUserInputLabels = [BoardStrings.update]
    }

    /// Beside the words a button keeps its width and the words wrap. Under them it wraps itself where a line is too short for it.
    override func layoutSubviews() {
        let stacked = traitCollection.isAccessibilitySize
        row.axis = stacked ? .vertical : .horizontal
        row.alignment = stacked ? .leading : .center
        for button in [meToo, update] {
            button.setContentCompressionResistancePriority(stacked ? .defaultHigh : .required, for: .horizontal)
        }
        wide.isActive = stacked
        super.layoutSubviews()
    }

    private func makeMeToo() -> BoardButton {
        BoardButton(BoardStrings.meToo, symbol: "hand.raised", kind: .choice(theme.uiSecondaryLabel.withAlphaComponent(0.14)), theme: theme, small: true) { [weak self] in
            guard let self, let line else { return }
            MidgarHaptics.shared.play(.selection)
            onMeToo?(!line.isMine)
        }
    }

    private func makeUpdate() -> BoardButton {
        BoardButton(BoardStrings.update, kind: .main, theme: theme, small: true) { [weak self] in
            guard let page = self?.line?.page else { return }
            self?.onUpdate?(page)
        }
    }
}

/// A heading over a card.
final class BoardHeading: UIStackView {
    /// How far words over or under a card stand in from its edge.
    static let edge = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)

    init(_ title: String, note: String? = nil, theme: MidgarTheme) {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 3
        isLayoutMarginsRelativeArrangement = true
        insetsLayoutMarginsFromSafeArea = false
        directionalLayoutMargins = Self.edge
        let heading = UILabel.board(title, .headline, theme.uiLabel, theme: theme)
        heading.accessibilityTraits = .header
        addArrangedSubview(heading)
        if let note {
            addArrangedSubview(UILabel.board(note, .footnote, theme.uiSecondaryLabel, theme: theme))
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
#endif
