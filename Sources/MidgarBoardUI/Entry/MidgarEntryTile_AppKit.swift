#if os(macOS)
import AppKit
import MidgarUI

/// What the cards at the top of Settings and the small one in a sidebar have in common on the Mac: a drawing, a short title and a line under it. ``MidgarBugBoardEntryView`` and ``MidgarRatingEntryView`` are its kinds; an app makes one of those.
@MainActor
public class MidgarEntryTile: MidgarMacCard {
    /// What a tile stands on.
    enum Ground {
        /// A colour of its own from top to bottom, with white words.
        case painted(MidgarColor, MidgarColor)
        /// Liquid Glass, so that whatever lies behind the tile is seen through it.
        case glass
    }

    private let ground: Ground
    private let backdrop = CAGradientLayer()
    private let stage = BoardMacView(theme: .board)
    private let art: NSView
    private let title: BoardMacLabel
    private let detail: BoardMacLabel
    private let badge: BoardMacGround

    init(ground: Ground, art: NSView) {
        self.ground = ground
        self.art = art
        let theme = MidgarTheme.board
        switch ground {
        case .painted:
            title = .make("", .headline, .white, theme: theme, lines: 0)
            detail = .make("", .subheadline, NSColor(white: 1, alpha: 0.82), theme: theme, lines: 2)
        case .glass:
            title = .make("", .headline, .labelColor, theme: theme, lines: 2)
            detail = .make("", .subheadline, .secondaryLabelColor, theme: theme, lines: 1)
        }
        badge = BoardMacGround(BoardPalette.shell.nsColor, radius: 5, theme: theme)
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 52))
        wantsLayer = true
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override var isFlipped: Bool {
        true
    }

    // MARK: Building

    private func build() {
        let corner: CGFloat = 14
        layer?.cornerRadius = corner
        layer?.cornerCurve = .continuous
        let back = makeBack(corner)
        back.frame = bounds
        back.autoresizingMask = [.width, .height]
        addSubview(back)
        title.font = Self.rounded(13, .bold)
        detail.font = Self.rounded(12, .medium)
        [art, title, detail, badge].forEach(stage.addSubview)
        [title, detail].forEach { $0.staySilent() }
        badge.isHidden = true
    }

    /// The ground with the stage on it. Glass gives legible colours only to what lies inside it, and shapes itself, so nothing cuts it off at its edge.
    private func makeBack(_ corner: CGFloat) -> NSView {
        guard case .glass = ground else {
            layer?.masksToBounds = true
            layer?.borderWidth = 1
            layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
            layer?.addSublayer(backdrop)
            return stage
        }
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = corner
            glass.contentView = stage
            return glass
        }
        layer?.masksToBounds = true
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.blendingMode = .withinWindow
        blur.state = .active
        stage.autoresizingMask = [.width, .height]
        blur.addSubview(stage)
        return blur
    }

    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let plain = NSFont.systemFont(ofSize: size, weight: weight)
        return plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
    }

    // MARK: What it says

    func say(_ title: String, _ detail: String, hasNews: Bool = false) {
        self.title.stringValue = title
        self.detail.stringValue = detail
        badge.isHidden = !hasNews
        setAccessibilityLabel(BoardVoice.sentences([title, detail]))
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    // MARK: Layout

    /// The card's height at a width, and where its parts are when it is `height` high.
    private func arrange(in width: CGFloat, height: CGFloat? = nil) -> CGFloat {
        let room = max(40, width - 54)
        let (top, under) = (title.size(in: room), detail.size(in: room))
        guard let height else {
            return max(48, top.height + under.height + 17)
        }
        let start = (height - top.height - under.height - 1) / 2
        put(art, x: 10, y: (height - 30) / 2, size: CGSize(width: 30, height: 30))
        put(title, x: 48, y: start, size: CGSize(width: room, height: top.height))
        put(detail, x: 48, y: start + top.height + 1, size: CGSize(width: room, height: under.height))
        put(badge, x: 33, y: (height - 30) / 2, size: CGSize(width: 10, height: 10))
        return height
    }

    private func put(_ part: NSView, x: CGFloat, y: CGFloat, size: CGSize) {
        let left = BoardMacDirection.isMirrored ? bounds.width - x - size.width : x
        part.frame = CGRect(x: left, y: y, width: size.width, height: size.height).integral
    }

    public override func layout() {
        super.layout()
        if case .painted(let top, let bottom) = ground {
            paint(top, bottom)
        }
        _ = arrange(in: bounds.width, height: bounds.height)
        if height(in: bounds.width) > bounds.height + 1 {
            invalidateIntrinsicContentSize()
        }
    }

    private func paint(_ top: MidgarColor, _ bottom: MidgarColor) {
        backdrop.frame = bounds
        backdrop.startPoint = CGPoint(x: 0.2, y: 0)
        backdrop.endPoint = CGPoint(x: 0.8, y: 1)
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        backdrop.colors = [top, bottom].map { color in
            let value = color.resolved(isDark: isDark)
            return CGColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        }
    }

    /// The height the card needs at a width, for a host that lays out by itself.
    public func height(in width: CGFloat) -> CGFloat {
        ceil(arrange(in: width))
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: height(in: bounds.width))
    }

    public override func setFrameSize(_ newSize: NSSize) {
        let isOther = newSize.width != frame.width
        super.setFrameSize(newSize)
        if isOther {
            invalidateIntrinsicContentSize()
        }
    }
}
#endif
