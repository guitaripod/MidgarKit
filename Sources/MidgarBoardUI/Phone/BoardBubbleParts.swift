#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

/// The message another one answers, in one or two lines behind a small bar: above the words of an answer, and above the field while the person writes one.
final class BoardQuoteView: UIControl {
    private let name: UILabel
    private let words: UILabel
    private let bar = UIView()
    private let theme: MidgarTheme

    init(theme: MidgarTheme, lines: Int) {
        self.theme = theme
        name = .board("", .caption, theme.uiLabel, theme: theme, lines: 1)
        words = .board("", .footnote, theme.uiSecondaryLabel, theme: theme, lines: lines)
        super.init(frame: .zero)
        bar.layer.cornerRadius = 1.5
        bar.translatesAutoresizingMaskIntoConstraints = false
        let column = UIStackView.board(.vertical, spacing: 1, [name, words])
        column.isUserInteractionEnabled = false
        bar.isUserInteractionEnabled = false
        addSubview(bar)
        fill(with: column, insets: NSDirectionalEdgeInsets(top: 1, leading: 10, bottom: 1, trailing: 0))
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.widthAnchor.constraint(equalToConstant: 3)
        ])
        for label in [name, words] {
            label.isAccessibilityElement = false
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// - Parameter ink: The colour of the words around it, where they do not stand on the page itself.
    func show(_ quote: MidgarBoardQuote, ink: UIColor? = nil) {
        name.text = BoardVoice.name(quote.author)
        name.font = theme.uiFont(.caption).bold
        words.text = BoardVoice.text(quote)
        name.textColor = ink ?? theme.accentWords.uiColor
        words.textColor = ink ?? theme.uiSecondaryLabel
        bar.backgroundColor = ink ?? theme.uiAccent
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.5 : 1 }
    }
}

/// What somebody put on a message: one emoji in a small round frame that overlaps the message's lower edge.
final class BoardReactionBadge: UIView {
    /// How far it reaches into the message above it.
    static let overlap: CGFloat = 9
    var onTap: (() -> Void)?
    private let emoji = UILabel()
    private let frameView = UIView()
    private let theme: MidgarTheme

    init(theme: MidgarTheme) {
        self.theme = theme
        super.init(frame: .zero)
        emoji.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 14), maximumPointSize: 26)
        emoji.adjustsFontForContentSizeCategory = true
        emoji.isAccessibilityElement = false
        frameView.layer.cornerCurve = .continuous
        frameView.layer.borderWidth = 2
        frameView.fill(with: emoji, insets: NSDirectionalEdgeInsets(top: 4, leading: 7, bottom: 4, trailing: 7))
        fill(with: frameView, insets: NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ reaction: MidgarBoardReaction, isMine: Bool) {
        let isNew = emoji.text != reaction.emoji
        emoji.text = reaction.emoji
        isUserInteractionEnabled = isMine
        if isNew {
            pop()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        frameView.layoutIfNeeded()
        frameView.layer.cornerRadius = frameView.bounds.height / 2
        frameView.backgroundColor = theme.uiSurface
        #if os(visionOS)
        frameView.layer.borderColor = UIColor.clear.cgColor
        #else
        frameView.layer.borderColor = theme.uiBackground.resolvedColor(with: traitCollection).cgColor
        #endif
    }

    /// A finger needs more room than the emoji takes.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -8, dy: -10).contains(point)
    }

    private func pop() {
        guard window != nil, !BoardMotion.isReduced else {
            return
        }
        frameView.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 6, options: [.allowUserInteraction]) {
            self.frameView.transform = .identity
        }
    }

    @objc private func tapped() {
        onTap?()
    }
}

/// Goes to the end of the conversation, and counts what came while the person read further up.
final class BoardLatestButton: UIView {
    private let button = UIButton(configuration: .plain())
    private let badge: UILabel
    private let badgeFrame = UIView()
    private let glass: UIVisualEffectView
    private(set) var isShown = false

    init(theme: MidgarTheme, onTap: @escaping () -> Void) {
        badge = .board("", .caption, theme.accent.ink.uiColor, theme: theme, lines: 1)
        #if os(iOS)
        glass = MidgarGlass.effectView(fallback: .systemThickMaterial, interactive: true)
        #else
        glass = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
        #endif
        super.init(frame: .zero)
        glass.clipsToBounds = true
        glass.layer.cornerRadius = 22
        fill(with: glass)
        glass.contentView.fill(with: button)
        button.configuration?.image = UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
        button.configuration?.baseForegroundColor = theme.uiLabel
        button.configuration?.contentInsets = .zero
        button.accessibilityLabel = BoardStrings.goToLatest
        button.accessibilityIdentifier = "board.latest"
        button.addAction(UIAction { _ in onTap() }, for: .primaryActionTriggered)
        badge.isAccessibilityElement = false
        badge.textAlignment = .center
        badge.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: .systemFont(ofSize: 12, weight: .bold), maximumPointSize: 20)
        badgeFrame.backgroundColor = theme.uiAccent
        badgeFrame.isUserInteractionEnabled = false
        badgeFrame.fill(with: badge, insets: NSDirectionalEdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
        badgeFrame.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badgeFrame)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 44),
            heightAnchor.constraint(equalToConstant: 44),
            badgeFrame.centerXAnchor.constraint(equalTo: centerXAnchor),
            badgeFrame.centerYAnchor.constraint(equalTo: topAnchor, constant: 1),
            badgeFrame.widthAnchor.constraint(greaterThanOrEqualTo: badgeFrame.heightAnchor)
        ])
        alpha = 0
        isHidden = true
        count = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// How many messages the person has not come to yet.
    var count = 0 {
        didSet {
            badgeFrame.isHidden = count == 0
            badge.text = count.formatted()
            button.accessibilityValue = count == 0 ? nil : count.formatted()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        badgeFrame.layoutIfNeeded()
        badgeFrame.layer.cornerRadius = badgeFrame.bounds.height / 2
    }

    func show(_ on: Bool) {
        guard on != isShown else {
            return
        }
        isShown = on
        isHidden = false
        let small = BoardMotion.isReduced ? CGAffineTransform.identity : CGAffineTransform(scaleX: 0.6, y: 0.6)
        if on {
            transform = small
        }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
            self.alpha = on ? 1 : 0
            self.transform = on ? .identity : small
        } completion: { _ in
            self.isHidden = !self.isShown
        }
    }
}

/// The line over the first message the person has not read yet.
final class BoardUnseenView: UIView {
    init(theme: MidgarTheme) {
        super.init(frame: .zero)
        let label = UILabel.board(BoardStrings.newMessages, .caption, theme.accentWords.uiColor, theme: theme, lines: 1)
        label.font = theme.uiFont(.caption).bold
        label.accessibilityTraits = .header
        let lines = [UIView(), UIView()]
        for line in lines {
            line.backgroundColor = theme.uiAccent.withAlphaComponent(0.35)
            line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        }
        let row = UIStackView.board(.horizontal, spacing: 10, alignment: .center, [lines[0], label, lines[1]])
        lines[0].widthAnchor.constraint(equalTo: lines[1].widthAnchor).isActive = true
        label.setContentHuggingPriority(.required, for: .horizontal)
        fill(with: row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

extension UIFont {
    /// The same letters, bold.
    var bold: UIFont {
        fontDescriptor.withSymbolicTraits(fontDescriptor.symbolicTraits.union(.traitBold)).map { UIFont(descriptor: $0, size: 0) } ?? self
    }
}

extension MidgarBoardReaction {
    /// The emoji as a picture, for the row of them in a menu.
    @MainActor
    var picture: UIImage {
        let words = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 26)])
        return UIGraphicsImageRenderer(size: words.size()).image { _ in words.draw(at: .zero) }.withRenderingMode(.alwaysOriginal)
    }
}
#endif
