#if canImport(UIKit) && !os(watchOS)
import MidgarBoard
import MidgarUI
import UIKit

/// The way to me, at the top of an app's settings right under the Midgar portal's card: a clearing with a ladybug on its leaf, a warm line and a button. Once I answered it says so, and a tap goes straight to the answer. It keeps itself up to date.
///
/// ```swift
/// MidgarSettingsViewController(sections: sections, portalCards: [MidgarEntryView(config: config), MidgarBugBoardEntryView()])
/// ```
@MainActor
public final class MidgarBugBoardEntryView: UIControl {
    /// How much room the card takes.
    public enum Style: Sendable {
        /// The whole card, for the top of a settings screen.
        case card
        /// A ladybug, a short title and a line under it, for the foot of a sidebar. A title wider than the sidebar wraps once.
        case compact
    }

    private static let scale: CGFloat = UIDevice.current.userInterfaceIdiom == .tv ? 2 : 1

    private let style: Style
    /// What a tap does instead of opening the board.
    var opensInstead: (@MainActor () -> Void)?
    private let backdrop = CAGradientLayer()
    private let ground = UIView()
    private let title = UILabel()
    private let detail = UILabel()
    private let action = UILabel()
    private let pill = UIView()
    private let badge = UIView()
    private let words = UIStackView.board(.vertical, spacing: 4 * scale, alignment: .leading)
    private lazy var meadow = BoardMeadowView(height: 84 * Self.scale, sways: false)
    private lazy var bug = BoardLadybugView(side: 34 * Self.scale)
    private lazy var besideArt = words.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -126 * Self.scale)
    private lazy var acrossCard = words.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20 * Self.scale)
    private var shown: BoardInvitation?

    /// - Parameters:
    ///   - style: The whole card, or its small form for a sidebar.
    ///   - open: What a tap does instead of opening the board, for an app that asks a grown-up first.
    public init(style: Style = .card, open: (@MainActor () -> Void)? = nil) {
        self.style = style
        opensInstead = open
        super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 140 * Self.scale))
        build()
        refresh()
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "midgar.board.entry"
        #if !os(tvOS)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        #endif
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: MidgarBugBoard.didChange, object: nil)
        #if os(iOS)
        addInteraction(UIPointerInteraction(delegate: self))
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Pins the card inside `container`, as the Midgar portal's card does it, so that a host places both the same way.
    public func embed(in container: UIView, verticalInset: CGFloat = 8, horizontalInset: CGFloat = 0) {
        container.fill(with: self, insets: NSDirectionalEdgeInsets(top: verticalInset, leading: horizontalInset, bottom: verticalInset, trailing: horizontalInset))
    }

    // MARK: Building

    private var corner: CGFloat {
        (style == .card ? 26 : 18) * Self.scale
    }

    private func build() {
        layer.cornerRadius = corner
        layer.cornerCurve = .continuous
        ground.isUserInteractionEnabled = false
        ground.clipsToBounds = true
        ground.layer.cornerRadius = corner
        ground.layer.cornerCurve = .continuous
        ground.layer.borderWidth = 1
        ground.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        backdrop.startPoint = CGPoint(x: 0.2, y: 0)
        backdrop.endPoint = CGPoint(x: 0.8, y: 1)
        ground.layer.addSublayer(backdrop)
        fill(with: ground)
        look(title, size: style == .card ? 18 : 15, weight: .bold, most: style == .card ? 30 : 20, color: .white, lines: style == .card ? 0 : 2)
        look(detail, size: style == .card ? 14 : 13, weight: .medium, most: style == .card ? 24 : 18, color: UIColor(white: 1, alpha: 0.82), lines: style == .card ? 5 : 1)
        words.isUserInteractionEnabled = false
        words.translatesAutoresizingMaskIntoConstraints = false
        addSubview(words)
        [title, detail].forEach(words.addArrangedSubview)
        style == .card ? buildCard() : buildCompact()
    }

    private func look(_ label: UILabel, size: CGFloat, weight: UIFont.Weight, most: CGFloat, color: UIColor, lines: Int) {
        label.font = Self.font(size > 15 ? .headline : .subheadline, size: size * Self.scale, weight: weight, most: most * Self.scale)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = lines
        label.isAccessibilityElement = false
    }

    /// Rounded letters that grow with the reader's text size, up to `most`. They come from the text style and not from the system font at a size, because only then does UIKit end the lines of a Japanese title between two phrases instead of inside a word.
    static func font(_ style: UIFont.TextStyle, size: CGFloat, weight: UIFont.Weight, most: CGFloat) -> UIFont {
        let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style).addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]])
        let rounded = UIFont(descriptor: descriptor.withDesign(.rounded) ?? descriptor, size: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: rounded, maximumPointSize: most)
    }

    private func buildCard() {
        look(action, size: 15, weight: .bold, most: 24, color: BoardCardPalette.action.uiColor, lines: 0)
        pill.backgroundColor = .white
        pill.layer.cornerCurve = .continuous
        pill.fill(with: action, insets: NSDirectionalEdgeInsets(top: 8 * Self.scale, leading: 16 * Self.scale, bottom: 8 * Self.scale, trailing: 16 * Self.scale))
        words.addArrangedSubview(pill)
        words.setCustomSpacing(12 * Self.scale, after: detail)
        meadow.isUserInteractionEnabled = false
        meadow.translatesAutoresizingMaskIntoConstraints = false
        ground.addSubview(meadow)
        let edge = 18 * Self.scale
        NSLayoutConstraint.activate([
            words.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20 * Self.scale),
            words.topAnchor.constraint(equalTo: topAnchor, constant: edge),
            words.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -edge),
            besideArt,
            meadow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 26 * Self.scale),
            meadow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14 * Self.scale),
            meadow.widthAnchor.constraint(equalToConstant: 168 * Self.scale)
        ])
        placeBadge(over: pill)
    }

    private func buildCompact() {
        bug.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bug)
        let edge = 10 * Self.scale
        NSLayoutConstraint.activate([
            bug.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12 * Self.scale),
            bug.centerYAnchor.constraint(equalTo: centerYAnchor),
            words.leadingAnchor.constraint(equalTo: bug.trailingAnchor, constant: 10 * Self.scale),
            words.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12 * Self.scale),
            words.topAnchor.constraint(equalTo: topAnchor, constant: edge),
            words.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -edge),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 56 * Self.scale)
        ])
        words.spacing = 1 * Self.scale
        placeBadge(over: bug)
    }

    private func placeBadge(over view: UIView) {
        let side = 13 * Self.scale
        badge.backgroundColor = BoardPalette.shell.uiColor
        badge.layer.cornerRadius = side / 2
        badge.layer.borderWidth = 2 * Self.scale
        badge.layer.borderColor = UIColor.white.cgColor
        badge.isUserInteractionEnabled = false
        badge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badge)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: side),
            badge.heightAnchor.constraint(equalToConstant: side),
            badge.centerXAnchor.constraint(equalTo: view.trailingAnchor, constant: -4 * Self.scale),
            badge.centerYAnchor.constraint(equalTo: view.topAnchor, constant: 4 * Self.scale)
        ])
    }

    // MARK: Keeping up

    @objc private func refresh() {
        show(.now)
    }

    func show(_ now: BoardInvitation) {
        guard now != shown else {
            return
        }
        shown = now
        title.text = style == .card || now.isAnswer ? now.title : MidgarBugBoard.title
        detail.text = style == .card || now.isAnswer ? now.detail : BoardStrings.writeToMe
        action.text = now.action
        badge.isHidden = !now.isAnswer
        accessibilityLabel = now.spoken
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        if style == .card {
            let isLarge = traitCollection.isAccessibilitySize || bounds.width < 270 * Self.scale
            meadow.isHidden = isLarge
            if acrossCard.isActive != isLarge {
                NSLayoutConstraint.deactivate([isLarge ? besideArt : acrossCard])
                NSLayoutConstraint.activate([isLarge ? acrossCard : besideArt])
            }
        }
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.frame = ground.bounds
        backdrop.colors = [BoardCardPalette.top, BoardCardPalette.bottom].map { $0.uiColor.resolvedColor(with: traitCollection).cgColor }
        CATransaction.commit()
        pill.layoutIfNeeded()
        pill.layer.cornerRadius = min(pill.bounds.height / 2, 20 * Self.scale)
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        systemLayoutSizeFitting(CGSize(width: size.width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    }

    // MARK: Under a finger

    /// How large the card is drawn while no finger is on it. What it holds grows and not the view itself, whose frame a host may set at any time.
    private var restingScale: CATransform3D {
        #if os(tvOS)
        isFocused ? CATransform3DMakeScale(1.06, 1.06, 1) : CATransform3DIdentity
        #else
        CATransform3DIdentity
        #endif
    }

    public override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.layer.sublayerTransform = self.isHighlighted && !UIAccessibility.isReduceMotionEnabled ? CATransform3DMakeScale(0.975, 0.975, 1) : self.restingScale
                self.alpha = self.isHighlighted ? 0.92 : 1
            }
        }
    }

    #if os(tvOS)
    public override var canBecomeFocused: Bool {
        true
    }

    /// The remote's button, which a plain control never turns into an event of its own.
    public override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard presses.contains(where: { $0.type == .select }) else {
            return super.pressesBegan(presses, with: event)
        }
        isHighlighted = true
    }

    public override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard presses.contains(where: { $0.type == .select }) else {
            return super.pressesEnded(presses, with: event)
        }
        isHighlighted = false
        tapped()
    }

    public override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        isHighlighted = false
        super.pressesCancelled(presses, with: event)
    }

    public override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        coordinator.addCoordinatedAnimations {
            self.layer.sublayerTransform = self.restingScale
            self.layer.shadowOpacity = self.isFocused ? 0.5 : 0
            self.layer.shadowRadius = 24
            self.ground.layer.borderWidth = self.isFocused ? 5 : 1
            self.ground.layer.borderColor = UIColor(white: 1, alpha: self.isFocused ? 0.95 : 0.14).cgColor
        }
    }
    #endif

    @objc func tapped() {
        guard let opensInstead else {
            MidgarBugBoard.open(from: nearestViewController)
            return
        }
        opensInstead()
    }

    private var nearestViewController: UIViewController? {
        sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
    }
}

#if !os(tvOS)
extension MidgarBugBoard {
    /// The card in its small form with room around it, for the foot of a sidebar. A `UITabBarController` takes it as its sidebar's `bottomBarView`; any other sidebar pins it under its list.
    public static func sidebarFoot() -> UIView {
        let foot = UIView()
        MidgarBugBoardEntryView(style: .compact).embed(in: foot, verticalInset: 10, horizontalInset: 12)
        return foot
    }
}
#endif

#if os(iOS)
extension MidgarBugBoardEntryView: UIPointerInteractionDelegate {
    public func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: self)))
    }
}
#endif
#endif
