import AppIntents
import Foundation

// Siri and Shortcuts actions. Each one opens Kura where it asks: a screen, the title read last, or a
// title from the Library. They hand the request to the same places the Home Screen quick actions
// and Spotlight use (QuickActions, LibrarySpotlight), which open it once the tabs are on screen.

/// A screen an action can open.
nonisolated enum KuraScreen: String, AppEnum, CaseIterable {
    case library
    case updates
    case browse
    case history
    case searchAll

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Screen" }

    static var caseDisplayRepresentations: [KuraScreen: DisplayRepresentation] {
        [
            .library: DisplayRepresentation(title: "Library", image: .init(systemName: "books.vertical")),
            .updates: DisplayRepresentation(title: "Updates", image: .init(systemName: "bell")),
            .browse: DisplayRepresentation(title: "Browse", image: .init(systemName: "safari")),
            .history: DisplayRepresentation(title: "History", image: .init(systemName: "clock.arrow.circlepath")),
            .searchAll: DisplayRepresentation(title: "Search All Extensions", image: .init(systemName: "globe"))
        ]
    }

    @MainActor
    var tab: AppRootTab {
        switch self {
        case .library: .library
        case .updates: .updates
        case .browse: .browse
        case .history: .search
        case .searchAll: .discover
        }
    }
}

/// A title in the Library, for actions that open one.
nonisolated struct LibraryTitleEntity: AppEntity {
    let id: String
    let name: String
    let detail: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Title" }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(detail)")
    }

    static var defaultQuery: LibraryTitleQuery { LibraryTitleQuery() }
}

/// Finds Library titles by id or by name; suggests the ones read last.
nonisolated struct LibraryTitleQuery: EntityStringQuery {
    @MainActor
    private static func all() -> [LibraryTitleEntity] {
        ExtensionLibrary.shared.titles
            .filter { $0.mergedInto == nil }
            .sorted { ($0.lastOpened ?? $0.dateAdded) > ($1.lastOpened ?? $1.dateAdded) }
            .map { LibraryTitleEntity(id: $0.id, name: $0.entry.title, detail: $0.source.name) }
    }

    func entities(for identifiers: [String]) async throws -> [LibraryTitleEntity] {
        let wanted = Set(identifiers)
        return await MainActor.run { Self.all().filter { wanted.contains($0.id) } }
    }

    func entities(matching string: String) async throws -> [LibraryTitleEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return await MainActor.run {
            Self.all().filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        }
    }

    func suggestedEntities() async throws -> [LibraryTitleEntity] {
        await MainActor.run { Array(Self.all().prefix(12)) }
    }
}

/// Opens one of Kura's screens.
nonisolated struct OpenScreenIntent: AppIntent {
    static var title: LocalizedStringResource { "Open a Screen" }
    static var description: IntentDescription { IntentDescription("Opens Kura on the Library, Updates, Browse, History or Search All Extensions.") }
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Screen", default: .library)
    var screen: KuraScreen

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$screen)")
    }

    init() {}

    init(screen: KuraScreen) {
        self.screen = screen
    }

    func perform() async throws -> some IntentResult {
        let screen = screen
        await MainActor.run { QuickActions.shared.pending = screen.tab }
        return .result()
    }
}

/// Opens the Library title read or watched last.
nonisolated struct ContinueReadingIntent: AppIntent {
    static var title: LocalizedStringResource { "Continue Reading" }
    static var description: IntentDescription { IntentDescription("Opens the title you read or watched last, from your Library.") }
    static var openAppWhenRun: Bool { true }

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            let last = ExtensionLibrary.shared.titles
                .filter { $0.mergedInto == nil && $0.lastOpened != nil }
                .max { ($0.lastOpened ?? .distantPast) < ($1.lastOpened ?? .distantPast) }
            if let last {
                LibrarySpotlight.shared.pendingTitleID = last.id
            } else {
                QuickActions.shared.pending = .library
            }
        }
        return .result()
    }
}

/// Opens a title from the Library.
nonisolated struct OpenTitleIntent: AppIntent {
    static var title: LocalizedStringResource { "Open a Title" }
    static var description: IntentDescription { IntentDescription("Opens a title from your Library.") }
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Title")
    var entry: LibraryTitleEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$entry)")
    }

    init() {}

    func perform() async throws -> some IntentResult {
        let id = entry.id
        await MainActor.run { LibrarySpotlight.shared.pendingTitleID = id }
        return .result()
    }
}

/// The phrases Siri knows, and the actions the Shortcuts app shows first.
nonisolated struct KuraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ContinueReadingIntent(),
            phrases: [
                "Continue reading in \(.applicationName)",
                "Continue watching in \(.applicationName)",
                "Resume \(.applicationName)"
            ],
            shortTitle: "Continue Reading",
            systemImageName: "book"
        )
        AppShortcut(
            intent: OpenTitleIntent(),
            phrases: ["Open \(\.$entry) in \(.applicationName)"],
            shortTitle: "Open a Title",
            systemImageName: "books.vertical"
        )
        AppShortcut(
            intent: OpenScreenIntent(),
            phrases: [
                "Open \(\.$screen) in \(.applicationName)",
                "Show \(.applicationName) \(\.$screen)"
            ],
            shortTitle: "Open a Screen",
            systemImageName: "rectangle.stack"
        )
    }
}
