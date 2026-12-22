import Foundation

/// Which way somebody's words run, whatever language the app itself is in.
enum BoardDirection {
    case leftToRight, rightToLeft

    /// The direction of the first letter that has one, or nil for a text without letters, such as a number or a smiley.
    init?(of text: String) {
        guard let letter = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else {
            return nil
        }
        self = Self.mirrored.contains { $0.contains(letter.value) } ? .rightToLeft : .leftToRight
    }

    /// Hebrew, Arabic, Syriac, Thaana and N'Ko with their presentation forms, and the old scripts beside them.
    private static let mirrored: [ClosedRange<UInt32>] = [0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF]
}
