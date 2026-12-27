import Foundation

/// What a control is set to. It travels as the plain JSON value it is.
public enum MediaValue: Sendable, Hashable, Codable {
    case word(String)
    case number(Double)
    case flag(Bool)

    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let flag = try? box.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? box.decode(Double.self) {
            self = .number(number)
        } else {
            self = .word(try box.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        switch self {
        case .word(let word): try box.encode(word)
        case .flag(let flag): try box.encode(flag)
        case .number(let number):
            if let whole = Int(exactly: number) { try box.encode(whole) } else { try box.encode(number) }
        }
    }

    public var word: String? {
        if case .word(let word) = self { return word }
        return nil
    }

    public var number: Double? {
        if case .number(let number) = self { return number }
        return nil
    }

    public var flag: Bool? {
        if case .flag(let flag) = self { return flag }
        return nil
    }
}

extension MediaValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral {
    public init(stringLiteral word: String) { self = .word(word) }
    public init(integerLiteral number: Int) { self = .number(Double(number)) }
    public init(booleanLiteral flag: Bool) { self = .flag(flag) }
}
