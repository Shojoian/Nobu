import SwiftUI
import UniformTypeIdentifiers

/// The files Install from a File takes: Android extension packages.
enum ExtensionFileTypes {
    static var allowed: [UTType] {
        // Android extensions, Aidoku sources and CloudStream extensions.
        [
            UTType(filenameExtension: "apk"), UTType("com.android.package-archive"),
            UTType(filenameExtension: "aix"), UTType(filenameExtension: "cs3"),
        ].compactMap { $0 }
    }
}

/// Installed extensions, with their updates, and the repositories to install more from.
struct ExtensionReposView: View {
    @State private var store = ExtensionStore.shared
    @State private var newRepoURL = ""
    @State private var page: Page = .installed
    @State private var query = ""
    @State private var busy: Set<String> = []
    @State private var actionError: String?
    @State private var incognito = ExtensionIncognito.shared
    @State private var pickingFile = false
    @State private var installingFile = false
    /// A picked file whose signer no repository vouches for, waiting for the person's answer.
    @State private var fileTrust: FileTrust?
    @State private var installedFromFile: String?
    @AppStorage(ExtensionStore.autoUpdateKey) private var updatesAutomatically = false
    @Environment(\.dismiss) private var dismiss

    private struct FileTrust: Identifiable {
        let url: URL
        let message: String
        var id: URL { url }
    }

    private enum Page: Hashable {
        case installed
        case repositories
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        NobuSearchField(page == .installed ? Text("Search extensions") : Text("Search repositories"), text: $query)
                        Picker("Page", selection: $page) {
                            Text("Installed").tag(Page.installed)
                            Text("Repositories").tag(Page.repositories)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)

                switch page {
                case .installed:
                    installedSections
                case .repositories:
                    repositorySections
                }
            }
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Extensions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Couldn't complete that", isPresented: Binding(
                get: { actionError != nil },
                set: { if !$0 { actionError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(actionError ?? "")
            }
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: ExtensionFileTypes.allowed) { result in
                switch result {
                case .success(let url): installFile(url, trust: false)
                case .failure(let error): actionError = error.localizedDescription
                }
            }
            .alert(
                "Install Without a Signature Check?",
                isPresented: Binding(get: { fileTrust != nil }, set: { if !$0 { fileTrust = nil } }),
                presenting: fileTrust
            ) { request in
                Button("Trust and Install") { installFile(request.url, trust: true) }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(request.message)
            }
            .alert("Extension Installed", isPresented: Binding(
                get: { installedFromFile != nil },
                set: { if !$0 { installedFromFile = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("\(installedFromFile ?? "") is ready in Browse.")
            }
        }
    }

    private func matches(_ name: String) -> Bool {
        query.isEmpty || name.localizedCaseInsensitiveContains(query)
    }

    // MARK: Installed

    @ViewBuilder
    private var installedSections: some View {
        let updates = store.availableUpdates.filter { matches($0.update.name) }
        if !updates.isEmpty {
            Section {
                ForEach(updates, id: \.update.packageName) { item in
                    HStack(spacing: 12) {
                        ExtensionIcon(url: item.update.iconUrl.flatMap { URL(string: $0) }, kind: item.update.kind)
                            .frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.update.name)
                                .font(.body.weight(.semibold))
                            Text(verbatim: "\(store.installedVersion(of: item.update.packageName)?.versionName ?? "") → \(item.update.versionName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if busy.contains(item.update.packageName) {
                            ProgressView()
                        } else {
                            Button("Update") { update(item.update, from: item.repoURL) }
                                .font(.subheadline.weight(.bold))
                                .buttonStyle(.borderedProminent)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                        }
                    }
                }
            } header: {
                Text("Updates · \(updates.count)")
            }
        }
        Section {
            Button {
                pickingFile = true
            } label: {
                HStack {
                    Label("Install from a File", systemImage: "doc.badge.plus")
                    Spacer()
                    if installingFile { ProgressView() }
                }
            }
            .disabled(installingFile)
            Toggle(isOn: $updatesAutomatically) {
                Label("Update Extensions by Themselves", systemImage: "arrow.triangle.2.circlepath")
            }
            if let last = store.lastAutomaticUpdate, !last.updated.isEmpty || !last.failed.isEmpty {
                Text(automaticUpdateSummary(last))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Install from a File takes an extension's .apk file from Files. Updates by themselves happen when Kura starts, with the same signature checks as updating by hand.")
        }
        Section {
            if store.installed.isEmpty {
                Text("No extensions yet. Add a repository, then install extensions from it.")
                    .foregroundStyle(.secondary)
            }
            ForEach(installedShown) { ext in
                HStack(spacing: 12) {
                    ExtensionIcon(url: store.iconURL(for: ext.packageName), kind: ext.kind)
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ext.name)
                            .font(.body.weight(.semibold))
                        HStack(spacing: 4) {
                            Text(ext.kind == .anime ? "Anime" : "Manga")
                            Text(verbatim: "· v\(ext.versionName)")
                            if ext.nsfw {
                                Text("18+").foregroundStyle(.red)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        if let repo = repoName(of: ext) {
                            Label(repo, systemImage: "shippingbox")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        } else if ext.fromFile == true {
                            Label("From a file", systemImage: "doc")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        if incognito.contains(ext.packageName) {
                            Label("Incognito", systemImage: "eyes")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    if busy.contains(ext.packageName) {
                        ProgressView()
                    }
                }
                .swipeActions {
                    Button(role: .destructive) {
                        uninstall(ext.packageName)
                    } label: {
                        Label("Uninstall", systemImage: "trash")
                    }
                }
                .contextMenu {
                    Button {
                        incognito.set(ext.packageName, incognito: !incognito.contains(ext.packageName))
                    } label: {
                        if incognito.contains(ext.packageName) {
                            Label("Turn Off Incognito", systemImage: "eye")
                        } else {
                            Label("Incognito for This Extension", systemImage: "eyes")
                        }
                    }
                    Button(role: .destructive) {
                        uninstall(ext.packageName)
                    } label: {
                        Label("Uninstall", systemImage: "trash")
                    }
                }
            }
        } header: {
            Text("Installed")
        } footer: {
            Text("Extensions come from repositories you add. Kura comes with none.")
        }
    }

    /// The repository the extension came from: its name when it's added, otherwise its address.
    private func repoName(of ext: InstalledExtension) -> String? {
        guard let base = ext.repoBaseUrl, !base.isEmpty else { return nil }
        if let repo = store.repos.values.first(where: { $0.baseUrl == base }) { return repo.name }
        guard let url = URL(string: base), let host = url.host else { return base }
        let path = url.path.split(separator: "/").prefix(2).joined(separator: "/")
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    private var installedShown: [InstalledExtension] {
        store.installed
            .filter { matches($0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func update(_ ext: RepoExtension, from repoURL: String) {
        busy.insert(ext.packageName)
        Task {
            defer { busy.remove(ext.packageName) }
            do {
                try await store.install(ext, from: repoURL)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func installFile(_ url: URL, trust: Bool) {
        installingFile = true
        Task {
            defer { installingFile = false }
            do {
                let installed = try await store.installFile(at: url, trust: trust)
                installedFromFile = installed.name
            } catch where ExtensionStore.needsTrust(error) {
                fileTrust = FileTrust(url: url, message: error.localizedDescription)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func automaticUpdateSummary(_ last: (updated: [String], failed: [String])) -> String {
        var parts: [String] = []
        if !last.updated.isEmpty {
            parts.append(String(localized: "Updated by themselves: \(last.updated.joined(separator: ", "))."))
        }
        if !last.failed.isEmpty {
            parts.append(String(localized: "Couldn't update: \(last.failed.joined(separator: ", "))."))
        }
        return parts.joined(separator: " ")
    }

    private func uninstall(_ packageName: String) {
        busy.insert(packageName)
        Task {
            defer { busy.remove(packageName) }
            do {
                try await store.uninstall(packageName)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    // MARK: Repositories

    @ViewBuilder
    private var repositorySections: some View {
        Section {
            // The field looks like a field and the button like a button, so it's clear where the
            // address goes: they used to be two plain rows that looked alike.
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Paste the repository's address", text: $newRepoURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .onSubmit(addRepo)
                        .accessibilityLabel(Text("Repository URL"))
                    if newRepoURL.isEmpty {
                        PasteButton(payloadType: String.self) { strings in
                            if let text = strings.first {
                                newRepoURL = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                        .buttonBorderShape(.capsule)
                        .labelStyle(.titleOnly)
                        .controlSize(.small)
                    } else {
                        Button {
                            newRepoURL = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Clear"))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.nobuAccent.opacity(newRepoURL.isEmpty ? 0.25 : 0.7), lineWidth: 1)
                )

                Button(action: addRepo) {
                    Label("Add Repository", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .nobuProminentButtonStyle()
                .controlSize(.large)
                .disabled(newRepoURL.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.vertical, 6)
        } header: {
            Text("Add a Repository")
        } footer: {
            Text("Kura comes without extensions or repositories. Add the address of one you trust: an extension index, the JSON file of a JavaScript or TypeScript module, or a Stremio addon's manifest.json. Installing an extension runs its code on this device.")
        }

        Section("Repositories") {
            ForEach(store.repoURLs.filter { matches(store.repos[$0]?.name ?? $0) }, id: \.self) { url in
                NavigationLink {
                    RepoExtensionsView(repoURL: url)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(store.repos[url]?.name ?? url)
                                .lineLimit(1)
                            if !store.isRepoEnabled(url) {
                                Text("Off")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color(.tertiarySystemFill), in: Capsule())
                            }
                        }
                        HStack(spacing: 4) {
                            if let count = store.repos[url]?.extensions.count {
                                Text("\(count) extensions ·")
                            }
                            Text(url)
                                .lineLimit(1)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .opacity(store.isRepoEnabled(url) ? 1 : 0.55)
                }
                .swipeActions {
                    Button(role: .destructive) {
                        store.removeRepo(url)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    repoSwitch(url)
                }
                .contextMenu {
                    repoSwitch(url)
                    Button(role: .destructive) {
                        store.removeRepo(url)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
        }
    }

    /// Turns a repository off, so it offers no installs or updates, or on again.
    private func repoSwitch(_ url: String) -> some View {
        let enabled = store.isRepoEnabled(url)
        return Button {
            store.setRepo(url, enabled: !enabled)
        } label: {
            if enabled {
                Label("Turn Off", systemImage: "pause.circle")
            } else {
                Label("Turn On", systemImage: "play.circle")
            }
        }
        .tint(.orange)
    }

    private func addRepo() {
        let address = newRepoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        store.addRepo(address)
        newRepoURL = ""
    }
}
