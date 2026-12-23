import Foundation

/// The links in somebody's words: web pages and email addresses. An address of any other kind stays plain words.
enum BoardLinks {
    private static let schemes: Set<String> = ["http", "https", "mailto"]
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    struct Link: Equatable {
        let range: NSRange
        let url: URL
    }

    /// Every link in the text. Only a text with a dot inside a word or a whole address can have one, which saves most messages the search.
    static func find(in text: String) -> [Link] {
        guard hasDotInWord(text) || text.contains("://"), let detector else {
            return []
        }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            match.url.flatMap(allowed).map { Link(range: match.range, url: $0) }
        }
    }

    /// The address, if it is of a kind the board opens.
    static func allowed(_ url: URL) -> URL? {
        schemes.contains(url.scheme?.lowercased() ?? "") ? url : nil
    }

    private static func hasDotInWord(_ text: String) -> Bool {
        zip(text.unicodeScalars, text.unicodeScalars.dropFirst()).contains { $0 == "." && CharacterSet.alphanumerics.contains($1) }
    }
}
