import Foundation

nonisolated enum DebugLogLevel: Equatable, Sendable {
    case fault
    case error
    case info
    case notice
    case debug
    case other
}

nonisolated struct DebugLogEntry: Identifiable, Equatable, Sendable {
    let id: UUID
    let date: Date
    let subsystem: String
    let category: String
    let message: String
    let level: DebugLogLevel

    init(
        id: UUID = UUID(),
        date: Date,
        subsystem: String,
        category: String,
        message: String,
        level: DebugLogLevel
    ) {
        self.id = id
        self.date = date
        self.subsystem = subsystem
        self.category = category
        self.message = message
        self.level = level
    }
}

nonisolated protocol DebugLogReading: Sendable {
    func readEntries(
        lookback: TimeInterval,
        allowedSubsystems: Set<String>
    ) async throws -> [DebugLogEntry]
}

/// Reads the app's own list. The system's log has no text for an app that was signed again ("compose failure").
nonisolated struct AppDebugLogReader: DebugLogReading {
    var store = AppLogStore.shared

    func readEntries(
        lookback: TimeInterval,
        allowedSubsystems: Set<String>
    ) async throws -> [DebugLogEntry] {
        store.entries(since: Date().addingTimeInterval(-lookback))
            .filter { allowedSubsystems.contains($0.subsystem) }
    }
}
