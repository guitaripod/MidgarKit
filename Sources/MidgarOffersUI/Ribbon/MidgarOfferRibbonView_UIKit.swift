#if canImport(UIKit) && (os(iOS) || os(visionOS))
import MidgarOffers
import MidgarUI
import UIKit

/// The ribbon: one piece of glass with the campaign's symbol, its headline, the regular price struck through under it, what it costs now, and a close button. A tap anywhere but on the close button opens the offer, and a swipe up sends it away.
@MainActor
final class MidgarOfferRibbonView: UIView {
    static let corner: CGFloat = 26
    private static let drop: CGFloat = 28
    private static let disc: CGFloat = 38
    /// How small the disc is as it sets out.
    private static let discAtFirst: CGFloat = 0.5
    fileprivate static let close: CGFloat = 44
    /// The narrowest the words get beside the price before it moves under them.
    private static let leastWords: CGFloat = 150
    /// Larger words would make the ribbon the page instead of a line above it. The offer waits on the paywall in any size.
    private static let largestWords = UIContentSizeCategory.accessibilityLarge
    /// Long enough for the screen to draw a frame between two steps, at any refresh rate.
    static let breath: Duration = .milliseconds(20)

    /// What a ribbon has to look up before it can be built, which needs no main thread and takes an iPhone XS 25 ms the first time.
    struct Findings: Sendable {
        let symbol: UIImage?
        let close: UIImage?
        let closeName: String
        /// The words before and after the regular price.
        let around: [String]
        /// All of the ribbon in one sentence, for VoiceOver.
        let spoken: String

        nonisolated init(_ offer: MidgarOffer) {
            let bold = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            symbol = UIImage(systemName: offer.look.symbol, withConfiguration: bold) ?? UIImage(systemName: "sparkles", withConfiguration: bold)
            close = UIImage(systemName: "xmark")
            closeName = MidgarUIStrings.close
            around = offer.regular.map { MidgarOffersUIStrings.aroundRegularPrice($0.displayPrice) }.map { [$0.before, $0.after] } ?? []
            spoken = [offer.title, offer.regular.map { MidgarOffersUIStrings.regularPrice($0.displayPrice) }, offer.price?.displayPrice, offer.regular == nil ? offer.body : nil]
                .compactMap { $0 }
                .joined(separator: ". ")
        }
    }

    let offer: MidgarOffer
    private let found: Findings
    private let theme: MidgarTheme
    private let tint: MidgarColor
    /// Hears how the ribbon ended.
    var onEnd: @MainActor (MidgarBanner.End) -> Void
    private let effect: UIVisualEffect?
    private let glass = UIVisualEffectView(effect: nil)
    private let gleam = MidgarOfferGleam()
    private let surface = MidgarTapControl()
    private let mark = UIImageView()
    private let row = UIStackView()
    private let words = UIStackView()
    private lazy var price = cost()
    private(set) var isLeaving = false
    private lazy var timer = MidgarBannerTimer(
        lifetime: .seconds(MidgarOfferRibbonDirector.lifetime),
        isUnhurried: { UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning },
        onEnd: { [weak self] in self?.leave(.faded) }
    )

    /// - Parameters:
    ///   - effect: What the ribbon is made of; glass where the system has it, a thin material before. Render tests pass a material, since a layer render draws no glass.
    ///   - found: What was looked up for it ahead of time. ``prepared(for:theme:width:)`` passes it and furnishes the bare glass a frame later.
    init(offer: MidgarOffer, theme: MidgarTheme, effect: UIVisualEffect? = nil, found: Findings? = nil, onEnd: @escaping @MainActor (MidgarBanner.End) -> Void = { _ in }) {
        self.offer = offer
        self.found = found ?? Findings(offer)
        self.theme = theme
        self.onEnd = onEnd
        self.effect = effect ?? Self.material()
        tint = offer.look.color
        super.init(frame: .zero)
        maximumContentSizeCategory = Self.largestWords
        buildGlass()
        if found == nil {
            furnish()
        }
    }

    private func furnish() {
        buildContent()
        listen()
    }

    /// The ribbon ready to land, made in steps with a frame between them. Built in one go it held an iPhone XS up for 80 ms.
    static func prepared(for offer: MidgarOffer, theme: MidgarTheme, width: CGFloat) async -> MidgarOfferRibbonView {
        let found = await Task.detached(priority: .userInitiated) { Findings(offer) }.value
        let ribbon = MidgarOfferRibbonView(offer: offer, theme: theme, found: found)
        try? await Task.sleep(for: breath)
        ribbon.furnish()
        try? await Task.sleep(for: breath)
        ribbon.fit(width: width)
        let height = ribbon.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        ribbon.frame = CGRect(x: 0, y: 0, width: width, height: height)
        ribbon.layoutIfNeeded()
        try? await Task.sleep(for: breath)
        return ribbon
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Coming and going

    /// Stands where it will land from, unseen, so its words are drawn before anything moves.
    func wait() {
        surface.alpha = 0
        gleam.opacity = 0
        transform = UIAccessibility.isReduceMotionEnabled ? .identity : CGAffineTransform(translationX: 0, y: -Self.drop)
        layoutIfNeeded()
    }

    /// Lands from under the bar: the glass forms, the words come up in it, and the light runs around its edge once.
    ///
    /// - Parameter alongside: What the screen does in the same movement.
    func land(alongside: @escaping @MainActor () -> Void = {}) {
        let isStill = UIAccessibility.isReduceMotionEnabled
        wait()
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.glass.effect = self.effect
            self.surface.alpha = 1
            self.transform = .identity
            alongside()
        }
        gleam.opacity = 1
        if !isStill {
            gleam.play(after: 0.18)
            springDisc()
        }
        UIAccessibility.post(notification: .announcement, argument: found.spoken)
        timer.start()
    }

    /// The campaign's symbol comes up a little after the glass. It is the disc that moves and not the symbol in it: the first symbol effect of a run costs an iPhone XS a frame just as the ribbon sets out.
    private func springDisc() {
        mark.transform = CGAffineTransform(scaleX: Self.discAtFirst, y: Self.discAtFirst)
        UIView.animate(withDuration: 0.6, delay: 0.1, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.mark.transform = .identity
        }
    }

    /// Shows the ribbon at rest, for a render test.
    func rest() {
        glass.effect = effect
    }

    func leave(_ end: MidgarBanner.End) {
        guard !isLeaving else {
            return
        }
        isLeaving = true
        isUserInteractionEnabled = false
        timer.stop()
        onEnd(end)
        let isStill = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration: 0.26, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.glass.effect = nil
            self.surface.alpha = 0
            self.gleam.opacity = 0
            self.transform = isStill ? .identity : CGAffineTransform(translationX: 0, y: -Self.drop)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit(width: bounds.width)
        gleam.fit(bounds, radius: Self.corner)
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: Self.corner).cgPath
    }

    // MARK: Building

    private static func material() -> UIVisualEffect {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            return UIGlassEffect(style: .regular)
        }
        #endif
        return UIBlurEffect(style: .systemThinMaterial)
    }

    private func buildGlass() {
        glass.clipsToBounds = true
        glass.layer.cornerRadius = Self.corner
        glass.layer.cornerCurve = .continuous
        glass.isUserInteractionEnabled = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 6)
        fill(self, with: glass)
        layer.addSublayer(gleam)
        paintGleam()
    }

    private func paintGleam() {
        gleam.paint(tint.uiColor.resolvedColor(with: traitCollection).cgColor)
    }

    private func buildContent() {
        fill(self, with: surface)
        words.axis = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.addArrangedSubview(title())
        secondLine().map(words.addArrangedSubview)
        row.alignment = .center
        row.spacing = theme.spacing.m
        row.isUserInteractionEnabled = false
        [disc(), words, price].forEach(row.addArrangedSubview)
        row.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(row)
        let close = closeButton()
        close.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(close)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: surface.topAnchor, constant: theme.spacing.m),
            row.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -theme.spacing.m),
            row.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: theme.spacing.m),
            row.trailingAnchor.constraint(equalTo: close.leadingAnchor),
            close.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            close.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: Self.close),
            close.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.close),
            surface.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        surface.isAccessibilityElement = false
        accessibilityElements = [speaker(), close]
    }

    private func fill(_ parent: UIView, with child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor)
        ])
    }

    /// The campaign's symbol on its colour.
    private func disc() -> UIView {
        mark.image = found.symbol
        mark.tintColor = tint.ink.uiColor
        mark.contentMode = .center
        mark.backgroundColor = tint.uiColor
        mark.layer.cornerRadius = Self.disc / 2
        mark.isAccessibilityElement = false
        mark.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            mark.widthAnchor.constraint(equalToConstant: Self.disc),
            mark.heightAnchor.constraint(equalToConstant: Self.disc)
        ])
        return mark
    }

    /// The second line's ink. Whatever the screen shows lies under the glass, a cover as often as a plain page, so it is the first line's own, a little lighter, and not the system's secondary grey.
    private var quietInk: UIColor {
        theme.uiLabel.withAlphaComponent(0.8)
    }

    private func title() -> UILabel {
        let label = line(theme.uiFont(.subheadline, weight: .semibold), theme.uiLabel, lines: 4)
        label.text = offer.title
        return label
    }

    /// The regular price, struck through, or without one the campaign's own sentence, which gets a line more.
    private func secondLine() -> UILabel? {
        let label = line(theme.uiFont(.footnote), quietInk, lines: offer.regular == nil ? 3 : 2)
        guard let regular = offer.regular?.displayPrice else {
            label.text = offer.body
            return label
        }
        let text = NSMutableAttributedString(string: found.around.first ?? "")
        text.append(NSAttributedString(string: regular, attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue]))
        text.append(NSAttributedString(string: found.around.last ?? ""))
        label.attributedText = text
        return label
    }

    private func line(_ font: UIFont, _ color: UIColor, lines: Int) -> UILabel {
        let label = UILabel()
        label.font = font
        label.textColor = color
        label.numberOfLines = lines
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
        return label
    }

    /// What it costs now, or without a price what a tap does, on the campaign's colour.
    private func cost() -> UIView {
        let label = line(theme.uiFont(.subheadline, weight: .bold), tint.ink.uiColor, lines: 1)
        label.text = offer.price?.displayPrice ?? offer.action
        label.textAlignment = .center
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        let pill = MidgarOfferPill()
        pill.backgroundColor = tint.uiColor
        pill.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 7),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -7),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 13),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -13)
        ])
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        return pill
    }

    private func closeButton() -> UIButton {
        var close = UIButton.Configuration.plain()
        close.image = found.close
        close.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .footnote, scale: .medium)
        close.baseForegroundColor = quietInk
        close.contentInsets = .zero
        let button = UIButton(configuration: close, primaryAction: UIAction { [weak self] _ in self?.leave(.closed) })
        button.accessibilityLabel = found.closeName
        return button
    }

    /// Gives the words the width that is left for them, so their height is right in the first layout and the ribbon lands in its final size. Where the price would leave them less than ``leastWords``, or they have an accessibility size, it goes under them.
    func fit(width: CGFloat) {
        let beside = width - 2 * theme.spacing.m - Self.disc - Self.close
        let cost = price.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
        let isStacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory || beside - theme.spacing.m - cost < Self.leastWords
        let room = max(1, isStacked ? beside : beside - theme.spacing.m - cost)
        for case let label as UILabel in words.arrangedSubviews where label.preferredMaxLayoutWidth != room {
            label.preferredMaxLayoutWidth = room
        }
        guard isStacked != (price.superview === words) else {
            return
        }
        price.removeFromSuperview()
        if isStacked {
            words.arrangedSubviews.last.map { words.setCustomSpacing(theme.spacing.s, after: $0) }
            words.addArrangedSubview(price)
        } else {
            row.addArrangedSubview(price)
        }
    }

    // MARK: Listening

    private func listen() {
        surface.addAction(UIAction { [weak self] _ in self?.leave(.acted) }, for: .primaryActionTriggered)
        surface.midgarPressable(cornerRadius: Self.corner)
        for event in [UIControl.Event.touchDown, .touchDragEnter] {
            surface.addAction(UIAction { [weak self] _ in self?.timer.hold(.touch, true) }, for: event)
        }
        for event in [UIControl.Event.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit] {
            surface.addAction(UIAction { [weak self] _ in self?.timer.hold(.touch, false) }, for: event)
        }
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipedUp))
        swipe.direction = .up
        addGestureRecognizer(swipe)
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered)))
        if #available(iOS 17.0, visionOS 1.0, *) {
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: MidgarOfferRibbonView, _: UITraitCollection) in view.setNeedsLayout() }
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: MidgarOfferRibbonView, _: UITraitCollection) in view.paintGleam() }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        paintGleam()
    }

    @objc private func swipedUp() {
        leave(.closed)
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        timer.hold(.pointer, hover.state == .began || hover.state == .changed)
    }

    // MARK: Speaking

    /// The ribbon as VoiceOver, Voice Control and Switch Control meet it: one button that says all of it.
    private func speaker() -> UIAccessibilityElement {
        let element = MidgarOfferSpeaker(ribbon: self)
        element.accessibilityLabel = found.spoken
        element.accessibilityHint = offer.action
        element.accessibilityTraits = .button
        element.accessibilityUserInputLabels = [offer.action, offer.title]
        return element
    }

    override func accessibilityPerformEscape() -> Bool {
        leave(.closed)
        return true
    }
}

/// A capsule at whatever height its words give it.
private final class MidgarOfferPill: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}

/// Stands where the ribbon is and opens it when it is activated.
private final class MidgarOfferSpeaker: UIAccessibilityElement {
    private weak var ribbon: MidgarOfferRibbonView?

    init(ribbon: MidgarOfferRibbonView) {
        self.ribbon = ribbon
        super.init(accessibilityContainer: ribbon)
    }

    override var accessibilityFrameInContainerSpace: CGRect {
        get { ribbon.map { CGRect(x: 0, y: 0, width: max(0, $0.bounds.width - MidgarOfferRibbonView.close), height: $0.bounds.height) } ?? .zero }
        set {}
    }

    override func accessibilityActivate() -> Bool {
        ribbon?.leave(.acted)
        return ribbon != nil
    }
}
#endif
