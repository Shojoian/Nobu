import SourceKit
import SwiftUI

/// Downloads: what is queued, with progress, and every saved chapter and episode by title. Saved ones
/// open from here without a connection.
struct ExtensionDownloadsView: View {
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var downloads = ExtensionDownloads.shared
    @State private var readerDestination: MediaDetailReaderDestination?
    @State private var playing: DownloadedItem?
    @Environment(\.dismiss) private var dismiss

    private struct TitleGroup: Identifiable {
        let id: String
        let title: String
        let items: [DownloadedItem]
    }

    private var groups: [TitleGroup] {
        Dictionary(grouping: downloads.completed.values) { ExtensionLibrary.key($0.source, $0.entry.url) }
            .map { key, items in
                TitleGroup(
                    id: key,
                    title: items.first?.entry.title ?? "",
                    items: items.sorted { $0.item.number < $1.item.number }
                )
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                if downloads.queue.isEmpty && downloads.completed.isEmpty {
                    ContentUnavailableView(
                        "No downloads",
                        systemImage: "arrow.down.circle",
                        description: Text("Download chapters and episodes from a title's page to read and watch them offline.")
                    )
                }

                if !downloads.queue.isEmpty {
                    Section {
                        if downloads.isWaitingForNetwork {
                            Label("Waiting for a network you allow downloads on (Settings > Network).", systemImage: "wifi.exclamationmark")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(downloads.queue) { job in
                            QueueRow(job: job, isActive: job.id == downloads.queue.first?.id && job.failure == nil && !downloads.isPaused)
                                .swipeActions {
                                    Button(role: .destructive) {
                                        downloads.cancel(job.id)
                                    } label: {
                                        Label("Cancel", systemImage: "xmark")
                                    }
                                }
                        }
                        .onMove { downloads.move($0, to: $1) }
                    } header: {
                        HStack {
                            Text("Queue")
                            Spacer()
                            Button(downloads.isPaused ? "Resume" : "Pause") {
                                if downloads.isPaused { downloads.resume() } else { downloads.pause() }
                            }
                            if downloads.queue.contains(where: { $0.failure != nil }) {
                                Button("Retry") { downloads.retryFailed() }
                            }
                            Button("Cancel All", role: .destructive) { downloads.cancelAll() }
                        }
                        .font(.caption.weight(.semibold))
                        .textCase(nil)
                    }
                }

                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { item in
                            Button {
                                open(item)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.item.name)
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        Text("\(item.source.name) · \(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: item.source.kind == .anime ? "play.circle.fill" : "book.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(Color.nobuAccent)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    downloads.delete(item.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        // The title, and how much room its downloads take.
                        HStack {
                            Text(verbatim: group.title)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: group.items.reduce(0) { $0 + $1.bytes }, countStyle: .file))
                                .monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Downloads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if downloads.totalBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: downloads.totalBytes, countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(item: $readerDestination, onDismiss: { downloads.deleteFinished() }) { destination in
                readerFactory?.destination(for: destination)
            }
            .fullScreenCover(item: $playing, onDismiss: { downloads.deleteFinished() }) { item in
                if let readerFactory {
                    let siblings = downloads.downloads(for: item.source, entryURL: item.entry.url).map(\.item)
                    VideoPlayerView(
                        viewModel: readerFactory.makeVideoPlayerViewModel(
                            streamLoader: ExtensionVideoStreamLoader(source: item.source, episodes: siblings),
                            pluginID: ExtensionPluginID.make(item.source),
                            anime: item.entry.asAnime(episodes: siblings),
                            episode: item.item.asEpisode
                        )
                    )
                }
            }
        }
    }

    private func open(_ item: DownloadedItem) {
        ExtensionHistory.shared.record(item.source, entry: item.entry, item: item.item)
        if item.source.kind == .anime {
            playing = item
            return
        }
        let siblings = downloads.downloads(for: item.source, entryURL: item.entry.url).map(\.item)
        readerDestination = .reading(
            item.item.asChapter(of: item.source),
            of: .manga(item.entry.asManga(chapters: siblings, source: item.source)),
            content: ReaderContentSource(
                remote: nil,
                extensionPages: ExtensionMangaPageLoader(source: item.source, chapters: siblings),
                extensionText: ExtensionTextLoader(source: item.source, chapters: siblings)
            ),
            pluginID: ExtensionPluginID.make(item.source)
        )
    }
}

private struct QueueRow: View {
    let job: ExtensionDownloads.Job
    let isActive: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(job.entry.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(job.item.name)
                    .lineLimit(1)
                if let failure = job.failure {
                    Text(failure)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                } else if isActive {
                    ProgressView(value: job.progress)
                }
            }
            Spacer()
            if job.failure != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if !isActive {
                Image(systemName: "clock")
                    .foregroundStyle(.secondary)
            } else {
                Text("\(Int(job.progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}
