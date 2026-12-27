@_exported import Foundation

public struct CGAffineTransform: Sendable, Equatable, Codable {
    public var a, b, c, d, tx, ty: CGFloat
    public init(a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat) {
        self.a = a; self.b = b; self.c = c; self.d = d; self.tx = tx; self.ty = ty
    }
    public init() { self = .identity }
    public init(translationX x: CGFloat, y: CGFloat) { self.init(a: 1, b: 0, c: 0, d: 1, tx: x, ty: y) }
    public init(scaleX x: CGFloat, y: CGFloat) { self.init(a: x, b: 0, c: 0, d: y, tx: 0, ty: 0) }
    public init(rotationAngle r: CGFloat) { self.init(a: cos(r), b: sin(r), c: -sin(r), d: cos(r), tx: 0, ty: 0) }
    public static let identity = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)
    public var isIdentity: Bool { self == .identity }
    /// self, then `t`.
    public func concatenating(_ t: CGAffineTransform) -> CGAffineTransform {
        .init(a: a * t.a + b * t.c, b: a * t.b + b * t.d, c: c * t.a + d * t.c, d: c * t.b + d * t.d,
              tx: tx * t.a + ty * t.c + t.tx, ty: tx * t.b + ty * t.d + t.ty)
    }
    public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(translationX: x, y: y).concatenating(self) }
    public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { CGAffineTransform(scaleX: x, y: y).concatenating(self) }
    public func inverted() -> CGAffineTransform {
        let det = a * d - b * c
        guard det != 0 else { return self }
        return .init(a: d / det, b: -b / det, c: -c / det, d: a / det, tx: (c * ty - d * tx) / det, ty: (b * tx - a * ty) / det)
    }
}

public extension CGPoint {
    func applying(_ t: CGAffineTransform) -> CGPoint { CGPoint(x: x * t.a + y * t.c + t.tx, y: x * t.b + y * t.d + t.ty) }
}

public extension CGRect {
    func applying(_ t: CGAffineTransform) -> CGRect {
        guard !isNull else { return self }
        return .around([CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: minX, y: maxY), CGPoint(x: maxX, y: maxY)]
            .map { $0.applying(t) })
    }
    static func around(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .null }
        var (l, r, t, b) = (first.x, first.x, first.y, first.y)
        for p in points { l = min(l, p.x); r = max(r, p.x); t = min(t, p.y); b = max(b, p.y) }
        return CGRect(x: l, y: t, width: r - l, height: b - t)
    }
}

/// Straight-line contours; curves are flattened as they are added.
public struct CGPath: Sendable {
    public var contours: [[CGPoint]]
    public init(contours: [[CGPoint]]) { self.contours = contours }
    public var boundingBoxOfPath: CGRect { .around(contours.flatMap { $0 }) }
    public func copy(using transform: UnsafePointer<CGAffineTransform>?) -> CGPath? {
        guard let t = transform?.pointee else { return self }
        return CGPath(contours: contours.map { $0.map { $0.applying(t) } })
    }
}

public enum CGPathElementType: Int32, Sendable { case moveToPoint = 0, addLineToPoint, addQuadCurveToPoint, addCurveToPoint, closeSubpath }
public struct CGPathElement { public var type: CGPathElementType, points: UnsafeMutablePointer<CGPoint> }
public extension CGPath {
    func applyWithBlock(_ block: (UnsafePointer<CGPathElement>) -> Void) {
        for contour in contours {
            for (i, point) in contour.enumerated() {
                var p = point
                withUnsafeMutablePointer(to: &p) { var e = CGPathElement(type: i == 0 ? .moveToPoint : .addLineToPoint, points: $0); block(&e) }
            }
            var p = CGPoint.zero
            withUnsafeMutablePointer(to: &p) { var e = CGPathElement(type: .closeSubpath, points: $0); block(&e) }
        }
    }
}

public final class CGColorSpace: Sendable {}
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace() }
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace() }
public enum CGImageAlphaInfo: UInt32 { case none = 0, premultipliedLast = 1 }
/// A gray bitmap, top row first. `alpha` is 0 where nothing was drawn.
public final class CGImage: Sendable {
    public let width, height: Int
    public let gray, alpha: [UInt8]
    public init(width: Int, height: Int, gray: [UInt8], alpha: [UInt8]) { self.width = width; self.height = height; self.gray = gray; self.alpha = alpha }
}
public extension CGRect { var debugDescription: String { "(\(minX), \(minY), \(width), \(height))" } }

/// An 8-bit gray bitmap that can fill a path (nonzero winding, sampled at pixel centers).
public final class CGContext {
    private let bytes: UnsafeMutablePointer<UInt8>, width: Int, height: Int, stride: Int, owned: Bool
    public var data: UnsafeMutableRawPointer? { UnsafeMutableRawPointer(bytes) }
    deinit { if owned { bytes.deallocate() } }
    /// Copies `image` over the whole bitmap, which must be four bytes per pixel and as large as the image.
    public func draw(_ image: CGImage, in rect: CGRect) {
        for i in 0..<min(width * height, image.gray.count) { for c in 0..<3 { bytes[i * 4 + c] = image.gray[i] }; bytes[i * 4 + 3] = image.alpha[i] }
    }
    private var ctm = CGAffineTransform.identity
    private var path: [[CGPoint]] = []
    private var gray: UInt8 = 0
    public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {
        guard bitsPerComponent == 8 else { return nil }
        owned = data == nil
        bytes = data?.assumingMemoryBound(to: UInt8.self) ?? .allocate(capacity: bytesPerRow * height)
        if owned { bytes.initialize(repeating: 0, count: bytesPerRow * height) }
         self.width = width; self.height = height; stride = bytesPerRow
    }
    public func translateBy(x: CGFloat, y: CGFloat) { ctm = ctm.translatedBy(x: x, y: y) }
    public func scaleBy(x: CGFloat, y: CGFloat) { ctm = ctm.scaledBy(x: x, y: y) }
    public func addPath(_ p: CGPath) { path += p.contours.map { $0.map { $0.applying(ctm) } } }
    public func setFillColor(gray g: CGFloat, alpha: CGFloat) { gray = UInt8(max(0, min(255, g * 255))) }
    public func fillPath() {
        for row in 0..<height {
            let y = CGFloat(height - 1 - row) + 0.5   // memory row 0 is the top
            var crossings: [(x: CGFloat, up: Int)] = []
            for c in path where c.count > 1 {
                for i in c.indices {
                    let p = c[i], q = c[(i + 1) % c.count]
                    guard (p.y <= y) != (q.y <= y) else { continue }
                    crossings.append((p.x + (y - p.y) / (q.y - p.y) * (q.x - p.x), q.y > p.y ? 1 : -1))
                }
            }
            crossings.sort { $0.x < $1.x }
            var winding = 0
            for (i, c) in crossings.enumerated() {
                winding += c.up
                guard winding != 0, i + 1 < crossings.count else { continue }
                let from = max(0, Int((c.x - 0.5).rounded(.up))), to = min(width - 1, Int((crossings[i + 1].x - 0.5).rounded(.down)))
                if from <= to { for x in from...to { bytes[row * stride + x] = gray } }
            }
        }
        path = []
    }
}
