import Foundation
import OSLog

/// The app's logs. They go to the system's log, and to a list of the app's own that Debug Logs shows: the system
/// can't give back its messages' text in an app that was signed again after it was built.
public enum AppLogger {
    nonisolated static let subsystem = "Na.Shojoian.Nobu"

    nonisolated public static let general = AppLogChannel("general")
    nonisolated public static let network = AppLogChannel("network")
    nonisolated public static let plugin = AppLogChannel("plugin")
    nonisolated public static let player = AppLogChannel("player")
    nonisolated public static let database = AppLogChannel("database")
    nonisolated public static let ui = AppLogChannel("ui")
    nonisolated public static let auth = AppLogChannel("auth")
    nonisolated public static let update = AppLogChannel("update")
}

nonisolated public struct AppLogChannel: Sendable {
    let category: String
    private let logger: Logger

    init(_ category: String) {
        self.category = category
        logger = Logger(subsystem: AppLogger.subsystem, category: category)
    }

    public func debug(_ message: AppLogMessage) { write(message.text, .debug, .debug) }
    public func info(_ message: AppLogMessage) { write(message.text, .info, .info) }
    public func notice(_ message: AppLogMessage) { write(message.text, .notice, .default) }
    public func error(_ message: AppLogMessage) { write(message.text, .error, .error) }
    public func critical(_ message: AppLogMessage) { write(message.text, .fault, .fault) }

    private func write(_ text: String, _ level: DebugLogLevel, _ type: OSLogType) {
        // What is private was left out when the text was made.
        logger.log(level: type, "\(text, privacy: .public)")
        AppLogStore.shared.add(
            DebugLogEntry(date: Date(), subsystem: AppLogger.subsystem, category: category, message: text, level: level)
        )
    }
}

/// A log message. Numbers, and errors' kinds, are kept; other values are left out unless marked public.
nonisolated public struct AppLogMessage: ExpressibleByStringInterpolation, Sendable {
    nonisolated public enum Privacy: Sendable {
        case `public`
        case `private`
    }

    let text: String

    public init(stringLiteral value: String) {
        text = value
    }

    public init(stringInterpolation: StringInterpolation) {
        text = stringInterpolation.text
    }

    nonisolated public struct StringInterpolation: StringInterpolationProtocol {
        fileprivate var text = ""

        public init(literalCapacity: Int, interpolationCount: Int) {
            text.reserveCapacity(literalCapacity)
        }

        public mutating func appendLiteral(_ literal: String) {
            text += literal
        }

        public mutating func appendInterpolation<Number: BinaryInteger>(_ value: Number, privacy: Privacy = .public) {
            append(String(describing: value), privacy)
        }

        public mutating func appendInterpolation(_ value: Bool, privacy: Privacy = .public) {
            append(value ? "true" : "false", privacy)
        }

        /// An error's domain and code, and its cause's. Its description can hold an address.
        public mutating func appendInterpolation<Failure: Error>(_ value: Failure, privacy: Privacy = .public) {
            let failure = value as any Error as NSError
            var kind = "\(failure.domain) \(failure.code)"
            if let cause = failure.userInfo[NSUnderlyingErrorKey] as? NSError { kind += " (\(cause.domain) \(cause.code))" }
            append(kind, privacy)
        }

        public mutating func appendInterpolation<Value>(_ value: Value, privacy: Privacy = .private) {
            append(String(describing: value), privacy)
        }

        private mutating func append(_ value: String, _ privacy: Privacy) {
            text += privacy == .public ? value : "<private>"
        }
    }

    /// `text` with only the hosts of the addresses in it.
    static func withoutAddresses(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"https?://(?:[^/\s?#@]*@)?([^/\s?#"']+)[^\s"']*"#,
            with: "$1",
            options: .regularExpression
        )
    }
}

/// The latest messages since the app started.
nonisolated final class AppLogStore: @unchecked Sendable {
    static let shared = AppLogStore()
    private static let limit = 3_000

    private let lock = NSLock()
    private var kept: [DebugLogEntry] = []

    func add(_ entry: DebugLogEntry) {
        lock.withLock {
            kept.append(entry)
            // Not one by one, which would move them all each time.
            if kept.count > Self.limit + 500 { kept.removeFirst(kept.count - Self.limit) }
        }
    }

    func entries(since date: Date) -> [DebugLogEntry] {
        lock.withLock { kept.filter { $0.date >= date } }
    }
}
