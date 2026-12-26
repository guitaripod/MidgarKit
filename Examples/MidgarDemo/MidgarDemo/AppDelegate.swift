import MidgarKit
import SwiftUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        MidgarLog.configure(fileName: "midgardemo.log")
        #if DEBUG
        MidgarFrameWatch.shared.startIfRequested()
        #endif
        MidgarOffers.configure(slug: "flaccy", shop: nil)
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = Self.root()
        window.makeKeyAndVisible()
        self.window = window
        #if DEBUG
        MidgarSelfTest.autorun()
        MidgarPassDoor.rehearse()
        #endif
    }

    /// The UIKit shell, or the SwiftUI one when `MIDGAR_DEMO_SHELL=swiftui`.
    private static func root() -> UIViewController {
        guard ProcessInfo.processInfo.environment["MIDGAR_DEMO_SHELL"] == "swiftui" else { return SidebarDemoHost() }
        return UIHostingController(rootView: SidebarSwiftUIDemo())
    }
}
