import Foundation

/// The address a pass or a gift travels under: `https://midgarcorp.cc/pass/<app>/<token>#<giver>`, or `<the app's scheme>://pass/<token>#<giver>` from the page behind it, with `gift` in the place of `pass` for a gift.
///
/// The giver's name stands after the `#`, which a browser and the App Store keep to themselves, so no server ever learns it.
public struct MidgarPassLink: Sendable, Equatable {
    /// What the link brings.
    public enum Kind: String, Sendable {
        case pass
        case gift
    }

    static let host = "midgarcorp.cc"
    static let longestName = 40
    private static let tokenLength = 22

    public let token: String
    public let giver: String?

    /// Reads a link that opened the app, or nil when it is nothing of the kind for this app.
    public init?(_ url: URL, slug: String, kind: Kind = .pass) {
        let path = url.path.split(separator: "/").map(String.init)
        let isPage = url.scheme == "https" && url.host == Self.host && path.count == 3 && path[0] == kind.rawValue && path[1] == slug
        let isScheme = url.scheme != "https" && url.scheme != "http" && url.host == kind.rawValue && path.count == 1
        guard isPage || isScheme, let token = path.last, Self.isToken(token) else {
            return nil
        }
        self.token = token
        giver = url.fragment(percentEncoded: false).flatMap(Self.name)
    }

    /// The link with the giver's name on it.
    static func signed(_ link: URL, by giver: String?) -> URL {
        guard let name = giver.flatMap(name), var parts = URLComponents(url: link, resolvingAgainstBaseURL: false) else {
            return link
        }
        parts.fragment = name
        return parts.url ?? link
    }

    /// A name as it may stand in a link: one line, not too long, or nil when nothing is left of it.
    static func name(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").filter { !$0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } }
        return line.isEmpty ? nil : String(line.prefix(longestName))
    }

    private static func isToken(_ text: String) -> Bool {
        text.count == tokenLength && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}
