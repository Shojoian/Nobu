import Combine
import Observation
import SwiftUI
import WebKit

/// The manga or anime, or its chapter or episode, whose comments to show.
nonisolated struct CommentsTarget: Identifiable, Hashable, Sendable {
    let source: ExtensionSource
    let entry: ExtensionEntry
    /// Nil for the title itself.
    let item: ExtensionItem?

    var id: String { source.id + "\u{1}" + entry.url + "\u{1}" + (item?.url ?? "") }

    /// Nil for files on the device.
    init?(source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem? = nil) {
        guard !source.isLocal else { return nil }
        self.source = source
        self.entry = entry
        self.item = item
    }

    var isAnime: Bool { source.kind == .anime }
    /// A Stremio addon has no site of its own to read comments from: only AniList's are shown.
    var hasSitePage: Bool { !source.isStremio }
}

/// What people say about a title, a chapter or an episode: the source's own comments, and AniList's.
struct CommentsView: View {
    let target: CommentsTarget
    /// False where the view sits inside another screen, such as under the video in the player.
    var isSheet = true

    private enum Place: Hashable {
        case site
        case aniList
    }

    @State private var place: Place
    @Environment(\.dismiss) private var dismiss

    init(target: CommentsTarget, isSheet: Bool = true) {
        self.target = target
        self.isSheet = isSheet
        _place = State(initialValue: target.hasSitePage ? .site : .aniList)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch place {
                case .site: SiteComments(target: target)
                case .aniList: AniListThreads(target: target)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if target.hasSitePage {
                    Picker("Comments From", selection: $place) {
                        Text(target.source.name).tag(Place.site)
                        Text(verbatim: "AniList").tag(Place.aniList)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.bar)
                }
            }
            .navigationTitle(target.item?.name ?? target.entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isSheet ? .automatic : .hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if isSheet { Button("Done") { dismiss() } }
                }
            }
        }
    }
}

// MARK: - The source's site

/// The page's own comments, read out of it and shown here. The page itself stays behind the list, for
/// writing one, signing in, or when its comments can't be read.
private struct SiteComments: View {
    let target: CommentsTarget

    @StateObject private var model = SourceBrowserModel(script: CommentFinder.script, message: CommentFinder.message)
    @State private var comments: [SiteComment] = []
    @State private var status: String?
    @State private var failure: String?
    @State private var isSearching = true
    @State private var showsPage = false
    /// Where the comments are, when a comment service shows them in a frame.
    @State private var frame: WKFrameInfo?
    @State private var hasMore = false
    @State private var isLoadingMore = false
    @State private var search: Task<Void, Never>?
    /// The whole series' comments instead of the chapter's.
    @State private var showsSeries: Bool
    /// The chapter's page had none, so the series' are shown.
    @State private var fellBack = false
    @State private var isOpen = false
    @Environment(\.openURL) private var openURL

    init(target: CommentsTarget) {
        self.target = target
        _showsSeries = State(initialValue: target.item == nil)
    }

    var body: some View {
        ZStack {
            // Always there, so the page loads what it shows only when seen.
            SourceWebView(webView: model.webView)
                .ignoresSafeArea(edges: .bottom)
                .accessibilityHidden(!showsPage)
            if !showsPage {
                list
                    .background(Color(.systemGroupedBackground).ignoresSafeArea())
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    showsPage.toggle()
                    Task { _ = await run("window.nobuComments && window.nobuComments.only(\(showsPage ? "true" : "false"))") }
                } label: {
                    Label(showsPage ? "Show Comments" : "Show the Page", systemImage: showsPage ? "text.bubble" : "doc.richtext")
                        .labelStyle(.titleAndIcon)
                }
                Spacer()
                Button(action: reload) { Label("Reload", systemImage: "arrow.clockwise") }
                Spacer()
                if let url = model.url {
                    Button { openURL(url) } label: { Label("Open in Safari", systemImage: "safari") }
                }
            }
        }
        .task {
            guard !isOpen else { return }
            isOpen = true
            await open()
        }
        .onDisappear {
            search?.cancel()
            model.shareCookies()
        }
    }

    private var list: some View {
        List {
            if target.item != nil {
                Section {
                    Picker("Comments On", selection: Binding(get: { showsSeries }, set: { choose(series: $0) })) {
                        (target.isAnime ? Text("This Episode") : Text("This Chapter")).tag(false)
                        Text("The Series").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    if fellBack {
                        target.isAnime
                            ? Text("The episode's page showed no comments, so these are the series'.")
                            : Text("The chapter's page showed no comments, so these are the series'.")
                    }
                }
            }
            if !comments.isEmpty {
                Section {
                    ForEach(comments) { comment in
                        CommentRow(content: comment.content)
                            .task {
                                if comment.id == comments.last?.id { await loadMore() }
                            }
                    }
                    if hasMore || isLoadingMore {
                        Button {
                            Task { await loadMore() }
                        } label: {
                            HStack {
                                Text("More Comments")
                                if isLoadingMore {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isLoadingMore)
                    }
                } header: {
                    Text("\(comments.count) comments")
                } footer: {
                    Text("To write one or sign in, show the page.")
                }
            } else if let problem = failure ?? model.failure {
                ContentUnavailableView {
                    Label("The page didn't load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Try Again", action: reload)
                }
            } else if isSearching {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(status ?? "")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowBackground(Color.clear)
            } else {
                ContentUnavailableView {
                    Label("No comments found", systemImage: "text.bubble")
                } description: {
                    Text("This page has none, or shows them in a way that can't be read. The page itself may have more.")
                } actions: {
                    Button("Show the Page") { showsPage = true }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Loading

    private func open() async {
        isSearching = true
        status = String(localized: "Opening the page…")
        // A chapter's page has many pictures: the comments are looked for while they load.
        model.onCommit = { look() }
        model.onMessage = { body, sender in receive(body, from: sender) }
        do {
            let url = try await ExtensionStore.shared.webURL(target.source, entry: target.entry, item: showsSeries ? nil : target.item)
            await model.open(url)
        } catch {
            isSearching = false
            failure = error.localizedDescription
        }
    }

    private func reload() {
        search?.cancel()
        failure = nil
        comments = []
        frame = nil
        hasMore = false
        showsPage = false
        Task { await open() }
    }

    private func choose(series: Bool) {
        guard series != showsSeries else { return }
        showsSeries = series
        fellBack = false
        reload()
    }

    /// Looks for the comments for a while: many pages add them late, some only once scrolled to.
    private func look() {
        search?.cancel()
        isSearching = true
        status = String(localized: "Looking for comments…")
        // Reader pages are slow to start, and may ask for a check first; the series' page is there for that.
        let canFallBack = !showsSeries && target.item != nil
        search = Task {
            for attempt in 0..<(canFallBack ? 24 : 36) {
                try? await Task.sleep(for: .milliseconds(700))
                if Task.isCancelled { return }
                let state = await run("window.nobuComments ? window.nobuComments.look() : 'none'") as? String
                // A comment service's frame may have answered meanwhile.
                if frame != nil { return }
                guard state == "found" || attempt % 6 == 5 else { continue }
                await read()
                if !comments.isEmpty {
                    await settle()
                    return
                }
            }
            if canFallBack, !showsPage {
                showsSeries = true
                fellBack = true
                await open()
            } else {
                isSearching = false
            }
        }
    }

    /// What a comment service's frame read.
    private func receive(_ body: Any, from sender: WKFrameInfo) {
        guard let json = body as? String, frame != nil || comments.isEmpty else { return }
        if frame == nil {
            search?.cancel()
            frame = sender
            isSearching = false
        }
        keep(json)
    }

    /// Comments often come in over a few seconds.
    private func settle() async {
        isSearching = false
        _ = await run("window.nobuComments.unfold()")
        for _ in 0..<5 {
            try? await Task.sleep(for: .milliseconds(900))
            if Task.isCancelled { return }
            await read()
        }
    }

    private func loadMore() async {
        guard !isLoadingMore, await run("window.nobuComments ? window.nobuComments.more() : false") as? Bool == true else {
            hasMore = false
            return
        }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let before = comments.count
        for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(700))
            if Task.isCancelled { return }
            await read()
            if comments.count > before {
                _ = await run("window.nobuComments.unfold()")
                return
            }
        }
        hasMore = false
    }

    private func read() async {
        if let json = await run("window.nobuComments ? window.nobuComments.read() : ''") as? String { keep(json) }
    }

    /// Keeps what was read when it is no less than before.
    private func keep(_ json: String) {
        guard let page = try? JSONDecoder().decode(SiteComment.Page.self, from: Data(json.utf8)),
              page.comments.count >= comments.count else { return }
        comments = SiteComment.numbered(page.comments)
        hasMore = page.more
    }

    /// Runs a script where the comments are.
    private func run(_ script: String) async -> Any? {
        try? await model.webView.evaluateJavaScript(script, in: frame, contentWorld: .page)
    }
}

/// A comment read out of a page.
nonisolated struct SiteComment: Identifiable, Hashable, Sendable {
    /// What the reader gives.
    nonisolated struct Page: Decodable, Sendable {
        let comments: [Read]
        let more: Bool
    }

    nonisolated struct Read: Decodable, Hashable, Sendable {
        let author: String
        let time: String
        let text: String
        let avatar: String
        let likes: String
        let images: [String]
        let depth: Int
    }

    let id: Int
    let content: CommentContent

    static func numbered(_ read: [Read]) -> [SiteComment] {
        read.enumerated().map { index, comment in
            SiteComment(id: index, content: CommentContent(
                author: comment.author,
                avatar: URL(string: comment.avatar),
                time: comment.time,
                likes: comment.likes == "0" ? "" : comment.likes,
                text: comment.text,
                images: comment.images.compactMap { URL(string: $0) },
                depth: comment.depth
            ))
        }
    }
}

/// What a comment's row shows, wherever it comes from.
nonisolated struct CommentContent: Hashable, Sendable {
    let author: String
    let avatar: URL?
    let time: String
    let likes: String
    let text: String
    let images: [URL]
    /// How deep in a chain of replies.
    let depth: Int
}

// MARK: - AniList

@Observable
private final class AniListThreadsModel {
    private(set) var media: AniListDiscussions.Media?
    private(set) var candidates: [AniListDiscussions.Media] = []
    private(set) var about: [AniListDiscussions.Thread] = []
    private(set) var threads: [AniListDiscussions.Thread] = []
    private(set) var isLoading = false
    private(set) var hasMore = false
    private(set) var failure: String?
    private var page = 0
    private let target: CommentsTarget

    init(target: CommentsTarget) {
        self.target = target
    }

    func start() async {
        guard media == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        failure = nil
        do {
            candidates = try await AniListDiscussions.search(target.entry.title, anime: target.isAnime)
            let linked = ExtensionServices.trackers?
                .trackerId(for: ExtensionReadState.media(target.source, target.entry.url), providerId: "anilist")
                .flatMap(Int.init)
            let ranked = candidates.max { lhs, rhs in
                ExtensionAvailabilityModel.similarity(target.entry.title, lhs.names)
                    < ExtensionAvailabilityModel.similarity(target.entry.title, rhs.names)
            }
            guard let best = candidates.first(where: { $0.id == linked }) ?? ranked else { return }
            try await load(best)
        } catch {
            failure = error.localizedDescription
        }
    }

    func choose(_ choice: AniListDiscussions.Media) async {
        isLoading = true
        defer { isLoading = false }
        failure = nil
        do {
            try await load(choice)
        } catch {
            failure = error.localizedDescription
        }
    }

    private func load(_ choice: AniListDiscussions.Media) async throws {
        media = choice
        page = 0
        threads = []
        about = []
        if let number = target.item?.number, number >= 0 {
            let name = VideoPlayerView.formattedNumber(number)
            let words = target.isAnime ? "Episode \(name)" : "Chapter \(name)"
            // The search also finds 12 for 1.
            let pattern = try Regex("(?i)\(words)(?![0-9.])")
            about = try await AniListDiscussions.threads(mediaID: choice.id, page: 1, about: words).values
                .filter { ($0.title ?? "").contains(pattern) }
        }
        try await nextPage()
    }

    private func nextPage() async throws {
        guard let media else { return }
        let result = try await AniListDiscussions.threads(mediaID: media.id, page: page + 1)
        page += 1
        let known = Set(threads.map(\.id)).union(about.map(\.id))
        threads += result.values.filter { !known.contains($0.id) }
        hasMore = result.hasMore
    }

    func more() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await nextPage()
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// AniList's threads about the title.
private struct AniListThreads: View {
    let target: CommentsTarget
    @State private var model: AniListThreadsModel

    init(target: CommentsTarget) {
        self.target = target
        _model = State(initialValue: AniListThreadsModel(target: target))
    }

    var body: some View {
        List {
            if let media = model.media {
                Section {
                    Menu {
                        ForEach(model.candidates) { candidate in
                            Button(Self.label(candidate)) { Task { await model.choose(candidate) } }
                        }
                    } label: {
                        HStack {
                            Text(Self.label(media))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                        }
                    }
                } footer: {
                    Text("Not this title? Tap it to pick another.")
                }
            }
            if !model.about.isEmpty {
                Section(target.item?.name ?? "") {
                    ForEach(model.about) { row($0) }
                }
            }
            if !model.threads.isEmpty {
                Section("Discussions") {
                    ForEach(model.threads) { row($0) }
                    if model.hasMore {
                        Button("Load More") { Task { await model.more() } }
                    }
                }
            }
            if let failure = model.failure {
                Label(failure, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
            if model.isLoading {
                ProgressView().frame(maxWidth: .infinity)
            } else if model.threads.isEmpty, model.about.isEmpty, model.failure == nil {
                ContentUnavailableView(
                    "No discussions",
                    systemImage: "text.bubble",
                    description: Text("AniList has none about this title.")
                )
            }
        }
        .task { await model.start() }
    }

    private static func label(_ media: AniListDiscussions.Media) -> String {
        [media.name, media.startDate?.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }

    private func row(_ thread: AniListDiscussions.Thread) -> some View {
        NavigationLink {
            AniListThreadView(thread: thread)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(thread.title ?? "")
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 10) {
                    if let user = thread.user { Text(user.name) }
                    Label("\(thread.replyCount ?? 0)", systemImage: "text.bubble")
                    Label("\(thread.likeCount ?? 0)", systemImage: "heart")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// One thread and its comments.
private struct AniListThreadView: View {
    let thread: AniListDiscussions.Thread

    @State private var opening = ""
    @State private var comments: [AniListDiscussions.Comment] = []
    @State private var page = 0
    @State private var hasMore = true
    @State private var isLoading = false
    @State private var failure: String?

    var body: some View {
        List {
            if !opening.isEmpty {
                Section { CommentText(text: opening) }
            }
            Section {
                ForEach(comments) { comment in
                    CommentRow(content: comment.content)
                        .task {
                            if comment.id == comments.last?.id { await load() }
                        }
                }
                if let failure {
                    Text(failure).foregroundStyle(.secondary)
                    Button("Try Again") { Task { await load() } }
                }
                if isLoading { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(thread.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let address = thread.siteUrl, let url = URL(string: address) {
                ToolbarItem(placement: .topBarTrailing) {
                    Link(destination: url) { Label("Open on AniList", systemImage: "safari") }
                }
            }
        }
        .task {
            guard page == 0 else { return }
            opening = (try? await AniListDiscussions.body(threadID: thread.id)) ?? ""
            await load()
        }
    }

    private func load() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await AniListDiscussions.comments(threadID: thread.id, page: page + 1)
            page += 1
            let known = Set(comments.map(\.id))
            comments += result.values.filter { !known.contains($0.id) }
            hasMore = result.hasMore
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
    }
}

private struct CommentRow: View {
    let content: CommentContent

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if content.depth > 0 {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.nobuAccent.opacity(0.35))
                    .frame(width: 2)
            }
            avatar
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(content.author)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(content.time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if !content.likes.isEmpty {
                        Label(content.likes, systemImage: "heart")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if !content.text.isEmpty { CommentText(text: content.text) }
                ForEach(content.images, id: \.self) { image in
                    AsyncImage(url: image) { loaded in
                        loaded.resizable().scaledToFit()
                    } placeholder: {
                        Color(.secondarySystemFill).frame(height: 90)
                    }
                    .frame(maxWidth: 240, maxHeight: 240, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(.leading, CGFloat(min(max(content.depth - 1, 0), 5)) * 12)
        .accessibilityElement(children: .contain)
    }

    private var avatar: some View {
        AsyncImage(url: content.avatar) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            ZStack {
                Color.nobuAccent.opacity(0.2)
                Text(content.author.prefix(1).uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.nobuAccent)
            }
        }
        .frame(width: 30, height: 30)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// A comment's text, with its spoilers behind a tap.
private struct CommentText: View {
    let text: String
    @State private var revealed: Set<Int> = []

    var body: some View {
        let parts = AniListDiscussions.parts(text)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(parts.indices, id: \.self) { index in
                if parts[index].isSpoiler, !revealed.contains(index) {
                    Button {
                        revealed.insert(index)
                    } label: {
                        Label("Spoiler: tap to show", systemImage: "eye.slash")
                            .font(.footnote)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(.secondarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(Self.styled(parts[index].text))
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private static func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}
