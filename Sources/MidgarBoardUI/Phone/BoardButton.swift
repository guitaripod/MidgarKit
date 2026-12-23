#if os(iOS) || os(visionOS)
import MidgarUI
import UIKit

/// The board's buttons: in the theme's type, round at their ends, never smaller than a finger, and as large as their words need.
final class BoardButton: UIButton {
    enum Kind {
        /// The one thing to do here.
        case main
        /// An equal or lesser choice.
        case quiet
        /// One of several to choose from: on the colour given while it is not chosen, on the accent once it is.
        case choice(UIColor)
        /// A few words that do something.
        case plain
        /// The same for something that cannot be undone.
        case destructive
    }

    /// The least room a button takes, which is what a finger needs. A small one is drawn slimmer than that.
    static let finger: CGFloat = 44
    private static let slim: CGFloat = 6
    /// Half as high as a button with one line of words, so that one is round at its ends. A taller one keeps these corners: a button cuts its words along its shape, and rounder ends would cut into several lines.
    private static let corner: CGFloat = 26

    var words: String {
        didSet {
            if words != oldValue {
                BoardMotion.exchange(in: self) { updateConfiguration() }
            }
        }
    }
    /// Stands before the words, except where they are so large that they need its room.
    var symbol: String? {
        didSet { setNeedsUpdateConfiguration() }
    }
    /// The side on which several lines of words line up. The side where text begins for a plain button and the middle for the others, unless something else is said.
    var lines: UIButton.Configuration.TitleAlignment? {
        didSet { setNeedsUpdateConfiguration() }
    }
    private let kind: Kind
    private let theme: MidgarTheme
    private let isSmall: Bool
    private let insets: NSDirectionalEdgeInsets?

    /// - Parameter insets: The room around the words, for a button that stands among others of its kind. The system's own for its size otherwise.
    init(_ words: String, symbol: String? = nil, kind: Kind, theme: MidgarTheme, small: Bool = false, insets: NSDirectionalEdgeInsets? = nil, action: @escaping @MainActor () -> Void) {
        self.words = words
        self.symbol = symbol
        self.kind = kind
        self.theme = theme
        self.insets = insets
        isSmall = small
        super.init(frame: .zero)
        addAction(UIAction { _ in action() }, for: .primaryActionTriggered)
        updateConfiguration()
        titleLabel?.numberOfLines = 0
        setContentCompressionResistancePriority(.required, for: .vertical)
        heightAnchor.constraint(greaterThanOrEqualToConstant: Self.finger).isActive = true
        widthAnchor.constraint(greaterThanOrEqualToConstant: Self.finger).isActive = true
        #if os(iOS)
        isPointerInteractionEnabled = true
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// A button with a ground of its own sinks a little under the finger and springs back.
    override var isHighlighted: Bool {
        didSet {
            if !isPlain, isHighlighted != oldValue {
                midgarShowsPress(isHighlighted)
            }
        }
    }

    override var isSelected: Bool {
        didSet {
            if isSelected != oldValue {
                BoardMotion.exchange(in: self) { updateConfiguration() }
            }
        }
    }

    private var isPlain: Bool {
        switch kind {
        case .plain, .destructive: true
        case .main, .quiet, .choice: false
        }
    }

    override func updateConfiguration() {
        let isLarge = traitCollection.isAccessibilitySize
        var look = ground()
        look.buttonSize = isSmall ? .small : .large
        look.cornerStyle = .fixed
        look.background.cornerRadius = isPlain ? Self.slim : Self.corner
        if isSmall, !isPlain, !isLarge {
            look.background.backgroundInsets = NSDirectionalEdgeInsets(top: Self.slim, leading: 0, bottom: Self.slim, trailing: 0)
        }
        if let insets = isPlain ? insets ?? NSDirectionalEdgeInsets(top: Self.slim, leading: 0, bottom: Self.slim, trailing: 0) : isLarge ? NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16) : insets {
            look.contentInsets = insets
        }
        look.title = words
        look.titleAlignment = lines ?? (isPlain ? .leading : .center)
        look.titleTextAttributesTransformer = dressed(theme.uiFont(isSmall || isPlain ? .footnote : .subheadline, weight: .semibold, traits: traitCollection))
        if let symbol, !isLarge {
            look.image = UIImage(systemName: symbol)
            look.imagePadding = isSmall ? 5 : theme.spacing.s
            look.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: isSmall ? .footnote : .subheadline)
        }
        configuration = look
        if lines == .trailing {
            titleLabel?.textAlignment = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right
        }
        if case .choice = kind {
            accessibilityTraits = isSelected ? [.button, .selected] : .button
        }
    }

    private func dressed(_ font: UIFont) -> UIConfigurationTextAttributesTransformer {
        UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = font
            return outgoing
        }
    }

    /// The colours of the button's kind, and an outline for a choice where the person asked for more contrast.
    private func ground() -> UIButton.Configuration {
        var look: UIButton.Configuration
        switch kind {
        case .main:
            look = .filled()
            look.baseBackgroundColor = theme.uiAccent
            look.baseForegroundColor = theme.accent.ink.uiColor
        case .quiet:
            look = .gray()
            look.baseForegroundColor = theme.uiLabel
        case .choice(let ground):
            look = .filled()
            look.baseBackgroundColor = isSelected ? theme.uiAccent : ground
            look.baseForegroundColor = isSelected ? theme.accent.ink.uiColor : theme.uiLabel
            look.background.strokeWidth = traitCollection.accessibilityContrast == .high ? 1 : 0
            look.background.strokeColor = theme.uiSecondaryLabel
        case .plain:
            look = .plain()
            look.baseForegroundColor = theme.accentWords.uiColor
        case .destructive:
            look = .plain()
            look.baseForegroundColor = theme.uiDestructive
        }
        return look
    }
}
#endif
