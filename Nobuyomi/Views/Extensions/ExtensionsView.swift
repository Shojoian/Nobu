import NukeUI
import SwiftUI

/// The Browse tab: installed sources, pinned and last used first, in the languages the user enabled,
/// updates to extensions, and the repositories to install from.
struct ExtensionsView: View {
    /// The app's reader and player, for opening chapters and episodes.
    var readerFactory: MediaDetailReaderViewFactory?
    /// Opens Global (trending and seasonal titles) where it has no tab of its own, as on iPhone.
    var openGlobal: (() -> Void)?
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
    @State private var path = NavigationPath()
    /// What the search field held when it was sent to every source.
    @State private var searchedQuery = ""
    @AppStorage("nobu_browse_kind") private var kind: BrowseKind = .all

    /// Which sources Browse lists.
    enum BrowseKind: String {
        case all
        case anime
        case manga
        case novels

        func admits(_ source: ExtensionSource) -> Bool {
            switch self {
            case .all: true
            case .anime: source.kind == .anime
            case .manga: source.kind == .manga && !source.isNovel
            case .novels: source.isNovel
            }
        }
    }

    /// A source to open, on its latest titles or its popular ones.
    private struct SourceRoute: Hashable {
        let source: ExtensionSource
        var latest = false
    }

    private var hasNovels: Bool { store.sources.contains { $0.isNovel } }

    /// Novels is offered only while there are novel sources.
    private var shownKind: BrowseKind { kind == .novels && !hasNovels ? .all : kind }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    top
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                statusSection
                if query.isEmpty {
                    sourceList(String(localized: "Last Used"), sources: pins.lastUsed(among: shownSources))
                    sourceList(String(localized: "Pinned"), sources: pins.pinned(among: shownSources))
                }
                if shownKind == .all {
                    sourceSection(String(localized: "Anime"), kind: .anime)
                    sourceSection(String(localized: "Manga"), kind: .manga)
                } else {
                    sourceList(String(localized: "All Sources"), sources: shownSources)
                }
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
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.immediately)
            .nobuTabRoot(Text("Browse"))
            .navigationDestination(for: ExtensionSource.self) { source in
                ExtensionSourceView(source: source, readerFactory: readerFactory)
            }
            .navigationDestination(for: SourceRoute.self) { route in
                ExtensionSourceView(source: route.source, readerFactory: readerFactory, startsWithLatest: route.latest)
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
                ExtensionGlobalSearchView(readerFactory: readerFactory, showsDone: true, initialQuery: searchedQuery)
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

    /// The header, the search field, extension updates and the kinds, above the sources.
    private var top: some View {
        VStack(alignment: .leading, spacing: 14) {
            NobuTabHeader(Text("Browse")) {
                if let openGlobal {
                    Button(action: openGlobal) {
                        NobuPillIcon(systemImage: "globe")
                    }
                    .accessibilityLabel(Text("Global"))
                }
                Button {
                    showingRepos = true
                } label: {
                    NobuPillIcon(systemImage: "square.grid.2x2")
                }
                .accessibilityLabel(Text("Extensions"))
                .disabled(store.status != .ready)
                Button {
                    showingLanguages = true
                } label: {
                    NobuPillIcon(systemImage: languages.enabledLanguages == nil ? "character.bubble" : "character.bubble.fill")
                }
                .accessibilityLabel(Text("Languages"))
            }
            // Typing narrows the sources; Search sends it to every source.
            NobuSearchField(Text("Search every source"), text: $query, onSubmit: searchEverySource)
            updatesBanner
            Picker("Kind", selection: $kind) {
                Text("All").tag(BrowseKind.all)
                Text("Anime").tag(BrowseKind.anime)
                Text("Manga").tag(BrowseKind.manga)
                if hasNovels {
                    Text("Novels").tag(BrowseKind.novels)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 4)
    }

    private func searchEverySource() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, store.status == .ready else { return }
        searchedQuery = text
        showingSearch = true
    }

    /// Updates for installed extensions: opens the extensions, or updates them all.
    @ViewBuilder
    private var updatesBanner: some View {
        let updates = store.availableUpdates
        if !updates.isEmpty {
            HStack(spacing: 12) {
                Button {
                    showingRepos = true
                } label: {
                    HStack(spacing: 12) {
                        NobuIconTile(systemImage: "arrow.down", color: .nobuAccent, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Group {
                                if updates.count == 1 {
                                    Text("1 update ready")
                                } else {
                                    Text("\(updates.count) updates ready")
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            if updateFailures.isEmpty {
                                Text(updates.map(\.update.name).formatted())
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text("Couldn't update \(updateFailures.formatted()).")
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if isUpdating {
                    ProgressView()
                } else {
                    Button("Update All") {
                        Task {
                            isUpdating = true
                            updateFailures = await store.updateAll()
                            isUpdating = false
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(Color.nobuAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    /// Sources in the enabled languages that match the filter, by name.
    private var shownSources: [ExtensionSource] {
        store.sources
            .filter { languages.isEnabled($0.lang) }
            .filter { shownKind.admits($0) }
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
                    sourceRow(source)
                    .swipeActions(edge: .leading) {
                        Button {
                            pins.toggle(source)
                        } label: {
                            Label(pins.isPinned(source) ? "Unpin" : "Pin", systemImage: pins.isPinned(source) ? "pin.slash" : "pin")
                        }
                        .tint(.nobuAccent)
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

extension ExtensionsView {
    /// A source: the row opens it, and Latest opens it on its newest titles.
    private func sourceRow(_ source: ExtensionSource) -> some View {
        HStack(spacing: 10) {
            Button {
                path.append(SourceRoute(source: source))
            } label: {
                SourceRow(source: source, iconURL: store.iconURL(for: source.packageName), isPinned: pins.isPinned(source))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if source.supportsLatest, !source.isSearchOnly {
                Button("Latest") {
                    path.append(SourceRoute(source: source, latest: true))
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
            } else {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            if !source.isLocal {
                Button {
                    settingsSource = source
                } label: {
                    Image(systemName: "gearshape")
                        .font(.body)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("\(source.name) Settings"))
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
                LanguageBadge(language: source.lang)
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
                    .foregroundStyle(Color.nobuAccent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.nobuAccent.opacity(0.12))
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

/// Installed extensions, with their updates, and the repositories to install more from.
struct ExtensionReposView: View {
    @State private var store = ExtensionStore.shared
    @State private var newRepoURL = ""
    @State private var page: Page = .installed
    @State private var query = ""
    @State private var busy: Set<String> = []
    @State private var actionError: String?
    @Environment(\.dismiss) private var dismiss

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
            Text("Extensions come from repositories you add. Nobuyomi comes with none.")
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
            Text("Nobuyomi comes without extensions or repositories. Add the address of one you trust: an extension index, the JSON file of a JavaScript or TypeScript module, or a Stremio addon's manifest.json. Installing an extension runs its code on this device.")
        }

        Section("Repositories") {
            ForEach(store.repoURLs.filter { matches(store.repos[$0]?.name ?? $0) }, id: \.self) { url in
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
                .swipeActions {
                    Button(role: .destructive) {
                        store.removeRepo(url)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
        }
    }

    private func addRepo() {
        let address = newRepoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        store.addRepo(address)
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
