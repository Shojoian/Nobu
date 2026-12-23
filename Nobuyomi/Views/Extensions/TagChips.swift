import SwiftUI
import UIKit

/// A title's tags as chips. A tap searches the title's source for the tag; holding one offers to
/// search every extension for it, or to copy it.
struct TagChips: View {
    let tags: [String]
    let source: ExtensionSource
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var searching: SearchRequest?

    private struct SearchRequest: Identifiable {
        let query: String
        var id: String { query }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    NavigationLink {
                        ExtensionSourceView(source: source, readerFactory: readerFactory, initialQuery: tag)
                    } label: {
                        Text(tag)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(.secondarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            searching = SearchRequest(query: tag)
                        } label: {
                            Label("Search All Extensions", systemImage: "magnifyingglass")
                        }
                        Button {
                            UIPasteboard.general.string = tag
                        } label: {
                            Label("Copy Tag", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
        }
        .sheet(item: $searching) { request in
            ExtensionGlobalSearchView(readerFactory: readerFactory, showsDone: true, initialQuery: request.query)
        }
    }
}
