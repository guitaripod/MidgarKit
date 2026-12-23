#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

/// Something the board says happened, in the middle between the two sides of the conversation.
final class BoardNoticeView: UIView {
    /// What stands before the words: the ladybug for a report that arrived, a symbol for everything after it.
    private(set) var mark: UIView?
    private let theme: MidgarTheme
    private weak var delegate: (any BoardRowDelegate)?
    private let row = UIStackView.board(.horizontal, spacing: 8, alignment: .center)
    private let words: UILabel
    private let column = UIStackView.board(.vertical, spacing: 8, alignment: .center)
    private var notice: MidgarBoardNotice?

    init(theme: MidgarTheme, delegate: any BoardRowDelegate) {
        self.theme = theme
        self.delegate = delegate
        words = .board("", .subheadline, theme.uiSecondaryLabel, theme: theme)
        super.init(frame: .zero)
        column.addArrangedSubview(row)
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            column.centerXAnchor.constraint(equalTo: centerXAnchor),
            column.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ notice: MidgarBoardNotice, at date: Date) {
        guard notice != self.notice else {
            return
        }
        self.notice = notice
        let mark = makeMark(notice)
        self.mark = mark
        row.removeAll()
        [mark, words].forEach(row.addArrangedSubview)
        words.text = BoardVoice.text(notice)
        words.accessibilityLabel = "\(BoardVoice.text(notice)) \(BoardVoice.time(date))"
        column.arrangedSubviews.dropFirst().forEach { $0.removeFromSuperview() }
        if delegate?.rowsLeadOut == true, let page = BoardVoice.update(notice) {
            column.addArrangedSubview(BoardButton(BoardStrings.update, symbol: "arrow.down.app.fill", kind: .main, theme: theme, small: true) { [weak self] in
                self?.delegate?.rowOpens(page)
            })
        }
    }

    private func makeMark(_ notice: MidgarBoardNotice) -> UIView {
        guard notice != .received else {
            return BoardLadybugView(side: 30)
        }
        let symbol = UIImageView(image: UIImage(systemName: BoardVoice.symbol(notice)))
        symbol.tintColor = BoardVoice.isGoodNews(notice) ? theme.uiSuccess : theme.uiSecondaryLabel
        symbol.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .large)
        symbol.setContentHuggingPriority(.required, for: .horizontal)
        symbol.setContentCompressionResistancePriority(.required, for: .horizontal)
        symbol.isAccessibilityElement = false
        return symbol
    }
}

/// Asks once whether the helper may read along. Both answers are equally easy, and nothing goes to it before a yes.
final class BoardConsentCard: UIView {
    init(theme: MidgarTheme, delegate: any BoardRowDelegate) {
        super.init(frame: .zero)
        let card = BoardCard(theme: theme, padding: theme.spacing.l, spacing: theme.spacing.s)
        let title = UILabel.board(BoardStrings.wantAnAnswer, .headline, theme.uiLabel, theme: theme)
        title.accessibilityTraits = .header
        let offer = UILabel.board(BoardStrings.helperOffer, .subheadline, theme.uiLabel, theme: theme)
        let age = UILabel.board(BoardStrings.helperAge, .footnote, theme.uiSecondaryLabel, theme: theme)
        let yes = BoardButton(BoardStrings.helperYes, kind: .main, theme: theme) { [weak delegate] in delegate?.rowLetsHelper(true) }
        let no = BoardButton(BoardStrings.helperNo, kind: .quiet, theme: theme) { [weak delegate] in delegate?.rowLetsHelper(false) }
        yes.accessibilityIdentifier = "board.helper.yes"
        no.accessibilityIdentifier = "board.helper.no"
        [title, offer, age, yes, no].forEach(card.stack.addArrangedSubview)
        card.stack.setCustomSpacing(theme.spacing.l, after: age)
        fill(with: card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

/// Answers of one tap: the ones the helper suggests, or whether the bug is gone.
final class BoardAnswersView: UIView {
    private let theme: MidgarTheme
    private weak var delegate: (any BoardRowDelegate)?
    private let column = UIStackView.board(.vertical, spacing: 10, alignment: .fill)
    private lazy var question = UILabel.board(BoardStrings.isItGone, .headline, theme.uiLabel, theme: theme)
    private var choices: [String]?

    init(theme: MidgarTheme, delegate: any BoardRowDelegate) {
        self.theme = theme
        self.delegate = delegate
        super.init(frame: .zero)
        fill(with: column)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ choices: [String]) {
        guard choices != self.choices else {
            return
        }
        self.choices = choices
        column.removeAll()
        column.addArrangedSubview(BoardFlowView(choices.map { choice in
            BoardButton(choice, kind: .quiet, theme: theme) { [weak self] in self?.delegate?.rowAnswers(choice) }
        }, spacing: theme.spacing.s))
    }

    override func layoutSubviews() {
        question.textAlignment = traitCollection.isAccessibilitySize ? .natural : .center
        super.layoutSubviews()
    }

    /// Asks whether it is gone.
    func showVerdict() {
        guard choices == nil else {
            return
        }
        choices = []
        question.accessibilityTraits = .header
        let gone = BoardButton(BoardStrings.itIsGone, symbol: "checkmark", kind: .main, theme: theme) { [weak self] in self?.delegate?.rowSettles(.gone) }
        let still = BoardButton(BoardStrings.stillHappening, kind: .quiet, theme: theme) { [weak self] in self?.delegate?.rowSettles(.still) }
        column.addArrangedSubview(question)
        column.addArrangedSubview(BoardFlowView([gone, still], spacing: theme.spacing.s))
    }
}

/// Says that the helper is reading or that Marcus is typing, with three dots that breathe; under Reduce Motion they are still.
final class BoardWritingView: UIView {
    enum Writer {
        case helper, marcus
    }

    private let dots = BoardDots()
    private let holder = UIView()
    private let face = BoardLadybugView(side: 18)
    private let theme: MidgarTheme
    private var wiggling: Task<Void, Never>?

    init(_ writer: Writer, theme: MidgarTheme) {
        self.theme = theme
        super.init(frame: .zero)
        face.isHidden = writer == .marcus
        let label = UILabel.board(writer == .helper ? BoardStrings.helperName : BoardStrings.marcus, .caption, theme.uiSecondaryLabel, theme: theme)
        label.isAccessibilityElement = false
        let name = UIStackView.board(.horizontal, spacing: 5, alignment: .center, [face, label])
        let words = UILabel.board(writer == .helper ? BoardStrings.readingYourWords : BoardStrings.marcusIsWriting, .subheadline, theme.uiSecondaryLabel, theme: theme)
        words.accessibilityTraits = .updatesFrequently
        holder.layer.addSublayer(dots.layer)
        holder.widthAnchor.constraint(equalToConstant: BoardDots.size.width).isActive = true
        holder.heightAnchor.constraint(equalToConstant: BoardDots.size.height).isActive = true

        let bubble = UIView()
        bubble.backgroundColor = theme.uiSurface
        bubble.layer.cornerRadius = theme.radius.card
        bubble.layer.cornerCurve = .continuous
        bubble.fill(with: UIStackView.board(.horizontal, spacing: 10, alignment: .center, [holder, words]), insets: NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
        let column = UIStackView.board(.vertical, spacing: 4, alignment: .leading, [name, bubble])
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(breathe), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        dots.paint(theme.uiSecondaryLabel.resolvedColor(with: traitCollection).cgColor)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        breathe()
    }

    @objc private func breathe() {
        let isAlive = window != nil && !UIAccessibility.isReduceMotionEnabled
        dots.setBreathing(isAlive)
        wiggling?.cancel()
        guard isAlive, !face.isHidden else {
            return
        }
        wiggling = Task { [weak self] in
            while !Task.isCancelled {
                self?.face.bug.wiggle()
                try? await Task.sleep(for: .seconds(1.6))
            }
        }
    }
}

/// The day over the first message of that day.
final class BoardDayView: UIView {
    private let label: UILabel

    init(theme: MidgarTheme) {
        label = .board("", .footnote, theme.uiSecondaryLabel, theme: theme)
        super.init(frame: .zero)
        label.textAlignment = .center
        label.accessibilityTraits = .header
        fill(with: label)
    }

    /// Names the day. At midnight today becomes yesterday.
    func show(_ day: String) {
        if label.text != day {
            label.text = day
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
#endif
