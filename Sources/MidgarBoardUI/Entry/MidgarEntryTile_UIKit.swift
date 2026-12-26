#if canImport(UIKit) && !os(watchOS)
import MidgarUI
import UIKit

/// What the cards at the top of Settings and the small one in a sidebar have in common: a drawing, a short title and a line under it, and how they give way under a finger. ``MidgarBugBoardEntryView`` and ``MidgarRatingEntryView`` are its kinds; an app makes one of those.
@MainActor
public class MidgarEntryTile: UIControl {
    /// What a tile stands on.
    enum Ground {
        /// A colour of its own from top to bottom, with white words.
        case painted(MidgarColor, MidgarColor)
        /// Liquid Glass, so that whatever scrolls behind the tile is seen through it. The words take the colours the system reads best on it.
        case glass
    }

    static let scale: CGFloat = UIDevice.current.userInterfaceIdiom == .tv ? 2 : 1

    private let ground: Ground
    private let back: UIView
    private let backdrop = CAGradientLayer()
    private let title = UILabel()
    private let detail = UILabel()
    private let badge = UIView()

    init(ground: Ground, art: UIView) {
        self.ground = ground
        switch ground {
        case .painted: back = UIView()
        case .glass: back = Self.glass()
        }
        super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 64 * Self.scale))
        build(art)
        isAccessibilityElement = true
        accessibilityTraits = .button
        #if !os(tvOS)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        #endif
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

    private static func glass() -> UIView {
        #if os(iOS)
        MidgarGlass.effectView(fallback: .systemThinMaterial)
        #elseif os(visionOS)
        UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        #else
        UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        #endif
    }

    /// Where the tile's words and its drawing go. Glass gives legible colours only to what lies inside it.
    private var stage: UIView {
        (back as? UIVisualEffectView)?.contentView ?? back
    }

    private func build(_ art: UIView) {
        let corner = 20 * Self.scale
        layer.cornerRadius = corner
        layer.cornerCurve = .continuous
        back.isUserInteractionEnabled = false
        round(back, by: corner)
        fill(with: back)
        let words = UIStackView.board(.vertical, spacing: Self.scale, alignment: .leading, [title, detail])
        switch ground {
        case .painted:
            backdrop.startPoint = CGPoint(x: 0.2, y: 0)
            backdrop.endPoint = CGPoint(x: 0.8, y: 1)
            back.layer.addSublayer(backdrop)
            back.layer.borderWidth = 1
            back.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
            look(title, size: 15, weight: .bold, most: 24, color: .white, lines: 0)
            look(detail, size: 13, weight: .medium, most: 21, color: UIColor(white: 1, alpha: 0.82), lines: 2)
        case .glass:
            look(title, size: 15, weight: .bold, most: 20, color: .label, lines: 2)
            look(detail, size: 13, weight: .medium, most: 18, color: .secondaryLabel, lines: 1)
        }
        for view in [art, words, badge] {
            view.translatesAutoresizingMaskIntoConstraints = false
            stage.addSubview(view)
        }
        let edge = 10 * Self.scale
        NSLayoutConstraint.activate([
            art.leadingAnchor.constraint(equalTo: stage.leadingAnchor, constant: 12 * Self.scale),
            art.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            words.leadingAnchor.constraint(equalTo: art.trailingAnchor, constant: 10 * Self.scale),
            words.trailingAnchor.constraint(lessThanOrEqualTo: stage.trailingAnchor, constant: -10 * Self.scale),
            words.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            words.topAnchor.constraint(greaterThanOrEqualTo: stage.topAnchor, constant: edge),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 58 * Self.scale)
        ])
        place(badge, over: art)
    }

    /// Glass shapes itself, since a layer that cuts it off takes the light at its edge away.
    private func round(_ view: UIView, by corner: CGFloat) {
        #if os(iOS)
        if #available(iOS 26, *), view is UIVisualEffectView {
            view.cornerConfiguration = .corners(radius: .fixed(corner))
            return
        }
        #endif
        view.clipsToBounds = true
        view.layer.cornerRadius = corner
        view.layer.cornerCurve = .continuous
    }

    private func look(_ label: UILabel, size: CGFloat, weight: UIFont.Weight, most: CGFloat, color: UIColor, lines: Int) {
        label.font = Self.font(.subheadline, size: size * Self.scale, weight: weight, most: most * Self.scale)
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

    private func place(_ badge: UIView, over art: UIView) {
        let side = 13 * Self.scale
        badge.backgroundColor = BoardPalette.shell.uiColor
        badge.layer.cornerRadius = side / 2
        badge.layer.borderWidth = 2 * Self.scale
        badge.layer.borderColor = UIColor.white.cgColor
        badge.isHidden = true
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: side),
            badge.heightAnchor.constraint(equalToConstant: side),
            badge.centerXAnchor.constraint(equalTo: art.trailingAnchor, constant: -4 * Self.scale),
            badge.centerYAnchor.constraint(equalTo: art.topAnchor, constant: 4 * Self.scale)
        ])
    }

    // MARK: What it says

    func say(_ title: String, _ detail: String, hasNews: Bool = false) {
        self.title.text = title
        self.detail.text = detail
        badge.isHidden = !hasNews
        accessibilityLabel = BoardVoice.sentences([title, detail])
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard case .painted(let top, let bottom) = ground else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.frame = back.bounds
        backdrop.colors = [top, bottom].map { $0.uiColor.resolvedColor(with: traitCollection).cgColor }
        CATransaction.commit()
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        systemLayoutSizeFitting(CGSize(width: size.width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    }

    // MARK: Under a finger

    /// What a tap does.
    func open() {}

    @objc func tapped() {
        open()
    }

    /// How large the card is drawn while no finger is on it. What it holds grows and not the view itself, whose frame a host may set at any time.
    private var restingScale: CATransform3D {
        #if os(tvOS)
        isFocused ? CATransform3DMakeScale(1.06, 1.06, 1) : CATransform3DIdentity
        #else
        CATransform3DIdentity
        #endif
    }

    /// Glass stays as it is under a finger and only what lies in it fades.
    private var pressedAlpha: CGFloat {
        if case .glass = ground { 0.6 } else { 0.92 }
    }

    public override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.layer.sublayerTransform = self.isHighlighted && !UIAccessibility.isReduceMotionEnabled ? CATransform3DMakeScale(0.975, 0.975, 1) : self.restingScale
                self.stage.alpha = self.isHighlighted ? self.pressedAlpha : 1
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
            self.back.layer.borderWidth = self.isFocused ? 5 : 1
            self.back.layer.borderColor = UIColor(white: 1, alpha: self.isFocused ? 0.95 : 0.14).cgColor
        }
    }
    #endif
}

#if os(iOS)
extension MidgarEntryTile: UIPointerInteractionDelegate {
    public func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: self)))
    }
}
#endif
#endif
