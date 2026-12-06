import NukeUI
import SwiftUI

/// The Browse tab: installed sources, pinned and last used first, in the languages the user enabled,
/// updates to extensions, and the repositories to install from.
struct ExtensionsView: View {
    /// The app's reader and player, for opening chapters and episodes.
    var readerFactory: MediaDetailReaderViewFactory?
    @State private var store = ExtensionStore.shared
    @State private var languages = ContentLanguagePreferences.shared
    @State private var showingRepos = false
    @State private var showingLanguages = false
    @State private var query = ""
    @State private var settingsSource: ExtensionSource?
    @State private var showingSearch = false
    @State private var pins = SourcePins.shared
    @State private var isUpdating = false
    @State private var updateFailures: [String] = []

    var body: some View {
        NavigationStack {
            List {
                statusSection
                updatesSection
                if query.isEmpty {
                    sourceList(String(localized: "Last Used"), sources: pins.lastUsed(among: shownSources))
                    sourceList(String(localized: "Pinned"), sources: pins.pinned(among: shownSources))
                }
                sourceSection(String(localized: "Anime"), kind: .anime)
                sourceSection(String(localized: "Manga"), kind: .manga)
                if store.status == .ready && store.installed.isEmpty {
                    Section {
                        Button {
                            showingRepos = true
                        } label: {
                            Label("Add a repository and install extensions", systemImage: "plus.circle.fill")
                        }
                    }
                } else if hiddenCount > 0 {
                    Section {
                        Button {
                            showingLanguages = true
                        } label: {
                            Text("\(hiddenCount) sources hidden by your language filter")
                                .font(.footnote)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Browse")
            .searchable(text: $query, prompt: Text("Filter sources"))
            .navigationDestination(for: ExtensionSource.self) { source in
                ExtensionSourceView(source: source, readerFactory: readerFactory)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSearch = true
                    } label: {
                        Label("Search All Extensions", systemImage: "magnifyingglass")
                    }
                    .disabled(store.status != .ready)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingLanguages = true
                    } label: {
                        Label("Languages", systemImage: languages.enabledLanguages == nil ? "character.bubble" : "character.bubble.fill")
                    }
                    Button {
                        showingRepos = true
                    } label: {
                        Label("Extensions", systemImage: "shippingbox")
                    }
                    .disabled(store.status != .ready)
                }
            }
            .sheet(isPresented: $showingRepos) {
                ExtensionReposView()
            }
            .sheet(isPresented: $showingLanguages) {
                LanguageFilterView()
            }
            .sheet(item: $settingsSource) { source in
                ExtensionSettingsView(source: source)
            }
            .sheet(isPresented: $showingSearch) {
                ExtensionGlobalSearchView(readerFactory: readerFactory, showsDone: true)
            }
            .task { await store.bootstrap() }
            .refreshable { await store.refreshInstalled() }
        }
    }

    private var hiddenCount: Int {
        store.sources.filter { !languages.isEnabled($0.lang) }.count
    }

    @ViewBuilder
    private var statusSection: some View {
        switch store.status {
        case .idle, .starting:
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Starting the extension runtime…")
                        .foregroundStyle(.secondary)
                }
            }
        case .notBundled:
            ContentUnavailableView(
                "Extensions aren't available in this build",
                systemImage: "puzzlepiece.extension",
                description: Text("Install the IPA built by the iOS workflow to use extensions.")
            )
        case .failed(let message):
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("The extension runtime didn't start", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Button("Try Again") {
                        Task { await store.bootstrap() }
                    }
                }
            }
        case .ready:
            EmptyView()
        }
    }

    @ViewBuilder
    private var updatesSection: some View {
        let updates = store.availableUpdates
        if !updates.isEmpty {
            Section {
                ForEach(updates, id: \.update.packageName) { item in
                    HStack(spacing: 12) {
                        ExtensionIcon(url: item.update.iconUrl.flatMap { URL(string: $0) }, kind: item.update.kind)
                            .frame(width: 32, height: 32)
                        Text(item.update.name)
                        Spacer()
                        Text("v\(item.update.versionName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if isUpdating {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Updating…")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button("Update All") {
                        Task {
                            isUpdating = true
                            updateFailures = await store.updateAll()
                            isUpdating = false
                        }
                    }
                }
                if !updateFailures.isEmpty {
                    Text("Couldn't update \(updateFailures.formatted()).")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Extension Updates")
            }
        }
    }

    /// Sources in the enabled languages that match the filter, by name.
    private var shownSources: [ExtensionSource] {
        store.sources
            .filter { languages.isEnabled($0.lang) }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted { lhs, rhs in
                if lhs.name != rhs.name { return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending }
                return lhs.lang < rhs.lang
            }
    }

    private func sourceSection(_ title: String, kind: ExtensionKind) -> some View {
        sourceList(title, sources: shownSources.filter { $0.kind == kind })
    }

    @ViewBuilder
    private func sourceList(_ title: String, sources: [ExtensionSource]) -> some View {
        if !sources.isEmpty {
            Section {
                ForEach(sources) { source in
                    NavigationLink(value: source) {
                        SourceRow(source: source, iconURL: store.iconURL(for: source.packageName), isPinned: pins.isPinned(source))
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            pins.toggle(source)
                        } label: {
                            Label(pins.isPinned(source) ? "Unpin" : "Pin", systemImage: pins.isPinned(source) ? "pin.slash" : "pin")
                        }
                        .tint(.accentColor)
                    }
                    .contextMenu {
                        Button {
                            pins.toggle(source)
                        } label: {
                            Label(pins.isPinned(source) ? "Unpin" : "Pin to Top", systemImage: pins.isPinned(source) ? "pin.slash" : "pin")
                        }
                        if !source.isLocal {
                            Button {
                                settingsSource = source
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text(title)
                    Spacer()
                    Text("\(sources.count)")
                        .monospacedDigit()
                }
            }
        }
    }
}

private struct SourceRow: View {
    let source: ExtensionSource
    let iconURL: URL?
    let isPinned: Bool

    var body: some View {
        HStack(spacing: 12) {
            ExtensionIcon(url: iconURL, kind: source.kind)
                .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(source.name)
                    .font(.body.weight(.medium))
                HStack(spacing: 6) {
                    LanguageBadge(language: source.lang)
                    if source.supportsLatest {
                        Text("Latest")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// An extension's icon, or a placeholder for its kind.
struct ExtensionIcon: View {
    let url: URL?
    let kind: ExtensionKind

    var body: some View {
        LazyImage(url: url) { state in
            if let image = state.image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: kind == .anime ? "play.rectangle.fill" : "book.closed.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor.opacity(0.12))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

// MARK: - Languages

/// Which source languages Browse and the extension lists show: all at once, or one by one.
struct LanguageFilterView: View {
    @State private var store = ExtensionStore.shared
    @State private var languages = ContentLanguagePreferences.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button("Enable All") { languages.enableAll() }
                            .disabled(languages.enabledLanguages == nil)
                        Spacer()
                        Button("Disable All") { languages.disableAll() }
                            .disabled(languages.enabledLanguages?.isEmpty == true)
                    }
                    .buttonStyle(.borderless)
                } footer: {
                    Text("Sources and extensions in disabled languages are hidden in Browse, in repositories and when finding a title on your extensions.")
                }

                Section("Languages") {
                    let known = store.knownLanguages
                    if known.isEmpty {
                        Text("Add a repository to see its languages.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(known, id: \.self) { language in
                        Toggle(isOn: Binding(
                            get: { languages.isEnabled(language) },
                            set: { languages.setEnabled(language, $0, among: known) }
                        )) {
                            HStack(spacing: 8) {
                                Text(ContentLanguagePreferences.displayName(language))
                                Text(language.uppercased())
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Subtitles") {
                    Toggle("Show Subtitles by Default", isOn: $languages.showsSubtitlesByDefault)
                    HStack {
                        Text("Preferred Language")
                        Spacer()
                        TextField("English", text: $languages.preferredSubtitleLanguage)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                    }
                }
            }
            .navigationTitle("Languages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await store.loadAllRepos() }
        }
    }
}

// MARK: - Repositories

/// Added repositories, their extensions, and installing or removing them.
struct ExtensionReposView: View {
    @State private var store = ExtensionStore.shared
    @State private var newRepoURL = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Repository URL", text: $newRepoURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onSubmit(addRepo)
                    Button("Add Repository", action: addRepo)
                        .disabled(newRepoURL.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    Text("Nobuyomi comes without extensions or repositories. Add the address of one you trust: an extension index, or the JSON file of a JavaScript or TypeScript module. Installing an extension runs its code on this device.")
                }

                Section("Repositories") {
                    ForEach(store.repoURLs, id: \.self) { url in
                        NavigationLink {
                            RepoExtensionsView(repoURL: url)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.repos[url]?.name ?? url)
                                    .lineLimit(1)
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
                        }
                    }
                    .onDelete { offsets in
                        for url in offsets.map({ store.repoURLs[$0] }) { store.removeRepo(url) }
                    }
                }
            }
            .navigationTitle("Extensions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func addRepo() {
        store.addRepo(newRepoURL)
        newRepoURL = ""
    }
}

/// One repository's extensions, in the enabled languages, with install, update and remove.
struct RepoExtensionsView: View {
    let repoURL: String
    @State private var store = ExtensionStore.shared
    @State private var languages = ContentLanguagePreferences.shared
    @State private var query = ""
    @State private var loadError: String?
    @State private var busy: Set<String> = []
    @State private var actionError: String?
    @State private var showingLanguages = false
    @State private var kindFilter: ExtensionKind?
    @State private var showsNSFW = true
    /// An extension whose signer the repository doesn't vouch for, waiting for the person's answer.
    @State private var trustRequest: TrustRequest?

    private struct TrustRequest: Identifiable {
        let ext: RepoExtension
        let message: String
        var id: String { ext.packageName }
    }

    private var all: [RepoExtension] { store.repos[repoURL]?.extensions ?? [] }

    private var extensions: [RepoExtension] {
        all
            .filter { languages.isEnabled(anyOf: $0.sources.map(\.lang)) }
            .filter { kindFilter == nil || $0.kind == kindFilter }
            .filter { showsNSFW || !$0.nsfw }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted { lhs, rhs in
                let lhsInstalled = store.installedVersion(of: lhs.packageName) != nil
                let rhsInstalled = store.installedVersion(of: rhs.packageName) != nil
                if lhsInstalled != rhsInstalled { return lhsInstalled }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    private var hiddenByLanguage: Int {
        all.filter { !languages.isEnabled(anyOf: $0.sources.map(\.lang)) }.count
    }

    var body: some View {
        List {
            if let loadError {
                Label(loadError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            } else if store.repos[repoURL] == nil {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Loading the repository…")
                        .foregroundStyle(.secondary)
                }
            }

            if !all.isEmpty {
                Section {
                    Picker("Kind", selection: $kindFilter) {
                        Text("All").tag(ExtensionKind?.none)
                        Text("Anime").tag(ExtensionKind?.some(.anime))
                        Text("Manga").tag(ExtensionKind?.some(.manga))
                    }
                    .pickerStyle(.segmented)
                    Toggle("Show 18+", isOn: $showsNSFW)
                    if hiddenByLanguage > 0 {
                        Button {
                            showingLanguages = true
                        } label: {
                            Text("\(hiddenByLanguage) extensions hidden by your language filter")
                                .font(.footnote)
                        }
                    }
                } footer: {
                    if store.repos[repoURL]?.signingKey == nil {
                        Text("This repository doesn't publish a signing key, so Nobuyomi can't check who made its extensions. It asks before the first install of each one.")
                    }
                }
            }

            Section {
                ForEach(extensions) { ext in
                    row(ext)
                }
            }
        }
        .navigationTitle(store.repos[repoURL]?.name ?? String(localized: "Extensions"))
        .searchable(text: $query)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingLanguages = true
                } label: {
                    Label("Languages", systemImage: languages.enabledLanguages == nil ? "character.bubble" : "character.bubble.fill")
                }
            }
        }
        .sheet(isPresented: $showingLanguages) {
            LanguageFilterView()
        }
        .task {
            // The index loads once; pulling down loads it again.
            if store.repos[repoURL] == nil { await load() }
        }
        .refreshable { await load() }
        .alert(
            "Install Without a Signature Check?",
            isPresented: Binding(get: { trustRequest != nil }, set: { if !$0 { trustRequest = nil } }),
            presenting: trustRequest
        ) { request in
            Button("Trust and Install") { install(request.ext, trust: true) }
            Button("Cancel", role: .cancel) {}
        } message: { request in
            Text(request.message)
        }
        .alert("Couldn't complete that", isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func row(_ ext: RepoExtension) -> some View {
        let installed = store.installedVersion(of: ext.packageName)
        return HStack(spacing: 12) {
            ExtensionIcon(url: ext.iconUrl.flatMap { URL(string: $0) }, kind: ext.kind)
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(ext.name)
                        .font(.body.weight(.medium))
                    if ext.nsfw {
                        Text("18+")
                            .font(.caption2.bold())
                            .foregroundStyle(.red)
                    }
                }
                HStack(spacing: 6) {
                    LanguageBadge(language: ext.languages)
                    Text("v\(ext.versionName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if busy.contains(ext.packageName) {
                ProgressView()
            } else if let installed {
                if installed.versionCode < ext.versionCode {
                    Button("Update") { install(ext) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Menu {
                        Button("Uninstall", role: .destructive) { uninstall(ext) }
                    } label: {
                        Label("Installed", systemImage: "checkmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .font(.title3)
                            .foregroundStyle(.green)
                    }
                }
            } else {
                Button("Install") { install(ext) }
                    .buttonStyle(.bordered)
                    .disabled(ext.torrent)
            }
        }
    }

    private func load() async {
        do {
            loadError = nil
            try await store.loadRepo(repoURL)
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func install(_ ext: RepoExtension, trust: Bool = false) {
        busy.insert(ext.packageName)
        Task {
            defer { busy.remove(ext.packageName) }
            do {
                try await store.install(ext, from: repoURL, trust: trust)
            } catch where !trust && ExtensionStore.needsTrust(error) {
                trustRequest = TrustRequest(ext: ext, message: error.localizedDescription)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func uninstall(_ ext: RepoExtension) {
        busy.insert(ext.packageName)
        Task {
            defer { busy.remove(ext.packageName) }
            do {
                try await store.uninstall(ext.packageName)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }
}
