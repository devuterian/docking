import Foundation

/// xxHash64. 복사 검증용으로 가장 가벼운 해시. 조각으로 나눠 넣을 수 있다.
nonisolated struct XXH64: Sendable {
    private static let p1: UInt64 = 11_400_714_785_074_694_791
    private static let p2: UInt64 = 14_029_467_366_897_019_727
    private static let p3: UInt64 = 1_609_587_929_392_839_161
    private static let p4: UInt64 = 9_650_029_242_287_828_579
    private static let p5: UInt64 = 2_870_177_450_012_600_261

    private var v1: UInt64
    private var v2: UInt64
    private var v3: UInt64
    private var v4: UInt64
    private let seed: UInt64
    private var totalLength: UInt64 = 0
    private var buffer: [UInt8] = []

    init(seed: UInt64 = 0) {
        self.seed = seed
        v1 = seed &+ Self.p1 &+ Self.p2
        v2 = seed &+ Self.p2
        v3 = seed
        v4 = seed &- Self.p1
        buffer.reserveCapacity(32)
    }

    private static func round(_ acc: UInt64, _ input: UInt64) -> UInt64 {
        var acc = acc &+ input &* p2
        acc = (acc << 31) | (acc >> 33)
        return acc &* p1
    }

    private static func merge(_ acc: UInt64, _ value: UInt64) -> UInt64 {
        var acc = acc ^ round(0, value)
        acc = acc &* p1 &+ p4
        return acc
    }

    mutating func update(_ data: Data) {
        data.withUnsafeBytes { raw in update(raw) }
    }

    mutating func update(_ raw: UnsafeRawBufferPointer) {
        totalLength &+= UInt64(raw.count)
        var offset = 0
        if !buffer.isEmpty {
            let take = min(32 - buffer.count, raw.count)
            buffer.append(contentsOf: raw[0..<take])
            offset = take
            guard buffer.count == 32 else { return }
            buffer.withUnsafeBytes { consumeStripe($0, at: 0) }
            buffer.removeAll(keepingCapacity: true)
        }
        while offset + 32 <= raw.count {
            consumeStripe(raw, at: offset)
            offset += 32
        }
        if offset < raw.count {
            buffer.append(contentsOf: raw[offset...])
        }
    }

    private mutating func consumeStripe(_ raw: UnsafeRawBufferPointer, at offset: Int) {
        v1 = Self.round(v1, raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self).littleEndian)
        v2 = Self.round(v2, raw.loadUnaligned(fromByteOffset: offset + 8, as: UInt64.self).littleEndian)
        v3 = Self.round(v3, raw.loadUnaligned(fromByteOffset: offset + 16, as: UInt64.self).littleEndian)
        v4 = Self.round(v4, raw.loadUnaligned(fromByteOffset: offset + 24, as: UInt64.self).littleEndian)
    }

    func finalize() -> UInt64 {
        var hash: UInt64
        if totalLength >= 32 {
            hash = ((v1 << 1) | (v1 >> 63)) &+ ((v2 << 7) | (v2 >> 57)) &+ ((v3 << 12) | (v3 >> 52)) &+ ((v4 << 18) | (v4 >> 46))
            hash = Self.merge(hash, v1)
            hash = Self.merge(hash, v2)
            hash = Self.merge(hash, v3)
            hash = Self.merge(hash, v4)
        } else {
            hash = seed &+ Self.p5
        }
        hash &+= totalLength
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + 8 <= raw.count {
                let k1 = Self.round(0, raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self).littleEndian)
                hash ^= k1
                hash = ((hash << 27) | (hash >> 37)) &* Self.p1 &+ Self.p4
                offset += 8
            }
            if offset + 4 <= raw.count {
                hash ^= UInt64(raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self).littleEndian) &* Self.p1
                hash = ((hash << 23) | (hash >> 41)) &* Self.p2 &+ Self.p3
                offset += 4
            }
            while offset < raw.count {
                hash ^= UInt64(raw[offset]) &* Self.p5
                hash = ((hash << 11) | (hash >> 53)) &* Self.p1
                offset += 1
            }
        }
        hash ^= hash >> 33
        hash = hash &* Self.p2
        hash ^= hash >> 29
        hash = hash &* Self.p3
        hash ^= hash >> 32
        return hash
    }
}
