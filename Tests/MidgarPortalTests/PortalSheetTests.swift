#if os(macOS)
import AppKit
import XCTest
@testable import MidgarPortal

/// The portal's sheet must fit on screen at any display scale: on a Mac scaled for large text the
/// fixed 700-point sheet hung off the bottom of the screen and the card's buttons could not be
/// clicked.
@MainActor
final class PortalSheetTests: XCTestCase {
    func testSheetFitsALargeDisplay() {
        let size = PortalSheetMetrics.fittedSize(within: CGSize(width: 1512, height: 944), chrome: 52)
        XCTAssertEqual(size, PortalSheetMetrics.preferred)
    }

    func testSheetShrinksOnTheReportedDisplay() {
        let size = PortalSheetMetrics.fittedSize(within: CGSize(width: 1147, height: 719), chrome: 72)
        XCTAssertEqual(size.width, 780)
        XCTAssertEqual(size.height, 623)
    }

    func testSheetLeavesRoomForShortScreens() {
        let size = PortalSheetMetrics.fittedSize(within: CGSize(width: 1024, height: 616), chrome: 60)
        XCTAssertLessThanOrEqual(size.height, 616 - 60 - PortalSheetMetrics.screenMargin)
        XCTAssertLessThan(size.height, PortalSheetMetrics.preferred.height)
    }

    func testSheetFitsAnEmptyScreen() {
        let size = PortalSheetMetrics.fittedSize(within: .zero, chrome: 0)
        XCTAssertEqual(size, PortalSheetMetrics.preferred)
    }

    func testSheetKeepsAUsableHeightOnATinyScreen() {
        let size = PortalSheetMetrics.fittedSize(within: CGSize(width: 500, height: 400), chrome: 100)
        XCTAssertEqual(size.height, PortalSheetMetrics.minimumHeight)
        XCTAssertEqual(size.width, 452)
    }

    func testChromeOfATitledWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        XCTAssertGreaterThan(MidgarPortalViewController.chromeHeight(of: window), 0)
    }

    func testPresentedSheetStaysOnScreen() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let host = NSViewController()
        host.view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 460))
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: screen.visibleFrame.minY + 20, width: 900, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = host
        addTitlebarAccessory(to: window, height: 40)
        window.orderFront(nil)

        let portal = MidgarPortalViewController(config: MidgarConfig(enableTelemetry: false))
        portal.fitSheet(for: window)
        host.presentAsSheet(portal)
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let sheet = try XCTUnwrap(portal.view.window)
        defer { window.orderOut(nil) }
        XCTAssertGreaterThanOrEqual(sheet.frame.minY, screen.visibleFrame.minY)
        XCTAssertLessThanOrEqual(sheet.frame.maxY, screen.visibleFrame.maxY)
        XCTAssertLessThanOrEqual(sheet.frame.width, screen.visibleFrame.width)
        XCTAssertEqual(portal.view.frame.size, sheet.frame.size)
    }

    func testHostSizedSheetShrinksItself() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let host = NSViewController()
        host.view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 460))
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: screen.visibleFrame.minY + 20, width: 900, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = host
        addTitlebarAccessory(to: window, height: 40)
        window.orderFront(nil)

        let portal = MidgarPortalViewController(config: MidgarConfig(enableTelemetry: false))
        portal.preferredContentSize = PortalSheetMetrics.preferred
        host.presentAsSheet(portal)
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let sheet = try XCTUnwrap(portal.view.window)
        defer { window.orderOut(nil) }
        XCTAssertGreaterThanOrEqual(sheet.frame.minY, screen.visibleFrame.minY)
        XCTAssertLessThanOrEqual(sheet.frame.maxY, screen.visibleFrame.maxY)
    }

    private func addTitlebarAccessory(to window: NSWindow, height: CGFloat) {
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: height))
        accessory.layoutAttribute = .bottom
        window.addTitlebarAccessoryViewController(accessory)
    }
}
#endif
