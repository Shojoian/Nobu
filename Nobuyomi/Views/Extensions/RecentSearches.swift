import Observation
import SwiftUI

/// The last words searched for across every extension, newest first, to search again with a tap.
@MainActor
@Observable
final class RecentSearches {
    static let shared = RecentSearches()
    static let key = "kura.recentSearches"
    static let limit = 12

    private(set) var terms: [String]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        terms = defaults.stringArray(forKey: Self.key) ?? []
    }

    /// Puts a search first, without repeating one already kept (in any letter case).
    func add(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        // A pasted link opens one title; it isn't words to search again. Incognito Mode keeps nothing.
        guard !trimmed.isEmpty, !trimmed.lowercased().hasPrefix("http"),
              ExtensionServices.settings?.incognitoMode != true else { return }
        terms.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        terms.insert(trimmed, at: 0)
        if terms.count > Self.limit { terms.removeLast(terms.count - Self.limit) }
        save()
    }

    func remove(_ term: String) {
        terms.removeAll { $0 == term }
        save()
    }

    func clear() {
        terms = []
        save()
    }

    private func save() {
        defaults.set(terms, forKey: Self.key)
    }
}

/// Recent searches under the empty Search page: tap one to search again, swipe or hold to forget it.
struct RecentSearchesSection: View {
    let search: (String) -> Void
    @State private var recents = RecentSearches.shared

    var body: some View {
        if !recents.terms.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                NobuSectionTitle(Text("Recent")) {
                    Button("Clear") {
                        withAnimation { recents.clear() }
                        Haptics.removal()
                    }
                    .font(.subheadline.weight(.semibold))
                }
                VStack(spacing: 0) {
                    ForEach(recents.terms, id: \.self) { term in
                        Button {
                            search(term)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.secondary)
                                Text(verbatim: term)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.left")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                withAnimation { recents.remove(term) }
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        if term != recents.terms.last { Divider().padding(.leading, 48) }
                    }
                }
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
            }
        }
    }
}
