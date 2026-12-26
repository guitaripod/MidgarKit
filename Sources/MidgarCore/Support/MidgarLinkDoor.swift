import Foundation

/// The links an app opens itself, for the parts of the Kit that show links without knowing what stands behind them.
///
/// The system sends a web address an app claims to the browser when the app itself opens it, so a gift inside a message would never reach the app that way.
@MainActor
public enum MidgarLinkDoor {
    /// Opens a link inside the app and tells whether it did. Whoever has pages behind links sets it.
    public static var open: (URL) -> Bool = { _ in false }
}
