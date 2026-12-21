import Combine
import Foundation
import GRDB
import SourceKit
import mal
import MangaBakaSDK
import OSLog

@MainActor
public final class TrackerManager: ObservableObject {
    enum CredentialBootstrapState: Equatable {
        case notStarted
        case inFlight
        case ready
        case retryableProtectedDataFailure
        case recoverableVerificationFailure
        case conflict
        case permanentFailure
    }

    @Published private var trackerMappings: [MediaIdentity: [String: String]] = [:]
    /// AniList's credential state; kept as the overall state for existing consumers.
    @Published private(set) var credentialBootstrapState: CredentialBootstrapState = .notStarted
    @Published private(set) var malCredentialBootstrapState: CredentialBootstrapState = .notStarted
    @Published private(set) var mangaBakaCredentialBootstrapState: CredentialBootstrapState = .notStarted

    public let providers: [any TrackerProvider]

    private let dbPool: DatabasePool
    private let anilistTracker: AnilistTracker
    private let malTracker: MALTracker
    private let mangaBakaTracker: MangaBakaTracker
    /// Kitsu, MangaUpdates, Shikimori, Simkl and Bangumi, which share `WebTracker`.
    private let webTrackers: [WebTracker]
    @Published private var webTrackerBootstrapStates: [String: CredentialBootstrapState] = [:]
    private var credentialBootstrapTask: Task<AniListCredentialRepository.BootstrapOutcome, any Error>?
    private var malBootstrapTask: Task<MALCredentialRepository.BootstrapState, Never>?
    private var mangaBakaBootstrapTask: Task<MangaBakaCredentialRepository.BootstrapState, Never>?

    init(
        dbPool: DatabasePool,
        credentialStore: any TrackerCredentialStoring,
        malCredentialStore: any TrackerCredentialStoring,
        mangaBakaCredentialStore: any TrackerCredentialStoring,
        webTrackerCredentialStore: (any TrackerCredentialStoring)? = nil,
        legacyTokenStore: any LegacyTokenStoring,
        usernameDefaults: UserDefaults,
        backgroundExecution: BackgroundExecution = .none,
        malSession: URLSession? = nil,
        mangaBakaSession: URLSession? = nil,
        networkContexts: PluginNetworkContexts? = nil
    ) {
        self.dbPool = dbPool
        // One authority provider for the three trackers. Without a live policy (tests, previews) they keep the
        // plain shared session and are not gated.
        let authorities = AppNetworkAuthorityProvider()
        let gatedSession: URLSession
        if let networkContexts {
            authorities.set(networkContexts)
            gatedSession = PolicyRedirectDelegate.session(authorities: authorities, purpose: .trackerWrite)
        } else {
            gatedSession = .shared
        }
        let malSession = malSession ?? gatedSession
        let mangaBakaSession = mangaBakaSession ?? gatedSession
        let credentialRepository = AniListCredentialRepository(
            secureStore: credentialStore,
            legacyStore: legacyTokenStore
        )
        let tracker = AnilistTracker(
            credentialRepository: credentialRepository,
            usernameDefaults: usernameDefaults,
            session: gatedSession,
            authorities: authorities
        )
        let malOAuth = MALOAuth(clientID: MALTracker.clientID, session: malSession)
        let malTracker = MALTracker(
            credentialRepository: MALCredentialRepository(
                store: malCredentialStore,
                refresher: PolicyMALTokenRefresher(inner: malOAuth, authorities: authorities),
                backgroundExecution: backgroundExecution
            ),
            oauth: malOAuth,
            usernameDefaults: usernameDefaults,
            session: malSession,
            authorities: authorities
        )
        anilistTracker = tracker
        self.malTracker = malTracker
        let mangaBakaOAuth = MangaBakaOAuth(
            clientID: MangaBakaTracker.clientID,
            redirectURI: MangaBakaTracker.redirectURI,
            session: mangaBakaSession
        )
        mangaBakaTracker = MangaBakaTracker(
            credentialRepository: MangaBakaCredentialRepository(
                store: mangaBakaCredentialStore,
                refresher: PolicyMangaBakaTokenRefresher(inner: mangaBakaOAuth, authorities: authorities),
                backgroundExecution: backgroundExecution
            ),
            oauth: mangaBakaOAuth,
            usernameDefaults: usernameDefaults,
            session: mangaBakaSession,
            authorities: authorities
        )
        // Their own store, like MAL's and MangaBaka's: sharing AniList's meant their Keychain reads ran
        // inside AniList's bootstrap and migration. Without one they keep AniList's.
        let webStore = webTrackerCredentialStore ?? credentialStore
        let kitsu = KitsuTracker(store: webStore, session: gatedSession)
        let mangaUpdates = MangaUpdatesTracker(store: webStore, session: gatedSession)
        let shikimori = ShikimoriTracker(store: webStore, session: gatedSession)
        let simkl = SimklTracker(store: webStore, session: gatedSession)
        let bangumi = BangumiTracker(store: webStore, session: gatedSession)
        let komga = KomgaTracker(store: webStore, session: gatedSession)
        let kavita = KavitaTracker(store: webStore, session: gatedSession)
        let suwayomi = SuwayomiTracker(store: webStore, session: gatedSession)
        let jellyfin = JellyfinTracker(store: webStore, session: gatedSession)
        webTrackers = [kitsu, mangaUpdates, shikimori, simkl, bangumi, komga, kavita, suwayomi, jellyfin]
        providers = [tracker, malTracker, mangaBakaTracker, kitsu, mangaUpdates, shikimori, simkl, bangumi, komga, kavita, suwayomi, jellyfin]
    }

    func reload() async throws {
        let records = try await dbPool.read { db in
            try TrackerLinkRecord.fetchAll(db)
        }
        trackerMappings = Dictionary(grouping: records) {
            MediaIdentity(pluginId: $0.pluginId, canonicalMediaId: $0.canonicalMediaId, mediaKind: $0.mediaKind)
        }.mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.providerId, $0.remoteMediaId) }) }
    }

    /// Loads every provider's saved credentials. Providers load independently, so a failure in
    /// one never blocks another.
    func bootstrapCredentials() async {
        async let anilist: Void = bootstrapAniListCredentials()
        async let mal: Void = bootstrapMALCredentials()
        async let mangaBaka: Void = bootstrapMangaBakaCredentials()
        async let others: Void = bootstrapWebTrackerCredentials()
        _ = await (anilist, mal, mangaBaka, others)
    }

    private func bootstrapWebTrackerCredentials() async {
        for tracker in webTrackers where webTrackerBootstrapStates[tracker.providerID] != .ready {
            webTrackerBootstrapStates[tracker.providerID] = .inFlight
            let loaded = await tracker.bootstrapCredentials()
            webTrackerBootstrapStates[tracker.providerID] = loaded ? .ready : .retryableProtectedDataFailure
        }
    }

    func credentialBootstrapState(for providerID: String) -> CredentialBootstrapState {
        switch providerID {
        case malTracker.identifier: malCredentialBootstrapState
        case mangaBakaTracker.identifier: mangaBakaCredentialBootstrapState
        case let other where webTrackers.contains(where: { $0.providerID == other }):
            webTrackerBootstrapStates[other] ?? .notStarted
        default: credentialBootstrapState
        }
    }

    private func bootstrapAniListCredentials() async {
        switch credentialBootstrapState {
        case .ready, .conflict, .permanentFailure:
            return
        case .notStarted, .inFlight, .retryableProtectedDataFailure, .recoverableVerificationFailure:
            break
        }
        if let credentialBootstrapTask {
            await finishBootstrap(credentialBootstrapTask)
            return
        }
        credentialBootstrapState = .inFlight
        let task = Task { try await anilistTracker.bootstrapCredentials() }
        credentialBootstrapTask = task
        await finishBootstrap(task)
    }

    private func bootstrapMALCredentials() async {
        // `.ready` still runs: it flushes a refreshed token the Keychain could not take yet.
        let task = malBootstrapTask ?? Task { await malTracker.bootstrapCredentials() }
        malBootstrapTask = task
        if malCredentialBootstrapState != .ready {
            malCredentialBootstrapState = .inFlight
        }
        let state = await task.value
        malBootstrapTask = nil
        malCredentialBootstrapState = switch state {
        case .notStarted: .notStarted
        case .ready: .ready
        case .retryableProtectedDataFailure: .retryableProtectedDataFailure
        }
    }

    private func bootstrapMangaBakaCredentials() async {
        let task = mangaBakaBootstrapTask ?? Task { await mangaBakaTracker.bootstrapCredentials() }
        mangaBakaBootstrapTask = task
        if mangaBakaCredentialBootstrapState != .ready {
            mangaBakaCredentialBootstrapState = .inFlight
        }
        let state = await task.value
        mangaBakaBootstrapTask = nil
        mangaBakaCredentialBootstrapState = switch state {
        case .notStarted: .notStarted
        case .ready: .ready
        case .retryableProtectedDataFailure: .retryableProtectedDataFailure
        }
    }

    private func finishBootstrap(
        _ task: Task<AniListCredentialRepository.BootstrapOutcome, any Error>
    ) async {
        do {
            credentialBootstrapState = CredentialBootstrapState(try await task.value.state)
        } catch {
            credentialBootstrapState = .permanentFailure
        }
        credentialBootstrapTask = nil
    }

    public func link(
        media: MediaIdentity,
        providerId: String,
        remoteMediaId: String
    ) async throws {
        try await persistLink(media: media, providerId: providerId, remoteMediaId: remoteMediaId, guardIdentity: nil)
    }

    func link(
        media: MediaIdentity,
        providerId: String,
        remoteMediaId: String,
        scoreSession: TrackerScoreSession?
    ) async throws {
        let guardIdentity: (TrackerScoreIdentity, UUID)?
        if let scoreSession {
            guard let provider = providers.first(where: { $0.identifier == providerId }) as? any TrackerScoreEditing else {
                throw TrackerScoreEditingError.unsupportedProvider
            }
            guardIdentity = (provider.scoreIdentity, scoreSession.identity)
        } else {
            guardIdentity = nil
        }
        try await persistLink(
            media: media, providerId: providerId, remoteMediaId: remoteMediaId, guardIdentity: guardIdentity
        )
    }

    private func persistLink(
        media: MediaIdentity,
        providerId: String,
        remoteMediaId: String,
        guardIdentity: (TrackerScoreIdentity, UUID)?
    ) async throws {
        let record = TrackerLinkRecord(
            pluginId: media.pluginId,
            canonicalMediaId: media.canonicalMediaId,
            mediaKind: media.mediaKind,
            providerId: providerId,
            remoteMediaId: remoteMediaId,
            updatedAt: Date(),
            provenance: .runtime
        )
        try await dbPool.writeWithoutTransaction { db in
            let commit = {
                try db.inTransaction {
                    try record.save(db)
                    return .commit
                }
            }
            if let (authority, expected) = guardIdentity {
                try authority.withCurrentIdentity(expected, operation: commit)
            } else {
                try commit()
            }
        }
        trackerMappings[media, default: [:]][providerId] = remoteMediaId
    }

    public func unlink(media: MediaIdentity, providerId: String) async throws {
        _ = try await dbPool.write { db in
            try TrackerLinkRecord
                .filter(Column("pluginId") == media.pluginId)
                .filter(Column("canonicalMediaId") == media.canonicalMediaId)
                .filter(Column("mediaKind") == media.mediaKind.rawValue)
                .filter(Column("providerId") == providerId)
                .deleteAll(db)
        }
        trackerMappings[media]?.removeValue(forKey: providerId)
        if trackerMappings[media]?.isEmpty == true {
            trackerMappings.removeValue(forKey: media)
        }
    }

    public func trackerId(for media: MediaIdentity, providerId: String) -> String? {
        trackerMappings[media]?[providerId]
    }

    /// Tracker links of titles whose plugin ID starts with `pluginPrefix`, provider to remote id, for a backup.
    func links(pluginPrefix: String) -> [MediaIdentity: [String: String]] {
        trackerMappings.filter { $0.key.pluginId.hasPrefix(pluginPrefix) && !$0.value.isEmpty }
    }

    /// Every series' tracker links, provider to remote id; emits the current links on subscription.
    var trackerLinksPublisher: AnyPublisher<[MediaIdentity: [String: String]], Never> {
        $trackerMappings.eraseToAnyPublisher()
    }

    /// Whether the media is linked to a tracker the user is signed in to. Links to signed-out trackers do not count.
    public func hasAuthenticatedLink(for media: MediaIdentity) -> Bool {
        authenticatedProviders.contains { trackerMappings[media]?[$0.identifier] != nil }
    }

    public var authenticatedProviders: [any TrackerProvider] {
        providers.filter(\.isAuthenticated)
    }

    /// Automatic progress writes have no durable retry queue; each invocation reports only to diagnostics.
    public func updateProgress(media: MediaIdentity, progress: Int) async {
        let mappings = trackerMappings[media] ?? [:]
        for provider in authenticatedProviders {
            guard let remoteMediaId = mappings[provider.identifier] else { continue }
            do {
                try await provider.updateProgress(mediaId: remoteMediaId, progress: progress, status: nil)
            } catch {
                if error is HostNetworkPolicyOutcome {
                    AppLogger.auth.info("Tracker progress update deferred by network policy.")
                } else {
                    AppLogger.auth.error("Tracker progress update was not acknowledged.")
                }
            }
        }
    }
}

private extension TrackerManager.CredentialBootstrapState {
    init(_ state: AniListCredentialRepository.BootstrapState) {
        switch state {
        case .notStarted: self = .notStarted
        case .ready: self = .ready
        case .retryableProtectedDataFailure: self = .retryableProtectedDataFailure
        case .recoverableVerificationFailure: self = .recoverableVerificationFailure
        case .conflict: self = .conflict
        case .permanentFailure: self = .permanentFailure
        }
    }
}
