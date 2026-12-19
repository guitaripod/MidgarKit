#if canImport(UIKit) && os(iOS)
import UIKit

/// Turns the status bar's clock and icons light while something dark stands under them that the app's own screens do
/// not know about, such as the sidebar's crown. Only a window's root view controller can say how the status bar looks,
/// so this hangs an empty window over the app's, which takes no touch, says nothing to VoiceOver and never becomes key,
/// and takes it down again when the dark ground goes.
@MainActor
final class MidgarStatusBarLift {
    private var window: UIWindow?

    /// Lights the status bar over `host`'s screen, or gives it back to the app when `lifted` is false.
    func set(_ lifted: Bool, over host: UIWindow?) {
        guard lifted, let host, let scene = host.windowScene else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window?.windowScene !== scene else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = host.windowLevel + 1
        window.rootViewController = LightStatusBar()
        window.backgroundColor = .clear
        window.isUserInteractionEnabled = false
        window.accessibilityElementsHidden = true
        window.isHidden = false
        self.window = window
    }

    #if DEBUG
    /// Whether the status bar is lit now, for tests.
    var isLifted: Bool { window?.isHidden == false }
    #endif
}

/// A root view controller that asks for the light status bar and draws nothing.
private final class LightStatusBar: UIViewController {
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        self.view = view
    }
}
#endif
