import SwiftUI

// MARK: - Row

struct ItemRow: View {
    let source: ExtensionSource
    let item: ExtensionItem
    let isAnime: Bool
    let isRead: Bool
    let isBookmarked: Bool
    let position: String?

    /// The episode's picture, when the source has one.
    private var preview: String? {
        guard isAnime, let url = item.previewUrl, !url.isEmpty else { return nil }
        return url
    }

    var body: some View {
        HStack(spacing: 12) {
            if let preview {
                CoverImage(url: preview, source: source)
                    .frame(width: 96, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .opacity(isRead ? 0.5 : 1)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.caption)
                            .foregroundStyle(Color.nobuAccent)
                            .accessibilityLabel(Text("Bookmarked"))
                    }
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isRead ? .secondary : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 6) {
                    if let position {
                        Text(position)
                            .foregroundStyle(Color.nobuAccent)
                    }
                    if item.dateUpload > 0 {
                        Text(Date(timeIntervalSince1970: TimeInterval(item.dateUpload) / 1000), style: .date)
                    }
                    if let scanlator = item.scanlator, !scanlator.isEmpty {
                        if item.dateUpload > 0 { Text("·") }
                        Text(scanlator)
                            .lineLimit(1)
                    }
                    if item.filler {
                        Text("Filler")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if isAnime, let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
            if isRead {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel(Text(isAnime ? "Watched" : "Read"))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 11)
    }
}

/// Downloads a chapter or episode, shows its progress, or offers to delete it once saved.
struct DownloadButton: View {
    let state: ItemDownloadState
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Group {
            switch state {
            case .none:
                Button(action: onDownload) {
                    Image(systemName: "arrow.down.circle")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(Text("Download"))
            case .queued:
                Button(action: onCancel) {
                    Image(systemName: "arrow.down.circle.dotted")
                        .foregroundStyle(.secondary)
                        .symbolEffect(.pulse, options: .repeating)
                }
                .accessibilityLabel(Text("Queued, tap to cancel"))
            case .downloading(let progress):
                Button(action: onCancel) {
                    ProgressRing(progress: progress)
                        .frame(width: 20, height: 20)
                }
                .accessibilityLabel(Text("Downloading, tap to cancel"))
            case .downloaded:
                Menu {
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete Download", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.green)
                }
                .accessibilityLabel(Text("Downloaded"))
            case .failed:
                Button(action: onDownload) {
                    Image(systemName: "exclamationmark.arrow.circlepath")
                        .foregroundStyle(.orange)
                }
                .accessibilityLabel(Text("Download failed, tap to retry"))
            }
        }
        .font(.title3)
        .buttonStyle(.plain)
        .frame(width: 40, height: 40)
        .contentShape(Rectangle())
    }
}

/// A circular progress indicator.
struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.25), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(0.02, progress))
                .stroke(Color.nobuAccent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
