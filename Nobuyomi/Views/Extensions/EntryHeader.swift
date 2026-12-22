import SourceKit
import SwiftUI

/// The top of a title's page: its cover, blurred behind it, the cover itself, and the title, author,
/// status and source. Tapping the cover shows it large.
struct EntryHeader: View {
    let source: ExtensionSource
    /// What the page shows: the listing filled in with the details and the person's edits.
    let shown: ExtensionEntry
    /// The title's address at its source, which custom covers are kept under.
    let entryURL: String
    /// The cover is blurred behind the whole page, so the header leaves its own out.
    let coverBackground: Bool

    @State private var showingCover = false

    private var isAnime: Bool { source.kind == .anime }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if coverBackground {
                Color.clear.frame(height: 260)
            } else {
                CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entryURL)
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                    .blur(radius: 28)
                    .opacity(0.55)
                    .overlay(
                        LinearGradient(
                            colors: [Color(.systemBackground).opacity(0.1), Color(.systemBackground)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipped()
            }

            HStack(alignment: .bottom, spacing: 16) {
                Button {
                    showingCover = true
                } label: {
                    CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entryURL)
                        .frame(width: 118, height: 177)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Show Cover"))

                VStack(alignment: .leading, spacing: 6) {
                    Text(shown.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(4)
                        .textSelection(.enabled)
                    if let author = shown.author, !author.isEmpty {
                        Label(author, systemImage: isAnime ? "film" : "person")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let status = ExtensionEntryView.statusLabel(shown.status) {
                        Label(status, systemImage: "clock")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text(source.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LanguageBadge(language: source.lang)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
        }
        .sheet(isPresented: $showingCover) {
            CoverViewer(source: source, shown: shown, entryURL: entryURL)
        }
    }
}

/// A title's cover as large as the screen allows, to look at closely. Pinch to zoom, double-tap to
/// zoom in or back out.
private struct CoverViewer: View {
    let source: ExtensionSource
    let shown: ExtensionEntry
    let entryURL: String

    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var settledZoom: CGFloat = 1

    var body: some View {
        NavigationStack {
            CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entryURL, fullSize: true)
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .scaleEffect(zoom)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in zoom = min(max(settledZoom * value.magnification, 1), 4) }
                        .onEnded { _ in settledZoom = zoom }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(duration: 0.3)) {
                        zoom = zoom > 1 ? 1 : 2.5
                        settledZoom = zoom
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(Text(verbatim: shown.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationDragIndicator(.visible)
    }
}
