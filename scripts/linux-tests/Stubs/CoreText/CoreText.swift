@_exported import CoreGraphics

public typealias CGGlyph = UInt16
public typealias CFIndex = Int
public struct CFRange { public var location, length: Int; public init(location: Int, length: Int) { self.location = location; self.length = length } }
nonisolated(unsafe) public let kCTFontAttributeName = NSString("NSFont")

/// Reads outlines and advances out of the app's bundled TrueType font (glyf, cmap formats 4 and 12).
public final class CTFont: NSObject, @unchecked Sendable {
    public let pointSize: CGFloat
    let file: TrueType?
    public var isBundled: Bool { file != nil }
    init(file: TrueType?, size: CGFloat) { self.file = file; pointSize = size }
    public convenience init?(name: String, size: CGFloat) {
        guard let file = TrueType.bundled, name == "LXGWWenKaiTC-Regular" else { return nil }
        self.init(file: file, size: size)
    }
    public static func systemFont(ofSize size: CGFloat) -> CTFont { CTFont(file: TrueType.bundled, size: size) }
}

final class TrueType: @unchecked Sendable {
    static let bundled = Bundle.main.url(forResource: "LXGWWenKaiTC-Regular", withExtension: "ttf").flatMap { try? Data(contentsOf: $0) }.map(TrueType.init)
    let d: [UInt8]
    var tables: [String: Int] = [:]
    let unitsPerEm: Int, longLoca: Bool, hMetrics: Int
    private var map: [UInt32: Int] = [:]
    func u8(_ o: Int) -> Int { Int(d[o]) }
    func u16(_ o: Int) -> Int { Int(d[o]) << 8 | Int(d[o + 1]) }
    func i16(_ o: Int) -> Int { Int(Int16(bitPattern: UInt16(u16(o)))) }
    func u32(_ o: Int) -> Int { u16(o) << 16 | u16(o + 2) }

    init(_ data: Data) {
        d = [UInt8](data)
        func r16(_ b: [UInt8], _ o: Int) -> Int { Int(b[o]) << 8 | Int(b[o + 1]) }
        func r32(_ b: [UInt8], _ o: Int) -> Int { r16(b, o) << 16 | r16(b, o + 2) }
        for i in 0..<r16(d, 4) {
            let o = 12 + i * 16
            tables[String(decoding: d[o..<o + 4], as: UTF8.self)] = r32(d, o + 8)
        }
        unitsPerEm = r16(d, tables["head"]! + 18)
        longLoca = r16(d, tables["head"]! + 50) == 1
        hMetrics = r16(d, tables["hhea"]! + 34)
        let cmap = tables["cmap"]!
        for i in 0..<u16(cmap + 2) {
            let sub = cmap + u32(cmap + 4 + i * 8 + 4)
            switch u16(sub) {
            case 12:
                for g in 0..<u32(sub + 12) {
                    let o = sub + 16 + g * 12, first = u32(o), last = u32(o + 4), glyph = u32(o + 8)
                    for c in first...last { map[UInt32(c)] = glyph + c - first }
                }
            case 4:
                let n = u16(sub + 6) / 2, ends = sub + 14, starts = ends + n * 2 + 2, deltas = starts + n * 2, ranges = deltas + n * 2
                for s in 0..<n {
                    let first = u16(starts + s * 2), last = u16(ends + s * 2), offset = u16(ranges + s * 2)
                    guard first <= last, first != 0xFFFF else { continue }
                    for c in first...last where map[UInt32(c)] == nil {
                        let raw = offset == 0 ? c : u16(ranges + s * 2 + offset + (c - first) * 2)
                        if raw != 0 { map[UInt32(c)] = (raw + u16(deltas + s * 2)) & 0xFFFF }
                    }
                }
            default: break
            }
        }
    }

    func glyph(_ s: Unicode.Scalar) -> Int { map[s.value] ?? 0 }
    func advance(_ g: Int) -> Int { u16(tables["hmtx"]! + min(g, hMetrics - 1) * 4) }

    func outline(_ g: Int, depth: Int = 0) -> [[CGPoint]] {
        let loca = tables["loca"]!, glyf = tables["glyf"]!
        let from = longLoca ? u32(loca + g * 4) : u16(loca + g * 2) * 2, to = longLoca ? u32(loca + g * 4 + 4) : u16(loca + g * 2 + 2) * 2
        guard to > from, depth < 6 else { return [] }
        var o = glyf + from
        let count = i16(o)
        o += 10
        if count < 0 {   // composite
            var out: [[CGPoint]] = [], flags = 0
            repeat {
                flags = u16(o); let part = u16(o + 2); o += 4
                var dx = 0, dy = 0
                if flags & 1 != 0 { dx = i16(o); dy = i16(o + 2); o += 4 } else { dx = Int(Int8(bitPattern: d[o])); dy = Int(Int8(bitPattern: d[o + 1])); o += 2 }
                var t = CGAffineTransform.identity
                func f(_ o: Int) -> CGFloat { CGFloat(i16(o)) / 16384 }
                if flags & 8 != 0 { t.a = f(o); t.d = t.a; o += 2 }
                else if flags & 0x40 != 0 { t.a = f(o); t.d = f(o + 2); o += 4 }
                else if flags & 0x80 != 0 { t.a = f(o); t.b = f(o + 2); t.c = f(o + 4); t.d = f(o + 6); o += 8 }
                t.tx = CGFloat(dx); t.ty = CGFloat(dy)
                out += outline(part, depth: depth + 1).map { $0.map { $0.applying(t) } }
            } while flags & 0x20 != 0
            return out
        }
        let ends = (0..<count).map { u16(o + $0 * 2) }
        o += count * 2
        o += 2 + u16(o)
        let points = (ends.last ?? -1) + 1
        var flags: [Int] = []
        while flags.count < points {
            let f = u8(o); o += 1; flags.append(f)
            if f & 8 != 0 { flags += Array(repeating: f, count: u8(o)); o += 1 }
        }
        func coordinates(_ short: Int, _ same: Int) -> [Int] {
            var v = 0
            return (0..<points).map { i in
                if flags[i] & short != 0 { v += flags[i] & same != 0 ? u8(o) : -u8(o); o += 1 } else if flags[i] & same == 0 { v += i16(o); o += 2 }
                return v
            }
        }
        let xs = coordinates(2, 16), ys = coordinates(4, 32)
        var out: [[CGPoint]] = [], first = 0
        for end in ends {
            defer { first = end + 1 }
            guard end > first else { continue }
            let n = end - first + 1
            func p(_ i: Int) -> (CGPoint, Bool) { let j = first + (i % n + n) % n; return (CGPoint(x: xs[j], y: ys[j]), flags[j] & 1 != 0) }
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            let start = (0..<n).first { p($0).1 } ?? 0
            var current = p(start).1 ? p(start).0 : mid(p(start).0, p(start - 1).0)
            var line = [current]
            for i in (p(start).1 ? 1 : 0)...n {
                let (point, on) = p(start + i)
                if on { if line.last != point { line.append(point) }; current = point; continue }
                if i == n { break }
                let (next, nextOn) = p(start + i + 1)
                let target = nextOn ? next : mid(point, next)
                for s in 1...8 {
                    let t = CGFloat(s) / 8, u = 1 - t
                    line.append(CGPoint(x: u * u * current.x + 2 * u * t * point.x + t * t * target.x, y: u * u * current.y + 2 * u * t * point.y + t * t * target.y))
                }
                current = target
            }
            out.append(line)
        }
        return out
    }
}

public final class CTRun { let glyphs: [CGGlyph], positions: [CGPoint], font: CTFont
    init(_ g: [CGGlyph], _ p: [CGPoint], _ f: CTFont) { glyphs = g; positions = p; font = f } }
public final class CTLine { let run: CTRun, offsets: [CGFloat]
    init(_ r: CTRun, _ o: [CGFloat]) { run = r; offsets = o } }

public func CTLineCreateWithAttributedString(_ s: NSAttributedString) -> CTLine {
    let font = s.length == 0 ? CTFont.systemFont(ofSize: 12) : s.attribute(.init("NSFont"), at: 0, effectiveRange: nil) as! CTFont
    var x: CGFloat = 0, glyphs: [CGGlyph] = [], positions: [CGPoint] = [], offsets: [CGFloat] = [0]
    for scalar in s.string.precomposedStringWithCanonicalMapping.unicodeScalars {
        let g = font.file?.glyph(scalar) ?? 0
        glyphs.append(CGGlyph(g)); positions.append(CGPoint(x: x, y: 0))
        x += CGFloat(font.file?.advance(g) ?? 0) * font.pointSize / CGFloat(font.file?.unitsPerEm ?? 1000)
        for _ in 0..<UTF16.width(scalar) { offsets.append(x) }
    }
    return CTLine(CTRun(glyphs, positions, font), offsets)
}
public func CTLineGetGlyphRuns(_ l: CTLine) -> Any { [l.run] }
public func CTLineGetOffsetForStringIndex(_ l: CTLine, _ i: Int, _: UnsafeMutablePointer<CGFloat>?) -> CGFloat { l.offsets[min(i, l.offsets.count - 1)] }
public func CTRunGetGlyphCount(_ r: CTRun) -> Int { r.glyphs.count }
public func CTRunGetGlyphs(_ r: CTRun, _: CFRange, _ out: UnsafeMutablePointer<CGGlyph>) { for (i, g) in r.glyphs.enumerated() { out[i] = g } }
public func CTRunGetPositions(_ r: CTRun, _: CFRange, _ out: UnsafeMutablePointer<CGPoint>) { for (i, p) in r.positions.enumerated() { out[i] = p } }
public func CTRunGetAttributes(_ r: CTRun) -> NSDictionary { NSDictionary(object: r.font, forKey: kCTFontAttributeName) }
public func CTFontCreatePathForGlyph(_ f: CTFont, _ g: CGGlyph, _: UnsafePointer<CGAffineTransform>?) -> CGPath? {
    guard let file = f.file else { return nil }
    let contours = file.outline(Int(g))
    guard !contours.isEmpty else { return nil }
    let k = f.pointSize / CGFloat(file.unitsPerEm)
    return CGPath(contours: contours.map { $0.map { CGPoint(x: $0.x * k, y: $0.y * k) } })
}
