import Nuke
import NukeUI
import SwiftUI

/// A few pages of a title's first chapter, on its page, as TachiyomiSY shows them: a look inside
/// before reading. Off by default, since it loads a chapter's pages each time a title opens.
struct PagePreviewsSection: View {
    let source: ExtensionSource
    let items: [ExtensionItem]

    @AppStorage(PagePreviews.settingKey) private var enabled = false
    @State private var pages: [URL] = []

    var body: some View {
        Group {
            if enabled && !pages.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Page Previews")
                        .font(.headline)
                        .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(pages, id: \.self) { page in
                                LazyImage(url: page) { state in
                                    if let image = state.image {
                                        image.resizable().scaledToFill()
                                    } else {
                                        Color.secondary.opacity(0.15)
                                    }
                                }
                                .processors([.resize(width: 240)])
                                .frame(width: 96, height: 140)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
        .task(id: PagePreviews.chapter(in: items)?.url) {
            guard enabled, let chapter = PagePreviews.chapter(in: items) else { return }
            pages = await PagePreviews.pages(source, chapter)
        }
    }
}

/// Which chapter page previews come from, and its first pages' image addresses.
enum PagePreviews {
    static let settingKey = "kura.pagePreviews"
    static let count = 8

    /// The first chapter by number; the last in the list (lists run newest first) when none has one.
    static func chapter(in items: [ExtensionItem]) -> ExtensionItem? {
        items.filter { $0.number >= 0 }.min { $0.number < $1.number } ?? items.last
    }

    static func pages(_ source: ExtensionSource, _ chapter: ExtensionItem) async -> [URL] {
        guard source.kind == .manga, !source.isNovel, !source.isLocal else { return [] }
        if let files = ExtensionDownloads.shared.localPages(source, chapterURL: chapter.url) {
            return files.prefix(count).map { ExtensionImageURL.local($0) }
        }
        guard let found = try? await ExtensionStore.shared.pages(source, chapter: chapter) else { return [] }
        return found.prefix(count).map { ExtensionImageURL.make(source: source, page: $0) }
    }
}
