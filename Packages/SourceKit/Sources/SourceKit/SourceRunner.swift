import Foundation

/// Stands where a packaged source would run. It runs nothing: sources are extensions that run elsewhere, so a
/// packaged file is refused and every call answers `SourceError.unsupportedFormat`.
public actor SourceRunner {
    public init() {}

    // MARK: Host

    // Nothing here calls back into the host, so its modules are not kept.
    public func setNetModule(_ module: any NetModule) {}
    public func setStdModule(_ module: any StdModule) {}
    public func setDefaultsModule(_ module: any DefaultsModule) {}
    public func setWebviewModule(_ module: any WebviewModule) {}

    // MARK: Loading

    public func loadBundle(from url: URL) async throws -> PluginManifest {
        throw SourceError.unsupportedFormat
    }

    public func loadPlugin(fromBytes bytes: [UInt8]) async throws {
        throw SourceError.unsupportedFormat
    }

    // MARK: Browsing

    public func getHome(context: NetworkOperationContext) async throws -> HomeLayout {
        throw SourceError.unsupportedFormat
    }

    public func getListing(
        _ listing: Listing,
        page: Int32,
        context: NetworkOperationContext
    ) async throws -> MediaPageResult {
        throw SourceError.unsupportedFormat
    }

    public func search(
        query: String,
        page: Int32,
        kind: MediaKind?,
        filterValues: [String: ControlValue] = [:],
        context: NetworkOperationContext
    ) async throws -> MediaPageResult {
        throw SourceError.unsupportedFormat
    }

    public func getSearchCapabilities(
        kind: MediaKind?,
        context: NetworkOperationContext
    ) async throws -> SearchCapabilities? {
        throw SourceError.unsupportedFormat
    }

    public func getSearchSuggestions(
        query: String,
        kind: MediaKind?,
        context: NetworkOperationContext
    ) async throws -> [SearchSuggestion]? {
        throw SourceError.unsupportedFormat
    }

    public func getOptionPage(
        _ request: OptionRequest,
        context: NetworkOperationContext
    ) async throws -> OptionPage? {
        throw SourceError.unsupportedFormat
    }

    /// What an address on the source's site leads to; nil when the source doesn't know it.
    public func handleUrl(_ url: String, context: NetworkOperationContext) async throws -> Destination? {
        throw SourceError.unsupportedFormat
    }

    // MARK: Titles

    /// Reads a title again: its details, its chapters or episodes, or both.
    public func getMediaUpdate(
        _ entry: MediaEntry,
        needsDetails: Bool = true,
        needsUnits: Bool = true,
        context: NetworkOperationContext
    ) async throws -> MediaEntry {
        throw SourceError.unsupportedFormat
    }

    /// Every upload of a title; nil when the source doesn't list them.
    public func getChapterEditions(
        _ entry: MediaEntry,
        context: NetworkOperationContext
    ) async throws -> ChapterEditionsResult? {
        throw SourceError.unsupportedFormat
    }

    public func getChapterPages(
        entry: MediaEntry,
        chapter: Chapter,
        context: NetworkOperationContext
    ) async throws -> [Page] {
        throw SourceError.unsupportedFormat
    }

    public func getEpisodeVideos(
        anime: Anime,
        episode: Anime.Episode,
        context: NetworkOperationContext
    ) async throws -> [Anime.Video] {
        throw SourceError.unsupportedFormat
    }

    /// Tells the source a chapter or episode was finished; false when it doesn't take that.
    public func markCompleted(
        kind: MediaKind,
        mediaKey: String,
        unitKey: String,
        context: NetworkOperationContext
    ) async throws -> Bool {
        throw SourceError.unsupportedFormat
    }

    // MARK: Images

    public func getImageRequest(
        _ locator: String,
        context: NetworkOperationContext
    ) async throws -> PluginImageRequest? {
        throw SourceError.unsupportedFormat
    }

    public func getImageOrigins(context: NetworkOperationContext) async throws -> [String]? {
        throw SourceError.unsupportedFormat
    }

    public func handleImage(_ locator: String, context: NetworkOperationContext) async throws -> Data? {
        throw SourceError.unsupportedFormat
    }

    // MARK: Settings

    public func getSettingsSurface(context: NetworkOperationContext) async throws -> SettingsSurface? {
        throw SourceError.unsupportedFormat
    }

    public func getSettingsActions(context: NetworkOperationContext) async throws -> [SettingsAction]? {
        throw SourceError.unsupportedFormat
    }

    /// What is wrong with the settings; nil when the source doesn't check them.
    public func validateSettings(context: NetworkOperationContext) async throws -> [SettingIssue]? {
        throw SourceError.unsupportedFormat
    }

    /// The message to show once the action is done, if any.
    public func runSettingsAction(_ id: String, context: NetworkOperationContext) async throws -> String? {
        throw SourceError.unsupportedFormat
    }
}

extension SourceRunner {
    /// Where an address leads within a source.
    public enum Destination: Hashable, Sendable {
        case manga(Manga)
        case anime(Anime)
        case novel(Novel)
        case listing(Listing)
        case url(String)
    }
}

// MARK: - Files

extension SourceRunner {
    /// What can be learned from a packaged file without running it.
    public struct Inspection: Hashable, Sendable {
        public var binary: PluginBinaryInterface

        public init(binary: PluginBinaryInterface) {
            self.binary = binary
        }
    }

    /// The module ABIs that packaged sources were published for.
    public static let supportedABIVersions: ClosedRange<Int> = 1...3

    public static func extractPluginInfo(from url: URL) throws -> (manifest: PluginManifest, icon: Data?) {
        throw SourceError.unsupportedFormat
    }

    public static func inspectBundle(at url: URL) throws -> Inspection {
        throw SourceError.unsupportedFormat
    }

    /// The imports this host doesn't provide. It provides none.
    public static func unsupportedImports(_ imports: [String]) -> [String] {
        imports
    }

    public static func compatibility(
        of binary: PluginBinaryInterface,
        supported: ClosedRange<Int>
    ) -> PluginBinaryCompatibility {
        if binary.hasStartSection { return .invalid }
        if binary.abiVersion < supported.lowerBound { return .pluginTooOld }
        if binary.abiVersion > supported.upperBound { return .pluginTooNew }
        return unsupportedImports(binary.imports).isEmpty ? .compatible : .missingImports
    }
}
