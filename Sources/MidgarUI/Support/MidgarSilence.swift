#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit

extension NSView {
    /// Keeps a screen reader from stopping here, because something beside or around it says the same in its own words. A control has a cell that is read in its place, so that one is silenced with it.
    package func staySilent() {
        setAccessibilityElement(false)
        (self as? NSControl)?.cell?.setAccessibilityElement(false)
    }
}
#endif
