@_exported import CoreGraphics
@_exported import CoreText

public typealias UIFont = CTFont
public extension NSAttributedString.Key { static let font = NSAttributedString.Key("NSFont") }

public final class UIColor: NSObject, @unchecked Sendable {
    public let rgba: [Float]
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { rgba = [red, green, blue, alpha].map { Float($0) } }
    public convenience init(white: CGFloat, alpha: CGFloat) { self.init(red: white, green: white, blue: white, alpha: alpha) }
    public static let black = UIColor(white: 0, alpha: 1), white = UIColor(white: 1, alpha: 1), clear = UIColor(white: 0, alpha: 0)
    public static let red = UIColor(red: 1, green: 0, blue: 0, alpha: 1), blue = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
    public static let green = UIColor(red: 0, green: 1, blue: 0, alpha: 1), systemRed = red, systemBlue = blue
    @discardableResult
    public func getRed(_ r: inout CGFloat, green g: inout CGFloat, blue b: inout CGFloat, alpha a: inout CGFloat) -> Bool {
        (r, g, b, a) = (CGFloat(rgba[0]), CGFloat(rgba[1]), CGFloat(rgba[2]), CGFloat(rgba[3])); return true
    }
    public override func isEqual(_ o: Any?) -> Bool { (o as? UIColor)?.rgba == rgba }
    public override var hash: Int { rgba.hashValue }
}

/// A word list stands in for the iOS spelling dictionary: $JIBIJI_WORDS, one word per line.
public final class UITextChecker {
    private static let words: Set<String> = {
        guard let path = ProcessInfo.processInfo.environment["JIBIJI_WORDS"], let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map { $0.lowercased() })
    }()
    public init() {}
    public func rangeOfMisspelledWord(in s: String, range: NSRange, startingAt: Int, wrap: Bool, language: String) -> NSRange {
        Self.words.contains(s.lowercased()) ? NSRange(location: NSNotFound, length: 0) : range
    }
}

public final class UIBezierPath: Sendable {
    public let cgPath: CGPath
    public init(cgPath: CGPath) { self.cgPath = cgPath }
    public init(rect r: CGRect) { cgPath = CGPath(contours: [[CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]]) }
}

public extension UIFont { var fontName: String { isBundled ? "LXGWWenKaiTC-Regular" : "system" } }

public final class UIImage: Sendable {
    public let size: CGSize, cgImage: CGImage?
    public init() { size = .zero; cgImage = nil }
    public init(size: CGSize, cgImage: CGImage) { self.size = size; self.cgImage = cgImage }
    public func pngData() -> Data? { nil }
    public func draw(at p: CGPoint) {
        guard let to = UIGraphicsImageRendererContext.current, let cgImage else { return }
        for y in 0..<min(cgImage.height, to.height) { for x in 0..<min(cgImage.width, to.width) where cgImage.alpha[y * cgImage.width + x] > 0 { to.gray[y * to.width + x] = cgImage.gray[y * cgImage.width + x] } }
    }
}
public final class UIGraphicsImageRendererFormat { public var scale: CGFloat = 1, opaque = false; public init() {} }
public final class UIGraphicsImageRendererContext {
    nonisolated(unsafe) static var current: UIGraphicsImageRendererContext?
    let width, height: Int
    var gray: [UInt8]
    init(_ w: Int, _ h: Int) { width = w; height = h; gray = Array(repeating: 0, count: w * h) }
    public func fill(_: CGRect) { gray = Array(repeating: 255, count: width * height) }
}
/// Draws whole images on a white page; nothing else.
public final class UIGraphicsImageRenderer {
    let size: CGSize, scale: CGFloat
    public init(size: CGSize, format: UIGraphicsImageRendererFormat) { self.size = size; scale = format.scale }
    public func image(_ draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let c = UIGraphicsImageRendererContext(Int(size.width * scale), Int(size.height * scale))
        UIGraphicsImageRendererContext.current = c; draw(c); UIGraphicsImageRendererContext.current = nil
        return UIImage(size: size, cgImage: CGImage(width: c.width, height: c.height, gray: c.gray, alpha: Array(repeating: 255, count: c.gray.count)))
    }
}
public extension UIColor { func setFill() {} }
public enum UIUserInterfaceStyle { case light, dark }
public struct UITraitCollection { public init(userInterfaceStyle: UIUserInterfaceStyle) {}; public func performAsCurrent(_ body: () -> Void) { body() } }
