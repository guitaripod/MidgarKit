#if canImport(UIKit) && !os(watchOS) && !os(visionOS)
import QuartzCore
import UIKit

/// A window above the app's own in the same scene, for a stage such as an opening. A window of its own covers the
/// app's bars and sheets without its screens knowing, lets them load underneath, and fades away over them when the
/// person goes on.
@MainActor
public final class MidgarCurtain {
    private var window: UIWindow?

    public init() {}

    /// Whether the curtain is up.
    public var isUp: Bool { window != nil }

    /// Raises `controller` in a window above the app's.
    public func raise(_ controller: UIViewController, in scene: UIWindowScene, style: UIUserInterfaceStyle = .unspecified) {
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        window.overrideUserInterfaceStyle = style
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
    }

    /// Hands the keyboard and VoiceOver back to `main` and fades the curtain away over it at the display's full rate.
    public func lower(returningKeyTo main: UIWindow?, over seconds: TimeInterval = 0.6, then finished: @escaping () -> Void = {}) {
        guard let window else { return }
        self.window = nil
        main?.makeKey()
        window.isUserInteractionEnabled = false
        window.fadeAtFullRate(to: 0, over: seconds) {
            window.isHidden = true
            window.rootViewController = nil
            finished()
        }
    }
}

extension UIView {
    /// Fades the view to `alpha` with a Core Animation fade asked for the screen's single fastest rate. A
    /// `UIView.animate` names no rate, and over a stage it drags a ProMotion display to 80 for as long as it runs.
    public func fadeAtFullRate(to alpha: CGFloat, over seconds: TimeInterval, completion: (() -> Void)? = nil) {
        let scene = (self as? UIWindow ?? window)?.windowScene
        let rate = Float(scene?.screen.maximumFramesPerSecond ?? 60)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue = Float(alpha)
        fade.duration = seconds
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fade.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        layer.add(fade, forKey: "midgar.fade")
        self.alpha = alpha
        CATransaction.commit()
    }
}
#endif
