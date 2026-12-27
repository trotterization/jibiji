@_exported import CoreGraphics
@_exported import UIKit

public struct PKInk: Equatable, Sendable {
    public enum InkType: String, Sendable, CaseIterable { case pen, pencil, marker, monoline, fountainPen, watercolor, crayon }
    public var inkType: InkType, color: UIColor
    public init(_ type: InkType, color: UIColor = .black) { inkType = type; self.color = color }
}

public struct PKStrokePoint: Equatable, Sendable {
    public var location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity, force, azimuth, altitude: CGFloat
    public init(location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity: CGFloat, force: CGFloat, azimuth: CGFloat, altitude: CGFloat) {
        self.location = location; self.timeOffset = timeOffset; self.size = size
        self.opacity = opacity; self.force = force; self.azimuth = azimuth; self.altitude = altitude
    }
}

/// Points are joined by straight lines here; PencilKit fits a B-spline.
public struct PKStrokePath: RandomAccessCollection, Equatable, Sendable {
    public enum Stride { case distance(CGFloat), time(TimeInterval) }
    var points: [PKStrokePoint]
    public let creationDate: Date
    public init<T: Sequence>(controlPoints: T, creationDate: Date) where T.Element == PKStrokePoint { points = Array(controlPoints); self.creationDate = creationDate }
    public var startIndex: Int { 0 }
    public var endIndex: Int { points.count }
    public subscript(i: Int) -> PKStrokePoint { points[i] }
    public func interpolatedPoints(in range: ClosedRange<CGFloat>? = nil, by stride: Stride) -> [PKStrokePoint] {
        guard case .distance(let step) = stride, points.count > 1 else { return points }
        var out: [PKStrokePoint] = [points[0]], carry: CGFloat = 0
        for (p, q) in zip(points, points.dropFirst()) {
            let length = hypot(q.location.x - p.location.x, q.location.y - p.location.y)
            var at = step - carry
            while at <= length, length > 0 {
                var m = p; let t = at / length
                m.location = CGPoint(x: p.location.x + (q.location.x - p.location.x) * t, y: p.location.y + (q.location.y - p.location.y) * t)
                out.append(m); at += step
            }
            carry = length - (at - step)
        }
        return out
    }
}

public struct PKStroke: Sendable {
    public var ink: PKInk, path: PKStrokePath, transform: CGAffineTransform, id = UUID()
    public var mask: UIBezierPath?
    public init(ink: PKInk, path: PKStrokePath, transform: CGAffineTransform = .identity, mask: UIBezierPath? = nil) {
        self.ink = ink; self.path = path; self.transform = transform; self.mask = mask
    }
    public var renderBounds: CGRect {
        guard !path.isEmpty else { return .null }
        let r = (path.map { max($0.size.width, $0.size.height) }.max() ?? 0) / 2 + 1   // PencilKit's own bounds are a little wider than the ink too
        return CGRect.around(path.map(\.location)).insetBy(dx: -r, dy: -r).applying(transform)
    }
}

/// Saving keeps every coordinate and stroke ID exactly, as the app's tests require of PencilKit.
public struct PKDrawing: Equatable, Sendable {
    public var strokes: [PKStroke]
    public init() { strokes = [] }
    public init<S: Sequence>(strokes: S) where S.Element == PKStroke { self.strokes = Array(strokes) }
    public var bounds: CGRect { strokes.reduce(CGRect.null) { $0.union($1.renderBounds) } }
    public static func == (a: PKDrawing, b: PKDrawing) -> Bool { a.content == b.content }
    private var content: [UInt8] { bytes(identified: false) }
    public mutating func append(_ other: PKDrawing) { strokes += other.strokes }
    public func appending(_ other: PKDrawing) -> PKDrawing { PKDrawing(strokes: strokes + other.strokes) }
    public func transformed(using t: CGAffineTransform) -> PKDrawing {
        PKDrawing(strokes: strokes.map { var s = $0; s.transform = s.transform.concatenating(t); return s })
    }

    /// Black dots of the pen's width along each stroke.
    public func image(from rect: CGRect, scale: CGFloat) -> UIImage {
        let w = max(1, Int(rect.width * scale)), h = max(1, Int(rect.height * scale))
        var alpha = [UInt8](repeating: 0, count: w * h)
        for s in strokes { for p in s.path.interpolatedPoints(by: .distance(1)) {
            let c = p.location.applying(s.transform), r = max(0.5, p.size.width / 2 * scale), cx = (c.x - rect.minX) * scale, cy = (c.y - rect.minY) * scale
            guard cx.isFinite, cy.isFinite, cx > -r, cy > -r, cx < CGFloat(w) + r, cy < CGFloat(h) + r else { continue }
            for y in max(0, Int(cy - r))...max(0, min(h - 1, Int(cy + r))) { for x in max(0, Int(cx - r))...max(0, min(w - 1, Int(cx + r)))
                where hypot(CGFloat(x) + 0.5 - cx, CGFloat(y) + 0.5 - cy) <= r { alpha[y * w + x] = 255 } }
        } }
        return UIImage(size: rect.size, cgImage: CGImage(width: w, height: h, gray: Array(repeating: 0, count: w * h), alpha: alpha))
    }

    private static let magic = Array("STUBINK1".utf8)
    public func dataRepresentation() -> Data { Data(bytes(identified: true)) }
    private func bytes(identified: Bool) -> [UInt8] {
        var out = Self.magic
        func put(_ v: CGFloat) { withUnsafeBytes(of: Double(v).bitPattern.littleEndian) { out += $0 } }
        func put(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { out += $0 } }
        put(strokes.count)
        for s in strokes {
            if identified { withUnsafeBytes(of: s.id.uuid) { out += $0 } }
            put(PKInk.InkType.allCases.firstIndex(of: s.ink.inkType)!)
            s.ink.color.rgba.forEach { put(CGFloat($0)) }
            withUnsafeBytes(of: s.path.creationDate.timeIntervalSinceReferenceDate.bitPattern.littleEndian) { out += $0 }
            [s.transform.a, s.transform.b, s.transform.c, s.transform.d, s.transform.tx, s.transform.ty].forEach { put($0) }
            let mask = s.mask?.cgPath.contours ?? []
            put(s.mask == nil ? 0 : 1); put(mask.count)
            for c in mask { put(c.count); for p in c { put(p.x); put(p.y) } }
            put(s.path.count)
            for p in s.path { [p.location.x, p.location.y, CGFloat(p.timeOffset), p.size.width, p.size.height, p.opacity, p.force, p.azimuth, p.altitude].forEach { put($0) } }
        }
        return out
    }
    public init(data: Data) throws {
        let d = [UInt8](data); var o = 8
        struct Unreadable: LocalizedError { var errorDescription: String? { "The data isn't a drawing." } }
        guard d.count >= 12, Array(d[0..<8]) == Self.magic else { throw Unreadable() }
        func u32() throws -> Int { guard o + 4 <= d.count else { throw Unreadable() }; defer { o += 4 }; return (0..<4).reduce(0) { $0 | Int(d[o + $1]) << (8 * $1) } }
        func u64() throws -> UInt64 { let low = UInt64(try u32()); return UInt64(try u32()) << 32 | low }
        func f() throws -> CGFloat { CGFloat(Double(bitPattern: try u64())) }
        strokes = []
        for _ in 0..<(try u32()) {
            guard o + 16 <= d.count else { throw Unreadable() }
            let id = d[o..<o + 16].withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
            o += 16
            let type = PKInk.InkType.allCases[try u32()]
            let c = [try f(), try f(), try f(), try f()]
            let date = Date(timeIntervalSinceReferenceDate: Double(bitPattern: try u64()))
            let t = CGAffineTransform(a: try f(), b: try f(), c: try f(), d: try f(), tx: try f(), ty: try f())
            let masked = try u32() == 1
            var mask: [[CGPoint]] = []
            for _ in 0..<(try u32()) { mask.append([]); for _ in 0..<(try u32()) { mask[mask.count - 1].append(CGPoint(x: try f(), y: try f())) } }
            var points: [PKStrokePoint] = []
            for _ in 0..<(try u32()) {
                points.append(PKStrokePoint(location: CGPoint(x: try f(), y: try f()), timeOffset: Double(try f()), size: CGSize(width: try f(), height: try f()),
                                            opacity: try f(), force: try f(), azimuth: try f(), altitude: try f()))
            }
            var stroke = PKStroke(ink: PKInk(type, color: UIColor(red: c[0], green: c[1], blue: c[2], alpha: c[3])),
                                  path: PKStrokePath(controlPoints: points, creationDate: date), transform: t, mask: masked ? UIBezierPath(cgPath: CGPath(contours: mask)) : nil)
            stroke.id = id
            strokes.append(stroke)
        }
    }
}

/// Reads nothing: no language is supported, as in the Simulator for Chinese.
public actor PKStrokeRecognizer {
    public init(preferredLanguages: [Locale.Language]) {}
    public static let supportedLanguages: [Locale.Language] = []
    public static let recognitionVersion = 0
    public func updateDrawing(_ drawing: PKDrawing) {}
    public func recognizedText(strokeIDs: Set<UUID>) -> String? { nil }
}
