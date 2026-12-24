#if os(macOS)
import AppKit
import MidgarCore
import XCTest
@testable import MidgarPortal

/// The portal on the Mac for somebody who hears it: its card and every icon in it are buttons that open when VoiceOver presses them.
@MainActor
final class PortalVoiceOverTests: XCTestCase {
    private func canvas() -> PortalCanvasView {
        let canvas = PortalCanvasView(frame: NSRect(x: 0, y: 0, width: 600, height: 500))
        canvas.load(ranked: Array(PortalEntryContent.ranked(hostBundleID: nil, installed: []).prefix(6)), hostBundleID: nil, installed: [], initialFocus: nil)
        return canvas
    }

    func testTheCardIsAButtonWithAName() {
        let card = MidgarEntryView(config: MidgarConfig(enableTelemetry: false))
        XCTAssertTrue(card.isAccessibilityElement())
        XCTAssertEqual(card.accessibilityRole(), .button)
        XCTAssertEqual(card.accessibilityLabel(), "Midgar")
    }

    func testEveryIconOpensItsOwnApp() throws {
        let canvas = canvas()
        var opened: [Int] = []
        canvas.onAccessibilityActivate = { opened.append($0.index) }
        let icons = try XCTUnwrap(canvas.accessibilityChildren() as? [NSAccessibilityElement])
        XCTAssertEqual(icons.count, canvas.controller.layout.cells.count)
        XCTAssertGreaterThan(icons.count, 6)
        for icon in icons {
            XCTAssertEqual(icon.accessibilityRole(), .button)
            XCTAssertFalse((icon.accessibilityLabel() ?? "").isEmpty)
            XCTAssertTrue(icon.accessibilityPerformPress())
        }
        XCTAssertEqual(opened, canvas.controller.layout.cells.map(\.index))
    }

    func testTheIconsStayTheSameFromOneQuestionToTheNext() throws {
        let canvas = canvas()
        let first = try XCTUnwrap(canvas.accessibilityChildren() as? [NSAccessibilityElement])
        let second = try XCTUnwrap(canvas.accessibilityChildren() as? [NSAccessibilityElement])
        XCTAssertEqual(first.map(ObjectIdentifier.init), second.map(ObjectIdentifier.init))
    }
}
#endif
