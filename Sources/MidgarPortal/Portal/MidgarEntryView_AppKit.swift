#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffersUI
import MidgarUI

/// The doorway into the portal on macOS: a card with a live miniature of the honeycomb. Click it
/// to open the portal as a sheet.
@MainActor
public final class MidgarEntryView: MidgarMacCard {
    public static let preferredHeight: CGFloat = 116

    private let config: MidgarConfig
    private let renderer: PortalRenderer
    private let backdrop = CAGradientLayer()
    private let glow = CAGradientLayer()
    private let clip = CALayer()
    private let titleLabel = NSTextField(labelWithString: MidgarStrings.entryTitle)
    private let subtitleLabel = NSTextField(labelWithString: "")
    private var loadedIDs: [String] = []

    public init(config: MidgarConfig = MidgarConfig(placement: "entry")) {
        self.config = config
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        renderer = PortalRenderer(
            layout: PortalLayout.make(appIDs: [], pitch: 46),
            scale: scale,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        )
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: Self.preferredHeight))
        wantsLayer = true
        configureLayers()
        configureLabels()
        setAccessibilityLabel("Midgar")
        reload()
        PortalEntryContent.refreshIfStale(config: config)
        MidgarOffersInspector.open(fromMenuOf: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.preferredHeight)
    }

    public override func layout() {
        super.layout()
        clip.frame = bounds
        backdrop.frame = bounds
        glow.frame = bounds
        renderer.rootLayer.frame = bounds
        let sides = PortalEntryLayout(
            width: bounds.width, scale: PortalMetrics.scale, rightToLeft: userInterfaceLayoutDirection == .rightToLeft,
            titleWidth: titleLabel.fittingSize.width
        )
        let center = CGPoint(x: sides.honeycombCentreX, y: bounds.height / 2)
        renderer.setViewport(size: bounds.size, center: center, halfExtent: CGSize(width: 108, height: 78), diameter: 38)
        renderer.render(camera: .zero, intro: 99)
        backdrop.startPoint = CGPoint(x: sides.backdropStartX, y: 1)
        backdrop.endPoint = CGPoint(x: sides.backdropEndX, y: 0)
        glow.startPoint = CGPoint(x: sides.glowStartX, y: 0.5)
        glow.endPoint = CGPoint(x: sides.glowEndX, y: 1.1)
        for label in [titleLabel, subtitleLabel] {
            label.alignment = sides.textStartsAtTheRight ? .right : .left
        }
        layoutLabels(x: sides.textX, textWidth: sides.textWidth)
    }

    /// Stacks the title and subtitle as one block, centred vertically in the card.
    private func layoutLabels(x: CGFloat, textWidth: CGFloat) {
        let titleHeight = titleLabel.sizeThatFits(NSSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        let subtitleHeight = min(subtitleLabel.sizeThatFits(NSSize(width: textWidth, height: .greatestFiniteMagnitude)).height, bounds.height * 0.4)
        let gap: CGFloat = 3
        let total = titleHeight + gap + subtitleHeight
        let bottom = (bounds.height - total) / 2
        subtitleLabel.frame = NSRect(x: x, y: bottom, width: textWidth, height: subtitleHeight)
        titleLabel.frame = NSRect(x: x, y: bottom + subtitleHeight + gap, width: textWidth, height: titleHeight)
    }

    public override func press() {
        Midgar.present(config: config)
    }

    private func configureLayers() {
        layer?.cornerRadius = 26
        layer?.cornerCurve = .continuous
        clip.masksToBounds = true
        clip.cornerRadius = 26
        clip.cornerCurve = .continuous
        clip.borderWidth = 1
        clip.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
        backdrop.colors = [
            PortalColor(r: 0.03, g: 0.035, b: 0.1).cgColor,
            PortalColor(r: 0.09, g: 0.1, b: 0.3).cgColor,
        ]
        glow.type = .radial
        glow.colors = [PortalColor.midgar.withAlpha(0.45).cgColor, PortalColor.midgar.withAlpha(0).cgColor]
        layer?.addSublayer(clip)
        clip.addSublayer(backdrop)
        clip.addSublayer(glow)
        clip.addSublayer(renderer.rootLayer)
    }

    private func configureLabels() {
        titleLabel.font = NSFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.textColor = .white
        subtitleLabel.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        subtitleLabel.textColor = NSColor(white: 1, alpha: 0.7)
        subtitleLabel.maximumNumberOfLines = 2
        subtitleLabel.lineBreakMode = .byWordWrapping
        addSubview(titleLabel)
        addSubview(subtitleLabel)
    }

    /// Whether the card may fetch icons. With a gate it draws the bundled ones, since nothing may reach the network before a grown-up has passed it.
    private var loadsRemoteArtwork: Bool { config.gate == nil }

    private func reload() {
        let host = Bundle.main.bundleIdentifier
        let ranked = PortalEntryContent.ranked(hostBundleID: host, installed: [])
        subtitleLabel.stringValue = PortalEntryContent.subtitle(appCount: ranked.count)
        setAccessibilityValue(subtitleLabel.stringValue)
        let ids = ranked.map(\.appId)
        guard ids != loadedIDs else { return }
        loadedIDs = ids
        let shown = Array(ranked.filter { $0.bundleId.lowercased() != host?.lowercased() }.prefix(12))
        let layout = PortalLayout.make(appIDs: shown.map(\.appId), pitch: 46, ghostRings: 1)
        renderer.configure(
            layout: layout,
            apps: Dictionary(uniqueKeysWithValues: shown.map { ($0.appId, $0) }),
            hostBundleID: host,
            installed: []
        )
        needsLayout = true
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        for app in shown {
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
}
#endif
