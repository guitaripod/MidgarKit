#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit

extension MidgarBannerPresenter {
    /// Whether a banner is on screen. The next one waits for a later time.
    package static var isShowing: Bool {
        MidgarBannerNSView.showing != nil
    }

    /// Shows the banner at the top of the app's key window once the app is in front, and answers whether it was shown.
    package static func present(_ banner: MidgarBanner, after delay: Duration = settleDelay) async -> Bool {
        guard !isShowing, await waitForFront(after: NSApplication.didBecomeActiveNotification, isFront: { NSApp.isActive }) else {
            return false
        }
        try? await Task.sleep(for: delay)
        guard NSApp.isActive, !isShowing, let window = NSApp.keyWindow ?? NSApp.mainWindow, let host = window.contentView else {
            return false
        }
        let view = MidgarBannerNSView(banner: banner, theme: .current)
        view.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(view, positioned: .above, relativeTo: nil)
        let preferredWidth = view.widthAnchor.constraint(equalTo: host.widthAnchor, constant: -32)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 12),
            view.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            view.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            view.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor, constant: 16),
            preferredWidth
        ])
        view.present()
        return true
    }

    /// Takes a banner back that is still on screen.
    package static func withdraw(_ id: UUID) {
        guard let view = MidgarBannerNSView.showing, view.id == id else {
            return
        }
        view.leave(.withdrawn)
    }
}

/// The banner on the Mac: its mark, the title and the message on a popover material, a button when there is something to do, and a close button. It leaves by itself after its lifetime, which starts again whenever the pointer was on it and never runs out for VoiceOver or Switch Control, or with the close button.
@MainActor
final class MidgarBannerNSView: NSVisualEffectView {
    /// The banner on screen, so a second one waits for a later time instead of stacking on it.
    static weak var showing: MidgarBannerNSView?

    private let banner: MidgarBanner
    private let theme: MidgarTheme
    private var isLeaving = false
    private lazy var timer = MidgarBannerTimer(
        lifetime: .seconds(banner.lifetime),
        isUnhurried: { NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled },
        onEnd: { [weak self] in self?.leave(.faded) }
    )

    var id: UUID {
        banner.id
    }

    init(banner: MidgarBanner, theme: MidgarTheme) {
        self.banner = banner
        self.theme = theme
        super.init(frame: .zero)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        alphaValue = 0
        configureContent()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present() {
        Self.showing = self
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            animator().alphaValue = 1
        }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: "\(banner.title). \(banner.message)", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        timer.start()
    }

    func leave(_ end: MidgarBanner.End) {
        guard !isLeaving else {
            return
        }
        isLeaving = true
        timer.stop()
        banner.onEnd(end)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.removeFromSuperview()
            }
        }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        timer.hold(.pointer, true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        timer.hold(.pointer, false)
    }

    private func configureContent() {
        let title = NSTextField(wrappingLabelWithString: banner.title)
        title.font = theme.nsFont(.headline)
        title.textColor = theme.nsLabel
        let message = NSTextField(wrappingLabelWithString: banner.message)
        message.font = theme.nsFont(.subheadline)
        message.textColor = theme.nsSecondaryLabel
        var wordViews: [NSView] = [title, message]
        if let action = banner.action {
            wordViews.append(MidgarBannerPill(action.title, theme: theme, target: self, action: #selector(act)))
        }
        let words = NSStackView(views: wordViews)
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.setCustomSpacing(theme.spacing.s, after: message)

        let row = NSStackView(views: [markView(), words, closeButton()])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = theme.spacing.m
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: theme.spacing.m),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -theme.spacing.m),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: theme.spacing.l),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -theme.spacing.m)
        ])
    }

    private func markView() -> NSView {
        let icon = NSImageView()
        switch banner.mark {
        case .symbol(let name, let isGoodNews):
            icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            icon.symbolConfiguration = NSImage.SymbolConfiguration(textStyle: .title2)
            icon.contentTintColor = isGoodNews ? theme.nsSuccess : theme.nsAccent
        case .picture(let picture):
            icon.image = picture
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.widthAnchor.constraint(equalToConstant: 44).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.staySilent()
        return icon
    }

    private func closeButton() -> NSButton {
        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: MidgarUIStrings.close) ?? NSImage(), target: self, action: #selector(closeTapped))
        close.isBordered = false
        close.contentTintColor = theme.nsSecondaryLabel
        close.setAccessibilityLabel(MidgarUIStrings.close)
        close.setContentHuggingPriority(.required, for: .horizontal)
        return close
    }

    @objc private func act() {
        guard !isLeaving, let action = banner.action else {
            return
        }
        leave(.acted)
        action.perform()
    }

    @objc private func closeTapped() {
        leave(.closed)
    }
}
#endif
