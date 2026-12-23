#if canImport(UIKit) && os(iOS)
import UIKit

/// What a window looks like: a view of the app's own, moving, under a card's rounded corners, with its name and what goes
/// on in it over its foot, where the window darkens so they read over anything. It is drawn dark in every appearance, as
/// a window onto somewhere is. The sidebar shows it for a ``MidgarSidebarWindow``; an app whose wide windows have a
/// sidebar of the system's own puts the same view in that one's cell, so both open onto the same thing.
@available(iOS 17.0, *)
@MainActor
public final class MidgarSidebarWindowView: UIView {
    /// The app's moving view, behind the words and as large as the window; the picture is what is seen without one.
    public var liveView: UIView? {
        didSet {
            guard liveView !== oldValue else { return }
            if oldValue?.superview === self { oldValue?.removeFromSuperview() }
            guard let liveView else { return }
            liveView.frame = bounds
            liveView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            liveView.isUserInteractionEnabled = false
            insertSubview(liveView, aboveSubview: picture)
        }
    }
    let picture = UIImageView()
    /// Told each time the window has taken its size, for whoever makes its picture to fit.
    var onLayout: (() -> Void)?
    private let shade = MidgarSidebarWindowShade()
    private let mark = UIImageView()
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.windowTitle, .white, lines: 1)
    private let detailLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.windowDetail, UIColor.white.withAlphaComponent(0.82), lines: 1)
    private let live = MidgarSidebarLiveMark(tint: .white)
    private let lock = MidgarSidebarLockMark()
    private var tall: NSLayoutConstraint?

    override public init(frame: CGRect) {
        super.init(frame: frame)
        overrideUserInterfaceStyle = .dark
        backgroundColor = MidgarSidebarStyle.windowGround
        layer.cornerRadius = MidgarSidebarStyle.cardRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        isUserInteractionEnabled = false
        picture.contentMode = .scaleAspectFill
        for view in [picture, shade] as [UIView] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
        }
        lock.tintColor = .white
        let words = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        words.axis = .vertical
        words.spacing = 1
        let foot = UIStackView(arrangedSubviews: [mark, words, live, lock])
        foot.spacing = 8
        foot.alignment = .center
        foot.translatesAutoresizingMaskIntoConstraints = false
        mark.tintColor = .white
        mark.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.windowTitle)
        for view in [mark, live, lock] as [UIView] {
            view.setContentHuggingPriority(.required, for: .horizontal)
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        addSubview(foot)
        let inset = MidgarSidebarStyle.cardInset
        NSLayoutConstraint.activate([
            foot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            foot.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            foot.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset + 2),
            foot.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: inset),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override public func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    /// Draws `window`'s words and marks, and takes its shape once it lies in constraints of its owner's.
    public func show(_ window: MidgarSidebarWindow, isLocked: Bool = false) {
        let multiplier = 1 / CGFloat(max(0.5, window.aspect))
        if tall?.multiplier != multiplier {
            tall?.isActive = false
            let tall = heightAnchor.constraint(equalTo: widthAnchor, multiplier: multiplier)
            tall.priority = .required - 1
            tall.isActive = true
            self.tall = tall
        }
        mark.image = UIImage(systemName: window.symbol)
        titleLabel.text = window.title
        detailLabel.text = window.detail
        detailLabel.isHidden = window.detail?.isEmpty ?? true
        lock.isHidden = !isLocked
        live.isHidden = !window.isLive || isLocked
    }

    /// Gives under a finger, and comes back when it lifts.
    public func press(_ isDown: Bool) {
        UIView.animate(withDuration: isDown ? 0.12 : 0.28, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = isDown ? CGAffineTransform(scaleX: 0.975, y: 0.975) : .identity
            self.alpha = isDown ? 0.86 : 1
        }
    }
}

/// A window across the panel: one button, for a finger and for VoiceOver.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarWindowCell: UICollectionViewListCell {
    private let glass = MidgarSidebarWindowView()
    private var liveArt: MidgarSidebarArt?
    private var load = MidgarSidebarPictureLoad()
    private var shown: MidgarSidebarWindow?
    private weak var pictures: MidgarSidebarPictures?
    private var drawnSize: CGSize = .zero
    private var isPressed = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundConfiguration = .clear()
        isAccessibilityElement = true
        accessibilityTraits = .button
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.onLayout = { [weak self] in self?.paint() }
        contentView.addSubview(glass)
        let gap = MidgarSidebarStyle.cardGap
        let bottom = glass.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -gap)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: contentView.topAnchor, constant: gap),
            bottom,
            glass.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -MidgarSidebarStyle.rowHighlightTrailingInset),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        backgroundConfiguration = .clear()
        guard state.isHighlighted != isPressed else { return }
        isPressed = state.isHighlighted
        glass.press(isPressed)
    }

    func show(_ window: MidgarSidebarWindow, lockedLabel: String?, pictures: MidgarSidebarPictures) {
        shown = window
        self.pictures = pictures
        glass.show(window, isLocked: lockedLabel != nil)
        accessibilityLabel = lockedLabel ?? window.spokenLabel ?? window.title
        let value = [window.detail, window.isLive ? MidgarUIStrings.active : nil].compactMap { $0 }.joined(separator: ", ")
        accessibilityValue = value.isEmpty ? nil : value
        accessibilityUserInputLabels = [window.title]
        if window.art != liveArt || glass.liveView == nil {
            liveArt = window.art
            glass.liveView = pictures.live?(window.art)
        }
        drawnSize = .zero
        glass.setNeedsLayout()
    }

    /// Asks for the picture at the size the window has taken, while nothing moves in front of it.
    private func paint() {
        let size = CGSize(width: glass.bounds.width.rounded(), height: glass.bounds.height.rounded())
        guard size.width > 0, size.height > 0, size != drawnSize, let shown, glass.liveView == nil else { return }
        drawnSize = size
        let slot = MidgarSidebarPictures.Slot(art: shown.art, size: size, radius: 0, scale: traitCollection.displayScale)
        load.show(slot, from: pictures) { [weak self] in self?.glass.picture.image = $0 }
    }
}

/// What darkens a window's foot under its words.
private final class MidgarSidebarWindowShade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let layer = layer as? CAGradientLayer else { return }
        layer.colors = [0, 0.10, 0.72].map { UIColor.black.withAlphaComponent($0).cgColor }
        layer.locations = [0.42, 0.62, 1]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
#endif
