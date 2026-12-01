#if os(iOS)
    import UIKit

    /// The moment a Duo changes displays, which UIKit does not animate.
    ///
    /// `UIWindowSceneDelegate.windowScene(_:didUpdateEffectiveGeometry:)` is delivered on every move
    /// between the two displays, and it arrives *before* the window takes its new size: measured
    /// 2026-12-01, the scene already reported 951 × 669 while the window was still 466 × 678, and the
    /// first layout at the new size came about a tenth of a second later. Left alone, the app paints
    /// its phone-shaped layout on the panel that has just lit up, holds it for those hundred
    /// milliseconds, and snaps to the wide one.
    ///
    /// This photographs the window at the size it still has, settles it at the new size at once, and
    /// dissolves the picture out over the new layout. The picture keeps its own aspect — a phone
    /// column fading out on a wide canvas, never stretched into a shape the screen never had — which
    /// is the only honest transition between two layouts that do not share one. Nothing is animated
    /// when the window only resizes within one display, and Reduce Motion cuts straight.
    ///
    /// The hinge is a different signal, and an earlier one: `UIHingeInteraction` streams the angle
    /// while the device is being opened, for effects that track the fold. It is not a layout input
    /// and it reports nothing on the simulator.
    @available(iOS 16.0, *)
    @MainActor
    public enum MidgarDisplayMove {
        /// Call from the scene delegate's geometry callback.
        public static func perform(in window: UIWindow?) {
            guard let window, let scene = window.windowScene else { return }
            let size = scene.coordinateSpace.bounds.size
            let was = window.bounds.size
            guard size.width > 0, size.height > 0, was.width > 0, was.height > 0, was != size,
                window.rootViewController != nil
            else { return }

            let picture = UIAccessibility.isReduceMotionEnabled ? nil : photograph(window)
            window.bounds.size = size
            window.layoutIfNeeded()
            guard let picture else { return }

            let view = UIImageView(image: picture)
            view.contentMode = .scaleAspectFit
            view.frame = window.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.isUserInteractionEnabled = false
            window.addSubview(view)
            UIView.animate(
                withDuration: 0.24, delay: 0,
                options: [.curveEaseOut, .beginFromCurrentState]
            ) {
                view.alpha = 0
            } completion: { _ in
                view.removeFromSuperview()
            }
        }

        private static func photograph(_ window: UIWindow) -> UIImage? {
            let bounds = window.bounds
            guard bounds.width > 0, bounds.height > 0 else { return nil }
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = window.traitCollection.displayScale
            format.opaque = false
            return UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
                window.drawHierarchy(in: bounds, afterScreenUpdates: false)
            }
        }
    }
#endif
