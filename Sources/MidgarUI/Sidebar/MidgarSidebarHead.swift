#if canImport(UIKit) && os(iOS)
import UIKit

/// The head of the sidebar: an avatar and a name over a subtitle, and a chevron. It opens the account or Settings. Its
/// type and avatar grow with Dynamic Type all the way; at the accessibility sizes it stacks the avatar above the text,
/// which then wraps at the head's full width, and the panel lets it scroll away with the list.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarHeaderButton: MidgarTapControl {
    private let avatar = MidgarSidebarAvatar()
    private let nameLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.name, MidgarSidebarStyle.label, lines: 2)
    private let subtitleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.subtitle, MidgarSidebarStyle.secondaryLabel, lines: 3)
    private let text = UIStackView()
    private let marks = UIStackView()
    private var shownMarks: [MidgarSidebarMark] = []
    private let chevron = MidgarSidebarCardCell.chevron()
    private let row = UIStackView()
    private lazy var widening = text.widthAnchor.constraint(equalTo: row.widthAnchor)

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        avatar.isUserInteractionEnabled = false
        text.addArrangedSubview(nameLabel)
        text.addArrangedSubview(subtitleLabel)
        text.axis = .vertical
        text.spacing = MidgarSidebarStyle.cardLineSpacing
        marks.spacing = MidgarSidebarStyle.cardLineSpacing * 3
        marks.isHidden = true
        for view in [avatar, text, marks, chevron] {
            row.addArrangedSubview(view)
        }
        row.spacing = MidgarSidebarStyle.headerSpacing
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        let padding = MidgarSidebarStyle.headerPadding
        let bottom = row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -padding.bottom)
        bottom.priority = .init(999)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: padding.top),
            bottom,
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding.left),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding.right),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "sidebar.profile"
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (head: MidgarSidebarHeaderButton, _: UITraitCollection) in
            head.fitTextSize()
        }
        fitTextSize()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Whether the avatar stands above the text, as it does at the accessibility text sizes.
    var isStacked: Bool { row.axis == .vertical }

    /// Sets the avatar, the text and the chevron side by side and centred, or, at the accessibility text sizes, the
    /// avatar above text as wide as the head, in as many lines as it needs, and no chevron.
    private func fitTextSize() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        row.axis = stacked ? .vertical : .horizontal
        row.alignment = stacked ? .leading : .center
        chevron.isHidden = stacked
        widening.isActive = stacked
        nameLabel.numberOfLines = stacked ? 0 : 2
        subtitleLabel.numberOfLines = stacked ? 0 : 3
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? MidgarSidebarStyle.pressedAlpha : 1 }
    }

    func show(_ header: MidgarSidebarHeader, pictures: MidgarSidebarPictures?) {
        avatar.show(name: header.name, art: header.avatar, pictures: pictures)
        nameLabel.text = header.name
        subtitleLabel.text = header.subtitle
        subtitleLabel.isHidden = header.subtitle.isEmpty
        show(header.marks)
        accessibilityLabel = header.spokenLabel
        accessibilityValue = Self.spokenValue(of: header)
        accessibilityUserInputLabels = [header.spokenLabel, header.name].filter { !$0.isEmpty }
    }

    private func show(_ marks: [MidgarSidebarMark]) {
        guard marks != shownMarks else { return }
        shownMarks = marks
        self.marks.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for mark in marks {
            let view = UIImageView(image: UIImage(systemName: mark.symbol))
            view.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.subtitle)
            view.adjustsImageSizeForAccessibilityContentSizeCategory = true
            view.tintColor = mark.tint?.uiColor ?? MidgarSidebarStyle.secondaryLabel
            view.setContentHuggingPriority(.required, for: .horizontal)
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
            self.marks.addArrangedSubview(view)
        }
        self.marks.isHidden = marks.isEmpty
    }

    /// What VoiceOver reads after the label: the name, the line under it and the marks, leaving out the name when
    /// the label already is the name, so "Flaccy" is not read twice.
    static func spokenValue(of header: MidgarSidebarHeader) -> String? {
        let parts = (header.spokenLabel == header.name ? [] : [header.name]) + [header.subtitle] + header.marks.map(\.spokenLabel)
        let value = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        return value.isEmpty ? nil : value
    }
}

/// A round picture, or the app's own icon while there is none, or the initials of a name on the accent's gradient where
/// the app has no icon to read.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarAvatar: UIView {
    private let gradient = CAGradientLayer()
    private let initials = UILabel()
    private let picture = UIImageView()
    private var art: MidgarSidebarArt?
    private weak var pictures: MidgarSidebarPictures?
    private var load = MidgarSidebarPictureLoad()
    private var sides: [NSLayoutConstraint] = []

    init() {
        super.init(frame: .zero)
        layer.insertSublayer(gradient, at: 0)
        layer.masksToBounds = true
        gradient.startPoint = CGPoint(x: 0.43, y: 0)
        gradient.endPoint = CGPoint(x: 0.57, y: 1)
        initials.font = MidgarSidebarStyle.initials
        initials.textColor = MidgarSidebarStyle.onAvatar
        initials.adjustsFontForContentSizeCategory = true
        picture.contentMode = .scaleAspectFill
        picture.isHidden = true
        for view in [initials, picture] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let side = MidgarSidebarStyle.avatarDiameter
        sides = [widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side)]
        NSLayoutConstraint.activate(sides + [
            initials.centerXAnchor.constraint(equalTo: centerXAnchor),
            initials.centerYAnchor.constraint(equalTo: centerYAnchor),
            picture.topAnchor.constraint(equalTo: topAnchor),
            picture.bottomAnchor.constraint(equalTo: bottomAnchor),
            picture.leadingAnchor.constraint(equalTo: leadingAnchor),
            picture.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: MidgarSidebarAvatar, _: UITraitCollection) in view.paint() }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: MidgarSidebarAvatar, _: UITraitCollection) in view.fitTextSize() }
        paint()
        fitTextSize()
    }

    /// Grows the circle as the initials in it grow with Dynamic Type, so they always fit it as they do at the default size.
    private func fitTextSize() {
        sides.forEach { $0.constant = side }
        loadPicture()
    }

    private var side: CGFloat {
        UIFontMetrics(forTextStyle: .headline).scaledValue(for: MidgarSidebarStyle.avatarDiameter, compatibleWith: traitCollection).rounded()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        layer.cornerRadius = bounds.width / 2
    }

    func show(name: String, art: MidgarSidebarArt?, pictures: MidgarSidebarPictures?) {
        let letters = Self.initials(of: name)
        initials.text = letters.isEmpty ? "?" : letters
        let keepsPicture = art != nil && art == self.art && pictures === self.pictures
        self.art = art
        self.pictures = pictures
        if !keepsPicture { showIcon() }
        loadPicture()
    }

    /// Whether the round picture is on show, the app's own or its icon, rather than the initials.
    var showsPicture: Bool { !picture.isHidden && picture.image != nil }

    /// The icon the app wears now, an alternate one a person picked included, standing in for a missing picture.
    private func showIcon() {
        let icon = art == nil ? Self.appIcon() : nil
        picture.image = icon
        picture.isHidden = icon == nil
        picture.transform = icon == nil ? .identity : CGAffineTransform(scaleX: Self.iconBleed, y: Self.iconBleed)
        initials.isHidden = icon != nil
    }

    /// How far the icon is drawn past the circle, so the light rim an icon file carries at its edge falls outside it.
    static let iconBleed: CGFloat = 1.12

    /// The app's current icon as the system stores it in the bundle, or nil for an app whose catalog keeps none.
    static func appIcon(bundle: Bundle = .main, alternate: String? = UIApplication.shared.alternateIconName) -> UIImage? {
        let icons = bundle.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let entry = alternate.flatMap { (icons?["CFBundleAlternateIcons"] as? [String: Any])?[$0] as? [String: Any] }
            ?? icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let files = (entry?["CFBundleIconFiles"] as? [String]) ?? []
        let named = entry?["CFBundleIconName"] as? String
        for name in files.reversed() + [named, alternate].compactMap({ $0 }) {
            if let image = UIImage(named: name, in: bundle, with: nil) { return image }
        }
        return nil
    }

    /// Shows the avatar's picture, made round at the circle's size, over the initials once it has come.
    private func loadPicture() {
        let side = side
        let slot = art.map { MidgarSidebarPictures.Slot(art: $0, size: CGSize(width: side, height: side), radius: side / 2, scale: traitCollection.displayScale) }
        guard slot != nil else { return load.show(nil, from: pictures) { _ in } }
        load.show(slot, from: pictures) { [weak self] image in
            self?.picture.transform = .identity
            self?.picture.image = image
            self?.picture.isHidden = image == nil
        }
    }

    /// The first letter of the first and last words of `name`, as a monogram shows them: "Marcus Ahlberg" is "MA".
    static func initials(of name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).filter { $0.first?.isLetter == true || $0.first?.isNumber == true }
        let letters = [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first }
        return String(letters).uppercased()
    }

    private func paint() {
        gradient.colors = MidgarSidebarStyle.avatarGradient.map { $0.resolvedColor(with: traitCollection).cgColor }
    }
}

/// The foot of the sidebar: the app's mark and version, in the footnote's size and colour. A tap opens About.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarFooterCell: UICollectionViewListCell {
    private var loaded: UIImage?
    private var load = MidgarSidebarPictureLoad()
    private var footer: MidgarSidebarFooter?

    func show(_ footer: MidgarSidebarFooter, pictures: MidgarSidebarPictures?) {
        self.footer = footer
        backgroundConfiguration = MidgarSidebarPanel.rowBackground()
        accessibilityLabel = footer.spokenLabel
        accessibilityValue = footer.spokenValue
        accessibilityIdentifier = "sidebar.about"
        let side = MidgarSidebarStyle.footerMarkSide
        let slot = footer.art.map {
            MidgarSidebarPictures.Slot(art: $0, size: CGSize(width: side, height: side), radius: MidgarSidebarStyle.artRadius($0.shape, side: side), scale: traitCollection.displayScale)
        }
        load.show(slot, from: pictures) { [weak self] image in
            self?.loaded = image
            self?.apply()
        }
        apply()
    }

    private func apply() {
        guard let footer else { return }
        var content = UIListContentConfiguration.sidebarCell()
        content.text = footer.text
        content.textProperties.font = MidgarSidebarStyle.footer
        content.textProperties.color = MidgarSidebarStyle.secondaryLabel
        content.image = loaded ?? footer.symbol.flatMap { UIImage(systemName: $0) }
        if let tint = footer.tint { content.imageProperties.tintColor = tint.uiColor }
        let side = MidgarSidebarStyle.footerMarkSide
        content.imageProperties.maximumSize = loaded == nil ? .zero : CGSize(width: side, height: side)
        content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.footer, scale: .large)
        contentConfiguration = content
    }
}
#endif
