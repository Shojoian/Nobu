import AVFoundation
import Foundation
import Observation
import SourceKit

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

    private let defaults: UserDefaults

    private enum Keys {
        static let new = "nobu_downloads_new"
        static let ahead = "nobu_downloads_ahead"
        static let delete = "nobu_downloads_delete_after_reading"
        static let deleteBookmarked = "nobu_downloads_delete_bookmarked"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        downloadsNew = defaults.bool(forKey: Keys.new)
        downloadAhead = defaults.integer(forKey: Keys.ahead)
        deletesAfterReading = defaults.bool(forKey: Keys.delete)
        deletesBookmarked = defaults.bool(forKey: Keys.deleteBookmarked)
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
/// one at a time, and serves them back to the reader and player.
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

    private(set) var completed: [String: DownloadedItem]
    private(set) var queue: [Job] = []
    /// Waiting for a network the person allows downloads on (Settings > Network).
    private(set) var isWaitingForNetwork = false
    private(set) var isPaused = false
    private var worker: Task<Void, Never>?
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
        return index == 0 && worker != nil ? .downloading(job.progress) : .queued
    }

    /// Saved chapters and episodes of one title, in the order they were listed.
    func downloads(for source: ExtensionSource, entryURL: String) -> [DownloadedItem] {
        completed.values
            .filter { $0.source.id == source.id && $0.entry.url == entryURL }
            .sorted { $0.item.number < $1.item.number }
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
        if queue.first?.id == id {
            worker?.cancel()
        }
        queue.removeAll { $0.id == id }
        saveQueue()
    }

    func cancelAll() {
        worker?.cancel()
        queue.removeAll()
        saveQueue()
    }

    func pause() {
        isPaused = true
        worker?.cancel()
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
        guard worker == nil, !isPaused, queue.contains(where: { $0.failure == nil }) else { return }
        worker = Task { [weak self] in
            await self?.work()
            self?.worker = nil
            // Cancelling one download ends the worker; the rest of the queue goes on.
            self?.startIfNeeded()
        }
    }

    private func work() async {
        while let job = queue.first(where: { $0.failure == nil }) {
            if Task.isCancelled { return }
            while !ExtensionServices.allowsDownloads {
                isWaitingForNetwork = true
                try? await Task.sleep(for: .seconds(4))
                if Task.isCancelled {
                    isWaitingForNetwork = false
                    return
                }
            }
            isWaitingForNetwork = false
            // The job being worked on goes first, so the state reads "downloading".
            if let index = queue.firstIndex(where: { $0.id == job.id }), index != 0 {
                queue.swapAt(0, index)
            }
            do {
                let result = try await download(job)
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
    }

    private func setProgress(_ id: String, _ progress: Double) {
        if let index = queue.firstIndex(where: { $0.id == id }) {
            queue[index].progress = min(max(progress, 0), 1)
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
        let videos = hosters.flatMap(\.videos)
        guard let video = videos.first(where: \.preferred) ?? Self.best(videos),
              let url = URL(string: video.url) else { throw DownloadError.noVideo }
        let id = job.id
        let progress: @Sendable (Double) -> Void = { [weak self] value in
            Task { @MainActor [weak self] in self?.setProgress(id, value * 0.95) }
        }

        let videoFile: URL
        if Self.isHLS(url) {
            let location = try await HLSDownloader().download(
                url: url, headers: video.headers, title: job.item.name, progress: progress
            )
            videoFile = location
        } else {
            let ext = url.pathExtension.isEmpty || url.pathExtension.count > 4 ? "mp4" : url.pathExtension
            let target = folder.appendingPathComponent("video.\(ext)")
            try await FileDownloader().download(url: url, headers: video.headers, to: target, progress: progress)
            videoFile = target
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
        ExtensionDataFile.save(completed, to: Self.file)
    }

    private func saveQueue() {
        ExtensionDataFile.save(
            queue.map { QueuedDownload(source: $0.source, entry: $0.entry, item: $0.item) }, to: Self.queueFile
        )
    }

    enum DownloadError: LocalizedError {
        case empty
        case noVideo

        var errorDescription: String? {
            switch self {
            case .empty: String(localized: "The chapter has no pages.")
            case .noVideo: String(localized: "No video to download.")
            }
        }
    }
}

// MARK: - Downloaders

/// Downloads one file with progress, sending the stream's headers.
nonisolated final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var target: URL?
    private var moveError: Error?
    private var progress: (@Sendable (Double) -> Void)?

    func download(url: URL, headers: [String: String], to target: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: request)
        lock.withLock {
            self.target = target
            self.progress = progress
        }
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

/// Downloads an HLS stream for offline playback with AVFoundation, sending the stream's headers.
nonisolated final class HLSDownloader: NSObject, AVAssetDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var location: URL?
    private var progress: (@Sendable (Double) -> Void)?

    func download(url: URL, headers: [String: String], title: String, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        // AVFoundation downloads streams only through a background session.
        let configuration = URLSessionConfiguration.background(withIdentifier: "Na.Shojoian.Nobu.hls." + UUID().uuidString)
        let session = AVAssetDownloadURLSession(configuration: configuration, assetDownloadDelegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let asset = AVURLAsset(url: url, options: headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers])
        guard let task = session.makeAssetDownloadTask(asset: asset, assetTitle: title, assetArtworkData: nil, options: nil) else {
            throw URLError(.cannotCreateFile)
        }
        lock.withLock { self.progress = progress }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                lock.withLock { self.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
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
