import Foundation

/// SHA-256 that buffers its input and hashes it at the end.
public struct SHA256 {
    private var buffer = Data()
    public init() {}
    public mutating func update(bufferPointer p: UnsafeRawBufferPointer) { buffer.append(contentsOf: p) }
    public mutating func update(data: Data) { buffer.append(data) }
    public func finalize() -> [UInt8] { Self.hash(data: buffer) }

    private static let k: [UInt32] = {
        func frac(_ x: Double) -> UInt32 { UInt32((x - x.rounded(.down)) * 4294967296) }
        return primes(64).map { frac(cbrt(Double($0))) }
    }()
    private static func primes(_ n: Int) -> [Int] {
        var out: [Int] = [], i = 2
        while out.count < n { if !out.contains(where: { i % $0 == 0 }) { out.append(i) }; i += 1 }
        return out
    }
    private static let start: [UInt32] = primes(8).map { let r = Double($0).squareRoot(); return UInt32((r - r.rounded(.down)) * 4294967296) }

    public static func hash<D: DataProtocol>(data: D) -> [UInt8] {
        var m = Array(data); let bits = UInt64(m.count) * 8
        m.append(0x80); while m.count % 64 != 56 { m.append(0) }
        for s in stride(from: 56, through: 0, by: -8) { m.append(UInt8(truncatingIfNeeded: bits >> UInt64(s))) }
        var h = start, w = [UInt32](repeating: 0, count: 64)
        func r(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
        m.withUnsafeBufferPointer { m in k.withUnsafeBufferPointer { k in
            for block in stride(from: 0, to: m.count, by: 64) {
                for i in 0..<16 { let o = block + i * 4; w[i] = UInt32(m[o]) << 24 | UInt32(m[o + 1]) << 16 | UInt32(m[o + 2]) << 8 | UInt32(m[o + 3]) }
                for i in 16..<64 {
                    let a = r(w[i - 15], 7) ^ r(w[i - 15], 18) ^ w[i - 15] >> 3, b = r(w[i - 2], 17) ^ r(w[i - 2], 19) ^ w[i - 2] >> 10
                    w[i] = w[i - 16] &+ a &+ w[i - 7] &+ b
                }
                var (a, b, c, d, e, f, g, z) = (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7])
                for i in 0..<64 {
                    let t1 = z &+ (r(e, 6) ^ r(e, 11) ^ r(e, 25)) &+ (e & f ^ ~e & g) &+ k[i] &+ w[i]
                    let t2 = (r(a, 2) ^ r(a, 13) ^ r(a, 22)) &+ (a & b ^ a & c ^ b & c)
                    z = g; g = f; f = e; e = d &+ t1; d = c; c = b; b = a; a = t1 &+ t2
                }
                h[0] &+= a; h[1] &+= b; h[2] &+= c; h[3] &+= d; h[4] &+= e; h[5] &+= f; h[6] &+= g; h[7] &+= z
            }
        } }
        return h.flatMap { v in [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: v >> UInt32($0)) } }
    }
}
