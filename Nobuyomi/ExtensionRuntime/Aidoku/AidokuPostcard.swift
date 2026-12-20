import Foundation

// Postcard (https://postcard.jamesmunns.com), the binary format Aidoku sources read and write their
// data in. Integers are LEB128 varints (signed ones zigzagged), floats are little-endian, a string
// or list starts with its length, an optional with a 0 or 1 byte and an enum with its case's index.

nonisolated struct PostcardWriter {
    private(set) var bytes: [UInt8] = []

    mutating func varint(_ value: UInt64) {
        var value = value
        while value >= 0x80 {
            bytes.append(UInt8(value & 0x7F) | 0x80)
            value >>= 7
        }
        bytes.append(UInt8(value))
    }

    mutating func int(_ value: Int32) {
        varint(UInt64(UInt32(bitPattern: (value << 1) ^ (value >> 31))))
    }

    mutating func long(_ value: Int64) {
        varint(UInt64(bitPattern: (value << 1) ^ (value >> 63)))
    }

    mutating func bool(_ value: Bool) {
        bytes.append(value ? 1 : 0)
    }

    mutating func float(_ value: Float) {
        let bits = value.bitPattern
        for shift in stride(from: 0, to: 32, by: 8) { bytes.append(UInt8((bits >> UInt32(shift)) & 0xFF)) }
    }

    mutating func double(_ value: Double) {
        let bits = value.bitPattern
        for shift in stride(from: 0, to: 64, by: 8) { bytes.append(UInt8((bits >> UInt64(shift)) & 0xFF)) }
    }

    mutating func string(_ value: String) {
        let utf8 = Array(value.utf8)
        varint(UInt64(utf8.count))
        bytes.append(contentsOf: utf8)
    }

    mutating func optional<Value>(_ value: Value?, _ write: (inout PostcardWriter, Value) -> Void) {
        guard let value else {
            bytes.append(0)
            return
        }
        bytes.append(1)
        write(&self, value)
    }

    mutating func list<Value>(_ values: [Value], _ write: (inout PostcardWriter, Value) -> Void) {
        varint(UInt64(values.count))
        for value in values { write(&self, value) }
    }

    mutating func strings(_ values: [String]) {
        list(values) { $0.string($1) }
    }

    /// A map, with its keys sorted so the same map always encodes the same way.
    mutating func map(_ values: [String: String]) {
        varint(UInt64(values.count))
        for key in values.keys.sorted() {
            string(key)
            string(values[key] ?? "")
        }
    }
}

nonisolated struct PostcardReader {
    nonisolated enum Failure: Error {
        case truncated
        case invalid
    }

    private let bytes: [UInt8]
    private(set) var offset = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    var isAtEnd: Bool { offset >= bytes.count }

    mutating func byte() throws -> UInt8 {
        guard offset < bytes.count else { throw Failure.truncated }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            let next = try byte()
            guard shift < 64 else { throw Failure.invalid }
            result |= UInt64(next & 0x7F) << shift
            if next & 0x80 == 0 { return result }
            shift += 7
        }
    }

    mutating func int() throws -> Int32 {
        let raw = UInt32(truncatingIfNeeded: try varint())
        return Int32(bitPattern: (raw >> 1) ^ (0 &- (raw & 1)))
    }

    mutating func long() throws -> Int64 {
        let raw = try varint()
        return Int64(bitPattern: (raw >> 1) ^ (0 &- (raw & 1)))
    }

    mutating func bool() throws -> Bool {
        try byte() != 0
    }

    mutating func float() throws -> Float {
        var bits: UInt32 = 0
        for shift in stride(from: 0, to: 32, by: 8) { bits |= UInt32(try byte()) << UInt32(shift) }
        return Float(bitPattern: bits)
    }

    mutating func double() throws -> Double {
        var bits: UInt64 = 0
        for shift in stride(from: 0, to: 64, by: 8) { bits |= UInt64(try byte()) << UInt64(shift) }
        return Double(bitPattern: bits)
    }

    mutating func string() throws -> String {
        let count = Int(try varint())
        guard count <= bytes.count - offset else { throw Failure.truncated }
        defer { offset += count }
        return String(bytes: bytes[offset..<(offset + count)], encoding: .utf8) ?? ""
    }

    mutating func optional<Value>(_ read: (inout PostcardReader) throws -> Value) throws -> Value? {
        try byte() == 0 ? nil : try read(&self)
    }

    mutating func list<Value>(_ read: (inout PostcardReader) throws -> Value) throws -> [Value] {
        let count = try varint()
        // Every value takes at least a byte, so a longer list can't be real.
        guard count <= UInt64(bytes.count - offset) else { throw Failure.invalid }
        var values: [Value] = []
        values.reserveCapacity(Int(count))
        for _ in 0..<count { values.append(try read(&self)) }
        return values
    }

    mutating func strings() throws -> [String] {
        try list { try $0.string() }
    }

    mutating func map() throws -> [String: String] {
        let count = try varint()
        guard count <= UInt64(bytes.count - offset) else { throw Failure.invalid }
        var values: [String: String] = [:]
        for _ in 0..<count {
            let key = try string()
            values[key] = try string()
        }
        return values
    }
}
