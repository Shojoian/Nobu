import SwiftUI

// MARK: - Sort and filter

/// How a chapter or episode list is ordered. Remembered separately for manga and anime.
nonisolated struct ItemOrder: Codable, Equatable, Sendable {
    nonisolated enum Field: String, Codable, CaseIterable, Sendable {
        case number
        case uploadDate
        case source
    }

    var field: Field = .number
    var descending = true

    func sorted(_ items: [ExtensionItem]) -> [ExtensionItem] {
        // Sources list newest first; their order is the list as it came, reversed for ascending.
        let indexed = Array(items.enumerated())
        let ascending: [ExtensionItem]
        switch field {
        case .source:
            ascending = Array(indexed.reversed()).map(\.element)
        case .number:
            ascending = indexed.sorted { lhs, rhs in
                let left = lhs.element.number, right = rhs.element.number
                // Unknown numbers (negative) after known ones, in source order.
                if (left < 0) != (right < 0) { return right < 0 }
                if left != right { return left < right }
                return lhs.offset > rhs.offset
            }.map(\.element)
        case .uploadDate:
            ascending = indexed.sorted { lhs, rhs in
                let left = lhs.element.dateUpload, right = rhs.element.dateUpload
                if left != right { return left < right }
                return lhs.offset > rhs.offset
            }.map(\.element)
        }
        return descending ? Array(ascending.reversed()) : ascending
    }

    private static func key(_ kind: ExtensionKind) -> String { "nobu_item_order_\(kind.rawValue.lowercased())" }

    static func load(for kind: ExtensionKind) -> ItemOrder {
        guard let data = UserDefaults.standard.data(forKey: key(kind)),
              let order = try? JSONDecoder().decode(ItemOrder.self, from: data) else { return ItemOrder() }
        return order
    }

    func save(for kind: ExtensionKind) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key(kind))
        }
    }
}

/// Which chapters or episodes are shown: by translation group (scanlator; on anime sources often
/// "Sub" or "Dub"), and whether filler episodes are. Remembered per series.
nonisolated struct ItemFilter: Codable, Equatable, Sendable {
    /// Show only matching chapters, or only the others.
    nonisolated enum Match: String, Codable, CaseIterable, Sendable {
        case only
        case exclude

        func admits(_ matches: Bool) -> Bool { self == .only ? matches : !matches }
    }

    var hiddenGroups: Set<String> = []
    var hidesFiller = false
    var unread: Match?
    var downloaded: Match?
    var bookmarked: Match?

    var isActive: Bool { !hiddenGroups.isEmpty || hidesFiller || unread != nil || downloaded != nil || bookmarked != nil }

    /// Whether its group is shown, and it isn't hidden filler: what there is to read at all.
    func admitsGroup(_ item: ExtensionItem) -> Bool {
        if hidesFiller && item.filler { return false }
        return !hiddenGroups.contains(Self.group(of: item))
    }

    /// Whether the list shows it.
    func admits(_ item: ExtensionItem, isRead: Bool, isDownloaded: Bool, isBookmarked: Bool) -> Bool {
        admitsGroup(item)
            && unread?.admits(!isRead) ?? true
            && downloaded?.admits(isDownloaded) ?? true
            && bookmarked?.admits(isBookmarked) ?? true
    }

    static func group(of item: ExtensionItem) -> String {
        item.scanlator?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func groups(in items: [ExtensionItem]) -> [String] {
        Set(items.map(group(of:))).sorted { lhs, rhs in
            if lhs.isEmpty { return false }
            if rhs.isEmpty { return true }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
    }

    private static func key(_ source: ExtensionSource, _ url: String) -> String {
        "nobu_item_filter|\(source.id)|\(url)"
    }

    static func load(source: ExtensionSource, entryURL: String) -> ItemFilter {
        guard let data = UserDefaults.standard.data(forKey: key(source, entryURL)),
              let filter = try? JSONDecoder().decode(ItemFilter.self, from: data) else { return ItemFilter() }
        return filter
    }

    func save(source: ExtensionSource, entryURL: String) {
        let key = Self.key(source, entryURL)
        if !isActive {
            UserDefaults.standard.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// Any, only those, or only the others.
/// A filter with a box that each tap moves on: show only these, hide them, then either.
struct MatchPicker: View {
    let title: LocalizedStringKey
    @Binding var match: ItemFilter.Match?

    /// What the footer under a list of these says.
    static let explanation: LocalizedStringKey = "Tap once to show only these, again to hide them, and a third time for either."

    var body: some View {
        Button {
            switch match {
            case .none: match = .only
            case .some(.only): match = .exclude
            case .some(.exclude): match = nil
            }
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(Color.primary)
                Spacer()
                box
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(match == .only ? Text("Only") : match == .exclude ? Text("Hidden") : Text("Either"))
    }

    private var box: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(match == .only ? Color.nobuAccent : match == .exclude ? Color.red : Color.clear)
            .overlay {
                if match == nil {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color(.systemGray3), lineWidth: 2)
                } else {
                    Image(sumi: match == .only ? "checkmark" : "minus")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(match == .only ? Color.nobuOnAccent : Color.white)
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}

struct ItemOptionsSheet: View {
    @Binding var order: ItemOrder
    @Binding var filter: ItemFilter
    let groups: [String]
    let isAnime: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort By") {
                    Picker("Sort By", selection: $order.field) {
                        Text(isAnime ? "Episode Number" : "Chapter Number").tag(ItemOrder.Field.number)
                        Text("Upload Date").tag(ItemOrder.Field.uploadDate)
                        Text("Source Order").tag(ItemOrder.Field.source)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Picker("Direction", selection: $order.descending) {
                        Text("Newest First").tag(true)
                        Text("Oldest First").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    MatchPicker(title: isAnime ? "Unwatched" : "Unread", match: $filter.unread)
                    MatchPicker(title: "Downloaded", match: $filter.downloaded)
                    MatchPicker(title: "Bookmarked", match: $filter.bookmarked)
                    if isAnime {
                        Toggle("Hide Filler Episodes", isOn: $filter.hidesFiller)
                    }
                } header: {
                    Text("Show")
                } footer: {
                    Text(MatchPicker.explanation)
                }

                if groups.count > 1 {
                    Section {
                        HStack {
                            Button("Show All") { filter.hiddenGroups = [] }
                                .disabled(filter.hiddenGroups.isEmpty)
                            Spacer()
                            Button("Hide All") { filter.hiddenGroups = Set(groups) }
                                .disabled(filter.hiddenGroups.count == groups.count)
                        }
                        .buttonStyle(.borderless)
                        ForEach(groups, id: \.self) { group in
                            Toggle(isOn: Binding(
                                get: { !filter.hiddenGroups.contains(group) },
                                set: { shown in
                                    if shown { filter.hiddenGroups.remove(group) } else { filter.hiddenGroups.insert(group) }
                                }
                            )) {
                                Text(group.isEmpty ? String(localized: "No group") : group)
                            }
                        }
                    } header: {
                        Text(isAnime ? "Groups and Versions" : "Translation Groups")
                    } footer: {
                        Text(isAnime
                             ? "Sources often list sub, dub and other versions as groups."
                             : "Hide groups or languages you don't read.")
                    }
                }
            }
            .sumiList()
            .navigationTitle("Sort & Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
