import Foundation

/// Tolerant parser for a growing prefix of a JSON document (streamed model output).
///
/// The result contains only what has fully arrived: closed strings and values, objects and arrays with
/// the members that are complete so far (an unclosed container is returned as far as it goes).
/// A string, number or literal that is still being written is dropped. Malformed input stops the parse.
enum PartialJSON {
    indirect enum Value: Equatable {
        case string(String)
        /// Number, `true`, `false`, `null`: not used by the translation schema.
        case other
        case array([Value])
        case object([Member])

        struct Member: Equatable {
            var key: String
            var value: Value
        }

        subscript(key: String) -> Value? {
            guard case .object(let members) = self else { return nil }
            return members.last { $0.key == key }?.value
        }

        var string: String? {
            if case .string(let value) = self { value } else { nil }
        }

        var items: [Value] {
            if case .array(let values) = self { values } else { [] }
        }
    }

    static func parse(_ text: String) -> Value? {
        var parser = Parser(bytes: Array(text.utf8))
        return parser.value()?.value
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0

        private var atEnd: Bool { index >= bytes.count }

        private mutating func skipWhitespace() {
            while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        /// `nil`: nothing usable (end of input inside a scalar, or malformed). `complete`: the value is closed.
        mutating func value() -> (value: Value, complete: Bool)? {
            skipWhitespace()
            guard !atEnd else { return nil }
            switch bytes[index] {
            case UInt8(ascii: "\""):
                guard let string = string() else { return nil }
                return (.string(string), true)
            case UInt8(ascii: "{"): return object()
            case UInt8(ascii: "["): return array()
            default: return literal()
            }
        }

        private mutating func literal() -> (value: Value, complete: Bool)? {
            let delimiters: Set<UInt8> = [0x2C, 0x7D, 0x5D, 0x20, 0x09, 0x0A, 0x0D]
            let start = index
            while index < bytes.count, !delimiters.contains(bytes[index]) { index += 1 }
            // Reaching the end means the token may still grow.
            guard !atEnd, index > start else { return nil }
            return (.other, true)
        }

        private mutating func object() -> (value: Value, complete: Bool)? {
            index += 1
            var members: [Value.Member] = []
            while true {
                skipWhitespace()
                guard !atEnd else { return (.object(members), false) }
                switch bytes[index] {
                case UInt8(ascii: "}"):
                    index += 1
                    return (.object(members), true)
                case UInt8(ascii: ","):
                    index += 1
                case UInt8(ascii: "\""):
                    guard let key = string() else { return (.object(members), false) }
                    skipWhitespace()
                    guard !atEnd, bytes[index] == UInt8(ascii: ":") else { return (.object(members), false) }
                    index += 1
                    guard let (value, complete) = value() else { return (.object(members), false) }
                    members.append(Value.Member(key: key, value: value))
                    if !complete { return (.object(members), false) }
                default:
                    return (.object(members), false)
                }
            }
        }

        private mutating func array() -> (value: Value, complete: Bool)? {
            index += 1
            var items: [Value] = []
            while true {
                skipWhitespace()
                guard !atEnd else { return (.array(items), false) }
                switch bytes[index] {
                case UInt8(ascii: "]"):
                    index += 1
                    return (.array(items), true)
                case UInt8(ascii: ","):
                    index += 1
                default:
                    guard let (value, complete) = value() else { return (.array(items), false) }
                    items.append(value)
                    if !complete { return (.array(items), false) }
                }
            }
        }

        /// A closed string, or `nil` when the input ends inside it. Starts at the opening quote.
        private mutating func string() -> String? {
            index += 1
            var buffer: [UInt8] = []
            while index < bytes.count {
                let byte = bytes[index]
                switch byte {
                case UInt8(ascii: "\""):
                    index += 1
                    return String(decoding: buffer, as: UTF8.self)
                case UInt8(ascii: "\\"):
                    guard index + 1 < bytes.count else { return nil }
                    let escape = bytes[index + 1]
                    index += 2
                    switch escape {
                    case UInt8(ascii: "n"): buffer.append(0x0A)
                    case UInt8(ascii: "t"): buffer.append(0x09)
                    case UInt8(ascii: "r"): buffer.append(0x0D)
                    case UInt8(ascii: "b"): buffer.append(0x08)
                    case UInt8(ascii: "f"): buffer.append(0x0C)
                    case UInt8(ascii: "u"):
                        guard let scalar = unicodeEscape() else { return nil }
                        buffer.append(contentsOf: Array(String(scalar).utf8))
                    default: buffer.append(escape)
                    }
                default:
                    buffer.append(byte)
                    index += 1
                }
            }
            return nil
        }

        /// After `\u`: four hex digits, plus a following `\uXXXX` for a surrogate pair. `nil`: input ended.
        private mutating func unicodeEscape() -> Unicode.Scalar? {
            guard let high = hex4() else { return nil }
            guard (0xD800...0xDBFF).contains(high) else {
                return Unicode.Scalar(high) ?? "\u{FFFD}"
            }
            guard index + 1 < bytes.count else { return nil }
            guard bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u") else { return "\u{FFFD}" }
            index += 2
            guard let low = hex4() else { return nil }
            guard (0xDC00...0xDFFF).contains(low) else { return "\u{FFFD}" }
            return Unicode.Scalar(0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00)) ?? "\u{FFFD}"
        }

        private mutating func hex4() -> UInt32? {
            guard index + 4 <= bytes.count else { return nil }
            var value: UInt32 = 0
            for offset in 0..<4 {
                guard let digit = Character(UnicodeScalar(bytes[index + offset])).hexDigitValue else {
                    index += 4
                    return 0xFFFD
                }
                value = value * 16 + UInt32(digit)
            }
            index += 4
            return value
        }
    }
}
