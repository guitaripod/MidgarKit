import Foundation

/// The naming rules that let an app sell a product it was not built with. The product says itself what it unlocks, so a new price or a gift needs no new version of the app. The ledger reads the same rules (`services/ledger`), and `midgar offers check` holds every product to them.
///
/// - A shelf, `<bundle id>.shelf.<entitlement>.<name>`, unlocks the entitlement for the one who buys it.
/// - A gift, `<bundle id>.gift.<entitlement>`, unlocks it for a friend and nothing for the one who buys it.
public enum MidgarShelf {
    /// The entitlement a shelf unlocks, or nil for a product that is no shelf. An entitlement may hold dots, a shelf's own name may not.
    public static func entitlement(of productID: String) -> String? {
        guard let rest = tail(of: productID, after: ".shelf."), let end = rest.lastIndex(of: ".") else {
            return nil
        }
        return isName(rest[rest.index(after: end)...]) ? entitlement(rest[..<end]) : nil
    }

    /// The entitlement a gift unlocks for whoever gets it, or nil for a product that is no gift.
    public static func gift(of productID: String) -> String? {
        tail(of: productID, after: ".gift.").flatMap(entitlement)
    }

    private static func tail(of productID: String, after marker: String) -> Substring? {
        guard let found = productID.range(of: marker), found.lowerBound != productID.startIndex else {
            return nil
        }
        return productID[found.upperBound...]
    }

    private static func entitlement(_ text: Substring) -> String? {
        text.split(separator: ".", omittingEmptySubsequences: false).allSatisfy(isName) ? String(text) : nil
    }

    private static func isName(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "_") }
    }
}
