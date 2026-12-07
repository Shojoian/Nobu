import Observation
import SwiftUI

/// Titles the person puts together as one series (a story's seasons, spin-offs, a novel and its
/// manga). With the Library grouped by series, each series is one section. Kept on this device.
@Observable
final class LibrarySeries {
    static let shared = LibrarySeries()

    /// Library title ID → its series.
    private(set) var names: [String: String]
    private let defaults: UserDefaults
    private static let key = "nobu_library_series"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        names = defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }

    func series(of id: String) -> String? {
        names[id]
    }

    /// Every series, by name.
    var allNames: [String] {
        Set(names.values).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func count(of name: String) -> Int {
        names.values.filter { $0 == name }.count
    }

    /// Puts the titles in `name`, or takes them out of their series when it's nil or blank.
    func set(_ name: String?, for ids: some Sequence<String>) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        for id in ids {
            names[id] = trimmed.isEmpty ? nil : trimmed
        }
        save()
    }

    func rename(_ old: String, to new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != old else { return }
        for (id, name) in names where name == old {
            names[id] = trimmed
        }
        save()
    }

    private func save() {
        defaults.set(names, forKey: Self.key)
    }
}

/// Puts library titles into a series: a new one or one the person made before.
struct LibrarySeriesSheet: View {
    let titleIDs: Set<String>

    @State private var series = LibrarySeries.shared
    @State private var newName = ""
    @Environment(\.dismiss) private var dismiss

    private var current: Set<String> {
        Set(titleIDs.compactMap { series.series(of: $0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Series Name", text: $newName)
                        .submitLabel(.done)
                        .onSubmit(addToNew)
                    Button("Put in New Series", action: addToNew)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    Text("Group a story's seasons, spin-offs or a novel and its manga. Choose Group by Series in the Library's options to see them together.")
                }
                if !series.allNames.isEmpty {
                    Section("Your Series") {
                        ForEach(series.allNames, id: \.self) { name in
                            Button {
                                series.set(name, for: titleIDs)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(name).foregroundStyle(.primary)
                                    Spacer()
                                    if current == [name] {
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    } else {
                                        Text(series.count(of: name), format: .number)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                if !current.isEmpty {
                    Section {
                        Button("Take Out of Series", role: .destructive) {
                            series.set(nil, for: titleIDs)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Series")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                if current.count == 1, let name = current.first { newName = name }
            }
        }
    }

    private func addToNew() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        // Typing an existing series' name, edited, renames it when every chosen title is in it.
        if current.count == 1, let old = current.first, old != name,
           series.names.filter({ $0.value == old }).keys.allSatisfy(titleIDs.contains) {
            series.rename(old, to: name)
        } else {
            series.set(name, for: titleIDs)
        }
        dismiss()
    }
}
