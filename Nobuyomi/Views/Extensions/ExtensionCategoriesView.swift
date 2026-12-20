import SwiftUI

/// Puts one or more saved titles in categories.
struct ExtensionCategoriesSheet: View {
    let titleIDs: Set<String>

    @State private var library = ExtensionLibrary.shared
    @State private var chosen: Set<String> = []
    @State private var newName = ""
    @State private var didLoad = false
    @Environment(\.dismiss) private var dismiss

    init(titleIDs: some Sequence<String>) {
        self.titleIDs = Set(titleIDs)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if library.categories.isEmpty {
                        Text("No categories yet. Add one below.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(library.categories) { category in
                        Button {
                            chosen.formSymmetricDifference([category.id])
                        } label: {
                            HStack {
                                Text(category.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if chosen.contains(category.id) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.nobuAccent)
                                }
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        TextField("New category", text: $newName)
                            .onSubmit(add)
                        Button("Add", action: add)
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        library.setCategories(chosen, for: titleIDs)
                        dismiss()
                    }
                }
            }
            .onAppear(perform: load)
        }
        .presentationDetents([.medium, .large])
    }

    /// Starts with the categories every chosen title is in.
    private func load() {
        guard !didLoad else { return }
        didLoad = true
        let titles = library.titles.filter { titleIDs.contains($0.id) }
        guard let first = titles.first else { return }
        chosen = titles.dropFirst().reduce(Set(first.categories ?? [])) { $0.intersection($1.categories ?? []) }
    }

    private func add() {
        if let category = library.addCategory(newName) { chosen.insert(category.id) }
        newName = ""
    }
}

/// Adds, renames, orders and deletes categories.
struct ExtensionCategoryManagerView: View {
    @State private var library = ExtensionLibrary.shared
    @State private var newName = ""
    @State private var renaming: ExtensionCategory?
    @State private var renamed = ""

    var body: some View {
        List {
            Section {
                ForEach(library.categories) { category in
                    Button {
                        renamed = category.name
                        renaming = category
                    } label: {
                        HStack {
                            Text(category.name)
                                .foregroundStyle(category.isHidden ? .secondary : .primary)
                            if category.isHidden {
                                Image(systemName: "eye.slash")
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel(Text("Hidden"))
                            }
                            Spacer()
                            Text("\(library.titles.filter { $0.categories?.contains(category.id) == true }.count)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            library.setCategory(category.id, hidden: !category.isHidden)
                        } label: {
                            if category.isHidden {
                                Label("Show", systemImage: "eye")
                            } else {
                                Label("Hide", systemImage: "eye.slash")
                            }
                        }
                        .tint(.indigo)
                    }
                }
                .onMove { library.moveCategories($0, to: $1) }
                .onDelete { offsets in
                    for id in offsets.map({ library.categories[$0].id }) { library.deleteCategory(id) }
                }
            } footer: {
                Text("Deleting a category keeps its titles in the Library. Tap one to rename it, or swipe right to hide it: a hidden category leaves the Library's row, and titles only in hidden categories leave the list of all titles.")
            }
            Section {
                HStack {
                    TextField("New category", text: $newName)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .navigationTitle("Categories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .alert("Rename Category", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renamed)
            Button("Save") {
                if let renaming { library.renameCategory(renaming.id, to: renamed) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func add() {
        _ = library.addCategory(newName)
        newName = ""
    }
}
