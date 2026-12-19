import Foundation
import Testing
@testable import AnkiCore

struct ProtoWireTests {
    @Test(arguments: [UInt64(0), 1, 127, 128, 300, 16_384, 1_758_517_532_785, UInt64.max])
    func varintRoundTrip(value: UInt64) throws {
        let bytes = ProtoWriter.encodeVarint(value)
        var index = 0
        #expect(try ProtoMessage.readVarint(bytes, &index) == value)
        #expect(index == bytes.count)
    }

    @Test func knownEncodings() {
        #expect(ProtoWriter.encodeVarint(300) == [0xAC, 0x02])
        #expect(proto { $0.string(1, "hi") } == Data([0x0A, 0x02, 0x68, 0x69]))
        #expect(proto { $0.varint(2, 150) } == Data([0x10, 0x96, 0x01]))
    }

    @Test func roundTripMessage() throws {
        let data = proto {
            $0.string(1, "Привет")
            $0.string(1, "")
            $0.int64(2, -1)
            $0.message(3, { var inner = ProtoWriter(); inner.int64(1, 42); return inner }())
        }
        let message = try ProtoMessage(decoding: data)
        #expect(message.strings(1) == ["Привет", ""])
        #expect(message.int64(2) == -1)
        #expect(try message.message(3)?.int64(1) == 42)
        #expect(message.string(9) == nil)
    }

    @Test func lastValueWinsForSingularFields() throws {
        let message = try ProtoMessage(decoding: proto { $0.varint(1, 1); $0.varint(1, 2) })
        #expect(message.varint(1) == 2)
    }

    @Test func skipsFixed64AndFixed32() throws {
        var data = Data([0x09]) + Data(repeating: 0xFF, count: 8) // field 1, wire type 1
        data += Data([0x15]) + Data(repeating: 0xEE, count: 4) // field 2, wire type 5
        data += proto { $0.string(3, "ok") }
        let message = try ProtoMessage(decoding: data)
        #expect(message.fields.keys.sorted() == [3])
        #expect(message.string(3) == "ok")
    }

    @Test func rejectsMalformedInput() {
        #expect(throws: ProtoWireError.truncated) { try ProtoMessage(decoding: Data([0x0A, 0x05, 0x61])) }
        #expect(throws: ProtoWireError.truncated) { try ProtoMessage(decoding: Data([0x08, 0x80])) }
        #expect(throws: ProtoWireError.truncated) { try ProtoMessage(decoding: Data([0x09, 0x00])) }
        #expect(throws: ProtoWireError.unsupportedWireType(3)) { try ProtoMessage(decoding: Data([0x0B])) }
        #expect(throws: ProtoWireError.invalidFieldNumber) { try ProtoMessage(decoding: Data([0x00, 0x00])) }
        #expect(throws: ProtoWireError.varintTooLong) {
            try ProtoMessage(decoding: Data([0x08] + Array(repeating: 0xFF, count: 11)))
        }
    }

    @Test func decodesGetInfoForAddingFixture() throws {
        let message = try ProtoMessage(decoding: try Fixture.data("get-info-for-adding"))
        let notetypes = try message.messages(1)
        let decks = try message.messages(2)
        #expect(notetypes.count == 10)
        #expect(decks.map { $0.string(2) } == ["Default", "English", "Русский"])
        #expect(message.int64(4) == 1_758_517_532_785)
        // Field entries contain varints above Int64.max (field 9) — must decode.
        let fields = try message.messages(5)
        #expect(fields.map { $0.string(2) } == ["Foreign", "Polish"])
        #expect(try fields[0].message(5)?.varint(9) == 15_834_239_078_354_694_917)
    }

    @Test func decodesEmptyAddResponse() throws {
        let message = try ProtoMessage(decoding: try Fixture.data("add-or-update-response"))
        #expect(message.fields.isEmpty)
    }
}
