import ActivityKit
import Foundation
import KuraActivity
import Observation
import SwiftUI
import UIKit

/// Where the download queue stands, worked out from the queue alone so it can be tested.
nonisolated struct DownloadActivityStatus: Equatable, Sendable {
    /// A chapter or episode in the queue.
    nonisolated struct Job: Equatable, Sendable {
        var id: String
        var title: String
        var item: String
        var isVideo: Bool
        var progress: Double
        var failed: Bool
    }

    nonisolated enum Phase: Equatable, Sendable {
        case downloading
        case paused
        case waitingForNetwork
        case finished
    }

    var phase: Phase
    /// The title downloading; empty once the queue is done.
    var title = ""
    var item = ""
    var isVideo = false
    /// Downloaded since the Live Activity started.
    var done: Int
    /// Still to download, the ones downloading included.
    var left = 0
    /// Failed since the Live Activity started.
    var failed: Int
    /// The whole queue's progress, from 0 to 1.
    var progress: Double

    /// The 1-based place of the one downloading, out of `total`.
    var position: Int { done + 1 }
    var total: Int { done + left }

    static func make(jobs: [Job], done: Int, failed: Int, isPaused: Bool, isWaitingForNetwork: Bool) -> Self {
        let waiting = jobs.filter { !$0.failed }
        // The one downloading: the first with progress, as the queue starts from the top.
        guard let current = waiting.first(where: { $0.progress > 0 }) ?? waiting.first else {
            return Self(phase: .finished, done: done, failed: failed, progress: 1)
        }
        let started = waiting.reduce(0) { $0 + ($1.progress.isFinite ? min(max($1.progress, 0), 1) : 0) }
        let total = done + waiting.count
        let phase: Phase = isPaused ? .paused : isWaitingForNetwork ? .waitingForNetwork : .downloading
        return Self(
            phase: phase,
            title: current.title,
            item: current.item,
            isVideo: current.isVideo,
            done: done,
            left: waiting.count,
            failed: failed,
            progress: min((Double(done) + started) / Double(max(total, 1)), 1)
        )
    }
}

extension DownloadActivityStatus {
    /// What the Live Activity shows, in the person's language.
    var content: DownloadActivityAttributes.ContentState {
        switch phase {
        case .finished:
            let summary = failed > 0
                ? String(localized: "\(done) downloaded, \(failed) failed")
                : String(localized: "\(done) downloaded")
            return .init(
                phase: .finished,
                title: done > 0 ? String(localized: "Downloads finished") : String(localized: "Downloads stopped"),
                item: "",
                status: summary,
                progress: 1,
                isVideo: isVideo
            )
        case .paused, .waitingForNetwork, .downloading:
            let status: String = switch phase {
            case .paused: String(localized: "Paused")
            case .waitingForNetwork: String(localized: "Waiting for a network")
            default: total > 1 ? String(localized: "\(position) of \(total)") : progress.formatted(.percent.precision(.fractionLength(0)))
            }
            return .init(
                phase: phase == .paused ? .paused : phase == .waitingForNetwork ? .waiting : .downloading,
                title: String(title.prefix(120)),
                item: String(item.prefix(120)),
                status: status,
                progress: progress,
                isVideo: isVideo
            )
        }
    }
}

/// Shows the download queue as a Live Activity on the Lock Screen and in the Dynamic Island while
/// chapters and episodes download, and ends it when the queue is done. Settings > Downloads and iOS
/// Settings can turn it off.
@MainActor
final class DownloadActivity {
    static let shared = DownloadActivity()

    /// Settings > Downloads > Show on Lock Screen.
    static let enabledKey = "kura.downloadLiveActivity"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// How often progress is sent, at most: iOS limits how often a Live Activity changes.
    private static let interval: TimeInterval = 2

    private var activity: Activity<DownloadActivityAttributes>?
    private var isStarted = false
    /// Every chapter and episode that waited while this Live Activity showed, to count what finished.
    private var shown: Set<String> = []
    private var sent: DownloadActivityAttributes.ContentState?
    private var sentAt = Date.distantPast
    private var pending: DownloadActivityAttributes.ContentState?
    private var scheduled: Task<Void, Never>?
    /// The person swiped it away: none comes back until the queue is done.
    private var isDismissed = false
    private var failedRequestAt = Date.distantPast

    private init() {}

    /// Starts following the download queue. Called once, when Kura opens.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        AppLogger.general.info(
            "Downloads Live Activity: widget extension \(Self.hasWidgetExtension), Live Activities on \(ActivityAuthorizationInfo().areActivitiesEnabled)"
        )
        // One left from the last time Kura ran goes on showing the queue, which picks up again.
        let existing = Activity<DownloadActivityAttributes>.activities
        activity = existing.first
        for extra in existing.dropFirst() {
            let id = extra.id
            Task { await Self.end(id, nil, after: nil) }
        }
        // iOS starts a Live Activity only while Kura is open: try again when it comes back.
        _ = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in DownloadActivity.shared.refresh() }
        }
        observe()
    }

    private func observe() {
        withObservationTracking {
            refresh()
        } onChange: {
            Task { @MainActor in DownloadActivity.shared.observe() }
        }
    }

    /// Brings the Live Activity in line with the queue and the settings.
    func refresh() {
        let downloads = ExtensionDownloads.shared
        let jobs = downloads.queue.map { job in
            DownloadActivityStatus.Job(
                id: job.id,
                title: job.entry.title,
                item: job.item.name,
                isVideo: job.source.kind == .anime,
                progress: job.progress,
                failed: job.failure != nil
            )
        }
        let isPaused = downloads.isPaused
        let isWaiting = downloads.isWaitingForNetwork
        let completed = downloads.completed

        guard Self.isEnabled else {
            end(nil, immediately: true)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            if !jobs.isEmpty { Self.report(.turnedOff) }
            end(nil, immediately: true)
            return
        }
        if let activity, activity.activityState == .dismissed || activity.activityState == .ended {
            // Swiped away from the Lock Screen.
            self.activity = nil
            isDismissed = activity.activityState == .dismissed
        }

        let waiting = jobs.filter { !$0.failed }
        if activity == nil && !isDismissed {
            // A new queue: count only what it holds.
            shown = []
        }
        shown.formUnion(waiting.map(\.id))
        let done = shown.count(where: { completed[$0] != nil })
        let failed = jobs.count(where: { $0.failed && shown.contains($0.id) })
        let status = DownloadActivityStatus.make(
            jobs: jobs.filter { shown.contains($0.id) },
            done: done,
            failed: failed,
            isPaused: isPaused,
            isWaitingForNetwork: isWaiting
        )

        if status.phase == .finished {
            isDismissed = false
            end(status.content, immediately: done == 0 && failed == 0)
            shown = []
            return
        }
        guard !isDismissed else { return }
        if activity == nil {
            request(status.content)
        } else {
            send(status.content)
        }
    }

    private func request(_ content: DownloadActivityAttributes.ContentState) {
        guard UIApplication.shared.applicationState == .active,
              Date().timeIntervalSince(failedRequestAt) > 60 else { return }
        // iOS draws a Live Activity with the app's widget extension. A sideloaded copy can be
        // installed without it, as when AltStore removes app extensions to fit the app.
        guard Self.hasWidgetExtension else {
            failedRequestAt = Date()
            Self.report(.noWidgetExtension)
            return
        }
        do {
            activity = try Activity.request(
                attributes: DownloadActivityAttributes(accent: Self.accent),
                content: ActivityContent(state: content, staleDate: nil)
            )
            sent = content
            sentAt = Date()
            Self.report(nil)
        } catch {
            // Such as in an app that runs Kura inside it, which has no Live Activities of its own.
            failedRequestAt = Date()
            Self.report(.refused(String(describing: error)), error: error)
        }
    }

    // MARK: - Problems

    /// Why the Live Activity couldn't show, for Settings > Downloads and the debug log.
    enum Problem: Equatable {
        case turnedOff
        case noWidgetExtension
        /// iOS refused it, with ActivityKit's reason.
        case refused(String)

        var message: String {
            switch self {
            case .turnedOff:
                String(localized: "Live Activities are off for Kura. Turn them on in iOS Settings > Kura.")
            case .noWidgetExtension:
                String(localized: "This copy of Kura was installed without its widget extension, which draws the Lock Screen progress. Sideloading apps leave it out when they remove app extensions to save an app slot or App ID. Installing Kura again with its extensions brings it back.")
            case .refused(let reason):
                String(localized: "iOS didn't show the Live Activity (\(reason)). Installs that run Kura inside another app can't show Live Activities.")
            }
        }

        /// The reason, as the debug log shows it.
        var logText: String {
            switch self {
            case .turnedOff: "Live Activities are off for Kura in iOS Settings"
            case .noWidgetExtension: "the app has no PlugIns/KuraWidgets.appex"
            case .refused(let reason): "iOS refused it: \(reason)"
            }
        }
    }

    /// Settings > Downloads shows the last problem under Show on Lock Screen, until one shows.
    static let problemKey = "kura.downloadLiveActivityProblem"

    private static var lastProblem: Problem?

    private static func report(_ problem: Problem?, error: Error? = nil) {
        guard problem != lastProblem else { return }
        lastProblem = problem
        if let problem {
            UserDefaults.standard.set(problem.message, forKey: problemKey)
            let detail = problem.logText
            if let error {
                AppLogger.general.notice("The downloads Live Activity didn't start: \(detail, privacy: .public) [\(error)]")
            } else {
                AppLogger.general.notice("The downloads Live Activity didn't start: \(detail, privacy: .public)")
            }
        } else {
            UserDefaults.standard.removeObject(forKey: problemKey)
        }
    }

    /// Whether the installed app holds its widget extension.
    static var hasWidgetExtension: Bool {
        guard let plugIns = Bundle.main.builtInPlugInsURL else { return false }
        return FileManager.default.fileExists(atPath: plugIns.appendingPathComponent("KuraWidgets.appex").path)
    }

    /// Sends the new state, no more often than `interval` while only progress changes.
    private func send(_ content: DownloadActivityAttributes.ContentState) {
        guard content != sent else {
            pending = nil
            return
        }
        pending = content
        let wait = sentAt.addingTimeInterval(Self.interval).timeIntervalSinceNow
        guard wait > 0, content.phase == sent?.phase, content.title == sent?.title, content.item == sent?.item else {
            push()
            return
        }
        guard scheduled == nil else { return }
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.scheduled = nil
            self?.push()
        }
    }

    private func push() {
        scheduled?.cancel()
        scheduled = nil
        guard let activity, let content = pending else { return }
        pending = nil
        sent = content
        sentAt = Date()
        let id = activity.id
        Task { await Self.update(id, content) }
    }

    /// Ends the Live Activity: a finished queue stays on the Lock Screen for a few minutes.
    private func end(_ content: DownloadActivityAttributes.ContentState?, immediately: Bool) {
        scheduled?.cancel()
        scheduled = nil
        pending = nil
        sent = nil
        guard let activity else { return }
        self.activity = nil
        let dismissal: Date? = immediately ? nil : Date().addingTimeInterval(5 * 60)
        let id = activity.id
        Task { await Self.end(id, content, after: dismissal) }
    }

    // ActivityKit's Activity isn't Sendable, so these look it up again by its id where they run.

    nonisolated private static func update(_ id: String, _ content: DownloadActivityAttributes.ContentState) async {
        guard let activity = Activity<DownloadActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.update(ActivityContent(state: content, staleDate: nil))
    }

    nonisolated private static func end(
        _ id: String, _ content: DownloadActivityAttributes.ContentState?, after dismissal: Date?
    ) async {
        let policy: ActivityUIDismissalPolicy = dismissal.map { .after($0) } ?? .immediate
        guard let activity = Activity<DownloadActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.end(content.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: policy)
    }

    /// The accent color picked in Settings > Appearance, as the Lock Screen's dark look draws it.
    private static var accent: [Double] {
        let color = UIColor(Color.nobuAccent).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return [] }
        return [Double(red), Double(green), Double(blue)]
    }

    // MARK: - Opening Downloads

    /// Opens Downloads for a tap on the Live Activity. Returns false for any other address.
    static func open(_ url: URL) -> Bool {
        guard url == DownloadActivityAttributes.downloadsURL else { return false }
        QuickActions.shared.pending = .library
        DownloadsLink.shared.isPending = true
        return true
    }
}

/// A tap on the downloads Live Activity, until the Library opens Downloads for it.
@MainActor
@Observable
final class DownloadsLink {
    static let shared = DownloadsLink()

    var isPending = false
}

extension View {
    /// Shows Downloads when the person taps the downloads Live Activity.
    func opensDownloadsFromLiveActivity(_ isShowing: Binding<Bool>) -> some View {
        onChange(of: DownloadsLink.shared.isPending, initial: true) { _, isPending in
            guard isPending else { return }
            DownloadsLink.shared.isPending = false
            isShowing.wrappedValue = true
        }
    }
}
