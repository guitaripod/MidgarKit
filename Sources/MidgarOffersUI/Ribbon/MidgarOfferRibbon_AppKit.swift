#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
import MidgarOffers
import MidgarUI

/// Brings the offer that has the ribbon to an app's main window, under its toolbar. One line once the window's first screen is loaded is all an app adds:
///
/// ```swift
/// MidgarOfferRibbon.attach(to: self) { [weak self] _ in self?.showPaywall(from: "ribbon") }
/// ```
///
/// A sheet lies over it, and it is gone when the screen is. When it may come out at all is decided by `MidgarOffers`, from the campaign and from what this person has.
@MainActor
public final class MidgarOfferRibbon: NSViewController {
    private static let widest: CGFloat = 520
    private static let gap: CGFloat = 10
    private static let margin: CGFloat = 16

    private weak var screen: NSViewController?
    private weak var ribbon: MidgarOfferRibbonNSView?
    private let isGoodMoment: @MainActor () -> Bool
    private let openPlans: @MainActor (MidgarOffer) -> Void
    private lazy var director = MidgarOfferRibbonDirector(stage: MidgarOfferRibbonDirector.Stage(
        isClear: { [weak self] in self?.isClear ?? false },
        present: { [weak self] offer, end in self?.present(offer, end) },
        withdraw: { [weak self] in self?.ribbon?.leave(.withdrawn) },
        openPlans: { [weak self] offer in self?.openPlans(offer) }
    ))

    /// Adds the ribbon to a screen.
    ///
    /// - Parameters:
    ///   - screen: The first screen of the app's main window, whose view is loaded.
    ///   - isGoodMoment: Whether nothing the person does right now should be spoken over, such as a stream. Asked again until it is.
    ///   - openPlans: Opens the app's paywall, which shows the same offer. The store opens it with this too.
    @discardableResult
    public static func attach(to screen: NSViewController, isGoodMoment: @escaping @MainActor () -> Bool = { true }, openPlans: @escaping @MainActor (MidgarOffer) -> Void) -> MidgarOfferRibbon {
        let ribbon = MidgarOfferRibbon(screen: screen, isGoodMoment: isGoodMoment, openPlans: openPlans)
        MidgarOffers.openPlans = openPlans
        screen.addChild(ribbon)
        screen.view.addSubview(ribbon.view, positioned: .above, relativeTo: nil)
        ribbon.view.translatesAutoresizingMaskIntoConstraints = false
        let height = ribbon.view.heightAnchor.constraint(equalToConstant: 0)
        height.priority = .fittingSizeCompression
        NSLayoutConstraint.activate([
            ribbon.view.topAnchor.constraint(equalTo: screen.view.safeAreaLayoutGuide.topAnchor, constant: gap),
            ribbon.view.leadingAnchor.constraint(equalTo: screen.view.leadingAnchor),
            ribbon.view.trailingAnchor.constraint(equalTo: screen.view.trailingAnchor),
            height
        ])
        return ribbon
    }

    private init(screen: NSViewController, isGoodMoment: @escaping @MainActor () -> Bool, openPlans: @escaping @MainActor (MidgarOffer) -> Void) {
        self.screen = screen
        self.isGoodMoment = isGoodMoment
        self.openPlans = openPlans
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func loadView() {
        view = MidgarOfferRibbonNSPlace()
    }

    override public func viewDidAppear() {
        super.viewDidAppear()
        director.appeared()
    }

    override public func viewWillDisappear() {
        super.viewWillDisappear()
        director.left()
    }

    private func present(_ offer: MidgarOffer, _ onEnd: @escaping @MainActor (MidgarBanner.End) -> Void) {
        let ribbon = MidgarOfferRibbonNSView(offer: offer, theme: .current, onEnd: onEnd)
        ribbon.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ribbon)
        let width = ribbon.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -2 * Self.margin)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            ribbon.topAnchor.constraint(equalTo: view.topAnchor),
            ribbon.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ribbon.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            ribbon.widthAnchor.constraint(lessThanOrEqualToConstant: Self.widest),
            width
        ])
        self.ribbon = ribbon
        view.superview?.layoutSubtreeIfNeeded()
        ribbon.land()
    }

    private var isClear: Bool {
        guard let window = view.window, NSApp.isActive, window.isKeyWindow, window.attachedSheet == nil else {
            return false
        }
        return !MidgarBannerPresenter.isShowing && isGoodMoment()
    }
}

/// Lets every click beside the ribbon through to the screen.
private final class MidgarOfferRibbonNSPlace: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

/// The ribbon on the Mac: the campaign's symbol, its headline, the regular price struck through under it, what it costs now, and a close button. A click anywhere but on the close button opens the offer.
@MainActor
final class MidgarOfferRibbonNSView: NSView {
    static let corner: CGFloat = 20
    private static let disc: CGFloat = 32

    let offer: MidgarOffer
    private let theme: MidgarTheme
    private let tint: MidgarColor
    private let onEnd: @MainActor (MidgarBanner.End) -> Void
    private let gleam = MidgarOfferGleam()
    private let light = NSView()
    private var isLeaving = false
    private lazy var timer = MidgarBannerTimer(
        lifetime: .seconds(MidgarOfferRibbonDirector.lifetime),
        isUnhurried: { NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled },
        onEnd: { [weak self] in self?.leave(.faded) }
    )

    init(offer: MidgarOffer, theme: MidgarTheme, onEnd: @escaping @MainActor (MidgarBanner.End) -> Void) {
        self.offer = offer
        self.theme = theme
        self.onEnd = onEnd
        tint = offer.look.color
        super.init(frame: .zero)
        wantsLayer = true
        build()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(spoken)
        setAccessibilityHelp(offer.action)
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: MidgarUIStrings.close) { [weak self] in
            self?.leave(.closed)
            return true
        }])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Coming and going

    func land() {
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            animator().alphaValue = 1
        }
        if !isStill {
            gleam.play(after: 0.15)
        }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        timer.start()
    }

    func leave(_ end: MidgarBanner.End) {
        guard !isLeaving else {
            return
        }
        isLeaving = true
        timer.stop()
        onEnd(end)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.removeFromSuperview()
            }
        }
    }

    override func layout() {
        super.layout()
        gleam.fit(light.bounds, radius: Self.corner)
    }

    override func updateLayer() {
        super.updateLayer()
        paintGleam()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paintGleam()
    }

    private func paintGleam() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            gleam.paint(tint.nsColor.cgColor)
        }
    }

    // MARK: Building

    private func build() {
        let row = NSStackView(views: [disc(), words(), cost(), closeButton()])
        row.orientation = .horizontal
        row.distribution = .fill
        row.alignment = .centerY
        row.spacing = theme.spacing.m
        row.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: content.topAnchor, constant: theme.spacing.m),
            row.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -theme.spacing.m),
            row.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: theme.spacing.m),
            row.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -theme.spacing.l)
        ])
        fill(self, with: ground(for: content))
        light.wantsLayer = true
        light.layer?.addSublayer(gleam)
        fill(self, with: light)
        paintGleam()
    }

    /// Glass from macOS 26 on, a popover's material before.
    private func ground(for content: NSView) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Self.corner
            glass.contentView = content
            return glass
        }
        let ground = NSVisualEffectView()
        ground.material = .popover
        ground.blendingMode = .withinWindow
        ground.state = .active
        ground.wantsLayer = true
        ground.layer?.cornerRadius = Self.corner
        ground.layer?.cornerCurve = .continuous
        ground.layer?.masksToBounds = true
        fill(ground, with: content)
        return ground
    }

    private func fill(_ parent: NSView, with child: NSView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor)
        ])
    }

    private func disc() -> NSView {
        let mark = MidgarOfferDisc(color: tint)
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: offer.look.symbol, accessibilityDescription: nil) ?? NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        icon.contentTintColor = tint.ink.nsColor
        icon.staySilent()
        icon.translatesAutoresizingMaskIntoConstraints = false
        mark.addSubview(icon)
        NSLayoutConstraint.activate([
            mark.widthAnchor.constraint(equalToConstant: Self.disc),
            mark.heightAnchor.constraint(equalToConstant: Self.disc),
            icon.centerXAnchor.constraint(equalTo: mark.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: mark.centerYAnchor)
        ])
        return mark
    }

    /// The second line's ink. Whatever the screen shows lies under the glass, a cover as often as a plain page, so it is the first line's own, a little lighter, and not the system's secondary grey.
    private var quietInk: NSColor {
        NSColor(name: nil) { [label = theme.nsLabel] appearance in
            var ink = label
            appearance.performAsCurrentDrawingAppearance {
                ink = label.usingColorSpace(.extendedSRGB)?.withAlphaComponent(0.8) ?? label
            }
            return ink
        }
    }

    private func words() -> NSView {
        let title = line(offer.title, theme.nsFont(.headline), theme.nsLabel)
        let second = line(offer.body, theme.nsFont(.subheadline), quietInk)
        if let regular = offer.regular?.displayPrice {
            let around = MidgarOffersUIStrings.aroundRegularPrice(regular)
            let quiet: [NSAttributedString.Key: Any] = [.font: theme.nsFont(.subheadline), .foregroundColor: quietInk]
            let text = NSMutableAttributedString(string: around.before, attributes: quiet)
            text.append(NSAttributedString(string: regular, attributes: quiet.merging([.strikethroughStyle: NSUnderlineStyle.single.rawValue]) { $1 }))
            text.append(NSAttributedString(string: around.after, attributes: quiet))
            second.attributedStringValue = text
        }
        let words = NSStackView(views: [title, second])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = theme.spacing.xxs
        words.setHuggingPriority(.defaultLow, for: .horizontal)
        return words
    }

    private func line(_ text: String, _ font: NSFont, _ color: NSColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = font
        label.textColor = color
        label.isSelectable = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.staySilent()
        return label
    }

    private func cost() -> NSView {
        let pill = MidgarOfferDisc(color: tint)
        let label = NSTextField(labelWithString: offer.price?.displayPrice ?? offer.action)
        label.font = theme.nsFont(.headline)
        label.textColor = tint.ink.nsColor
        label.staySilent()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -5),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12)
        ])
        pill.setContentHuggingPriority(.required, for: .horizontal)
        return pill
    }

    private func closeButton() -> NSButton {
        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: MidgarUIStrings.close) ?? NSImage(), target: self, action: #selector(closed))
        close.isBordered = false
        close.contentTintColor = quietInk
        close.setAccessibilityLabel(MidgarUIStrings.close)
        close.setContentHuggingPriority(.required, for: .horizontal)
        return close
    }

    // MARK: Listening

    private var spoken: String {
        [offer.title, offer.regular.map { MidgarOffersUIStrings.regularPrice($0.displayPrice) }, offer.price?.displayPrice, offer.regular == nil ? offer.body : nil]
            .compactMap { $0 }
            .joined(separator: ". ")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSButton || hit == nil ? hit : self
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            leave(.acted)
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

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func accessibilityPerformPress() -> Bool {
        leave(.acted)
        return true
    }

    @objc private func closed() {
        leave(.closed)
    }
}

/// A capsule in the campaign's colour, a circle when it is as wide as it is tall.
private final class MidgarOfferDisc: NSView {
    private let color: MidgarColor

    init(color: MidgarColor) {
        self.color = color
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        color.nsColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}
#endif
