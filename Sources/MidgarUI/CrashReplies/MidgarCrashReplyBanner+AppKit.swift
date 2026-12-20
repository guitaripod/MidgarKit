#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit

extension MidgarCrashReplyBanner {
    /// Shows the banner at the top of the app's key window once the app is in front, and answers whether it was shown.
    static func present(_ content: MidgarCrashReplyContent) async -> Bool {
        guard await waitUntilActive() else {
            return false
        }
        try? await Task.sleep(for: settleDelay)
        guard NSApp.isActive, let window = NSApp.keyWindow ?? NSApp.mainWindow, let host = window.contentView else {
            return false
        }
        let banner = MidgarCrashReplyNSView(content: content, theme: .current)
        banner.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(banner, positioned: .above, relativeTo: nil)
        let preferredWidth = banner.widthAnchor.constraint(equalTo: host.widthAnchor, constant: -32)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 12),
            banner.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            banner.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            banner.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor, constant: 16),
            preferredWidth
        ])
        banner.present()
        return true
    }

    /// Whether the app is in front, waiting for it to come to the front for up to a minute.
    private static func waitUntilActive() async -> Bool {
        if NSApp.isActive {
            return true
        }
        let deadline = ContinuousClock.now + activationWait
        for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
            if NSApp.isActive {
                return true
            }
            if ContinuousClock.now > deadline {
                return false
            }
        }
        return false
    }
}

/// The banner on the Mac: a symbol, the title and the message on a popover material, an Update button when an update fixes the fault, and a close button. It leaves by itself after its lifetime (not while VoiceOver is on) or with the close button.
@MainActor
final class MidgarCrashReplyNSView: NSVisualEffectView {
    private let content: MidgarCrashReplyContent
    private let theme: MidgarTheme
    private var dismissTask: Task<Void, Never>?

    init(content: MidgarCrashReplyContent, theme: MidgarTheme) {
        self.content = content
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
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            animator().alphaValue = 1
        }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: "\(content.title). \(content.message)", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        guard !NSWorkspace.shared.isVoiceOverEnabled else {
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

    func dismiss() {
        dismissTask?.cancel()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.removeFromSuperview()
            }
        }
    }

    private func configureContent() {
        let icon = NSImageView(image: NSImage(systemSymbolName: content.systemImage, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = NSImage.SymbolConfiguration(textStyle: .title2)
        icon.contentTintColor = content.isGoodNews ? theme.nsSuccess : theme.nsAccent
        icon.setContentHuggingPriority(.required, for: .horizontal)

        let title = NSTextField(wrappingLabelWithString: content.title)
        title.font = theme.nsFont(.headline)
        title.textColor = theme.nsLabel
        let message = NSTextField(wrappingLabelWithString: content.message)
        message.font = theme.nsFont(.subheadline)
        message.textColor = theme.nsSecondaryLabel
        var wordViews: [NSView] = [title, message]
        if content.action != nil {
            let update = NSButton(title: MidgarUIStrings.update, target: self, action: #selector(openUpdate))
            update.bezelStyle = .push
            update.controlSize = .small
            update.bezelColor = theme.nsAccent
            wordViews.append(update)
        }
        let words = NSStackView(views: wordViews)
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.setCustomSpacing(theme.spacing.s, after: message)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: MidgarUIStrings.close) ?? NSImage(), target: self, action: #selector(closeTapped))
        close.isBordered = false
        close.contentTintColor = theme.nsSecondaryLabel
        close.setAccessibilityLabel(MidgarUIStrings.close)
        close.setContentHuggingPriority(.required, for: .horizontal)
        let views: [NSView] = [icon, words, close]

        let row = NSStackView(views: views)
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

    @objc private func openUpdate() {
        if let url = content.action {
            NSWorkspace.shared.open(url)
        }
        dismiss()
    }

    @objc private func closeTapped() {
        dismiss()
    }
}
#endif
