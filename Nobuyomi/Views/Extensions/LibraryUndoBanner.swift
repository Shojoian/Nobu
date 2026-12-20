import SwiftUI

/// After titles leave the Library, a few seconds to put them back.
struct LibraryUndoBanner: View {
    @State private var library = ExtensionLibrary.shared
    /// How long the banner stays.
    static let duration: Duration = .seconds(5)

    var body: some View {
        if let removed = library.recentlyRemoved {
            HStack(spacing: 12) {
                Text(message(removed))
                    .font(.subheadline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Undo") { library.undoRemoval() }
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .padding(.horizontal, 16)
            .padding(.bottom, 64)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: removed.id) {
                try? await Task.sleep(for: Self.duration)
                if library.recentlyRemoved?.id == removed.id {
                    withAnimation { library.dismissUndo() }
                }
            }
        }
    }

    private func message(_ removed: ExtensionLibrary.RemovedTitles) -> String {
        if removed.titles.count == 1, let title = removed.titles.first {
            return String(localized: "Removed \(title.entry.title)")
        }
        return String(localized: "Removed \(removed.titles.count) titles")
    }
}
