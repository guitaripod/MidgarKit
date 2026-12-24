#if os(macOS)
import AppKit

/// A card that is one button as a whole: a click anywhere on it, Return or the space bar while the keyboard is on it, and VoiceOver's press all call ``press()``.
@MainActor
open class MidgarMacCard: NSControl {
    private final var isPressed = false

    public override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// What the card does, however it was pressed.
    open func press() {}

    /// The keyboard stops here while keyboard navigation is on, as at the system's own buttons, so that a click leaves no ring behind for anyone else.
    open override var acceptsFirstResponder: Bool {
        NSApplication.shared.isFullKeyboardAccessEnabled
    }

    open override func drawFocusRingMask() {
        let corner = layer?.cornerRadius ?? 0
        NSBezierPath(roundedRect: bounds, xRadius: corner, yRadius: corner).fill()
    }

    open override var focusRingMaskBounds: NSRect {
        bounds
    }

    /// None of the card's parts takes a click for itself.
    open override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    open override func mouseDown(with event: NSEvent) {
        isPressed = true
        alphaValue = 0.9
    }

    open override func mouseUp(with event: NSEvent) {
        alphaValue = 1
        defer { isPressed = false }
        guard isPressed, bounds.contains(convert(event.locationInWindow, from: nil)) else {
            return
        }
        press()
    }

    open override func keyDown(with event: NSEvent) {
        guard [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) else {
            super.keyDown(with: event)
            return
        }
        press()
    }

    open override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }
}
#endif
