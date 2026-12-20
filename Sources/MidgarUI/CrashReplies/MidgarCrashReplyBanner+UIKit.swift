#if canImport(UIKit)
import UIKit

extension MidgarCrashReplyBanner {
    /// Shows the banner in a window of its own above the app once a scene is in front, and answers whether it was shown.
    static func present(_ content: MidgarCrashReplyContent) async -> Bool {
        guard let scene = await activeScene() else {
            return false
        }
        try? await Task.sleep(for: settleDelay)
        guard scene.activationState == .foregroundActive else {
            return false
        }
        let window = MidgarCrashReplyWindow(windowScene: scene, content: content)
        window.show()
        return true
    }

    /// The scene in front, waiting for one to come to the front for up to a minute.
    private static func activeScene() async -> UIWindowScene? {
        if let scene = frontScene() {
            return scene
        }
        let deadline = ContinuousClock.now + activationWait
        for await _ in NotificationCenter.default.notifications(named: UIScene.didActivateNotification) {
            if let scene = frontScene() {
                return scene
            }
            if ContinuousClock.now > deadline {
                return nil
            }
        }
        return nil
    }

    private static func frontScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
    }
}

/// A window above the app's that holds only the banner: touches outside the banner reach the app underneath, it never becomes the key window, and it goes away with the banner.
@MainActor
final class MidgarCrashReplyWindow: UIWindow {
    private static var shown: [MidgarCrashReplyWindow] = []
    private let banner: MidgarCrashReplyView

    init(windowScene: UIWindowScene, content: MidgarCrashReplyContent) {
        banner = MidgarCrashReplyView(content: content, theme: .current)
        super.init(windowScene: windowScene)
        windowLevel = Self.level
        backgroundColor = .clear
        rootViewController = MidgarCrashReplyHostController(banner: banner)
        banner.onDismiss = { [weak self] in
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
        banner.present()
    }

    /// Passes every touch outside the banner to the app underneath.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit?.isDescendant(of: banner) == true ? hit : nil
    }

    private func close() {
        isHidden = true
        Self.shown.removeAll { $0 === self }
    }
}

/// Lays the banner out under the top safe area, centred and at most 560 points wide, and lets the app's own status bar style show through.
@MainActor
final class MidgarCrashReplyHostController: UIViewController {
    private let banner: MidgarCrashReplyView

    init(banner: MidgarCrashReplyView) {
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
        windowScene?.windows.first(where: \.isKeyWindow)?.rootViewController
    }
    #endif

    private var windowScene: UIWindowScene? {
        view.window?.windowScene
    }
}

/// The banner: a symbol, the title and the message on glass, an Update button when an update fixes the fault, and a close button. It leaves by itself after its lifetime (not while VoiceOver is on), with a swipe up, or with the close button.
@MainActor
final class MidgarCrashReplyView: UIView {
    var onDismiss: (() -> Void)?
    private let content: MidgarCrashReplyContent
    private let theme: MidgarTheme
    private let effectView: UIVisualEffectView
    private var dismissTask: Task<Void, Never>?
    private var isLeaving = false

    /// - Parameter effect: What the banner is drawn on; glass where the system has it, a thin material before. Render tests pass a material, since a layer render draws no glass.
    init(content: MidgarCrashReplyContent, theme: MidgarTheme, effect: UIVisualEffect? = nil) {
        self.content = content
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
        UIAccessibility.post(notification: .announcement, argument: "\(content.title). \(content.message)")
        scheduleDismiss()
    }

    func dismiss() {
        guard !isLeaving else {
            return
        }
        isLeaving = true
        dismissTask?.cancel()
        let offset: CGFloat = UIAccessibility.isReduceMotionEnabled ? 0 : -24
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseIn]) {
            self.alpha = 0
            self.transform = CGAffineTransform(translationX: 0, y: offset)
        } completion: { _ in
            self.onDismiss?()
        }
    }

    /// Leaves after the content's lifetime, unless VoiceOver is on, where the person closes it when they have heard it.
    private func scheduleDismiss() {
        guard !UIAccessibility.isVoiceOverRunning else {
            return
        }
        dismissTask = Task { [weak self, lifetime = content.lifetime] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled else {
                return
            }
            self?.dismiss()
        }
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
        let icon = UIImageView(image: UIImage(systemName: content.systemImage))
        icon.tintColor = content.isGoodNews ? theme.uiSuccess : theme.uiAccent
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title2)
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalTo: icon.heightAnchor).isActive = true
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        icon.isAccessibilityElement = false

        let title = label(content.title, style: .headline, color: theme.uiLabel)
        title.accessibilityTraits = .header
        let message = label(content.message, style: .subheadline, color: theme.uiSecondaryLabel)
        let words = UIStackView(arrangedSubviews: [title, message] + updateButton())
        words.axis = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.setCustomSpacing(theme.spacing.s, after: message)

        let row = UIStackView(arrangedSubviews: [icon, words] + closeButton())
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = theme.spacing.m
        row.translatesAutoresizingMaskIntoConstraints = false
        effectView.contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: effectView.contentView.topAnchor, constant: theme.spacing.m),
            row.bottomAnchor.constraint(equalTo: effectView.contentView.bottomAnchor, constant: -theme.spacing.m),
            row.leadingAnchor.constraint(equalTo: effectView.contentView.leadingAnchor, constant: theme.spacing.l),
            row.trailingAnchor.constraint(equalTo: effectView.contentView.trailingAnchor, constant: -theme.spacing.xs)
        ])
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

    /// The Update button under the message when an update fixes the fault; tvOS has none, since the banner there takes no focus and leaves by itself.
    private func updateButton() -> [UIView] {
        #if os(tvOS)
        return []
        #else
        guard let url = content.action else {
            return []
        }
        var configuration = UIButton.Configuration.filled()
        configuration.title = MidgarUIStrings.update
        configuration.baseBackgroundColor = theme.uiAccent
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .small
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            UIApplication.shared.open(url)
            self?.dismiss()
        })
        return [button]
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
            self?.dismiss()
        })
        button.accessibilityLabel = MidgarUIStrings.close
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return [button]
        #endif
    }

    private func configureGestures() {
        #if !os(tvOS)
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipedUp))
        swipe.direction = .up
        addGestureRecognizer(swipe)
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: MidgarUIStrings.close) { [weak self] _ in
            self?.dismiss()
            return true
        }]
        #endif
    }

    @objc private func swipedUp() {
        dismiss()
    }
}

#endif
