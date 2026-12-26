#if canImport(UIKit) && os(iOS)
import MidgarCore
import UIKit

/// The small drawings a sidebar marks its items with: a symbol on a tile of its colour, as Settings marks its places,
/// and the faint tile in a picture's shape that holds its place until the picture arrives. Each is drawn once for light
/// and once for dark into one image asset, so an image view swaps it by itself when the appearance changes, and kept,
/// so a scroll or a redraw only looks it up.
@available(iOS 17.0, *)
@MainActor
enum MidgarSidebarMarks {
    private static var drawn: [String: UIImage] = [:]
    private static let mostKept = 256

    /// A white `symbol` on a rounded tile of `tint`, `side` points across.
    static func tile(_ symbol: String, tint: UIColor, side: CGFloat, traits: UITraitCollection) -> UIImage? {
        let glyph = side * MidgarSidebarStyle.symbolTileGlyph / MidgarSidebarStyle.symbolTileSide
        return mark(symbol, size: CGSize(width: side, height: side), radius: side * 0.225, fill: tint, glyph: .white, glyphSize: glyph, traits: traits)
    }

    /// `symbol` on a faint tile of `size`, in the shape of the picture it stands in for.
    static func placeholder(_ symbol: String, size: CGSize, radius: CGFloat, traits: UITraitCollection) -> UIImage? {
        let fill = MidgarSidebarStyle.label.withAlphaComponent(MidgarSidebarStyle.stillPlaceholder)
        let glyph = min(size.width, size.height) * MidgarSidebarStyle.placeholderGlyphShare
        return mark(symbol, size: size, radius: radius, fill: fill, glyph: MidgarSidebarStyle.secondaryLabel, glyphSize: glyph, traits: traits)
    }

    private static func mark(
        _ symbol: String, size: CGSize, radius: CGFloat, fill: UIColor, glyph: UIColor, glyphSize: CGFloat, traits: UITraitCollection
    ) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = traits.displayScale > 0 ? traits.displayScale : 3
        let styles: [UIUserInterfaceStyle] = [.light, .dark]
        let resolved = styles.map { UITraitCollection(traitsFrom: [traits, UITraitCollection(userInterfaceStyle: $0)]) }
        let key = ([symbol, "\(size.width)x\(size.height)", "\(radius)", "\(glyphSize)", "\(scale)"]
            + resolved.flatMap { [Self.key(fill.resolvedColor(with: $0)), Self.key(glyph.resolvedColor(with: $0))] }).joined(separator: "|")
        if let kept = drawn[key] { return kept.imageAsset?.image(with: traits) ?? kept }
        let asset = UIImageAsset()
        for (style, traits) in zip(styles, resolved) {
            let image = draw(symbol, size: size, radius: radius, fill: fill.resolvedColor(with: traits), glyph: glyph.resolvedColor(with: traits), glyphSize: glyphSize, scale: scale)
            asset.register(image, with: UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: style), UITraitCollection(displayScale: scale)]))
        }
        if drawn.count >= mostKept { drawn.removeAll() }
        let image = asset.image(with: traits)
        drawn[key] = image
        return image
    }

    private static func draw(_ symbol: String, size: CGSize, radius: CGFloat, fill: UIColor, glyph: UIColor, glyphSize: CGFloat, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        let bounds = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            fill.setFill()
            UIBezierPath(roundedRect: bounds, cornerRadius: min(radius, min(size.width, size.height) / 2)).fill()
            let configuration = UIImage.SymbolConfiguration(pointSize: glyphSize, weight: .semibold)
            guard let mark = (UIImage(systemName: symbol, withConfiguration: configuration) ?? UIImage(named: symbol))?
                .withTintColor(glyph, renderingMode: .alwaysOriginal) else { return }
            let room = bounds.insetBy(dx: size.width * 0.16, dy: size.height * 0.16)
            let fits = mark.size.width <= room.width && mark.size.height <= room.height
            let place = fits
                ? CGRect(x: bounds.midX - mark.size.width / 2, y: bounds.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height)
                : MidgarSidebarPictures.fit(mark.size, in: room)
            mark.draw(in: place)
        }
    }

    private static func key(_ color: UIColor) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "%.3f,%.3f,%.3f,%.3f", red, green, blue, alpha)
    }
}

/// The moving mark of an item where something runs now: three bars rising and falling like a level meter. Each bar
/// is a plain layer scaled by a repeating Core Animation animation the render server plays by itself, so starting it
/// costs no frame and running it costs the main thread nothing. It moves only while the panel shows and Reduce Motion is
/// off; shut, the panel keeps it still, so nothing animates out of sight.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarLiveMark: UIView, MidgarSidebarMover {
    /// Whether the mark moves whatever the setting says, for render tests; nil follows Reduce Motion.
    static var movesOverride: Bool?

    private static let barWidth: CGFloat = 2.5
    private static let barGap: CGFloat = 2
    private static let height: CGFloat = 12
    /// How tall each bar stands while still, and how long each takes to rise and fall, out of step with the others.
    private static let rests: [CGFloat] = [0.55, 1, 0.75]
    private static let periods: [CFTimeInterval] = [0.47, 0.59, 0.41]
    private static let motion = "midgar.live"

    private let bars = (0..<3).map { _ in CALayer() }
    private weak var panel: MidgarSidebarPanel?
    private var moving = false

    /// Whether the mark is moving now.
    var isMoving: Bool { moving }

    init(tint: UIColor) {
        super.init(frame: .zero)
        tintColor = tint
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        for (bar, rest) in zip(bars, Self.rests) {
            bar.anchorPoint = CGPoint(x: 0.5, y: 1)
            bar.cornerRadius = Self.barWidth / 2
            bar.transform = CATransform3DMakeScale(1, rest, 1)
            layer.addSublayer(bar)
        }
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        paint()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (mark: MidgarSidebarLiveMark, _: UITraitCollection) in
            mark.paint()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(settle), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        CGSize(width: Self.barWidth * 3 + Self.barGap * 2, height: Self.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let top = (bounds.height - Self.height) / 2
        let left = (bounds.width - intrinsicContentSize.width) / 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: Self.barWidth, height: Self.height)
            bar.position = CGPoint(x: left + CGFloat(index) * (Self.barWidth + Self.barGap) + Self.barWidth / 2, y: top + Self.height)
        }
        CATransaction.commit()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        paint()
    }

    private func paint() {
        let color = tintColor.resolvedColor(with: traitCollection).cgColor
        for bar in bars { bar.backgroundColor = color }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        panel?.forget(self)
        panel = window == nil ? nil : enclosingPanel()
        panel?.watch(self)
        settle()
    }

    /// Moves the mark while it is on a showing panel and motion is welcome, and holds it still otherwise.
    @objc func settle() {
        let moves = (Self.movesOverride ?? !UIAccessibility.isReduceMotionEnabled) && window != nil && !isHidden && panel?.isShowing == true
        guard moves != moving else { return }
        moving = moves
        for (index, bar) in bars.enumerated() {
            guard moves else {
                bar.removeAnimation(forKey: Self.motion)
                continue
            }
            let rise = CABasicAnimation(keyPath: "transform.scale.y")
            rise.preferredFrameRateRange = MidgarFrameRate.drift.range()
            rise.fromValue = 0.3
            rise.toValue = 1
            rise.duration = Self.periods[index]
            rise.autoreverses = true
            rise.repeatCount = .infinity
            rise.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            rise.timeOffset = Self.periods[index] * Double(index) * 0.5
            bar.add(rise, forKey: Self.motion)
        }
    }

    override var isHidden: Bool {
        didSet { settle() }
    }
}

/// Something on the panel that moves by itself, and only while the panel shows.
@available(iOS 17.0, *)
@MainActor
protocol MidgarSidebarMover: AnyObject {
    /// Moves or holds still, as the panel and the person's settings are now.
    func settle()
}

@available(iOS 17.0, *)
extension UIView {
    /// The panel the view stands on.
    func enclosingPanel() -> MidgarSidebarPanel? {
        var view = superview
        while let current = view {
            if let panel = current as? MidgarSidebarPanel { return panel }
            view = current.superview
        }
        return nil
    }
}
#endif
