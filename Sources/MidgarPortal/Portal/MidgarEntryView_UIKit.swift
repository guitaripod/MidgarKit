#if canImport(UIKit)
import MidgarOffersUI
import UIKit

/// The doorway into the portal: a card that shows a live miniature of the honeycomb, with the
/// host's closest relatives nearest the middle. Drop it into a settings screen; tapping it opens
/// the portal with an iris that grows out of the card.
@MainActor
public final class MidgarEntryView: UIControl {
    public static let preferredHeight: CGFloat = 116 * PortalMetrics.scale

    private let config: MidgarConfig
    private let renderer: PortalRenderer
    private let backdrop = CAGradientLayer()
    private let glow = CAGradientLayer()
    private let clip = CALayer()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var ranked: [MidgarApp] = []
    private var loadedIDs: [String] = []

    public init(config: MidgarConfig = MidgarConfig(placement: "entry")) {
        self.config = config
        let scale = MidgarEntryView.displayScale()
        renderer = PortalRenderer(
            layout: PortalLayout.make(appIDs: [], pitch: 46 * PortalMetrics.scale),
            scale: scale,
            reduceMotion: UIAccessibility.isReduceMotionEnabled
        )
        super.init(frame: CGRect(x: 0, y: 0, width: 360, height: Self.preferredHeight))
        configureLayers()
        configureLabels()
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Midgar"
        #if !os(tvOS)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        MidgarOffersInspector.open(onLongPressOf: self)
        #endif
        reload()
        PortalEntryContent.refreshIfStale(config: config)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func displayScale() -> CGFloat {
        #if os(visionOS)
        return 2
        #else
        return UIScreen.main.scale
        #endif
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.preferredHeight)
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: Self.preferredHeight)
    }

    /// Pins the card inside `container` (a cell's content view, a stack, a header) with the given
    /// vertical padding, so every host places it the same way.
    public func embed(in container: UIView, verticalInset: CGFloat = 8, horizontalInset: CGFloat = 0) {
        translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: container.topAnchor, constant: verticalInset),
            bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -verticalInset),
            leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: horizontalInset),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -horizontalInset),
            heightAnchor.constraint(equalToConstant: Self.preferredHeight),
        ])
    }

    #if os(tvOS)
    public override var canBecomeFocused: Bool { true }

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
            self.layer.shadowOpacity = self.isFocused ? 0.5 : 0.28
            self.clip.borderWidth = self.isFocused ? 5 : 1
            self.clip.borderColor = UIColor(white: 1, alpha: self.isFocused ? 0.95 : 0.14).cgColor
        }
    }
    #endif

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
                self.layer.sublayerTransform = self.isHighlighted ? CATransform3DMakeScale(0.975, 0.975, 1) : self.restingScale
                self.alpha = self.isHighlighted ? 0.92 : 1
            }
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        clip.frame = bounds
        clip.cornerRadius = 26 * PortalMetrics.scale
        backdrop.frame = bounds
        glow.frame = bounds
        renderer.rootLayer.frame = bounds
        let anySize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        let sides = PortalEntryLayout(
            width: bounds.width, scale: PortalMetrics.scale, rightToLeft: effectiveUserInterfaceLayoutDirection == .rightToLeft,
            titleWidth: titleLabel.sizeThatFits(anySize).width
        )
        let center = CGPoint(x: sides.honeycombCentreX, y: bounds.height / 2)
        renderer.setViewport(
            size: bounds.size,
            center: center,
            halfExtent: CGSize(width: 108 * PortalMetrics.scale, height: 78 * PortalMetrics.scale),
            diameter: 38 * PortalMetrics.scale
        )
        renderer.render(camera: .zero, intro: 99)
        backdrop.startPoint = CGPoint(x: sides.backdropStartX, y: 0)
        backdrop.endPoint = CGPoint(x: sides.backdropEndX, y: 1)
        glow.startPoint = CGPoint(x: sides.glowStartX, y: 0.5)
        glow.endPoint = CGPoint(x: sides.glowEndX, y: 1.1)
        for label in [titleLabel, subtitleLabel] {
            label.textAlignment = sides.textStartsAtTheRight ? .right : .left
        }
        layoutLabels(left: sides.textX, textWidth: sides.textWidth)
    }

    /// Stacks the title and subtitle as one block, centred vertically in the card.
    private func layoutLabels(left: CGFloat, textWidth: CGFloat) {
        let limit = CGSize(width: textWidth, height: .greatestFiniteMagnitude)
        let titleHeight = titleLabel.sizeThatFits(limit).height
        let subtitleHeight = min(subtitleLabel.sizeThatFits(limit).height, bounds.height * 0.4)
        let gap = 3 * PortalMetrics.scale
        let top = (bounds.height - (titleHeight + gap + subtitleHeight)) / 2
        titleLabel.frame = CGRect(x: left, y: top, width: textWidth, height: titleHeight)
        subtitleLabel.frame = CGRect(x: left, y: top + titleHeight + gap, width: textWidth, height: subtitleHeight)
    }

    private func configureLayers() {
        layer.cornerRadius = 26 * PortalMetrics.scale
        layer.cornerCurve = .continuous
        #if os(tvOS)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 6)
        #endif
        clip.masksToBounds = true
        clip.cornerCurve = .continuous
        clip.borderWidth = 1
        clip.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        backdrop.colors = [
            PortalColor(r: 0.03, g: 0.035, b: 0.1).cgColor,
            PortalColor(r: 0.09, g: 0.1, b: 0.3).cgColor,
        ]
        glow.type = .radial
        glow.colors = [PortalColor.midgar.withAlpha(0.45).cgColor, PortalColor.midgar.withAlpha(0).cgColor]
        layer.addSublayer(clip)
        clip.addSublayer(backdrop)
        clip.addSublayer(glow)
        clip.addSublayer(renderer.rootLayer)
    }

    private func configureLabels() {
        titleLabel.text = MidgarStrings.entryTitle
        titleLabel.font = UIFontMetrics(forTextStyle: .headline).scaledFont(
            for: .systemFont(ofSize: 18 * PortalMetrics.scale, weight: .bold).rounded,
            maximumPointSize: 24 * PortalMetrics.scale)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .white
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.75
        subtitleLabel.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
            for: .systemFont(ofSize: 14 * PortalMetrics.scale, weight: .medium).rounded,
            maximumPointSize: 18 * PortalMetrics.scale)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.7)
        subtitleLabel.numberOfLines = 2
        for view in [titleLabel, subtitleLabel] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
    }

    private func reload() {
        let host = Bundle.main.bundleIdentifier
        ranked = PortalEntryContent.ranked(hostBundleID: host, installed: [])
        subtitleLabel.text = PortalEntryContent.subtitle(appCount: ranked.count)
        accessibilityValue = subtitleLabel.text
        let ids = ranked.map(\.appId)
        guard ids != loadedIDs else { return }
        loadedIDs = ids
        let shown = Array(ranked.filter { $0.bundleId.lowercased() != host?.lowercased() }.prefix(12))
        let layout = PortalLayout.make(appIDs: shown.map(\.appId), pitch: 46 * PortalMetrics.scale, ghostRings: 1)
        renderer.configure(
            layout: layout,
            apps: Dictionary(uniqueKeysWithValues: shown.map { ($0.appId, $0) }),
            hostBundleID: host,
            installed: []
        )
        setNeedsLayout()
        loadArtwork(for: shown)
    }

    /// Whether the card may fetch icons. With a gate it draws the bundled ones, since nothing may reach the network before a grown-up has passed it.
    private var loadsRemoteArtwork: Bool { config.gate == nil }

    private func loadArtwork(for apps: [MidgarApp]) {
        let scale = Self.displayScale()
        for app in apps {
            Task { @MainActor [weak self, loadsRemoteArtwork] in
                if let fallback = await midgarBundledCGImage(app.appId, maxPixel: 96, scale: scale) {
                    self?.renderer.setArtwork(fallback, forApp: app.appId)
                }
                if loadsRemoteArtwork, let remote = await midgarLoadCGImage(app.iconURL, maxPixel: 96, scale: scale) {
                    self?.renderer.setArtwork(remote, forApp: app.appId)
                }
            }
        }
    }

    @objc private func tapped() {
        Midgar.present(from: nearestViewController(), config: config, sourceView: self)
    }

    private func nearestViewController() -> UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }
}

private extension UIFont {
    var rounded: UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
#endif
