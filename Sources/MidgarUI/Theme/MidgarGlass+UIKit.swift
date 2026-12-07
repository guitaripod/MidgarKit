#if canImport(UIKit) && os(iOS)
import UIKit

/// Liquid Glass for UIKit views: the glass effect on iOS 26 and later, a blur before that, and corners that follow
/// what holds them.
@MainActor
public enum MidgarGlass {
    public static var isAvailable: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// A view filled with glass, tinted with `tint` when one is given, or with a blur of `fallback` before iOS 26.
    public static func effectView(fallback: UIBlurEffect.Style, clear: Bool = false, interactive: Bool = false, tint: UIColor? = nil) -> UIVisualEffectView {
        if #available(iOS 26.0, *) {
            let effect = UIGlassEffect(style: clear ? .clear : .regular)
            effect.isInteractive = interactive
            effect.tintColor = tint
            return UIVisualEffectView(effect: effect)
        }
        return UIVisualEffectView(effect: UIBlurEffect(style: fallback))
    }

    /// Rounds `view` to follow the corners of what holds it, a corner far from any of the container's by `minimum`
    /// when one is given; before iOS 26, by `fallbackRadius`.
    public static func concentricCorners(_ view: UIView, fallbackRadius: CGFloat, minimum: CGFloat? = nil) {
        if #available(iOS 26.0, *) {
            view.cornerConfiguration = .corners(radius: .containerConcentric(minimum: minimum))
        } else {
            view.layer.cornerRadius = fallbackRadius
            view.layer.cornerCurve = .continuous
        }
    }
}
#endif
