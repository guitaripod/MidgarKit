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

    /// The UIKit shell, the SwiftUI one when `MIDGAR_DEMO_SHELL=swiftui`, the media module when it is `media`, or
    /// the settings screen with the portal's card when it is `settings`.
    private static func root() -> UIViewController {
        switch ProcessInfo.processInfo.environment["MIDGAR_DEMO_SHELL"] {
        case "swiftui": UIHostingController(rootView: SidebarSwiftUIDemo())
        case "media": MediaDemoViewController()
        case "settings": UINavigationController(rootViewController: SettingsDemoViewController())
        default: SidebarDemoHost()
        }
    }
}
