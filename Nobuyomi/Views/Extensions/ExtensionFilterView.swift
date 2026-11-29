import SwiftUI

/// A source's search filters (genres, status, sort...), as the extension defines them.
struct ExtensionFilterView: View {
    let source: ExtensionSource
    /// The filters in use; empty until chosen.
    @Binding var applied: [ExtensionFilter]
    let onApply: () -> Void

    @State private var filters: [ExtensionFilter] = []
    @State private var loading = true
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if loading {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Loading the filters…")
                            .foregroundStyle(.secondary)
                    }
                } else if let error {
                    Text(error)
                        .foregroundStyle(.secondary)
                    Button("Try Again") { Task { await load() } }
                } else if filters.isEmpty {
                    Text("This source has no filters.")
                        .foregroundStyle(.secondary)
                }
                ForEach(filters.indices, id: \.self) { index in
                    FilterRow(filter: $filters[index])
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { Task { await load() } }
                        .disabled(loading)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Search") {
                        applied = filters
                        dismiss()
                        onApply()
                    }
                    .disabled(filters.isEmpty)
                }
            }
            .task {
                if !applied.isEmpty {
                    filters = applied
                    loading = false
                } else {
                    await load()
                }
            }
        }
    }

    /// Asks the source again: some load their genres the first time.
    private func load() async {
        loading = true
        defer { loading = false }
        do {
            filters = try await ExtensionStore.shared.filters(source)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct FilterRow: View {
    @Binding var filter: ExtensionFilter

    var body: some View {
        switch filter.type {
        case "header":
            Text(filter.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        case "separator":
            Divider()
        case "select":
            Picker(filter.name, selection: Binding(
                get: { filter.index ?? 0 },
                set: { filter.index = $0 }
            )) {
                ForEach(filter.values.indices, id: \.self) { Text(filter.values[$0]).tag($0) }
            }
        case "text":
            HStack {
                Text(filter.name)
                TextField(filter.name, text: Binding(
                    get: { filter.text ?? "" },
                    set: { filter.text = $0 }
                ))
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
            }
        case "checkbox":
            Toggle(filter.name, isOn: Binding(
                get: { filter.checked ?? false },
                set: { filter.checked = $0 }
            ))
        case "tristate":
            TriStateRow(filter: $filter)
        case "sort":
            SortRows(filter: $filter)
        case "group":
            GroupRow(filter: $filter)
        default:
            EmptyView()
        }
    }
}

/// Any, included or excluded, changed by tapping.
private struct TriStateRow: View {
    @Binding var filter: ExtensionFilter

    var body: some View {
        let state = filter.index ?? 0
        Button {
            filter.index = (state + 1) % 3
        } label: {
            HStack {
                Text(filter.name)
                    .foregroundStyle(.primary)
                Spacer()
                switch state {
                case 1:
                    Image(systemName: "checkmark.square.fill").foregroundStyle(.green)
                case 2:
                    Image(systemName: "xmark.square.fill").foregroundStyle(.red)
                default:
                    Image(systemName: "square").foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityValue(state == 1 ? Text("Included") : state == 2 ? Text("Excluded") : Text("Any"))
    }
}

/// One order, and its direction: tapping the chosen one again turns it around.
private struct SortRows: View {
    @Binding var filter: ExtensionFilter

    var body: some View {
        DisclosureGroup(filter.name) {
            ForEach(filter.values.indices, id: \.self) { index in
                Button {
                    if filter.index == index {
                        filter.checked = !(filter.checked ?? false)
                    } else {
                        filter.index = index
                        filter.checked = filter.checked ?? false
                    }
                } label: {
                    HStack {
                        Text(filter.values[index])
                            .foregroundStyle(.primary)
                        Spacer()
                        if filter.index == index {
                            Image(systemName: filter.checked == true ? "arrow.up" : "arrow.down")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        }
    }
}

private struct GroupRow: View {
    @Binding var filter: ExtensionFilter

    private var chosenCount: Int {
        filter.children.filter { $0.checked == true || ($0.type == "tristate" && ($0.index ?? 0) > 0) }.count
    }

    var body: some View {
        DisclosureGroup {
            ForEach(filter.children.indices, id: \.self) { index in
                FilterRow(filter: $filter.children[index])
            }
        } label: {
            HStack {
                Text(filter.name)
                Spacer()
                if chosenCount > 0 {
                    Text("\(chosenCount)")
                        .foregroundStyle(Color.accentColor)
                        .monospacedDigit()
                }
            }
        }
    }
}
