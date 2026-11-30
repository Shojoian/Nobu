import Combine
import Observation
import SwiftUI
import WebKit

/// The manga, or its chapter, whose comments to show.
nonisolated struct CommentsTarget: Identifiable, Hashable, Sendable {
    let source: ExtensionSource
    let entry: ExtensionEntry
    /// Nil for the title itself.
    let item: ExtensionItem?

    var id: String { source.id + "\u{1}" + entry.url + "\u{1}" + (item?.url ?? "") }

    /// Nil for anime and for files on the device.
    init?(source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem? = nil) {
        guard source.kind == .manga, !source.isLocal else { return nil }
        self.source = source
        self.entry = entry
        self.item = item
    }
}

/// What people say about a manga or a chapter: on the source's own site, and on AniList.
struct CommentsView: View {
    let target: CommentsTarget

    private enum Place: Hashable {
        case site
        case aniList
    }

    @State private var place: Place = .site
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch place {
                case .site: SiteComments(target: target)
                case .aniList: AniListThreads(target: target)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("Comments From", selection: $place) {
                    Text(target.source.name).tag(Place.site)
                    Text(verbatim: "AniList").tag(Place.aniList)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .navigationTitle(target.item?.name ?? target.entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - The source's site

/// The comment section of the page, found in the page itself.
private struct SiteComments: View {
    let target: CommentsTarget

    @StateObject private var model = SourceBrowserModel(script: CommentFinder.script)
    @State private var status: String?
    @State private var failure: String?
    @State private var found = false
    @State private var showsWholePage = false
    @State private var search: Task<Void, Never>?
    @Environment(\.openURL) private var openURL

    var body: some View {
        SourceWebView(webView: model.webView)
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .top) {
                if let status {
                    HStack(spacing: 8) {
                        if !found { ProgressView() }
                        Text(status)
                            .font(.footnote.weight(.medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.top, 10)
                }
            }
            .overlay {
                if let failure = failure ?? model.failure {
                    ContentUnavailableView("No page to show", systemImage: "text.bubble", description: Text(failure))
                        .background(Color(.systemBackground))
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { model.webView.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                        .disabled(!model.canGoBack)
                    Spacer()
                    Toggle(isOn: $showsWholePage) { Label("Whole Page", systemImage: "doc.richtext") }
                        .disabled(!found)
                    Spacer()
                    Button {
                        found = false
                        model.webView.reload()
                    } label: {
                        Label("Reload", systemImage: "arrow.clockwise")
                    }
                    Spacer()
                    if let url = model.url {
                        Button { openURL(url) } label: { Label("Open in Safari", systemImage: "safari") }
                    }
                }
            }
            .onChange(of: showsWholePage) { whole in
                Task { _ = await run("window.nobuComments && window.nobuComments.only(\(whole ? "false" : "true"))") }
            }
            .task { await open() }
            .onDisappear {
                search?.cancel()
                model.shareCookies()
            }
    }

    private func open() async {
        guard model.url == nil else { return }
        status = String(localized: "Opening the page…")
        model.onFinish = { look() }
        do {
            let url = try await ExtensionStore.shared.webURL(target.source, entry: target.entry, item: target.item)
            await model.open(url)
        } catch {
            status = nil
            failure = error.localizedDescription
        }
    }

    /// Looks for the comments for a while: many pages add them late, some only once scrolled to.
    private func look() {
        search?.cancel()
        found = false
        status = String(localized: "Looking for comments…")
        search = Task {
            for _ in 0..<16 {
                try? await Task.sleep(for: .milliseconds(900))
                if Task.isCancelled { return }
                guard await run("window.nobuComments ? window.nobuComments.look() : 'none'") as? String == "found" else { continue }
                found = true
                if !showsWholePage { _ = await run("window.nobuComments.only(true)") }
                status = nil
                return
            }
            status = String(localized: "No comments found on this page.")
            found = true
            showsWholePage = true
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { status = nil }
        }
    }

    private func run(_ script: String) async -> Any? {
        try? await model.webView.evaluateJavaScript(script)
    }
}

/// Finds a page's comment section, by the names comment services and sites give theirs.
private enum CommentFinder {
    static let script = #"""
    (function () {
      if (window.nobuComments) { return; }

      var known = '#disqus_thread, .giscus, .utterances, #remark42, #cusdis_thread, #hyvor-talk-view, ' +
        'hyvor-talk-comments, .fb-comments, #commento, #isso-thread, #graphcomment, #waline, #vcomments, #twikoo, ' +
        '#HCB_comment_box, #fastcomments-widget';
      var named = '#comments, #comment, #comment-section, #comments-section, .comments-area, .comments, ' +
        '.comment-section, .comments-section, .comment-list, .commentlist, [id*="comment" i], [class*="comment" i], ' +
        '[data-comments], iframe[src*="comment" i], iframe[src*="disqus" i]';
      var heading = /^\s*(\(?[\d.,kK]+\)?\s*)?(comments?|discussions?|komentar|commentaires?|comentarios?|comentários|kommentare|commenti|yorumlar|коммента\S+|コメント|댓글|评论|評論|bình luận)/i;

      function visible(element) {
        var style = getComputedStyle(element);
        return style.display !== 'none' && style.visibility !== 'hidden';
      }

      // A wrapper of the whole page is never the comment section, whatever its class is called.
      function tooBig(element) {
        if (element === document.body || element === document.documentElement || element.tagName === 'MAIN') { return true; }
        var images = element.querySelectorAll('img').length;
        var avatars = element.querySelectorAll('img[class*="avatar" i], [class*="avatar" i] img').length;
        return images - avatars > 60 && element.querySelectorAll('textarea').length === 0;
      }

      function weight(element) {
        var score = Math.min(element.innerText ? element.innerText.length : 0, 4000) / 10;
        score += Math.min(element.offsetHeight, 2000) / 10;
        score += element.querySelectorAll('textarea, [contenteditable="true"]').length * 150;
        score += Math.min(element.querySelectorAll('[class*="avatar" i], time').length, 30) * 12;
        if (/comments?([-_ ]?(section|area|list|widget|container|wrap))?$/i.test(element.id || '')) { score += 200; }
        if (/^(A|BUTTON|SPAN|SVG)$/i.test(element.tagName)) { score -= 500; }
        return score;
      }

      function find() {
        var direct = document.querySelector(known);
        if (direct && visible(direct)) { return direct; }
        var found = [];
        document.querySelectorAll(named).forEach(function (element) {
          if (visible(element) && !tooBig(element)) { found.push(element); }
        });
        document.querySelectorAll('h1, h2, h3, h4, h5, summary, legend, [role="heading"], [class*="title"], [class*="head"]').forEach(function (element) {
          var text = element.textContent || '';
          if (text.length > 80 || !heading.test(text) || !visible(element)) { return; }
          var section = element.closest('section, article, aside, form') || element.parentElement;
          for (var i = 0; section && i < 3 && section.offsetHeight < 160; i++) { section = section.parentElement; }
          if (section && !tooBig(section)) { found.push(section); }
        });
        document.querySelectorAll('textarea').forEach(function (element) {
          if (!/comment|thought|reply|discuss/i.test(element.placeholder || element.name || '')) { return; }
          var section = element.closest('section, [class*="widget" i]');
          if (section && !tooBig(section)) { found.push(section); }
        });
        var best = null;
        var top = 0;
        found.forEach(function (element) {
          var score = weight(element);
          if (score > top) { top = score; best = element; }
        });
        return best;
      }

      // Opens a section that waits for a tap.
      function open() {
        var pattern = /^(show|load|view|open|see|read)?\s*(all\s*)?(\(?[\d.,kK]+\)?\s*)?comments?(\s*\(?[\d.,kK]*\)?)?$/i;
        document.querySelectorAll('button, [role="button"], summary, a[href^="#"]').forEach(function (element) {
          if (element.dataset.nobuOpened || !visible(element)) { return; }
          var label = (element.getAttribute('aria-label') || element.textContent || '').trim();
          if (pattern.test(label)) { element.dataset.nobuOpened = '1'; element.click(); }
        });
      }

      var hidden = [];
      var target = null;

      function restore() {
        hidden.forEach(function (entry) {
          if (entry[1]) { entry[0].style.setProperty('display', entry[1], entry[2]); } else { entry[0].style.removeProperty('display'); }
        });
        hidden = [];
      }

      function isolate(element) {
        restore();
        for (var node = element; node && node !== document.body; node = node.parentElement) {
          if (!node.parentElement) { break; }
          Array.prototype.forEach.call(node.parentElement.children, function (sibling) {
            if (sibling === node || /^(SCRIPT|STYLE|LINK|META)$/.test(sibling.tagName)) { return; }
            hidden.push([sibling, sibling.style.getPropertyValue('display'), sibling.style.getPropertyPriority('display')]);
            sibling.style.setProperty('display', 'none', 'important');
          });
        }
      }

      window.nobuComments = {
        // Looks for the comments and scrolls to them: 'found', 'loading' or 'none'.
        look: function () {
          open();
          var next = find();
          if (!next) {
            window.scrollTo(0, document.documentElement.scrollHeight);
            return 'none';
          }
          var moved = next !== target;
          target = next;
          target.scrollIntoView({ block: 'start' });
          var length = (target.innerText || '').length;
          return !moved && (length > 200 || target.querySelector('iframe')) ? 'found' : 'loading';
        },
        only: function (on) {
          if (on && target) {
            isolate(target);
            window.scrollTo(0, 0);
          } else {
            restore();
            if (target) { target.scrollIntoView({ block: 'start' }); }
          }
          return !!target;
        }
      };
    })();
    """#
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
            candidates = try await AniListDiscussions.search(target.entry.title)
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
            let words = "Chapter \(name)"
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
                    CommentRow(comment: comment)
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
    let comment: AniListDiscussions.Comment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: comment.avatar) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color(.secondarySystemFill)
            }
            .frame(width: 30, height: 30)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(comment.author)
                        .font(.subheadline.weight(.semibold))
                    if let date = comment.date {
                        Text(date, format: .relative(presentation: .named))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if comment.likes > 0 {
                        Label("\(comment.likes)", systemImage: "heart")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                CommentText(text: comment.text)
            }
        }
        .padding(.leading, CGFloat(min(comment.depth, 6)) * 14)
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
