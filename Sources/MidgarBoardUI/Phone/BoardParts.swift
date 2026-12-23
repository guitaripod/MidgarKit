#if os(iOS) || os(visionOS)
import MidgarUI
import UIKit

extension UILabel {
    /// A label in a style of the theme. It grows with the person's text size and wraps instead of cutting words off.
    static func board(_ text: String = "", _ style: MidgarTextStyle, _ color: UIColor, theme: MidgarTheme, lines: Int = 0) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = theme.uiFont(style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = lines
        return label
    }
}

/// A text in the middle of the screen whose lines are about equally long, so that no single word is left over for the last one. Where the words are large it runs from the leading edge over the whole width.
final class BoardBalancedLabel: UIView {
    let label: UILabel
    private var height: CGFloat = 0

    init(_ text: String = "", _ style: MidgarTextStyle, _ color: UIColor, theme: MidgarTheme) {
        label = .board(text, style, color, theme: theme)
        super.init(frame: .zero)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var text: String? {
        get { label.text }
        set {
            guard newValue != label.text else {
                return
            }
            label.text = newValue
            setNeedsLayout()
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isLarge = traitCollection.isAccessibilitySize
        label.textAlignment = isLarge ? .natural : .center
        let needed = height(at: bounds.width)
        let width = isLarge ? bounds.width : BoardBalance.width(in: bounds.width) { height(at: $0) }
        label.frame = CGRect(x: (bounds.width - width) / 2, y: 0, width: width, height: needed)
        if needed != height {
            height = needed
            invalidateIntrinsicContentSize()
        }
    }

    private func height(at width: CGFloat) -> CGFloat {
        ceil(label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }
}

extension UIStackView {
    /// A stack that keeps its own margins wherever it is on the screen, also where a bar covers it.
    static func board(_ axis: NSLayoutConstraint.Axis, spacing: CGFloat, alignment: Alignment = .fill, _ views: [UIView] = []) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = axis
        stack.spacing = spacing
        stack.alignment = alignment
        stack.insetsLayoutMarginsFromSafeArea = false
        return stack
    }

    func removeAll() {
        for view in arrangedSubviews {
            view.removeFromSuperview()
        }
    }

    /// Holds exactly these views in this order. Those already in their place stay untouched.
    func hold(_ views: [UIView]) {
        for view in arrangedSubviews where !views.contains(view) {
            view.removeFromSuperview()
        }
        for (index, view) in views.enumerated() where index >= arrangedSubviews.count || arrangedSubviews[index] !== view {
            insertArrangedSubview(view, at: index)
        }
    }
}

extension UIView {
    /// Fills this view with another one, at a distance from its edges.
    func fill(with view: UIView, insets: NSDirectionalEdgeInsets = .zero) {
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.leading),
            view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.trailing),
            view.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom)
        ])
    }
}

extension UITargetedPreview {
    /// What a long press lifts off the page: the view in its own round shape, on its own ground.
    static func board(_ view: UIView, corner: CGFloat, ground: UIColor = .clear) -> UITargetedPreview? {
        guard view.window != nil else {
            return nil
        }
        let look = UIPreviewParameters()
        look.backgroundColor = ground
        look.visiblePath = UIBezierPath(roundedRect: view.bounds, cornerRadius: corner)
        return UITargetedPreview(view: view, parameters: look)
    }
}

extension UILayoutPriority {
    /// Gives way only to what is required, not even to what a stack view adds for texts side by side.
    static let almostRequired = UILayoutPriority(999)
}

extension UITraitCollection {
    var isAccessibilitySize: Bool {
        preferredContentSizeCategory.isAccessibilityCategory
    }
}

/// A surface that holds rows or words, rounded and in the theme's colour. With Increase Contrast on it gets an outline.
final class BoardCard: UIView {
    let stack = UIStackView.board(.vertical, spacing: 0)
    private let theme: MidgarTheme
    private var lines: [UIView] = []

    init(theme: MidgarTheme, padding: CGFloat = 0, spacing: CGFloat = 0) {
        self.theme = theme
        super.init(frame: .zero)
        stack.spacing = spacing
        backgroundColor = theme.uiSurface
        layer.cornerRadius = theme.radius.card
        layer.cornerCurve = .continuous
        clipsToBounds = true
        fill(with: stack, insets: NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.borderWidth = traitCollection.accessibilityContrast == .high ? 1 : 0
        layer.borderColor = theme.uiSecondaryLabel.resolvedColor(with: traitCollection).cgColor
    }

    /// Fills the card with rows and thin lines between them. The lines stay the same views, so they stand still while rows come and go.
    func show(_ rows: [UIView]) {
        stack.removeAll()
        while lines.count < rows.count - 1 {
            lines.append(line())
        }
        for (index, row) in rows.enumerated() {
            if index > 0 {
                stack.addArrangedSubview(lines[index - 1])
            }
            stack.addArrangedSubview(row)
        }
    }

    private func line() -> UIView {
        let holder = UIView()
        let line = UIView()
        line.backgroundColor = theme.uiSeparator
        holder.fill(with: line, insets: NSDirectionalEdgeInsets(top: 0, leading: theme.spacing.l, bottom: 0, trailing: 0))
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return holder
    }
}

/// Lets what scrolls under the composer fade into the page's background, so the words in the field are never read through others.
final class BoardShoreView: UIView {
    var color = UIColor.systemBackground {
        didSet { paint() }
    }
    /// How far down the composer ends. Nothing can be seen through from there on, so no half lines stand under it.
    var bottom: CGFloat = 0 {
        didSet {
            if bottom != oldValue {
                setNeedsLayout()
            }
        }
    }
    private let fade = BoardFadeView()
    private let ground = UIView()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        [fade, ground].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        paint()
    }

    /// Only the ground gets taller and shorter with the keyboard. The fade keeps its shape, or lines would shine through it on the way.
    override func layoutSubviews() {
        super.layoutSubviews()
        let edge = min(bounds.height, max(bottom, BoardFadeView.reach))
        fade.frame = CGRect(x: 0, y: 0, width: bounds.width, height: edge)
        ground.frame = CGRect(x: 0, y: edge, width: bounds.width, height: bounds.height - edge)
    }

    private func paint() {
        ground.backgroundColor = color
        fade.color = color.resolvedColor(with: traitCollection)
    }
}

/// A color that comes in from nothing at the top and hides everything at the bottom.
private final class BoardFadeView: UIView {
    /// How far down almost nothing can be seen through any more.
    static let reach: CGFloat = 44
    var color = UIColor.clear {
        didSet { gradient?.colors = [0, 0.85, 1].map { color.withAlphaComponent($0).cgColor } }
    }

    override class var layerClass: AnyClass {
        CAGradientLayer.self
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient?.locations = [0, NSNumber(value: Double(min(1, Self.reach / max(1, bounds.height)))), 1]
    }

    private var gradient: CAGradientLayer? {
        layer as? CAGradientLayer
    }
}

#if os(visionOS)
/// Lets what scrolls go out before it reaches the composer. A sheet on Apple Vision is glass, so there is no ground for it to fade into.
final class BoardPaneView: UIView {
    /// Where the composer begins; nil while there is none.
    var floor: CGFloat? {
        didSet { setNeedsLayout() }
    }
    private let fade = CAGradientLayer()

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let floor, bounds.height > 0 else {
            layer.mask = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.colors = [UIColor.black, .black, .clear].map(\.cgColor)
        fade.locations = [0, floor - 14, floor + 12].map { NSNumber(value: Double(max(0, $0) / bounds.height)) }
        layer.mask = fade
        CATransaction.commit()
    }
}
#endif

/// Lays views out in lines, like words, and begins a new line when one is full. The lines are centred, and begin at the leading edge where the words are large.
final class BoardFlowView: UIView {
    private let items: [UIView]
    private let spacing: CGFloat
    private var height: CGFloat = 0

    init(_ items: [UIView], spacing: CGFloat) {
        self.items = items
        self.spacing = spacing
        super.init(frame: .zero)
        items.forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let sizes = items.map { item in
            let wish = item.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude))
            return CGSize(width: ceil(wish.width), height: max(BoardButton.finger, ceil(wish.height)))
        }
        let flow = BoardFlow(sizes, in: bounds.width, spacing: spacing, isCentred: !traitCollection.isAccessibilitySize, isMirrored: effectiveUserInterfaceLayoutDirection == .rightToLeft)
        for (item, frame) in zip(items, flow.frames.map(\.integral)) {
            item.bounds.size = frame.size
            item.center = CGPoint(x: frame.midX, y: frame.midY)
        }
        if flow.height != height {
            height = flow.height
            invalidateIntrinsicContentSize()
        }
    }
}
#endif
