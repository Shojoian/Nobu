import AVFoundation
import Foundation
import Observation
import SourceKit
import UIKit

/// A chapter or episode saved on the device.
nonisolated struct DownloadedItem: Codable, Sendable, Identifiable, Hashable {
    var id: String { ExtensionDownloads.key(source, item.url) }
    var source: ExtensionSource
    var entry: ExtensionEntry
    var item: ExtensionItem
    /// Files, relative to the app's home directory (the container path changes between installs):
    /// a chapter's pages in order, or an episode's video (a file or an HLS package).
    var files: [String]
    var subtitles: [DownloadedSubtitle]
    var bytes: Int64
    var date: Date
    /// Intro and ending times, when the source knows them.
    var timestamps: [ExtensionTimestamp]?
}

nonisolated struct DownloadedSubtitle: Codable, Sendable, Hashable {
    var file: String
    var language: String
}

/// A download waiting its turn, kept so the queue goes on after the app was closed.
nonisolated struct QueuedDownload: Codable, Sendable {
    var source: ExtensionSource
    var entry: ExtensionEntry
    var item: ExtensionItem
}

/// How downloads behave, set in Settings > Downloads.
@Observable
final class DownloadPreferences {
    static let shared = DownloadPreferences()

    /// Downloads new chapters of saved titles when a check finds them.
    var downloadsNew: Bool {
        didSet { defaults.set(downloadsNew, forKey: Keys.new) }
    }
    /// Chapters downloaded ahead of the one being read.
    var downloadAhead: Int {
        didSet { defaults.set(downloadAhead, forKey: Keys.ahead) }
    }
    var deletesAfterReading: Bool {
        didSet { defaults.set(deletesAfterReading, forKey: Keys.delete) }
    }
    var deletesBookmarked: Bool {
        didSet { defaults.set(deletesBookmarked, forKey: Keys.deleteBookmarked) }
    }
    /// How many download side by side.
    var parallel: Int {
        didSet { defaults.set(parallel, forKey: Keys.parallel) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let new = "nobu_downloads_new"
        static let ahead = "nobu_downloads_ahead"
        static let delete = "nobu_downloads_delete_after_reading"
        static let deleteBookmarked = "nobu_downloads_delete_bookmarked"
        static let parallel = "nobu_downloads_parallel"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        downloadsNew = defaults.bool(forKey: Keys.new)
        downloadAhead = defaults.integer(forKey: Keys.ahead)
        deletesAfterReading = defaults.bool(forKey: Keys.delete)
        deletesBookmarked = defaults.bool(forKey: Keys.deleteBookmarked)
        parallel = min(max(defaults.object(forKey: Keys.parallel) as? Int ?? 2, 1), 4)
    }
}

/// Where a chapter or episode stands with downloading.
enum ItemDownloadState: Equatable {
    case none
    case queued
    case downloading(Double)
    case downloaded
    case failed(String)
}

/// Downloads chapters (their pages, through the extension) and episodes (the video and its subtitles),
/// a few at a time, and serves them back to the reader and player. Videos go on while the app is closed:
/// iOS downloads them, and the queue picks them up again when the app is next open.
@Observable
final class ExtensionDownloads {
    static let shared = ExtensionDownloads()

    struct Job: Identifiable, Equatable {
        var id: String { ExtensionDownloads.key(source, item.url) }
        let source: ExtensionSource
        let entry: ExtensionEntry
        let item: ExtensionItem
        var progress: Double = 0
        var failure: String?

        static func == (lhs: Job, rhs: Job) -> Bool {
            lhs.id == rhs.id && lhs.progress == rhs.progress && lhs.failure == rhs.failure
        }
    }

    private(set) var completed: [String: DownloadedItem] {
        didSet { keysByTitle = nil }
    }
    /// The keys of each title's downloads, by Library key; built when first needed after a change. Library
    /// covers ask for their title's count, which went through every download before.
    @ObservationIgnored private var keysByTitle: [String: [String]]?
    /// The write waiting for `ExtensionDataFile.saveDelay` to pass.
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    private(set) var queue: [Job] = []
    /// Waiting for a network the person allows downloads on (Settings > Network).
    private(set) var isWaitingForNetwork = false
    private(set) var isPaused = false
    /// The downloads going on, by job.
    private var active: [String: Task<Void, Never>] = [:]
    private var backgroundTime: UIBackgroundTaskIdentifier = .invalid
    /// Finished chapters to delete once nothing shows them.
    private var finishedKeys: Set<String>

    private static let file = "downloads.json"
    private static let queueFile = "download-queue.json"
    private static let finishedKey = "nobu_downloads_finished"

    private init() {
        completed = ExtensionDataFile.load([String: DownloadedItem].self, from: Self.file) ?? [:]
        finishedKeys = Set(UserDefaults.standard.stringArray(forKey: Self.finishedKey) ?? [])
        let waiting = ExtensionDataFile.load([QueuedDownload].self, from: Self.queueFile) ?? []
        queue = waiting.map { Job(source: $0.source, entry: $0.entry, item: $0.item) }.filter { completed[$0.id] == nil }
    }

    nonisolated static func key(_ source: ExtensionSource, _ url: String) -> String { source.id + "|" + url }

    // MARK: - State

    func state(_ source: ExtensionSource, _ item: ExtensionItem) -> ItemDownloadState {
        let key = Self.key(source, item.url)
        if completed[key] != nil { return .downloaded }
        guard let index = queue.firstIndex(where: { $0.id == key }) else { return .none }
        let job = queue[index]
        if let failure = job.failure { return .failed(failure) }
        return active[key] != nil ? .downloading(job.progress) : .queued
    }

    /// Saved chapters and episodes of one title, in the order they were listed.
    func downloads(for source: ExtensionSource, entryURL: String) -> [DownloadedItem] {
        let all = completed
        return (titleKeys()[ExtensionLibrary.key(source, entryURL)] ?? [])
            .compactMap { all[$0] }
            .sorted { $0.item.number < $1.item.number }
    }

    /// How many chapters or episodes of one title are saved.
    func downloadCount(for source: ExtensionSource, entryURL: String) -> Int {
        // Read so a view that shows the count redraws when downloads change.
        _ = completed
        return titleKeys()[ExtensionLibrary.key(source, entryURL)]?.count ?? 0
    }

    private func titleKeys() -> [String: [String]] {
        if let keysByTitle { return keysByTitle }
        let built = Self.titleKeyIndex(completed)
        keysByTitle = built
        return built
    }

    /// The keys of `completed` grouped by their title's Library key.
    nonisolated static func titleKeyIndex(_ completed: [String: DownloadedItem]) -> [String: [String]] {
        var built: [String: [String]] = [:]
        for (key, item) in completed { built[ExtensionLibrary.key(item.source, item.entry.url), default: []].append(key) }
        return built
    }

    var totalBytes: Int64 { completed.values.reduce(0) { $0 + $1.bytes } }

    // MARK: - Queue

    func enqueue(_ source: ExtensionSource, entry: ExtensionEntry, items: [ExtensionItem]) {
        guard !source.isLocal else { return }
        for item in items {
            let key = Self.key(source, item.url)
            if completed[key] != nil { continue }
            if let index = queue.firstIndex(where: { $0.id == key }) {
                queue[index].failure = nil
            } else {
                queue.append(Job(source: source, entry: entry, item: item))
            }
        }
        saveQueue()
        startIfNeeded()
    }

    func cancel(_ id: String) {
        active[id]?.cancel()
        queue.removeAll { $0.id == id }
        saveQueue()
    }

    func cancelAll() {
        for task in active.values { task.cancel() }
        queue.removeAll()
        saveQueue()
    }

    func pause() {
        isPaused = true
        for task in active.values { task.cancel() }
    }

    /// Goes on with the queue: after a pause, or one left from the last time the app ran.
    func resume() {
        isPaused = false
        startIfNeeded()
    }

    func move(_ offsets: IndexSet, to destination: Int) {
        var moved = queue
        let items = offsets.map { moved[$0] }
        let before = offsets.filter { $0 < destination }.count
        for offset in offsets.sorted(by: >) { moved.remove(at: offset) }
        moved.insert(contentsOf: items, at: destination - before)
        queue = moved
        saveQueue()
    }

    // MARK: - Reading

    /// A chapter was read to its end: queues the next ones and, if the person asked for that, deletes
    /// its download once the reader closes.
    func finished(sourceID: String, entryURL: String, itemURL: String) {
        let preferences = DownloadPreferences.shared
        let key = sourceID + "|" + itemURL
        if preferences.deletesAfterReading, let item = completed[key],
           preferences.deletesBookmarked || !ExtensionBookmarks.shared.contains(item.source, entryURL, item.item) {
            finishedKeys.insert(key)
            UserDefaults.standard.set(Array(finishedKeys), forKey: Self.finishedKey)
        }
        guard preferences.downloadAhead > 0,
              let title = ExtensionLibrary.shared.titles.first(where: { $0.source.id == sourceID && $0.entry.url == entryURL }),
              let items = ExtensionItemCache.load(title.source, entryURL: entryURL) else { return }
        let filter = ItemFilter.load(source: title.source, entryURL: entryURL)
        let ordered = ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admitsGroup($0) })
        guard let position = ordered.firstIndex(where: { $0.url == itemURL }) else { return }
        let next = ordered.dropFirst(position + 1)
            .filter { !ExtensionReadState.isRead(title.source, entryURL, $0) }
            .prefix(preferences.downloadAhead)
        enqueue(title.source, entry: title.entry, items: Array(next))
    }

    /// Deletes the downloads of finished chapters. Called when no reader or player is open.
    func deleteFinished() {
        guard !finishedKeys.isEmpty else { return }
        for key in finishedKeys { delete(key) }
        finishedKeys = []
        UserDefaults.standard.removeObject(forKey: Self.finishedKey)
    }

    /// Deletes every download and empties the queue.
    func deleteEverything() {
        cancelAll()
        for id in Array(completed.keys) { delete(id) }
    }

    func retryFailed() {
        for index in queue.indices { queue[index].failure = nil }
        startIfNeeded()
    }

    func delete(_ id: String) {
        guard let item = completed.removeValue(forKey: id) else { return }
        for path in item.files + item.subtitles.map(\.file) {
            try? FileManager.default.removeItem(at: Self.absolute(path))
        }
        try? FileManager.default.removeItem(at: Self.folder(for: item.source, item: item.item))
        save()
    }

    func deleteAll(for source: ExtensionSource, entryURL: String) {
        for item in downloads(for: source, entryURL: entryURL) { delete(item.id) }
    }

    private func startIfNeeded() {
        guard !isPaused else { return }
        while active.count < DownloadPreferences.shared.parallel,
              let job = queue.first(where: { $0.failure == nil && active[$0.id] == nil }) {
            active[job.id] = Task { [weak self] in
                await self?.work(on: job)
                self?.active[job.id] = nil
                // Cancelling one download doesn't end the others; the rest of the queue goes on.
                self?.startIfNeeded()
                self?.endBackgroundTimeIfIdle()
            }
        }
    }

    private func work(on job: Job) async {
        while !ExtensionServices.allowsDownloads {
            isWaitingForNetwork = true
            try? await Task.sleep(for: .seconds(4))
            if Task.isCancelled {
                isWaitingForNetwork = false
                return
            }
        }
        isWaitingForNetwork = false
        do {
            // Nobody waits on a download: a Cloudflare check that wants a tap fails it instead of opening.
            let result = try await CloudflarePrompt.$isQuiet.withValue(true) { try await download(job) }
            completed[result.id] = result
            save()
            queue.removeAll { $0.id == job.id }
            saveQueue()
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch {
            if let index = queue.firstIndex(where: { $0.id == job.id }) {
                queue[index].failure = error.localizedDescription
                // Failed jobs wait at the end until retried.
                queue.append(queue.remove(at: index))
            }
        }
    }

    // MARK: - In the background

    /// The app went to the background: asks iOS for a little time to finish what is going on.
    func enteredBackground() {
        flushSaves()
        guard !active.isEmpty, backgroundTime == .invalid else { return }
        backgroundTime = UIApplication.shared.beginBackgroundTask(withName: "Downloads") { [weak self] in
            self?.endBackgroundTime()
        }
    }

    func enteredForeground() {
        endBackgroundTime()
    }

    private func endBackgroundTimeIfIdle() {
        if active.isEmpty { endBackgroundTime() }
    }

    private func endBackgroundTime() {
        guard backgroundTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTime)
        backgroundTime = .invalid
    }

    private func setProgress(_ id: String, _ progress: Double) {
        if let index = queue.firstIndex(where: { $0.id == id }) {
            // A video's length can be unknown, which makes its progress NaN.
            queue[index].progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        }
    }

    // MARK: - Downloading

    private func download(_ job: Job) async throws -> DownloadedItem {
        let store = ExtensionStore.shared
        await store.bootstrap()
        let folder = Self.folder(for: job.source, item: job.item)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if job.source.kind == .manga {
            return try await downloadChapter(job, into: folder, store: store)
        }
        return try await downloadEpisode(job, into: folder, store: store)
    }

    /// Every page, downloaded through the extension (which picks servers and unscrambles images).
    private func downloadChapter(_ job: Job, into folder: URL, store: ExtensionStore) async throws -> DownloadedItem {
        if job.source.isNovel {
            let text = try await store.text(job.source, chapter: job.item)
            guard !text.isEmpty else { throw DownloadError.empty }
            let target = folder.appendingPathComponent("chapter.html")
            let data = Data(text.utf8)
            try data.write(to: target, options: .atomic)
            return DownloadedItem(
                source: job.source, entry: job.entry, item: job.item,
                files: [Self.relative(target)], subtitles: [], bytes: Int64(data.count), date: Date()
            )
        }
        let pages = try await store.pages(job.source, chapter: job.item)
        guard !pages.isEmpty else { throw DownloadError.empty }
        var files: [String] = []
        var bytes: Int64 = 0
        for (offset, page) in pages.enumerated() {
            try Task.checkCancellation()
            let image = try await store.image(job.source, page: page)
            let ext = URL(fileURLWithPath: image.path).pathExtension.isEmpty ? "img" : URL(fileURLWithPath: image.path).pathExtension
            let target = folder.appendingPathComponent(String(format: "%04d.%@", offset, ext))
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: image.path), to: target)
            files.append(Self.relative(target))
            bytes += image.size
            setProgress(job.id, Double(offset + 1) / Double(pages.count))
        }
        return DownloadedItem(
            source: job.source, entry: job.entry, item: job.item,
            files: files, subtitles: [], bytes: bytes, date: Date()
        )
    }

    /// The episode's preferred video (an HLS stream through AVFoundation's downloader, or the file
    /// itself) and its subtitles.
    private func downloadEpisode(_ job: Job, into folder: URL, store: ExtensionStore) async throws -> DownloadedItem {
        let hosters = try await store.videos(job.source, episode: job.item)
        let videos = hosters.flatMap(\.videos).filter { !$0.url.hasPrefix("magnet:") }
        // DASH streams come in parts this can't put together.
        let whole = videos.filter { !VideoEngine.isDASH($0.url) }
        guard let video = whole.first(where: \.preferred) ?? Self.best(whole), let url = URL(string: video.url) else {
            throw videos.isEmpty ? DownloadError.noVideo : DownloadError.streamOnly
        }
        let id = job.id
        let progress: @Sendable (Double) -> Void = { [weak self] value in
            Task { @MainActor [weak self] in self?.setProgress(id, value * 0.95) }
        }

        func stream() async throws -> URL {
            try await HLSDownloader().download(
                id: job.id, url: url, headers: video.headers, title: job.item.name, progress: progress
            )
        }
        var videoFile: URL
        if Self.isHLS(url) {
            videoFile = try await stream()
        } else {
            let ext = url.pathExtension.isEmpty || url.pathExtension.count > 4 ? "mp4" : url.pathExtension
            videoFile = folder.appendingPathComponent("video.\(ext)")
            try await FileDownloader().download(id: job.id, url: url, headers: video.headers, to: videoFile, progress: progress)
            // Some servers give a playlist under another name.
            switch Self.beginning(of: videoFile) {
            case let text where text.hasPrefix("#EXTM3U"):
                try? FileManager.default.removeItem(at: videoFile)
                videoFile = try await stream()
            case let text where text.contains("<MPD"):
                try? FileManager.default.removeItem(at: videoFile)
                throw DownloadError.streamOnly
            default:
                break
            }
        }

        var subtitles: [DownloadedSubtitle] = []
        for (offset, track) in video.subtitles.prefix(4).enumerated() {
            guard let subtitleURL = URL(string: track.url) else { continue }
            let ext = ["vtt", "srt", "ass", "ssa"].contains(subtitleURL.pathExtension.lowercased())
                ? subtitleURL.pathExtension.lowercased() : "vtt"
            let target = folder.appendingPathComponent("subtitle-\(offset).\(ext)")
            var request = URLRequest(url: subtitleURL)
            for (name, value) in video.headers { request.setValue(value, forHTTPHeaderField: name) }
            if let response = try? await URLSession.shared.data(for: request) {
                try? response.0.write(to: target, options: .atomic)
                subtitles.append(DownloadedSubtitle(file: Self.relative(target), language: track.lang))
            }
        }
        setProgress(job.id, 1)
        return DownloadedItem(
            source: job.source, entry: job.entry, item: job.item,
            files: [Self.relative(videoFile)], subtitles: subtitles,
            bytes: Self.size(of: videoFile), date: Date(), timestamps: video.timestamps
        )
    }

    private static func best(_ videos: [ExtensionVideo]) -> ExtensionVideo? {
        videos.max { ($0.resolution ?? 0) < ($1.resolution ?? 0) } ?? videos.first
    }

    private static func beginning(of file: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return "" }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: 400)) ?? Data()
        return String(bytes: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func isHLS(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "m3u8" || url.absoluteString.lowercased().contains(".m3u8")
    }

    // MARK: - Serving downloads

    /// The saved pages of a chapter, in order, when every file is still there.
    func localPages(_ source: ExtensionSource, chapterURL: String) -> [URL]? {
        guard let item = completed[Self.key(source, chapterURL)] else { return nil }
        let urls = item.files.map(Self.absolute)
        return urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) } ? urls : nil
    }

    /// The saved video of an episode and its subtitles.
    func localVideo(_ source: ExtensionSource, episodeURL: String) -> (video: URL, subtitles: [(URL, String)], segments: [Anime.Video.Segment]?)? {
        guard let item = completed[Self.key(source, episodeURL)],
              let file = item.files.first.map(Self.absolute),
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return (file, item.subtitles.map { (Self.absolute($0.file), $0.language) }, item.timestamps?.compactMap(\.asSegment))
    }

    // MARK: - Files

    nonisolated static var root: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Downloads", isDirectory: true)
    }

    nonisolated static func folder(for source: ExtensionSource, item: ExtensionItem) -> URL {
        root
            .appendingPathComponent(safe(source.name + "-" + source.id), isDirectory: true)
            .appendingPathComponent(safe(item.url), isDirectory: true)
    }

    nonisolated private static func safe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return String(cleaned.suffix(80))
    }

    /// The path below the app's home directory ("/Documents/Downloads/..."); /private/var and /var are
    /// the same directory on iOS.
    nonisolated static func relative(_ url: URL) -> String {
        let home = unaliased(NSHomeDirectory())
        let path = unaliased(url.standardizedFileURL.path)
        return path.hasPrefix(home) ? String(path.dropFirst(home.count)) : path
    }

    nonisolated static func absolute(_ path: String) -> URL {
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        return URL(fileURLWithPath: NSHomeDirectory() + (path.hasPrefix("/") ? "" : "/") + path)
    }

    nonisolated private static func unaliased(_ path: String) -> String {
        path.hasPrefix("/private/var/") ? String(path.dropFirst("/private".count)) : path
    }

    nonisolated private static func size(of url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        if total == 0 { total = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return total
    }

    private func save() {
        guard pendingSave == nil else { return }
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: ExtensionDataFile.saveDelay)
            guard !Task.isCancelled else { return }
            self?.flushSaves()
        }
    }

    /// Writes the download index now if a change is waiting.
    private func flushSaves() {
        guard let pending = pendingSave else { return }
        pending.cancel()
        pendingSave = nil
        ExtensionDataFile.saveInBackground(completed, to: Self.file)
    }

    private func saveQueue() {
        ExtensionDataFile.save(
            queue.map { QueuedDownload(source: $0.source, entry: $0.entry, item: $0.item) }, to: Self.queueFile
        )
    }

    enum DownloadError: LocalizedError {
        case empty
        case noVideo
        case streamOnly

        var errorDescription: String? {
            switch self {
            case .empty: String(localized: "The chapter has no pages.")
            case .noVideo: String(localized: "No video to download.")
            case .streamOnly: String(localized: "This source only streams (DASH), which can't be downloaded.")
            }
        }
    }
}

// MARK: - Downloaders

/// Downloads one file with progress, sending the stream's headers. iOS does it, so it goes on while the
/// app is closed; the same `id` finds it again.
nonisolated final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var target: URL?
    private var moveError: Error?
    private var progress: (@Sendable (Double) -> Void)?
    /// The file was there already: it finished while the app was closed.
    private var finishedEarly = false

    func download(
        id: String, url: URL, headers: [String: String], to target: URL, progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        lock.withLock {
            self.target = target
            self.progress = progress
        }
        let configuration = URLSessionConfiguration.background(withIdentifier: BackgroundDownloads.identifier("file", id))
        configuration.httpAdditionalHeaders = headers
        configuration.sessionSendsLaunchEvents = false
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        // One left from before the app was closed goes on.
        let running = await session.allTasks.compactMap { $0 as? URLSessionDownloadTask }.first { $0.state == .running || $0.state == .suspended }
        if running == nil {
            // One that finished meanwhile reports it as the session starts.
            try await Task.sleep(for: .milliseconds(300))
            if lock.withLock({ finishedEarly }) { return }
        }
        let task = running ?? session.downloadTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.withLock { self.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let report = lock.withLock { progress }
        report?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The file is gone once this returns: move it now.
        let target = lock.withLock { self.target }
        guard let target else { return }
        if let response = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            lock.withLock { moveError = URLError(.badServerResponse) }
            return
        }
        do {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: location, to: target)
            lock.withLock { finishedEarly = continuation == nil }
        } catch {
            lock.withLock { moveError = error }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let (continuation, moveError) = lock.withLock { () -> (CheckedContinuation<Void, Error>?, Error?) in
            defer { self.continuation = nil }
            return (self.continuation, self.moveError)
        }
        if let error = error ?? moveError {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume()
        }
    }
}

/// Names of the sessions iOS downloads with, the same every time for the same download.
nonisolated enum BackgroundDownloads {
    static func identifier(_ kind: String, _ id: String) -> String {
        "Na.Shojoian.Nobu.\(kind)." + ExtensionDataFile.hash(id)
    }
}

/// Downloads an HLS stream for offline playback with AVFoundation, sending the stream's headers.
nonisolated final class HLSDownloader: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var location: URL?
    private var progress: (@Sendable (Double) -> Void)?

    func download(
        id: String, url: URL, headers: [String: String], title: String, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        lock.withLock { self.progress = progress }
        // AVFoundation downloads streams only through a background session.
        let configuration = URLSessionConfiguration.background(withIdentifier: BackgroundDownloads.identifier("hls", id))
        configuration.sessionSendsLaunchEvents = false
        let session = AVAssetDownloadURLSession(configuration: configuration, assetDownloadDelegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        // One left from before the app was closed goes on.
        let running = await session.allTasks.compactMap { $0 as? AVAssetDownloadTask }.first { $0.state == .running || $0.state == .suspended }
        if running == nil {
            // One that finished meanwhile reports it as the session starts.
            try await Task.sleep(for: .milliseconds(300))
            if let location = lock.withLock({ self.location }) { return location }
        }
        let asset = AVURLAsset(url: url, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
        // Left to itself, the task saves the stream's default selection, which has no sound when the stream's
        // audio is a track of its own that it doesn't mark as the default: name one to save with the video.
        let options = await Self.audioSelection(for: asset).map { [AVAssetDownloadTaskMediaSelectionKey: $0 as Any] }
        guard let task = running
            ?? session.makeAssetDownloadTask(asset: asset, assetTitle: title, assetArtworkData: nil, options: options) else {
            throw URLError(.cannotCreateFile)
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                lock.withLock { self.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    /// The stream's preferred selection (the person's languages first), with an audio track chosen in it when the
    /// stream has audio tracks of its own and none is chosen. Nil when the stream has no audio tracks to choose.
    static func audioSelection(for asset: AVURLAsset) async -> AVMediaSelection? {
        guard let group = try? await asset.loadMediaSelectionGroup(for: .audible),
              let preferred = try? await asset.load(.preferredMediaSelection) else { return nil }
        if preferred.selectedMediaOption(in: group) != nil { return preferred }
        guard let option = group.defaultOption ?? group.options.first(where: \.isPlayable) ?? group.options.first,
              let selection = preferred.mutableCopy() as? AVMutableMediaSelection else { return preferred }
        selection.select(option, in: group)
        return selection
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        lock.withLock { self.location = location }
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                    totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        let expected = timeRangeExpectedToLoad.duration.seconds
        guard expected > 0 else { return }
        let loaded = loadedTimeRanges.reduce(0.0) { $0 + $1.timeRangeValue.duration.seconds }
        let report = lock.withLock { progress }
        report?(loaded / expected)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let (continuation, location) = lock.withLock { () -> (CheckedContinuation<URL, Error>?, URL?) in
            defer { self.continuation = nil }
            return (self.continuation, self.location)
        }
        if let error {
            continuation?.resume(throwing: error)
        } else if let location {
            continuation?.resume(returning: location)
        } else {
            continuation?.resume(throwing: URLError(.cannotCreateFile))
        }
    }
}
