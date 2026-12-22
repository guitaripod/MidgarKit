#if canImport(UIKit)
import UIKit

extension MidgarBannerPresenter {
    /// Whether a banner is on screen. The next one waits for a later time.
    package static var isShowing: Bool {
        MidgarBannerWindow.isShowing
    }

    /// Shows the banner in a window of its own above the app once a scene is in front, and answers whether it was shown.
    package static func present(_ banner: MidgarBanner, after delay: Duration = settleDelay) async -> Bool {
        guard !isShowing, let scene = await activeScene() else {
            return false
        }
        try? await Task.sleep(for: delay)
        guard scene.activationState == .foregroundActive, !isShowing else {
            return false
        }
        MidgarBannerWindow(windowScene: scene, banner: banner).show()
        return true
    }

    /// Takes a banner back that is still on screen.
    package static func withdraw(_ id: UUID) {
        MidgarBannerWindow.withdraw(id)
    }

    /// The scene in front, waiting for one to come to the front for up to a minute.
    private static func activeScene() async -> UIWindowScene? {
        guard await waitForFront(after: UIScene.didActivateNotification, isFront: { frontScene() != nil }) else {
            return nil
        }
        return frontScene()
    }

    private static func frontScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
    }
}

/// A window above the app's that holds only the banner: touches outside the banner reach the app underneath, it never becomes the key window, and it goes away with the banner.
@MainActor
final class MidgarBannerWindow: UIWindow {
    private static var shown: [MidgarBannerWindow] = []

    static var isShowing: Bool {
        !shown.isEmpty
    }

    static func withdraw(_ id: UUID) {
        shown.first { $0.id == id }?.view.leave(.withdrawn)
    }

    private let id: UUID
    private let view: MidgarBannerView

    init(windowScene: UIWindowScene, banner: MidgarBanner) {
        id = banner.id
        view = MidgarBannerView(banner: banner, theme: .current)
        super.init(windowScene: windowScene)
        windowLevel = Self.level
        backgroundColor = .clear
        rootViewController = MidgarBannerHostController(banner: view)
        view.onGone = { [weak self] in
            self?.close()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Above the status bar where there is one; above alerts on tvOS, which has none.
    private static var level: UIWindow.Level {
        #if os(tvOS)
        .alert + 1
        #else
        .statusBar + 1
        #endif
    }

    func show() {
        Self.shown.append(self)
        isHidden = false
        view.present()
    }

    /// A touch would otherwise make this window the key one. The app would lose its keyboard, and whatever looks for the app's own window, the status bar first of all, would find the banner.
    override var canBecomeKey: Bool {
        false
    }

    /// Passes every touch outside the banner to the app underneath.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit?.isDescendant(of: view) == true ? hit : nil
    }

    /// Keeps the banner for as long as a finger rests on it, its buttons included.
    override func sendEvent(_ event: UIEvent) {
        super.sendEvent(event)
        guard event.type == .touches else {
            return
        }
        let touches = event.touches(for: self) ?? []
        view.timer.hold(.touch, touches.contains { $0.phase != .ended && $0.phase != .cancelled })
    }

    private func close() {
        isHidden = true
        Self.shown.removeAll { $0 === self }
    }
}

/// Lays the banner out under the top safe area, centred and at most 560 points wide, and lets the app's own status bar style show through.
@MainActor
final class MidgarBannerHostController: UIViewController {
    private let banner: MidgarBannerView

    init(banner: MidgarBannerView) {
        self.banner = banner
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        banner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(banner)
        let preferredWidth = banner.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            banner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            banner.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            banner.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            preferredWidth
        ])
    }

    #if !os(tvOS) && !os(visionOS)
    override var childForStatusBarStyle: UIViewController? {
        let app = view.window?.windowScene?.windows.first { $0.isKeyWindow && $0 !== view.window }
        return app?.rootViewController
    }
    #endif
}

/// The banner: its mark, the title and the message on glass, a button when there is something to do, and a close button. It leaves by itself after its lifetime, which starts again whenever a finger, a pointer or the keyboard was on it and never runs out for VoiceOver or Switch Control, or with a swipe up or the close button.
@MainActor
final class MidgarBannerView: UIView {
    /// Round ends for a button with one line of words. With several lines it keeps these corners, because a button cuts its words along its shape.
    private static let buttonCorner: CGFloat = 16
    /// The largest the words get. Beyond it a banner no longer fits the smallest screens, and would be the page rather than a word above it.
    private static let largestWords = UIContentSizeCategory.accessibilityLarge
    var onGone: (() -> Void)?
    private(set) lazy var timer = MidgarBannerTimer(
        lifetime: .seconds(banner.lifetime),
        isUnhurried: { UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning },
        onEnd: { [weak self] in self?.leave(.faded) }
    )
    private let banner: MidgarBanner
    private let theme: MidgarTheme
    private let effectView: UIVisualEffectView
    private let words = UIStackView()
    private let row = UIStackView()
    private let column = UIStackView()
    private var isLeaving = false

    /// - Parameter effect: What the banner is drawn on; glass where the system has it, a thin material before. Render tests pass a material, since a layer render draws no glass.
    init(banner: MidgarBanner, theme: MidgarTheme, effect: UIVisualEffect? = nil) {
        self.banner = banner
        self.theme = theme
        effectView = effect.map { UIVisualEffectView(effect: $0) } ?? Self.makeEffectView()
        super.init(frame: .zero)
        alpha = 0
        configureEffect()
        configureContent()
        configureGestures()
        accessibilityViewIsModal = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present() {
        let offset: CGFloat = UIAccessibility.isReduceMotionEnabled ? 0 : -24
        transform = CGAffineTransform(translationX: 0, y: offset)
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
            self.alpha = 1
            self.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: "\(banner.title). \(banner.message)")
        timer.start()
    }

    func leave(_ end: MidgarBanner.End) {
        guard !isLeaving else {
            return
        }
        isLeaving = true
        timer.stop()
        banner.onEnd(end)
        let offset: CGFloat = UIAccessibility.isReduceMotionEnabled ? 0 : -24
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseIn]) {
            self.alpha = 0
            self.transform = CGAffineTransform(translationX: 0, y: offset)
        } completion: { _ in
            self.onGone?()
        }
    }

    private func act() {
        guard !isLeaving, let action = banner.action else {
            return
        }
        leave(.acted)
        action.perform()
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        timer.hold(.focus, context.nextFocusedView?.isDescendant(of: self) == true)
    }

    private static func makeEffectView() -> UIVisualEffectView {
        #if os(iOS)
        MidgarGlass.effectView(fallback: .systemThinMaterial)
        #elseif os(tvOS)
        if #available(tvOS 26.0, *) {
            UIVisualEffectView(effect: UIGlassEffect())
        } else {
            UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        }
        #else
        UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        #endif
    }

    private func configureEffect() {
        effectView.translatesAutoresizingMaskIntoConstraints = false
        effectView.clipsToBounds = true
        effectView.layer.cornerRadius = 22
        effectView.layer.cornerCurve = .continuous
        addSubview(effectView)
        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: topAnchor),
            effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
            effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func configureContent() {
        let title = label(banner.title, style: .headline, color: theme.uiLabel)
        title.accessibilityTraits = .header
        let message = label(banner.message, style: .subheadline, color: theme.uiSecondaryLabel)
        ([title, message] + actionButton()).forEach(words.addArrangedSubview)
        words.axis = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.setCustomSpacing(theme.spacing.s, after: message)
        words.isLayoutMarginsRelativeArrangement = true
        words.insetsLayoutMarginsFromSafeArea = false

        ([markView(), words] + closeButton()).forEach(row.addArrangedSubview)
        row.alignment = .top
        row.spacing = theme.spacing.m
        column.addArrangedSubview(row)
        column.axis = .vertical
        column.spacing = theme.spacing.xs
        column.translatesAutoresizingMaskIntoConstraints = false
        effectView.contentView.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: effectView.contentView.topAnchor, constant: theme.spacing.m),
            column.bottomAnchor.constraint(equalTo: effectView.contentView.bottomAnchor, constant: -theme.spacing.m),
            column.leadingAnchor.constraint(equalTo: effectView.contentView.leadingAnchor, constant: theme.spacing.l),
            column.trailingAnchor.constraint(equalTo: effectView.contentView.trailingAnchor, constant: -theme.spacing.xs)
        ])
        arrange()
        maximumContentSizeCategory = Self.largestWords
        if #available(iOS 17.0, tvOS 17.0, *) {
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: MidgarBannerView, _: UITraitCollection) in view.arrange() }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        arrange()
    }

    /// Gives words of an accessibility size the banner's whole width, under the mark and the close button. Between those two a line would hold a few letters only.
    private func arrange() {
        let isStacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        words.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: isStacked ? theme.spacing.m : 0)
        guard isStacked != (words.superview === column) else {
            return
        }
        words.removeFromSuperview()
        row.distribution = isStacked ? .equalSpacing : .fill
        isStacked ? column.addArrangedSubview(words) : row.insertArrangedSubview(words, at: 1)
    }

    private func markView() -> UIView {
        switch banner.mark {
        case .symbol(let name, let isGoodNews):
            let icon = UIImageView(image: UIImage(systemName: name))
            icon.tintColor = isGoodNews ? theme.uiSuccess : theme.uiAccent
            icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title2)
            icon.contentMode = .center
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalTo: icon.heightAnchor).isActive = true
            icon.setContentHuggingPriority(.required, for: .horizontal)
            icon.setContentCompressionResistancePriority(.required, for: .horizontal)
            icon.isAccessibilityElement = false
            return icon
        case .picture(let picture):
            return pictureView(picture)
        }
    }

    /// A small copy of a picture in its own proportions, at most 44 by 64 points.
    private func pictureView(_ picture: UIImage) -> UIView {
        let view = UIImageView(image: picture)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = theme.radius.small
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.black.withAlphaComponent(0.12).cgColor
        view.accessibilityIgnoresInvertColors = true
        view.isAccessibilityElement = false
        view.translatesAutoresizingMaskIntoConstraints = false
        let size = picture.size
        let scale = min(44 / max(size.width, 1), 64 / max(size.height, 1))
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: max(24, size.width * scale)),
            view.heightAnchor.constraint(equalToConstant: max(24, size.height * scale))
        ])
        return view
    }

    private func label(_ text: String, style: MidgarTextStyle, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = theme.uiFont(style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    /// The button under the message; tvOS has none, since the banner there takes no focus and leaves by itself.
    private func actionButton() -> [UIView] {
        #if os(tvOS)
        return []
        #else
        guard let action = banner.action else {
            return []
        }
        var configuration = UIButton.Configuration.filled()
        configuration.title = action.title
        configuration.baseBackgroundColor = theme.uiAccent
        configuration.baseForegroundColor = theme.accent.ink.uiColor
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = Self.buttonCorner
        configuration.buttonSize = .small
        return [UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in self?.act() })]
        #endif
    }

    /// The close button; tvOS has none, and its banner takes no touches at all.
    private func closeButton() -> [UIView] {
        #if os(tvOS)
        isUserInteractionEnabled = false
        return []
        #else
        var close = UIButton.Configuration.plain()
        close.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote, scale: .medium))
        close.baseForegroundColor = theme.uiSecondaryLabel
        close.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12)
        let button = UIButton(configuration: close, primaryAction: UIAction { [weak self] _ in
            self?.leave(.closed)
        })
        button.accessibilityLabel = MidgarUIStrings.close
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return [button]
        #endif
    }

    /// A tap anywhere on a banner with something to do does it, as on a notification.
    private func configureGestures() {
        #if !os(tvOS)
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipedUp))
        swipe.direction = .up
        addGestureRecognizer(swipe)
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered)))
        if banner.action != nil {
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }
        accessibilityCustomActions = customActions()
        #endif
    }

    #if !os(tvOS)
    private func customActions() -> [UIAccessibilityCustomAction] {
        let close = UIAccessibilityCustomAction(name: MidgarUIStrings.close) { [weak self] _ in
            self?.leave(.closed)
            return true
        }
        guard let action = banner.action else {
            return [close]
        }
        let act = UIAccessibilityCustomAction(name: action.title) { [weak self] _ in
            self?.act()
            return true
        }
        return [act, close]
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        timer.hold(.pointer, hover.state == .began || hover.state == .changed)
    }

    @objc private func swipedUp() {
        leave(.closed)
    }

    @objc private func tapped() {
        act()
    }
    #endif
}
#endif
