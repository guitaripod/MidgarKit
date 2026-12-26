import Foundation
import Testing
@testable import MidgarBoardUI

/// The words in the source and the words in the catalog are the same ones, in every language the kit speaks.
@Suite struct StringsTests {
    private static let languages: Set<String> = [
        "ar", "cs", "da", "de", "en", "es", "fi", "fr", "id", "is", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "pt-PT", "ru", "sv", "th", "tr", "uk", "vi",
        "zh-Hans", "zh-Hant"
    ]

    /// Names nobody translates.
    private static let names = ["Claude", "Anthropic", "GitHub", "App Store", "VoiceOver"]

    private static let module = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/MidgarBoardUI")

    private static func catalog() throws -> [String: [String: String]] {
        let file = module.appendingPathComponent("Resources/Localizable.xcstrings")
        let document = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let strings = try #require(document["strings"] as? [String: [String: Any]])
        return strings.mapValues { entry in
            (entry["localizations"] as? [String: [String: Any]] ?? [:]).compactMapValues { ($0["stringUnit"] as? [String: Any])?["value"] as? String }
        }
    }

    static func translations(of key: String) throws -> [String: String] {
        try #require(try catalog()[key])
    }

    /// The keys of `BoardStrings.swift` as the catalog writes them: a number is `%lld`, everything else `%@`.
    private static func keysInTheSource() throws -> Set<String> {
        let source = try String(contentsOf: module.appendingPathComponent("Shared/BoardStrings.swift"), encoding: .utf8)
        var numbers: Set<String> = []
        var keys: Set<String> = []
        for line in source.split(separator: "\n") {
            if line.contains("static func") {
                numbers = Set(line.matches(of: /(\w+): Int/).map { String($0.output.1) })
            }
            guard let key = line.firstMatch(of: /^\s*text\("((?:[^"\\]|\\.)*)", "/)?.output.1 else {
                continue
            }
            keys.insert(String(key).replacing(/\\\((\w+)\)/) { numbers.contains(String($0.output.1)) ? "%lld" : "%@" })
        }
        return keys
    }

    private static func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|@)/).map { String($0.output.1) }.sorted()
    }

    @Test func theCatalogHoldsWhatTheSourceSaysAndNothingElse() throws {
        let source = try Self.keysInTheSource()
        let catalog = try Set(Self.catalog().keys)

        #expect(source.count > 150)
        #expect(source.subtracting(catalog).sorted() == [], "in the source only")
        #expect(catalog.subtracting(source).sorted() == [], "in the catalog only")
    }

    @Test func everyStringIsThereInEveryLanguage() throws {
        for (key, values) in try Self.catalog() {
            #expect(Set(values.keys) == Self.languages, "languages of: \(key)")
            #expect(values["en"] == key, "the English of: \(key)")
            for (language, value) in values {
                #expect(!value.isEmpty && value == value.trimmingCharacters(in: .whitespacesAndNewlines), "\(language) for: \(key)")
            }
        }
    }

    @Test func everyTranslationKeepsWhatIsPutIntoItAndTheNames() throws {
        for (key, values) in try Self.catalog() {
            for (language, value) in values {
                #expect(Self.placeholders(value) == Self.placeholders(key), "\(language) placeholders: \(value)")
                #expect(!value.contains("\u{2014}") && !value.contains("\u{2013}"), "\(language) has a dash: \(value)")
                for name in Self.names where key.contains(name) && !Self.hasItsOwnName(name, in: language) {
                    #expect(value.contains(name), "\(language) lost \(name): \(value)")
                }
            }
        }
    }

    /// Apple calls VoiceOver by another name in Arabic and Chinese.
    private static func hasItsOwnName(_ name: String, in language: String) -> Bool {
        name == "VoiceOver" && ["ar", "zh-Hans", "zh-Hant"].contains(language)
    }

    @Test func aLanguageWithItsOwnScriptIsNotLeftInEnglish() throws {
        let kept: Set<String> = ["Marcus", "VoiceOver", "Wi-Fi", "%@: %@", "OK"]
        for (key, values) in try Self.catalog() where !kept.contains(key) {
            for language in ["ar", "ja", "ko", "ru", "th", "uk", "zh-Hans", "zh-Hant"] {
                #expect(values[language] != key, "\(language) is still English for: \(key)")
            }
        }
    }

    /// Every word on a bug board has to be read at a glance, so a button never becomes a sentence in another language.
    @Test func aShortStringStaysShort() throws {
        for (key, values) in try Self.catalog() where key.count <= 24 && !key.contains("%") {
            for (language, value) in values {
                #expect(value.count <= 40, "\(language) is long for \(key): \(value)")
            }
        }
    }
}
