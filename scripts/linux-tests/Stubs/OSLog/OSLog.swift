import Foundation

public struct OSLogMessage: ExpressibleByStringInterpolation {
    public enum Privacy { case `public`, `private`, auto }
    public struct StringInterpolation: StringInterpolationProtocol {
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_: String) {}
        public mutating func appendInterpolation<T>(_: T, privacy: Privacy = .auto) {}
    }
    public init(stringLiteral: String) {}
    public init(stringInterpolation: StringInterpolation) {}
}
public struct Logger: Sendable {
    public init(subsystem: String, category: String) {}
    public func error(_: OSLogMessage) {}
    public func notice(_: OSLogMessage) {}
    public func info(_: OSLogMessage) {}
    public func debug(_: OSLogMessage) {}
}
