import SwiftUI

/// A source's own settings (server, quality, language, login fields...), as Mihon and Aniyomi show them.
/// Each change is saved to the extension right away.
struct ExtensionSettingsView: View {
    let source: ExtensionSource

    @State private var store = ExtensionStore.shared
    @State private var preferences: [ExtensionPreference] = []
    @State private var loading = true
    @State private var error: String?
    @State private var saving: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if loading && preferences.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if preferences.isEmpty && error == nil {
                    Text("This source has no settings.")
                        .foregroundStyle(.secondary)
                }

                if let error {
                    Section {
                        Label(error, sumi: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                }

                if !preferences.isEmpty {
                    Section {
                        ForEach(preferences) { preference in
                            row(preference)
                                .disabled(!preference.enabled || saving != nil)
                        }
                    } footer: {
                        Text("Settings come from the extension. Some take effect the next time you open the source.")
                    }
                }

                if source.isStremio, let configure = StremioAddons.configureURL(source) {
                    Section {
                        Link(destination: configure) {
                            Label("Set Up on the Addon's Site", sumi: "safari")
                        }
                    } footer: {
                        Text("After setting it up, copy the new addon address into Addon Address above.")
                    }
                }
            }
            .sumiList()
            .navigationTitle(source.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if saving != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        ProgressView()
                    }
                }
            }
            .task { await load() }
        }
    }

    @ViewBuilder
    private func row(_ preference: ExtensionPreference) -> some View {
        switch preference.type {
        case "switch", "checkbox":
            Toggle(isOn: Binding(
                get: { preference.checked ?? false },
                set: { save(preference, $0 ? "true" : "false") }
            )) {
                PreferenceLabel(preference: preference)
            }
        case "list":
            Picker(selection: Binding(
                get: { preference.value ?? "" },
                set: { save(preference, $0) }
            )) {
                ForEach(preference.entryValues.indices, id: \.self) { index in
                    Text(preference.entries.indices.contains(index) ? preference.entries[index] : preference.entryValues[index])
                        .tag(preference.entryValues[index])
                }
            } label: {
                PreferenceLabel(preference: preference)
            }
            .pickerStyle(.navigationLink)
        case "multiSelect":
            NavigationLink {
                MultiSelectPreferenceView(preference: preference) { selected in
                    let data = (try? JSONEncoder().encode(selected)) ?? Data("[]".utf8)
                    save(preference, String(bytes: data, encoding: .utf8) ?? "[]")
                }
            } label: {
                HStack {
                    PreferenceLabel(preference: preference)
                    Spacer()
                    Text("\(preference.values.count)")
                        .foregroundStyle(.secondary)
                }
            }
        case "text":
            TextPreferenceRow(preference: preference) { save(preference, $0) }
        default:
            EmptyView()
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            preferences = try await store.preferences(source)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save(_ preference: ExtensionPreference, _ value: String) {
        saving = preference.key
        Task {
            defer { saving = nil }
            do {
                preferences = try await store.setPreference(source, key: preference.key, value: value)
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct PreferenceLabel: View {
    let preference: ExtensionPreference

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(preference.title)
            if let summary = preference.summary, !summary.isEmpty {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
    }
}

private struct TextPreferenceRow: View {
    let preference: ExtensionPreference
    let onSave: (String) -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PreferenceLabel(preference: preference)
            HStack {
                TextField(preference.title, text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { onSave(text) }
                if text != (preference.value ?? "") {
                    Button("Save") { onSave(text) }
                        .buttonStyle(.borderless)
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(8)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .onAppear { text = preference.value ?? "" }
        .onChange(of: preference.value) { newValue in text = newValue ?? "" }
    }
}

private struct MultiSelectPreferenceView: View {
    let preference: ExtensionPreference
    let onSave: ([String]) -> Void
    @State private var selected: Set<String> = []

    var body: some View {
        List {
            Section {
                HStack {
                    Button("Select All") { update(Set(preference.entryValues)) }
                    Spacer()
                    Button("Select None") { update([]) }
                }
                .buttonStyle(.borderless)
            }
            Section {
                ForEach(preference.entryValues.indices, id: \.self) { index in
                    let value = preference.entryValues[index]
                    Button {
                        var next = selected
                        if next.contains(value) { next.remove(value) } else { next.insert(value) }
                        update(next)
                    } label: {
                        HStack {
                            Text(preference.entries.indices.contains(index) ? preference.entries[index] : value)
                                .foregroundStyle(.primary)
                            Spacer()
                            if selected.contains(value) {
                                Image(sumi: "checkmark")
                                    .foregroundStyle(Color.nobuAccent)
                            }
                        }
                    }
                }
            } footer: {
                if let summary = preference.summary, !summary.isEmpty {
                    Text(summary)
                }
            }
        }
        .sumiList()
        .navigationTitle(preference.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { selected = Set(preference.values) }
    }

    private func update(_ next: Set<String>) {
        selected = next
        onSave(preference.entryValues.filter { next.contains($0) })
    }
}
