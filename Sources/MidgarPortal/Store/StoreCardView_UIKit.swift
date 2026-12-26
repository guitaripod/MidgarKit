#if os(iOS)
import MidgarOffers
import MidgarUI
import UIKit

/// One thing on a shelf: its icon or symbol, what it is, what it costs where that is known, and what a tap does. All of it is one button.
@MainActor
final class StoreCardView: PortalTapControl {
    var onTap: (() -> Void)?
    private(set) var card: StoreRoom.Card?

    private let ground = CAGradientLayer()
    private let picture = UIImageView()
    private let emblem = UIView()
    private let title = StoreFont.label(19, .bold, .headline)
    private let body = StoreFont.label(15, .regular, .subheadline, white: 0.76)
    private let price = StoreFont.label(17, .bold, .headline)
    private let detail = StoreFont.label(13, .medium, .footnote, white: 0.6)
    private let stars = StoreFont.label(15, .semibold, .subheadline)
    private let pill = StorePill()
    private let foot = UIStackView()
    private var pictureShown: URL?

    private static let icon: CGFloat = 56

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 26
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        clipsToBounds = true
        ground.startPoint = CGPoint(x: 0, y: 0)
        ground.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(ground)
        pill.isUserInteractionEnabled = false
        arrange()
        isAccessibilityElement = true
        accessibilityTraits = .button
        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .primaryActionTriggered)
        registerForSizes()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func arrange() {
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.isHidden = true
        let words = UIStackView(arrangedSubviews: [title, body])
        words.axis = .vertical
        words.spacing = 4
        let head = UIStackView(arrangedSubviews: [emblem, words])
        head.spacing = 14
        head.alignment = .top
        let cost = UIStackView(arrangedSubviews: [price, stars, detail])
        cost.axis = .vertical
        cost.spacing = 2
        foot.addArrangedSubview(cost)
        foot.addArrangedSubview(pill)
        foot.spacing = 12
        foot.alignment = .center
        let inside = UIStackView(arrangedSubviews: [head, foot])
        inside.axis = .vertical
        inside.spacing = 14
        inside.isLayoutMarginsRelativeArrangement = true
        inside.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        let all = UIStackView(arrangedSubviews: [picture, inside])
        all.axis = .vertical
        all.isUserInteractionEnabled = false
        all.translatesAutoresizingMaskIntoConstraints = false
        addSubview(all)
        cost.setContentHuggingPriority(.defaultLow, for: .horizontal)
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            all.topAnchor.constraint(equalTo: topAnchor), all.bottomAnchor.constraint(equalTo: bottomAnchor),
            all.leadingAnchor.constraint(equalTo: leadingAnchor), all.trailingAnchor.constraint(equalTo: trailingAnchor),
            emblem.widthAnchor.constraint(equalToConstant: Self.icon), emblem.heightAnchor.constraint(equalToConstant: Self.icon),
            picture.heightAnchor.constraint(equalTo: picture.widthAnchor, multiplier: 0.5)
        ])
    }

    private func registerForSizes() {
        NotificationCenter.default.addObserver(self, selector: #selector(sizeChanged), name: UIContentSizeCategory.didChangeNotification, object: nil)
        sizeChanged()
    }

    /// The price stands beside the button while both fit, and above it in large letters.
    @objc private func sizeChanged() {
        let isLarge = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        foot.axis = isLarge ? .vertical : .horizontal
        foot.alignment = isLarge ? .fill : .center
    }

    func show(_ next: StoreRoom.Card) {
        guard next != card else { return }
        let isNewLook = next.tint != card?.tint || next.id != card?.id
        card = next
        title.text = next.title
        body.text = next.body
        body.isHidden = next.body.isEmpty
        price.attributedText = next.price.map { cost($0, insteadOf: next.regular) }
        price.isHidden = next.price == nil
        stars.attributedText = next.stars.map(starred)
        stars.isHidden = next.stars == nil
        detail.text = next.detail
        detail.isHidden = next.detail == nil
        pill.show(next.action, tint: next.tint)
        accessibilityLabel = next.spoken
        if isNewLook { dress(next) }
        load(next)
    }

    private func cost(_ price: String, insteadOf regular: String?) -> NSAttributedString {
        let line = NSMutableAttributedString(string: price)
        if let regular {
            line.append(NSAttributedString(string: "  "))
            line.append(NSAttributedString(string: regular, attributes: [
                .strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: UIColor(white: 1, alpha: 0.55), .font: StoreFont.rounded(15, .medium, .subheadline)
            ]))
        }
        return line
    }

    /// A golden star, and what it is worth beside it.
    private func starred(_ worth: String) -> NSAttributedString {
        let star = NSTextAttachment()
        star.image = UIImage(systemName: "star.fill", withConfiguration: UIImage.SymbolConfiguration(font: stars.font, scale: .small))?.withTintColor(PortalCardView.gold)
        let line = NSMutableAttributedString(attachment: star)
        line.append(NSAttributedString(string: " \(worth)"))
        line.addAttributes([.foregroundColor: PortalCardView.gold, .font: stars.font ?? .preferredFont(forTextStyle: .subheadline)], range: NSRange(location: 0, length: line.length))
        return line
    }

    private func dress(_ card: StoreRoom.Card) {
        ground.colors = [card.tint.darkened(0.45).withAlpha(0.95), card.tint.darkened(0.78).withAlpha(0.95)].map(\.cgColor)
        layer.borderColor = card.tint.lightened(0.3).withAlpha(0.35).cgColor
        emblem.subviews.forEach { $0.removeFromSuperview() }
        let sign: UIView = switch card.goods {
        case .app(let app): YourMidgarIconView(app: app, side: Self.icon)
        case .offer, .given: StoreSymbol(card.symbol, tint: card.tint, side: Self.icon)
        }
        emblem.addSubview(sign)
        NSLayoutConstraint.activate([sign.topAnchor.constraint(equalTo: emblem.topAnchor), sign.leadingAnchor.constraint(equalTo: emblem.leadingAnchor)])
    }

    /// The campaign's own picture above the words, for a thing that has to be seen.
    private func load(_ card: StoreRoom.Card) {
        guard case .offer(let offer) = card.goods, let url = offer.look.art.first else {
            picture.isHidden = true
            return
        }
        guard url != pictureShown else { return }
        pictureShown = url
        let scale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 2
        Task { [weak self] in
            guard let image = await midgarLoadImage(url, maxPixel: 560, scale: scale), let self, self.card?.id == card.id else { return }
            picture.image = image
            picture.isHidden = false
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.frame = bounds
        CATransaction.commit()
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.transform = self.isHighlighted && !UIAccessibility.isReduceMotionEnabled ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
                self.alpha = self.isHighlighted ? 0.85 : 1
            }
        }
    }
}

/// A campaign's symbol on a tile of its colour, the size of an app's icon.
private final class StoreSymbol: UIView {
    init(_ name: String, tint: PortalColor, side: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = tint.uiColor
        layer.cornerRadius = side * 0.225
        layer.cornerCurve = .continuous
        let image = UIImage(systemName: name) ?? UIImage(systemName: "sparkles")
        let symbol = UIImageView(image: image?.withConfiguration(UIImage.SymbolConfiguration(pointSize: side * 0.42, weight: .semibold)))
        symbol.tintColor = StorePill.ink(on: tint)
        symbol.contentMode = .center
        symbol.frame = CGRect(x: 0, y: 0, width: side, height: side)
        addSubview(symbol)
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// The lit capsule that says what a tap does. It takes the colour of what it belongs to, and letters that can be read on it.
@MainActor
final class StorePill: UIButton {
    convenience init() {
        self.init(configuration: .filled())
        configuration?.cornerStyle = .capsule
        configuration?.contentInsets = NSDirectionalEdgeInsets(top: 11, leading: 20, bottom: 11, trailing: 20)
        configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { old in
            var new = old
            new.font = StoreFont.rounded(15, .heavy, .subheadline)
            return new
        }
        configuration?.titleAlignment = .center
        configurationUpdateHandler = { $0.alpha = $0.isHighlighted ? 0.7 : 1 }
    }

    func show(_ title: String, tint: PortalColor) {
        configuration?.title = title
        configuration?.baseBackgroundColor = tint.uiColor
        configuration?.baseForegroundColor = Self.ink(on: tint)
    }

    static func ink(on tint: PortalColor) -> UIColor {
        tint.isPale ? UIColor(white: 0.05, alpha: 1) : .white
    }
}
#endif
