#if canImport(UIKit) && os(iOS)
import UIKit

/// The edge where a scrolling page runs off the screen. What scrolls past it softens and dissolves into the page's
/// colour, so no line is ever cut through its middle and the edge reads as more beyond it: a blur takes the words'
/// edges first, and the colour closes over them by the far side. It takes no touches; lay it over the content's edge,
/// as tall as the band that should fade.
///
/// Under Reduce Transparency the blur stays off and the colour alone fades the words.
@MainActor
public final class MidgarEdgeFade: UIView {
    public enum Edge: Sendable {
        case top
        case bottom
    }

    /// The side of the page the fade sits on. The words are sharp at its inner side and gone at the outer one.
    public var edge: Edge {
        didSet {
            guard edge != oldValue else { return }
            orient()
        }
    }

    /// The page colour the words fade into; a dynamic colour follows the traits, the app's own included.
    public var color: UIColor {
        get { tint.backgroundColor ?? .clear }
        set { tint.backgroundColor = newValue }
    }

    /// How much of the blur shows, from none to all. Over an empty band the colour alone matches the page and cannot
    /// be seen, where the blur's material would lay a pale band; raise it as content comes under the fade.
    public var blurAmount: CGFloat = 1 {
        didSet { blur.alpha = min(max(blurAmount, 0), 1) }
    }

    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let tint = UIView()
    private let blurRamp = Ramp(alphas: [0, 0.55, 0.92, 1], at: [0, 0.22, 0.5, 1])
    private let tintRamp = Ramp(alphas: [0, 0.24, 0.6, 0.88, 1], at: [0, 0.3, 0.6, 0.84, 1])

    public init(edge: Edge = .bottom, color: UIColor) {
        self.edge = edge
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        tint.backgroundColor = color
        for part in [blur, tint] {
            part.isUserInteractionEnabled = false
            part.frame = bounds
            part.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(part)
        }
        blur.mask = blurRamp
        tint.mask = tintRamp
        orient()
        followTransparency()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The ramps are masks rather than subviews, so they take their size here, inside whatever animation moved the
    /// edge, and stretch with it on the same curve.
    public override func layoutSubviews() {
        super.layoutSubviews()
        blurRamp.frame = blur.bounds
        tintRamp.frame = tint.bounds
    }

    private func orient() {
        blurRamp.point(toward: edge)
        tintRamp.point(toward: edge)
    }

    private func followTransparency() {
        blur.isHidden = UIAccessibility.isReduceTransparencyEnabled
        NotificationCenter.default.addObserver(
            self, selector: #selector(transparencyChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil
        )
    }

    @objc private func transparencyChanged() {
        blur.isHidden = UIAccessibility.isReduceTransparencyEnabled
    }
}

/// An alpha ramp from nothing at a fade's inner side to whole at its outer side, used as a mask.
@MainActor
private final class Ramp: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    private var gradient: CAGradientLayer { layer as! CAGradientLayer }

    init(alphas: [CGFloat], at locations: [Double]) {
        super.init(frame: .zero)
        gradient.colors = alphas.map { UIColor.black.withAlphaComponent($0).cgColor }
        gradient.locations = locations.map { NSNumber(value: $0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func point(toward edge: MidgarEdgeFade.Edge) {
        let outer: CGFloat = edge == .bottom ? 1 : 0
        gradient.startPoint = CGPoint(x: 0.5, y: 1 - outer)
        gradient.endPoint = CGPoint(x: 0.5, y: outer)
    }
}
#endif
