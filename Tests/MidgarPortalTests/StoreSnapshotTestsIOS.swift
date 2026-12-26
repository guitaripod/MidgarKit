#if os(iOS)
import UIKit
import XCTest
@testable import MidgarPortal

/// Opens the store in the portal at iPhone and iPad sizes and writes the pictures to `MIDGAR_SNAPSHOT_DIR` when it is set. The ring draws on the graphics processor, which such a picture leaves out.
@MainActor
final class StoreSnapshotTestsIOS: XCTestCase {
    private struct Screen {
        let name: String
        let size: CGSize
        var text = UIContentSizeCategory.large
    }

    func testTheStoreOnEveryScreen() async throws {
        let screens = [
            Screen(name: "phone", size: CGSize(width: 393, height: 852)),
            Screen(name: "phone-small", size: CGSize(width: 320, height: 568)),
            Screen(name: "phone-side", size: CGSize(width: 852, height: 393)),
            Screen(name: "phone-large-text", size: CGSize(width: 393, height: 852), text: .accessibilityMedium),
            Screen(name: "ipad", size: CGSize(width: 820, height: 1180)),
            Screen(name: "ipad-side", size: CGSize(width: 1180, height: 820))
        ]
        for screen in screens { try await render(screen) }
    }

    func testTheWayInAndBack() async throws {
        let (window, controller, model) = try await open(CGSize(width: 393, height: 852))
        defer { close(window, model) }
        XCTAssertFalse(controller.header.storeButton.isHidden)
        model.enterStore()
        try await settle(controller)
        XCTAssertNotNil(controller.room)
        XCTAssertEqual(controller.canvas.alpha, 0)
        XCTAssertTrue(controller.header.yourMidgarButton.isHidden)
        model.leaveStore()
        try await settle(controller)
        XCTAssertNil(controller.room)
        XCTAssertEqual(controller.canvas.alpha, 1)
        XCTAssertEqual(controller.canvas.frame, controller.view.bounds)
        XCTAssertFalse(controller.view.subviews.contains { $0 is StoreRoomView })
    }

    func testAnEmptyStoreIsNeverMentioned() async throws {
        let (window, controller, model) = try await open(CGSize(width: 393, height: 852), stock: StoreStock())
        defer { close(window, model) }
        XCTAssertTrue(controller.header.storeButton.isHidden)
        model.enterStore()
        XCTAssertFalse(model.isInStore)
    }

    private func render(_ screen: Screen) async throws {
        let (window, controller, model) = try await open(screen.size, text: screen.text)
        defer { close(window, model) }
        model.enterStore()
        try await settle(controller)
        PortalGlassStandIn.replaceGlass(in: window)
        let image = UIGraphicsImageRenderer(size: screen.size).image { window.layer.render(in: $0.cgContext) }
        let data = try XCTUnwrap(image.pngData())
        guard let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty else { return }
        try data.write(to: URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("store-\(screen.name).png"))
    }

    private func open(_ size: CGSize, text: UIContentSizeCategory = .large, stock: StoreStock? = nil) async throws -> (UIWindow, MidgarPortalViewController, PortalModel) {
        MidgarPlatform.simulated = .ios
        let stock = try stock ?? StoreFixtures.fullStock()
        let model = PortalModel(config: MidgarConfig(enableTelemetry: false), hostBundleID: "com.midgarcorp.flaccy", stock: { stock })
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.traitOverrides.preferredContentSizeCategory = text
        let controller = MidgarPortalViewController(model: model)
        window.rootViewController = controller
        window.isHidden = false
        controller.view.frame = window.bounds
        try await settle(controller)
        return (window, controller, model)
    }

    private func close(_ window: UIWindow, _ model: PortalModel) {
        window.isHidden = true
        model.stop()
        MidgarPlatform.simulated = nil
    }

    private func settle(_ controller: UIViewController) async throws {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        controller.view.layoutIfNeeded()
    }
}
#endif
