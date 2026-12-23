import Foundation

enum TeslaProtobuf {
    static func varint(_ value: UInt64) -> Data {
        var value = value
        var data = Data()
        while value >= 0x80 {
            data.append(UInt8(value & 0x7F) | 0x80)
            value >>= 7
        }
        data.append(UInt8(value))
        return data
    }

    static func key(_ field: Int, _ wire: Int) -> Data {
        varint(UInt64((field << 3) | wire))
    }

    static func varintField(_ field: Int, _ value: UInt64) -> Data {
        key(field, 0) + varint(value)
    }

    static func boolField(_ field: Int, _ value: Bool) -> Data {
        varintField(field, value ? 1 : 0)
    }

    static func fixed32Field(_ field: Int, _ value: UInt32) -> Data {
        var data = key(field, 5)
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        return data
    }

    static func bytesField(_ field: Int, _ value: Data) -> Data {
        key(field, 2) + varint(UInt64(value.count)) + value
    }

    static func messageField(_ field: Int, _ value: Data) -> Data {
        bytesField(field, value)
    }

    static func floatField(_ field: Int, _ value: Float) -> Data {
        var data = key(field, 5)
        var bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
        return data
    }
}

struct TeslaProtobufField {
    var number: Int
    var wire: Int
    var varint: UInt64 = 0
    var bytes: Data = Data()
    var fixed32: UInt32 = 0
}

enum TeslaProtobufDecoder {
    static func fields(in data: Data) -> [TeslaProtobufField] {
        var fields: [TeslaProtobufField] = []
        var index = data.startIndex
        while index < data.endIndex {
            guard let key = readVarint(data, index: &index) else { break }
            let number = Int(key >> 3)
            let wire = Int(key & 0x7)
            var field = TeslaProtobufField(number: number, wire: wire)
            switch wire {
            case 0:
                guard let value = readVarint(data, index: &index) else { return fields }
                field.varint = value
            case 2:
                guard let length = readVarint(data, index: &index) else { return fields }
                let end = data.index(index, offsetBy: Int(length), limitedBy: data.endIndex) ?? data.endIndex
                field.bytes = data[index..<end]
                index = end
            case 5:
                guard data.distance(from: index, to: data.endIndex) >= 4 else { return fields }
                let b0 = UInt32(data[index])
                let b1 = UInt32(data[data.index(index, offsetBy: 1)])
                let b2 = UInt32(data[data.index(index, offsetBy: 2)])
                let b3 = UInt32(data[data.index(index, offsetBy: 3)])
                field.fixed32 = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
                index = data.index(index, offsetBy: 4)
            case 1:
                guard data.distance(from: index, to: data.endIndex) >= 8 else { return fields }
                index = data.index(index, offsetBy: 8)
            default:
                return fields
            }
            fields.append(field)
        }
        return fields
    }

    static func firstBytes(_ data: Data, field: Int) -> Data? {
        fields(in: data).first(where: { $0.number == field && $0.wire == 2 })?.bytes
    }

    static func firstVarint(_ data: Data, field: Int) -> UInt64? {
        fields(in: data).first(where: { $0.number == field && $0.wire == 0 })?.varint
    }

    static func firstFixed32(_ data: Data, field: Int) -> UInt32? {
        fields(in: data).first(where: { $0.number == field && $0.wire == 5 })?.fixed32
    }

    private static func readVarint(_ data: Data, index: inout Data.Index) -> UInt64? {
        var result: UInt64 = 0
        var shift = 0
        while index < data.endIndex {
            let byte = data[index]
            index = data.index(after: index)
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
            if shift > 63 { return nil }
        }
        return nil
    }
}
