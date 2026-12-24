#if os(macOS)
import AppKit
import XCTest
@testable import MidgarUI

/// A card on the Mac opens whichever way a person presses it, and VoiceOver is told that it is a button.
@MainActor
final class MidgarMacCardTests: XCTestCase {
    private final class CountingCard: MidgarMacCard {
        var presses = 0

        override func press() {
            presses += 1
        }
    }

    private func card() -> (card: CountingCard, window: NSWindow) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let card = CountingCard(frame: NSRect(x: 50, y: 50, width: 200, height: 100))
        card.addSubview(NSTextField(labelWithString: "Words on the card"))
        window.contentView?.addSubview(card)
        return (card, window)
    }

    private func key(_ characters: String, _ code: UInt16) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        ))
    }

    private func click(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    func testVoiceOverFindsAButtonAndCanPressIt() {
        let (card, _) = card()
        XCTAssertTrue(card.isAccessibilityElement())
        XCTAssertEqual(card.accessibilityRole(), .button)
        XCTAssertTrue(card.accessibilityPerformPress())
        XCTAssertEqual(card.presses, 1)
    }

    func testReturnEnterAndSpacePressIt() throws {
        let (card, _) = card()
        for (characters, code) in [("\r", 36), ("\u{3}", 76), (" ", 49)] as [(String, UInt16)] {
            card.keyDown(with: try key(characters, code))
        }
        XCTAssertEqual(card.presses, 3)
    }

    func testAClickPressesItOnlyWhenItEndsOnTheCard() throws {
        let (card, window) = card()
        card.mouseDown(with: try click(.leftMouseDown, at: NSPoint(x: 100, y: 100), in: window))
        card.mouseUp(with: try click(.leftMouseUp, at: NSPoint(x: 5, y: 5), in: window))
        XCTAssertEqual(card.presses, 0)
        XCTAssertEqual(card.alphaValue, 1)
        card.mouseDown(with: try click(.leftMouseDown, at: NSPoint(x: 100, y: 100), in: window))
        card.mouseUp(with: try click(.leftMouseUp, at: NSPoint(x: 120, y: 90), in: window))
        XCTAssertEqual(card.presses, 1)
    }

    func testTheWordsOnTheCardLeaveTheClickToIt() {
        let (card, _) = card()
        XCTAssertTrue(card.hitTest(NSPoint(x: 55, y: 55)) === card)
        XCTAssertNil(card.hitTest(NSPoint(x: 5, y: 5)))
    }
}
#endif
