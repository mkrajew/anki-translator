import Foundation

// Minimal protobuf wire format: only what the AnkiWeb `/svc/*` messages need.
// Varint (0) and length-delimited (2) are decoded; fixed64 (1) and fixed32 (5) are skipped.

enum ProtoWireError: Error, Equatable {
    case truncated
    case varintTooLong
    case invalidFieldNumber
    case unsupportedWireType(Int)
}

enum ProtoValue: Sendable, Equatable {
    case varint(UInt64)
    case bytes(Data)
}

/// A decoded message: field number → values in wire order.
struct ProtoMessage: Sendable, Equatable {
    private(set) var fields: [Int: [ProtoValue]] = [:]

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        var index = 0
        while index < bytes.count {
            let key = try Self.readVarint(bytes, &index)
            let field = Int(key >> 3)
            guard field > 0 else { throw ProtoWireError.invalidFieldNumber }
            switch Int(key & 0x7) {
            case 0:
                fields[field, default: []].append(.varint(try Self.readVarint(bytes, &index)))
            case 2:
                let length = try Self.readVarint(bytes, &index)
                guard length <= UInt64(bytes.count - index) else { throw ProtoWireError.truncated }
                let end = index + Int(length)
                fields[field, default: []].append(.bytes(Data(bytes[index..<end])))
                index = end
            case 1:
                try Self.skip(8, bytes, &index)
            case 5:
                try Self.skip(4, bytes, &index)
            case let wireType:
                throw ProtoWireError.unsupportedWireType(wireType)
            }
        }
    }

    /// Last varint of a field (protobuf semantics for singular fields).
    func varint(_ field: Int) -> UInt64? {
        fields[field]?.reversed().lazy.compactMap { if case .varint(let v) = $0 { v } else { nil } }.first
    }

    func int64(_ field: Int) -> Int64? {
        varint(field).map { Int64(bitPattern: $0) }
    }

    func allBytes(_ field: Int) -> [Data] {
        fields[field]?.compactMap { if case .bytes(let d) = $0 { d } else { nil } } ?? []
    }

    func bytes(_ field: Int) -> Data? {
        allBytes(field).last
    }

    func string(_ field: Int) -> String? {
        bytes(field).map { String(decoding: $0, as: UTF8.self) }
    }

    func strings(_ field: Int) -> [String] {
        allBytes(field).map { String(decoding: $0, as: UTF8.self) }
    }

    func messages(_ field: Int) throws -> [ProtoMessage] {
        try allBytes(field).map { try ProtoMessage(decoding: $0) }
    }

    func message(_ field: Int) throws -> ProtoMessage? {
        try bytes(field).map { try ProtoMessage(decoding: $0) }
    }

    static func readVarint(_ bytes: [UInt8], _ index: inout Int) throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard index < bytes.count else { throw ProtoWireError.truncated }
            guard shift < 64 else { throw ProtoWireError.varintTooLong }
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
    }

    private static func skip(_ count: Int, _ bytes: [UInt8], _ index: inout Int) throws {
        guard bytes.count - index >= count else { throw ProtoWireError.truncated }
        index += count
    }
}

/// Builds a message by appending fields in order.
struct ProtoWriter: Sendable {
    private(set) var data = Data()

    mutating func varint(_ field: Int, _ value: UInt64) {
        appendKey(field, wireType: 0)
        data.append(contentsOf: Self.encodeVarint(value))
    }

    mutating func int64(_ field: Int, _ value: Int64) {
        varint(field, UInt64(bitPattern: value))
    }

    mutating func bytes(_ field: Int, _ value: Data) {
        appendKey(field, wireType: 2)
        data.append(contentsOf: Self.encodeVarint(UInt64(value.count)))
        data.append(value)
    }

    mutating func string(_ field: Int, _ value: String) {
        bytes(field, Data(value.utf8))
    }

    mutating func message(_ field: Int, _ value: ProtoWriter) {
        bytes(field, value.data)
    }

    static func encodeVarint(_ value: UInt64) -> [UInt8] {
        var out: [UInt8] = []
        var rest = value
        repeat {
            let byte = UInt8(rest & 0x7F)
            rest >>= 7
            out.append(rest == 0 ? byte : byte | 0x80)
        } while rest != 0
        return out
    }

    private mutating func appendKey(_ field: Int, wireType: UInt64) {
        data.append(contentsOf: Self.encodeVarint(UInt64(field) << 3 | wireType))
    }
}
