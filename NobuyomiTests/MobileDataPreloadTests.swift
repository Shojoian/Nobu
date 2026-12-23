import Foundation
import SourceKit
import Testing
@testable import Nobuyomi

/// The reader's page preload on cellular data and personal hotspots.
@MainActor
struct MobileDataPreloadTests {
    private let wifi = NetworkPathSnapshot(status: .satisfied)
    private let cellular = NetworkPathSnapshot(status: .satisfied, isExpensive: true)
    private let lowData = NetworkPathSnapshot(status: .satisfied, isExpensive: true, isConstrained: true)

    @Test func mobileDataPreloadIsOffByDefault() {
        #expect(AppPreferenceCatalog.mobileDataPreloadImageCount.defaultValue == .none)
        #expect(NetworkPolicyConfiguration.defaults.mobileDataPreloadImageCount == 0)
        #expect(NetworkPolicy.projection(configuration: .defaults, path: cellular).imagePreloadCount == 0)
    }

    @Test func eachPathUsesItsOwnAmount() {
        var configuration = NetworkPolicyConfiguration.defaults
        configuration.preloadImageCount = 15
        configuration.mobileDataPreloadImageCount = 3
        #expect(NetworkPolicy.projection(configuration: configuration, path: wifi).imagePreloadCount == 15)
        #expect(NetworkPolicy.projection(configuration: configuration, path: cellular).imagePreloadCount == 3)
        #expect(NetworkPolicy.projection(configuration: configuration, path: lowData).imagePreloadCount == 0)
        #expect(NetworkPolicy.projection(configuration: configuration, path: .unknown).imagePreloadCount == 0)
        #expect(NetworkPolicy.projection(configuration: configuration, path: .init(status: .unsatisfied)).imagePreloadCount == 0)
    }

    @Test func otherSpeculativeWorkStillWaitsForAnUnmeteredNetwork() {
        var configuration = NetworkPolicyConfiguration.defaults
        configuration.mobileDataPreloadImageCount = 10
        let projection = NetworkPolicy.projection(configuration: configuration, path: cellular)
        #expect(projection.speculative == .wait(.meteredNetwork))
        #expect(projection.adjacentChapterPrefetch == 0)
        #expect(!projection.novelPrefetch)
        #expect(NetworkPolicy.evaluate(.speculativePrefetch, path: cellular, configuration: configuration) == .wait(.meteredNetwork))
    }

    @Test func preloadedImagesAreAdmittedOnMobileDataOnlyWhenChosen() throws {
        let path = ManualNetworkPathObserver(initial: cellular)
        let policy = NetworkPolicyCenter(path: path)
        let contexts = PluginNetworkContexts(policy: policy)
        func authority(_ purpose: NetworkOperationContext.Purpose) -> NetworkRequestAuthority {
            NetworkRequestAuthority(
                contexts: contexts,
                context: contexts.context(pluginID: "fixture", PluginNetworkOperation(purpose: purpose, operationID: UUID()))
            )
        }

        #expect(throws: HostNetworkPolicyOutcome.deferred(.expensivePath)) { try authority(.prefetch).checkImageAdmission() }

        var configured = policy.current
        configured.mobileDataPreloadImageCount = 5
        policy.apply(configured)
        try authority(.prefetch).checkImageAdmission()
        // Only the image admission changes: every other speculative request still waits.
        #expect(throws: HostNetworkPolicyOutcome.deferred(.expensivePath)) { try authority(.prefetch).check() }

        path.set(lowData)
        #expect(throws: HostNetworkPolicyOutcome.deferred(.constrainedPath)) { try authority(.prefetch).checkImageAdmission() }
    }

    @Test func changingTheAmountStartsANewPrefetchEpoch() {
        let policy = NetworkPolicyCenter(path: ManualNetworkPathObserver(initial: cellular))
        let before = policy.prefetchEpoch
        var configured = policy.current
        configured.mobileDataPreloadImageCount = 10
        policy.apply(configured)
        #expect(policy.prefetchEpoch != before)
    }

    @Test func theStoreKeepsAndPublishesTheChoice() async throws {
        let store = AppSettingsStore(
            persistence: TestAppSettingsPersistence(),
            networkPolicy: NetworkPolicyCenter(path: ManualNetworkPathObserver(initial: cellular))
        )
        try await store.reload()
        #expect(store.mobileDataPreloadImageCount == .none)
        #expect(store.mangaReaderEffectivePreloadImageCount == 0)

        try await store.setMangaReaderMobileDataPreloadImageCount(10)
        #expect(store.mobileDataPreloadImageCount == .ten)
        #expect(store.mangaReaderMobileDataPreloadImageCount == 10)
        #expect(store.networkPolicy.current.mobileDataPreloadImageCount == 10)
        #expect(store.mangaReaderEffectivePreloadImageCount == 10)
        #expect(store.mangaReaderAdjacentPrefetchCount == 0)

        try await store.resetNetworkPreferences()
        #expect(store.mobileDataPreloadImageCount == .none)
    }
}
