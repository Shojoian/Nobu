import BackgroundTasks
import CoreSpotlight
import OSLog
import SwiftUI
import UserNotifications

@main
@MainActor
struct NobuyomiApp: App {
    @UIApplicationDelegateAdaptor(OrientationDelegate.self) private var orientationDelegate
    /// Opened first: the bootstrap and everything after it need the database, and a database that
    /// won't open gets a screen of its own instead of stopping the app.
    @StateObject private var database = DatabaseGate()
    @Environment(\.scenePhase) private var scenePhase

    private static let refreshTaskIdentifier = "Na.Shojoian.Nobu.refresh"

    init() {
        // The handler is MainActor-isolated in this target, so iOS must call it on the main queue;
        // with no queue it runs on a background one and fails the runtime isolation check.
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskIdentifier, using: .main) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            Self.handleAppRefresh(task: refreshTask)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if database.isOpen {
                    BootstrapGateView(bootstrap: DurableStateBootstrap.shared)
                } else {
                    DatabaseRecoveryView(gate: database)
                }
            }
            .onAppear {
                AppLock.shared.updateWindow()
                QuickActions.shared.install()
            }
            .launchLogo()
            .onContinueUserActivity(CSSearchableItemActionType) { LibrarySpotlight.shared.open($0) }
            .onContinueUserActivity(TitleHandoff.activityType) { TitleHandoff.open($0) }
            // Nobuyomi's type: SF Rounded throughout.
            .fontDesign(.rounded)
        }
        .onChange(of: scenePhase) { phase in
            AppLock.shared.phaseChanged(phase)
            guard database.isOpen else {
                // Nothing else has started. Coming back, as after unlocking the device, tries again.
                if phase == .active { database.tryOpen() }
                return
            }
            let bootstrap = DurableStateBootstrap.shared
            switch phase {
            case .background:
                bootstrap.setCompletionForeground(false)
                ExtensionDownloads.shared.enteredBackground()
                ExtensionLibrary.shared.flushSaves()
                Task { await Self.scheduleAppRefresh(bootstrap: bootstrap) }
            case .active:
                bootstrap.setCompletionForeground(true)
                ExtensionDownloads.shared.enteredForeground()
                // Notifications may have been allowed in iOS Settings since the last check.
                Task { await bootstrap.notificationManager?.checkStatus() }
            default:
                break
            }
        }
    }

    private static func scheduleAppRefresh(bootstrap: DurableStateBootstrap) async {
        guard await bootstrap.prepare() else { return }
        do {
            guard let settingsStore = bootstrap.settingsStore else { return }
            guard settingsStore.backgroundUpdatesEnabled else {
                // Drop a check queued before the user turned updates off.
                BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshTaskIdentifier)
                return
            }

            let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
            request.earliestBeginDate = Date(
                timeIntervalSinceNow: TimeInterval(settingsStore.updateInterval.rawValue * 3_600)
            )
            try BGTaskScheduler.shared.submit(request)
        } catch {
            if (error as? BGTaskScheduler.Error)?.code == .unavailable {
                // Not a fault of the app's: iOS won't run it in the background.
                AppLogger.general.notice("Background updates aren't scheduled: Background App Refresh is off, or this way of installing Kura has none.")
            } else {
                AppLogger.general.error("Failed to schedule app refresh: \(error)")
            }
        }
    }

    private static func handleAppRefresh(task: BGAppRefreshTask) {
        let completion = BackgroundTaskCompletion(task: task)
        let taskWrapper = Task { @MainActor in
            // A check can wake the app before its database opens, such as while the device is locked.
            guard case .success = AppDatabase.open() else {
                completion.finish(success: false)
                return
            }
            let bootstrap = DurableStateBootstrap.shared
            guard await bootstrap.prepare() else {
                completion.finish(success: false)
                return
            }

            // A request queued before the user turned updates off can still fire once.
            guard bootstrap.settingsStore?.backgroundUpdatesEnabled == true else {
                completion.finish(success: true)
                return
            }
            await scheduleAppRefresh(bootstrap: bootstrap)
            guard let updateManager = bootstrap.updateManager else {
                completion.finish(success: false)
                return
            }
            if ExtensionServices.allowsAutomaticChecks {
                let updated = await ExtensionLibrary.shared.refresh(budget: 18)
                await ExtensionUpdateNotifier.notify(updated)
            }
            let updatedItems = await updateManager.checkForUpdatesInBackground()
            if !updatedItems.isEmpty, let notificationManager = bootstrap.notificationManager {
                await notificationManager.dispatchUpdateSummary(updatedItems: updatedItems)
            }
            completion.finish(success: true)
        }

        // iOS expects the task to finish right away once it expires; a check still in a plugin
        // call cannot be waited for. Work saved so far stays saved. `@Sendable` keeps this handler
        // off the main actor, since iOS may call it on any queue.
        task.expirationHandler = { @Sendable in
            taskWrapper.cancel()
            completion.finish(success: false)
        }
    }
}

/// Tells the person about new chapters a check found while the app was closed.
enum ExtensionUpdateNotifier {
    static func notify(_ updated: [(SavedTitle, Int)]) async {
        guard !updated.isEmpty, ExtensionServices.settings?.updateNotifications == true else { return }
        let content = UNMutableNotificationContent()
        if updated.count == 1, let (title, count) = updated.first {
            content.title = title.entry.title
            content.body = title.source.kind == .anime
                ? String(localized: "New episodes: \(count)")
                : String(localized: "New chapters: \(count)")
        } else {
            content.title = String(localized: "\(updated.count) titles have updates")
            content.body = updated.prefix(4).map(\.0.entry.title).formatted()
        }
        content.sound = .default
        content.threadIdentifier = "LibraryUpdates"
        content.badge = NSNumber(value: ExtensionUpdates.shared.newCount)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }
}

/// Reports a background task's end to iOS exactly once, whichever path ends it first.
private nonisolated final class BackgroundTaskCompletion: @unchecked Sendable {
    private let task: BGTask
    private let once = OnceFlag()

    init(task: BGTask) {
        self.task = task
    }

    func finish(success: Bool) {
        guard once.claim() else { return }
        task.setTaskCompleted(success: success)
    }
}

@MainActor
private struct BootstrapGateView: View {
    @ObservedObject var bootstrap: DurableStateBootstrap

    var body: some View {
        switch bootstrap.state {
        case .idle, .preparing:
            ProgressView("Preparing your library…")
                .task { _ = await bootstrap.prepare() }
        case .awaitingRestoreAcknowledgment(let report):
            BackupRestoreReportView(report: report) {
                Task { _ = await bootstrap.acknowledgeRestoreReport() }
            }
            .interactiveDismissDisabled()
        case .restoreCommittedRefreshPending:
            VStack(spacing: 16) {
                Image(systemName: "arrow.clockwise.circle")
                    .font(.largeTitle)
                Text("Restore committed; refresh pending")
                    .font(.headline)
                Text("Your restored data is saved. Refresh must finish before the app can continue.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    Task { _ = await bootstrap.retry() }
                }
                .nobuProminentButtonStyle()
            }
            .padding()
        case .ready:
            if bootstrap.hasCompleteRuntimeDependencies,
               let settingsStore = bootstrap.settingsStore,
               let trackerManager = bootstrap.trackerManager,
               let libraryManager = bootstrap.libraryManager,
               let backupManager = bootstrap.backupManager,
               let appScope = bootstrap.appScope {
                DurableApplicationView(
                    settingsStore: settingsStore,
                    trackerManager: trackerManager,
                    libraryManager: libraryManager,
                    backupManager: backupManager,
                    appScope: appScope
                )
            } else {
                BootstrapFailureView(
                    title: String(localized: "Couldn’t start the app"),
                    message: String(localized: "Required runtime services are unavailable. Retry to prepare them again.")
                ) {
                    Task { _ = await bootstrap.retryRuntimeInvariantFailure() }
                }
            }
        case .failed(let message):
            BootstrapFailureView(
                title: String(localized: "Couldn’t prepare your library"),
                message: message
            ) {
                Task { _ = await bootstrap.retry() }
            }
        }
    }
}

private struct BootstrapFailureView: View {
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.clockwise.circle")
                .font(.largeTitle)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry", action: retry)
                .nobuProminentButtonStyle()
        }
        .padding()
    }
}

@MainActor
private struct DurableApplicationView: View {
    @ObservedObject var settingsStore: AppSettingsStore
    let libraryManager: LibraryManager
    let backupManager: BackupManager
    let appScope: AppScope
    private let trackerCredentialLifecycle: TrackerCredentialLifecycle
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    @State private var didPrepareUITestFixtures = false
    #endif
    /// The welcome on a new install, or What's New once after an update.
    @State private var launchScreen: LaunchScreen?

    init(
        settingsStore: AppSettingsStore,
        trackerManager: TrackerManager,
        libraryManager: LibraryManager,
        backupManager: BackupManager,
        appScope: AppScope
    ) {
        self.settingsStore = settingsStore
        self.libraryManager = libraryManager
        self.backupManager = backupManager
        self.appScope = appScope
        trackerCredentialLifecycle = TrackerCredentialLifecycle(manager: trackerManager)
    }

    /// What the Library does by itself whenever the app opens: a due check, a daily backup, and the
    /// rest of the download queue.
    private static func extensionUpkeep() async {
        await ExtensionBackups.makeAutomaticIfDue()
        if !ExtensionDownloads.shared.isPaused { ExtensionDownloads.shared.resume() }
        ExtensionItemCache.prune(keeping: ExtensionLibrary.shared.titles)
        await AppUpdateCheck.shared.checkIfDue()
        await ExtensionLibrary.shared.refreshIfDue()
        await LibrarySync.shared.syncIfWanted()
    }

    /// Opens the welcome or What's New, once per version.
    private func chooseLaunchScreen() {
        #if DEBUG
        if UITestLaunchConfiguration.current.isEnabled { return }
        #endif
        let current = AppVersion.marketing
        let lastSeen = LaunchNotes.lastSeenVersion()
        let hasData = !ExtensionLibrary.shared.titles.isEmpty || !ExtensionStore.shared.repoURLs.isEmpty
        if let screen = LaunchNotes.screen(lastSeen: lastSeen, current: current, hasData: hasData) {
            launchScreen = screen
        } else if lastSeen.map({ AppUpdateCheck.isNewer(current, than: $0) }) ?? true {
            LaunchNotes.markSeen(current)
        }
    }

    @ViewBuilder
    private func launchSheet(_ screen: LaunchScreen) -> some View {
        switch screen {
        case .welcome:
            WelcomeView {
                appScope.router.selectedTab = .browse
                launchScreen = nil
            } onDone: {
                launchScreen = nil
            }
            .interactiveDismissDisabled()
        case .whatsNew:
            WhatsNewView(
                releases: LaunchNotes.releases(
                    after: LaunchNotes.lastSeenVersion() ?? LaunchNotes.firstUntrackedVersion,
                    upTo: AppVersion.marketing
                )
            ) {
                launchScreen = nil
            }
        }
    }

    var body: some View {
        MainTabView(appScope: appScope)
            // A minimized episode plays on in a window over every tab.
            .overlay { MiniPlayerOverlay() }
            .preferredColorScheme(settingsStore.appTheme.colorScheme)
            // The accent color picked in Settings > Appearance.
            .tint(Color.nobuAccent)
            .onOpenURL { url in
                // A tap on the downloads Live Activity.
                if DownloadActivity.open(url) { return }
                appScope.router.handleRepositoryDeepLink(url)
            }
            .sheet(item: $launchScreen, onDismiss: { LaunchNotes.markSeen(AppVersion.marketing) }) { screen in
                launchSheet(screen)
            }
            .task {
                chooseLaunchScreen()
                LocalLibrary.prepare()
                ExtensionDownloads.shared.deleteFinished()
                // Download progress on the Lock Screen and in the Dynamic Island.
                DownloadActivity.shared.start()
                Task { await Self.extensionUpkeep() }
                await trackerCredentialLifecycle.appDidLaunch()
                #if DEBUG
                if !didPrepareUITestFixtures {
                    didPrepareUITestFixtures = true
                    await UITestLaunchFixtureCoordinator.shared.prepareIfNeeded(
                        appScope: appScope,
                        backupManager: backupManager,
                        libraryManager: libraryManager
                    )
                }
                #endif
            }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                Task {
                    await trackerCredentialLifecycle.appDidBecomeActive()
                    await Self.extensionUpkeep()
                }
            }
    }
}
