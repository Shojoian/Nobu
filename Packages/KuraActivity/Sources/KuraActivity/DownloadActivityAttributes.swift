#if canImport(ActivityKit)
import ActivityKit
import Foundation

/// The download queue, shown as a Live Activity on the Lock Screen and in the Dynamic Island.
///
/// Kura writes every text in it, in the person's language, so the widget extension needs no strings
/// of its own. Everything here has to stay under ActivityKit's 4 KB.
public struct DownloadActivityAttributes: ActivityAttributes, Sendable {
    /// The accent color picked in Settings > Appearance, as red, green and blue from 0 to 1.
    public var accent: [Double]

    public init(accent: [Double]) {
        self.accent = accent
    }

    public struct ContentState: Codable, Hashable, Sendable {
        public enum Phase: String, Codable, Hashable, Sendable {
            case downloading
            case paused
            case waiting
            case finished
        }

        public var phase: Phase
        /// The title downloading, or what was downloaded once the queue is done.
        public var title: String
        /// The chapter or episode downloading.
        public var item: String
        /// How far the queue is, such as "2 of 5" or "Paused".
        public var status: String
        /// The whole queue's progress, from 0 to 1.
        public var progress: Double
        /// Episodes show a play symbol, chapters a book.
        public var isVideo: Bool

        public init(phase: Phase, title: String, item: String, status: String, progress: Double, isVideo: Bool) {
            self.phase = phase
            self.title = title
            self.item = item
            self.status = status
            self.progress = progress
            self.isVideo = isVideo
        }
    }
}

public extension DownloadActivityAttributes {
    /// The address a tap on the Live Activity opens: Kura's Downloads.
    static let downloadsURL = URL(string: "nobu://downloads")!
}
#endif
