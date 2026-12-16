// The little of protobuf that Zwift's trainer messages need: varints and nested messages.

struct ProtoWriter {
    private(set) var bytes: [UInt8] = []

    mutating func varint(_ field: Int, _ value: UInt64) {
        raw(UInt64(field << 3))
        raw(value)
    }

    /// A `sint32` or `sint64` field, which is zigzag encoded.
    mutating func signed(_ field: Int, _ value: Int64) {
        varint(field, UInt64(bitPattern: (value << 1) ^ (value >> 63)))
    }

    mutating func message(_ field: Int, _ body: ProtoWriter) {
        raw(UInt64(field << 3 | 2))
        raw(UInt64(body.bytes.count))
        bytes += body.bytes
    }

    private mutating func raw(_ value: UInt64) {
        var rest = value
        while rest >= 0x80 {
            bytes.append(UInt8(rest & 0x7F) | 0x80)
            rest >>= 7
        }
        bytes.append(UInt8(rest))
    }
}

/// The varint fields of a message by field number, or nil when the bytes are not a whole message. Other fields are skipped.
func protoVarints(_ bytes: ArraySlice<UInt8>) -> [Int: UInt64]? {
    var fields: [Int: UInt64] = [:]
    var rest = bytes

    func varint() -> UInt64? {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while let byte = rest.popFirst(), shift < 64 {
            value |= UInt64(byte & 0x7F) << shift
            if byte < 0x80 { return value }
            shift += 7
        }
        return nil
    }

    while !rest.isEmpty {
        guard let key = varint() else { return nil }
        let skipped: Int
        switch key & 7 {
        case 0:
            guard let value = varint() else { return nil }
            fields[Int(key >> 3)] = value
            continue
        case 1: skipped = 8
        case 2:
            guard let length = varint(), length <= UInt64(rest.count) else { return nil }
            skipped = Int(length)
        case 5: skipped = 4
        default: return nil
        }
        guard skipped <= rest.count else { return nil }
        rest = rest.dropFirst(skipped)
    }
    return fields
}
