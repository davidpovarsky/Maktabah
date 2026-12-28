// Linux has no Apple OSLog. This explicit inert logger only permits the one
// original repository diagnostic to compile; it supplies no tested behavior.
public struct Logger: Sendable {
    public init(subsystem: String, category: String) {}
    public func debug(_ value: Message) {}
    public func error(_ value: Message) {}
    public struct Message: ExpressibleByStringLiteral, ExpressibleByStringInterpolation, Sendable {
        public init(stringLiteral value: String) {}
        public init(stringInterpolation: StringInterpolation) {}
        public struct StringInterpolation: StringInterpolationProtocol, Sendable {
            public enum Privacy: Sendable { case `public`, `private` }
            public init(literalCapacity: Int, interpolationCount: Int) {}
            public mutating func appendLiteral(_ value: String) {}
            public mutating func appendInterpolation<T>(_ value: T) {}
            public mutating func appendInterpolation<T>(_ value: T, privacy: Privacy) {}
        }
    }
}
