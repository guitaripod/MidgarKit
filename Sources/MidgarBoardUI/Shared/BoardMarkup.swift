import Foundation

/// An answer's words with what is light Markdown in them read: bold, italic, code, struck out words and links. Anything else in it, headings and lists included, stays as it was written, so nothing is ever lost.
struct BoardMarkup: Equatable {
    struct Style: OptionSet, Hashable {
        let rawValue: Int

        static let bold = Style(rawValue: 1)
        static let italic = Style(rawValue: 2)
        static let code = Style(rawValue: 4)
        static let struck = Style(rawValue: 8)
    }

    struct Run: Equatable {
        let range: NSRange
        let style: Style
    }

    let words: String
    var runs: [Run] = []
    var links: [BoardLinks.Link] = []

    /// What a person wrote, exactly as they wrote it.
    static func plain(_ text: String, leadsOut: Bool) -> BoardMarkup {
        BoardMarkup(words: text, links: leadsOut ? BoardLinks.find(in: text) : [])
    }

    /// - Parameter leadsOut: Whether links may be followed. Where they may not, their words stay and the rest goes.
    static func read(_ text: String, leadsOut: Bool) -> BoardMarkup {
        guard text.contains(where: "*_`~[".contains), let parsed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else {
            return plain(text, leadsOut: leadsOut)
        }
        let words = String(parsed.characters)
        var runs: [Run] = []
        var links: [BoardLinks.Link] = []
        var place = 0
        for run in parsed.runs {
            let range = NSRange(location: place, length: String(parsed[run.range].characters).utf16.count)
            place += range.length
            let style = Style(run.inlinePresentationIntent ?? [])
            if !style.isEmpty {
                runs.append(Run(range: range, style: style))
            }
            if leadsOut, let url = run.link.flatMap(BoardLinks.allowed) {
                links.append(BoardLinks.Link(range: range, url: url))
            }
        }
        let found = leadsOut ? BoardLinks.find(in: words).filter { found in !links.contains { NSIntersectionRange($0.range, found.range).length > 0 } } : []
        return BoardMarkup(words: words, runs: runs, links: (links + found).sorted { $0.range.location < $1.range.location })
    }

    /// An answer's words without the signs, for a list, a quote, a banner or a screen reader.
    static func words(of text: String) -> String {
        read(text, leadsOut: false).words
    }
}

private extension BoardMarkup.Style {
    init(_ intent: InlinePresentationIntent) {
        self = []
        if intent.contains(.stronglyEmphasized) { insert(.bold) }
        if intent.contains(.emphasized) { insert(.italic) }
        if intent.contains(.code) { insert(.code) }
        if intent.contains(.strikethrough) { insert(.struck) }
    }
}

#if canImport(UIKit)
import UIKit

extension BoardMarkup {
    /// The words as a view draws them. The fonts are the given one's, so they are made anew when the text size changes.
    func attributed(font: UIFont, color: UIColor) -> NSAttributedString {
        let text = NSMutableAttributedString(string: words, attributes: [.font: font, .foregroundColor: color])
        for run in runs {
            text.addAttributes(attributes(run.style, font: font, color: color), range: run.range)
        }
        for link in links {
            text.addAttribute(.link, value: link.url, range: link.range)
        }
        return text
    }

    private func attributes(_ style: Style, font: UIFont, color: UIColor) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [:]
        if style.contains(.code) {
            attributes[.font] = UIFont.monospacedSystemFont(ofSize: font.pointSize * 0.92, weight: style.contains(.bold) ? .semibold : .regular)
            attributes[.backgroundColor] = color.withAlphaComponent(0.09)
        } else {
            var traits = font.fontDescriptor.symbolicTraits
            if style.contains(.bold) { traits.insert(.traitBold) }
            if style.contains(.italic) { traits.insert(.traitItalic) }
            attributes[.font] = font.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: font.pointSize) } ?? font
        }
        if style.contains(.struck) {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        return attributes
    }
}
#elseif canImport(AppKit)
import AppKit

extension BoardMarkup {
    /// The words as a view draws them.
    func attributed(font: NSFont, color: NSColor) -> NSAttributedString {
        let text = NSMutableAttributedString(string: words, attributes: [.font: font, .foregroundColor: color])
        for run in runs {
            text.addAttributes(attributes(run.style, font: font, color: color), range: run.range)
        }
        for link in links {
            text.addAttribute(.link, value: link.url, range: link.range)
        }
        return text
    }

    private func attributes(_ style: Style, font: NSFont, color: NSColor) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [:]
        if style.contains(.code) {
            attributes[.font] = NSFont.monospacedSystemFont(ofSize: font.pointSize * 0.92, weight: style.contains(.bold) ? .semibold : .regular)
            attributes[.backgroundColor] = color.withAlphaComponent(0.09)
        } else {
            var traits = font.fontDescriptor.symbolicTraits
            if style.contains(.bold) { traits.insert(.bold) }
            if style.contains(.italic) { traits.insert(.italic) }
            attributes[.font] = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: font.pointSize) ?? font
        }
        if style.contains(.struck) {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        return attributes
    }
}
#endif
