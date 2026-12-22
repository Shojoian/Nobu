import SwiftUI
import SourceKit

// MARK: - ReaderView

struct ReaderView: View {
    @ObservedObject private var viewModel: MangaReaderViewModel
    /// The route is asking, preparing or laying out a handoff; the pager's notice then reads as loading.
    let isHandoffBusy: Bool
    let onPresentationReady: (UUID, UUID) -> Void
    let onInitialImageVisibleLeaseAcquired: (UUID, UUID) -> Void
    let signIn: PluginSignInSheets
    @State private var showSettings = false
    @State private var showUI = true
    @State private var showSignIn = false
    @State private var preferences = ReaderPreferences.shared
    @State private var isLandscape = false
    @State private var sharedPage: SharedPage?
    @State private var notice: String?
    @State private var autoScrolls = false
    @State private var commentsTarget: CommentsTarget?

    @Environment(\.readerComments) private var readerComments
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    /// The route owns the reader; this view only draws it and reports what the route asked to be told.
    init(
        viewModel: MangaReaderViewModel,
        isHandoffBusy: Bool,
        onPresentationReady: @escaping (UUID, UUID) -> Void,
        onInitialImageVisibleLeaseAcquired: @escaping (UUID, UUID) -> Void,
        signIn: PluginSignInSheets
    ) {
        self.viewModel = viewModel
        self.isHandoffBusy = isHandoffBusy
        self.onPresentationReady = onPresentationReady
        self.onInitialImageVisibleLeaseAcquired = onInitialImageVisibleLeaseAcquired
        self.signIn = signIn
    }

    var body: some View {
        GeometryReader { geometry in
            readerBody(
                safeAreaBottom: geometry.safeAreaInsets.bottom > 0
                    ? geometry.safeAreaInsets.bottom
                    : 34
            )
            .onAppear { isLandscape = geometry.size.width > geometry.size.height }
            .onChange(of: geometry.size) { size in isLandscape = size.width > size.height }
        }
        .navigationBarHidden(true)
        .background { keyCommands }
        .sheet(item: $sharedPage) { ActivityView(items: [$0.image]) }
        .sheet(item: $commentsTarget) { CommentsView(target: $0) }
        .onChange(of: viewModel.activeViewer) { _ in keepLayout() }
        .onChange(of: viewModel.currentChapter.key) { [old = viewModel.currentChapter] _ in warnOfGap(from: old) }
        .statusBarHidden(!showUI)
        .sheet(isPresented: $showSettings) {
            ReaderSettingsView(
                viewer: Binding(
                    get: { viewModel.overrideViewer },
                    set: { viewModel.setViewerOverride($0) }
                ),
                defaultViewer: viewModel.defaultViewer,
                preloadCount: Binding(
                    get: { viewModel.preloadImageCount },
                    set: { viewModel.setPreloadImageCount($0) }
                ),
                mobileDataPreloadCount: Binding(
                    get: { viewModel.mobileDataPreloadImageCount },
                    set: { viewModel.setMobileDataPreloadImageCount($0) }
                ),
                askBeforeSwitchingGroups: Binding(
                    get: { viewModel.askBeforeSwitchingGroups },
                    set: { viewModel.setAskBeforeSwitchingGroups($0) }
                )
            )
        }
        .sheet(isPresented: $showSignIn, onDismiss: { viewModel.retry() }) {
            if let target = signIn.target(pluginID: viewModel.pluginID) {
                signIn.sheet(for: target)
            }
        }
        .task { viewModel.start() }
        .onAppear {
            keepLayout()
            viewModel.appear()
            preferences.holdScreen(true)
        }
        .onDisappear {
            viewModel.disappear()
            preferences.holdScreen(false)
        }
        .onChange(of: preferences.keepsScreenOn) { _ in preferences.holdScreen(true) }
        .onChange(of: scenePhase) { phase in
            if phase != .active { viewModel.cancelGroupSwitch() }
        }
        .alert(
            String(localized: "Switch groups?", comment: "Reader consent title: open one exact upload from another translation group"),
            // The buttons decide: a setter that cancelled could run before Continue's action.
            isPresented: Binding(get: { viewModel.groupSwitchConsent != nil }, set: { _ in }),
            presenting: viewModel.groupSwitchConsent
        ) { consent in
            Button(String(localized: "Open This Upload", comment: "Reader consent alert button: opens the one upload from another translation group, for this reading only")) { viewModel.confirmGroupSwitch(consent.id) }
            Button("Cancel", role: .cancel) { viewModel.cancelGroupSwitch() }
        } message: { consent in
            Text(consent.message)
        }
    }

    /// A keyboard's arrows, space and escape.
    private var keyCommands: some View {
        Group {
            Button("Left Page") { turnPage(forward: isRightToLeft) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("Right Page") { turnPage(forward: !isRightToLeft) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button("Next Page") { turnPage(forward: true) }
                .keyboardShortcut(.space, modifiers: [])
            Button("Close Reader") { dismiss() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
        .volumeButtonPages(preferences.turnsWithVolumeButtons) { turnPage(forward: $0) }
    }

    private func readerBody(safeAreaBottom: CGFloat) -> some View {
        ZStack {
            // Loading and errors keep black, which their white text is drawn for.
            (viewModel.loadPhase == .content ? preferences.background.color(dark: colorScheme == .dark) : .black)
                .ignoresSafeArea()

            switch viewModel.loadPhase {
            case .idle, .loading:
                ProgressView("Loading Chapter...")
                    .foregroundColor(.white)
            case .failure(let error, let needsSignIn):
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(.white.opacity(0.7))
                    Text("Couldn't load this chapter")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                    Button("Try Again") { viewModel.retry() }
                        .buttonStyle(.bordered)
                        .tint(.white)
                        .padding(.top, 4)
                    if needsSignIn, signIn.target(pluginID: viewModel.pluginID) != nil {
                        Button("Sign In") { showSignIn = true }
                            .buttonStyle(.bordered)
                            .tint(.white)
                    }
                    if viewModel.canReadDownloadedCopy {
                        Button {
                            viewModel.readDownloadedCopy()
                        } label: {
                            Text("Read Downloaded Copy",
                                 comment: "Reader error: reopen this chapter from its saved copy after reading it online failed")
                        }
                            .buttonStyle(.bordered)
                            .tint(.white)
                    }
                }
                .padding(32)
            case .content:
                readComponent
                    .ignoresSafeArea()
                    .modifier(ReaderColorModifier())
            }

            pageNumber
            noticeText

            if showUI {
                VStack {
                    ReaderHeaderView(
                        title: viewModel.entry.title,
                        chapterTitle: ReaderChapterTitle.text(
                            title: viewModel.currentChapter.title,
                            number: viewModel.currentChapter.chapterNumber
                        ),
                        onDismiss: { dismiss() },
                        onSavePage: savePage,
                        onSharePage: sharePage,
                        onSetCover: coverAction,
                        onComments: commentsAction,
                        autoScrolls: viewModel.isPaged ? nil : $autoScrolls
                    )

                    Spacer()

                    ReaderFooterView(
                        displayIndex: displayIndex,
                        displayTotal: displayTotal,
                        hasPrev: viewModel.boundaryBefore(viewModel.currentChapter).canNavigate,
                        hasNext: viewModel.boundaryAfter(viewModel.currentChapter).canNavigate,
                        overrideViewer: Binding(
                            get: { viewModel.overrideViewer },
                            set: { viewModel.setViewerOverride($0) }
                        ),
                        safeAreaBottom: safeAreaBottom,
                        // Paged right-to-left turns pages leftwards; the footer follows.
                        isRightToLeft: viewModel.isPaged && isRightToLeft,
                        onPrevChapter: { viewModel.goToPreviousChapter() },
                        onNextChapter: { viewModel.goToNextChapter() },
                        onPrevPage: { turnPage(forward: false) },
                        onNextPage: { turnPage(forward: true) },
                        usesPageSlider: preferences.usesPageSlider,
                        onGoToPage: { viewModel.goToPage($0) },
                        onSettings: { showSettings.toggle() }
                    )
                }
                .transition(.opacity)
                .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    @ViewBuilder
    private var pageNumber: some View {
        if !showUI, preferences.showsPageNumber, displayTotal > 0 {
            Text(verbatim: "\(min(displayIndex, displayTotal - 1) + 1) / \(displayTotal)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.5), in: Capsule())
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 4)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var noticeText: some View {
        if let notice {
            Text(verbatim: notice)
                .font(.footnote.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.75), in: Capsule())
                .allowsHitTesting(false)
        }
    }

    private var displayIndex: Int {
        viewModel.isPaged ? viewModel.pagedDisplayIndex : viewModel.continuousChapterPage.index
    }

    private var displayTotal: Int {
        viewModel.isPaged ? viewModel.pagedPages.count : viewModel.continuousChapterPage.count
    }

    private var isRightToLeft: Bool {
        viewModel.activeViewer == .Rtl || viewModel.activeViewer == .Default
    }

    // MARK: - Pages

    /// Two pages at a time: in landscape, in the paged modes.
    private var showsSpreads: Bool { preferences.doublePages && isLandscape && viewModel.isPaged }

    private func turnPage(forward: Bool) {
        guard showsSpreads else {
            if forward { viewModel.nextPage() } else { viewModel.previousPage() }
            return
        }
        let count = viewModel.pagedPages.count
        let spread = spreadIndex(of: viewModel.pagedIndex, count: count) + (forward ? 1 : -1)
        guard spread >= 0, spread < spreadCount(count) else { return }
        viewModel.setPagedIndex(pageIndex(ofSpread: spread, count: count))
    }

    /// Taps turn the page where the chosen layout says so.
    private func handleTap(at point: CGPoint) -> Bool {
        guard !showUI else { return false }
        let forward: Bool
        switch preferences.tapLayout.action(at: point, isRightToLeft: isRightToLeft) {
        case .menu: return false
        case .forward: forward = true
        case .back: forward = false
        }
        let last = viewModel.pagedPages.count - 1
        if forward, viewModel.pagedIndex >= last {
            viewModel.goToNextChapter()
        } else if !forward, viewModel.pagedIndex <= 0 {
            viewModel.goToPreviousChapter()
        } else {
            turnPage(forward: forward)
        }
        return true
    }

    private func spreadCount(_ count: Int) -> Int { (count + 1) / 2 }

    private func spreadIndex(of page: Int, count: Int) -> Int {
        if page < 0 { return -1 }
        return page >= count ? spreadCount(count) : page / 2
    }

    /// A spread is at its last page, so the chapter counts as read on the last spread.
    private func pageIndex(ofSpread spread: Int, count: Int) -> Int {
        if spread < 0 { return -1 }
        return spread >= spreadCount(count) ? count : min(spread * 2 + 1, count - 1)
    }

    /// The image on screen, when it has loaded.
    private var currentImage: UIImage? {
        let page: Page?
        if viewModel.isPaged {
            page = viewModel.pagedPages.indices.contains(viewModel.pagedIndex) ? viewModel.pagedPages[viewModel.pagedIndex] : nil
        } else {
            let index = viewModel.continuousPageIndex
            page = viewModel.flatPages.indices.contains(index) ? viewModel.flatPages[index].page : nil
        }
        guard let page, case .url(let address) = page.content, let url = URL(string: address) else { return nil }
        let request = NukeMangaReaderImagePrefetcher.urlRequest(url: url, headers: page.headers)
        guard case .ready(let image) = viewModel.imageSession.state(for: ReaderPageImageKey(request: request)).phase else { return nil }
        return image
    }

    private func savePage() {
        guard let image = currentImage else { return show(String(localized: "The page hasn't loaded yet.")) }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        show(String(localized: "Saved to Photos"))
    }

    private func sharePage() {
        guard let image = currentImage else { return show(String(localized: "The page hasn't loaded yet.")) }
        sharedPage = SharedPage(image: image)
    }

    private var savedTitle: SavedTitle? {
        guard let sourceID = ExtensionPluginID.sourceID(viewModel.pluginID) else { return nil }
        return ExtensionLibrary.shared.titles.first { $0.source.id == sourceID && $0.entry.url == viewModel.entry.key }
    }

    /// Nil for a title that isn't in the Library.
    private var coverAction: (() -> Void)? {
        guard savedTitle != nil else { return nil }
        return { setCover() }
    }

    private func setCover() {
        guard let title = savedTitle, let data = currentImage?.jpegData(compressionQuality: 0.9) else {
            return show(String(localized: "The page hasn't loaded yet."))
        }
        ExtensionLibrary.shared.setCustomCover(data, title.source, entryURL: title.entry.url)
        show(String(localized: "Cover changed"))
    }

    private var commentsAction: (() -> Void)? {
        guard let target = readerComments?(viewModel.currentChapter.key) else { return nil }
        return { commentsTarget = target }
    }

    /// Wide pages are handled by mode, before they are drawn.
    private func keepLayout() {
        let rightToLeft = viewModel.defaultViewer == .Rtl || viewModel.defaultViewer == .Default
        switch viewModel.activeViewer {
        case .Rtl, .Default: ReaderImageProcessing.setLayout(.rightToLeft)
        case .Ltr: ReaderImageProcessing.setLayout(.leftToRight)
        case .Vertical, .Webtoon: ReaderImageProcessing.setLayout(rightToLeft ? .stripRightToLeft : .strip)
        }
    }

    /// Says when chapters are missing between the one before and this one.
    private func warnOfGap(from old: Manga.Chapter) {
        let new = viewModel.currentChapter
        let numbers = [old.chapter, new.chapter].compactMap { $0 }.sorted()
        guard numbers.count == 2 else { return }
        let missing = ChapterGaps.between(numbers[0], numbers[1])
        guard missing > 0 else { return }
        show(missing == 1 ? String(localized: "1 chapter is missing here") : String(localized: "\(missing) chapters are missing here"))
    }

    private func show(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if notice == text { notice = nil }
        }
    }

    // MARK: - Reader components

    @ViewBuilder
    private var readComponent: some View {
        if viewModel.isPaged {
            pagedReader
        } else {
            continuousReader
        }
    }

    // MARK: - Paged Reader (RTL/LTR)

    /// Each page view owns its tap: a SwiftUI tap around a page's UIKit zoom view would also
    /// fire for the taps the page already handles, toggling the controls twice.
    private var pagedReader: some View {
        let chapter = viewModel.currentChapter
        let pages = viewModel.pagedPages
        let previous = viewModel.boundaryBefore(chapter)
        let next = viewModel.boundaryAfter(chapter)
        let spreads = showsSpreads
        let count = pages.count
        return MangaPagedReaderView(
            // Another layout is another set of pages: it resets the pager.
            chapterKey: chapter.key + (spreads ? "#spreads" : ""),
            pageCount: spreads ? spreadCount(count) : count,
            hasPrevious: !previous.isEnd,
            hasNext: !next.isEnd,
            index: spreads ? spreadIndex(of: viewModel.pagedIndex, count: count) : viewModel.pagedIndex,
            isRightToLeft: isRightToLeft,
            content: { position in
                // Pages keep a left-to-right layout: the reading direction only orders them, and
                // a right-to-left environment would mirror the page's UIKit zoom view.
                Group {
                    if spreads {
                        spread(position, chapter: chapter, pages: pages, previous: previous, next: next)
                    } else {
                        pagedPosition(position, chapter: chapter, pages: pages, previous: previous, next: next)
                    }
                }
                .environment(\.readerTapZone, handleTap)
            },
            onIndexChange: { viewModel.setPagedIndex(spreads ? pageIndex(ofSpread: $0, count: count) : $0) }
        )
    }

    /// Two pages side by side, in reading order.
    @ViewBuilder
    private func spread(
        _ position: Int,
        chapter: Manga.Chapter,
        pages: [Page],
        previous: ReaderChapterBoundary<Manga.Chapter>,
        next: ReaderChapterBoundary<Manga.Chapter>
    ) -> some View {
        if position < 0 {
            neighborView(previous, isNext: false)
        } else if position >= spreadCount(pages.count) {
            neighborView(next, isNext: true)
        } else {
            let first = position * 2
            let order = [first, first + 1].filter { pages.indices.contains($0) }
            HStack(spacing: 0) {
                ForEach(isRightToLeft ? order.reversed() : order, id: \.self) { index in
                    pagedPosition(index, chapter: chapter, pages: pages, previous: previous, next: next)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    /// A pager position: the previous chapter's loading page (-1) or where reading stops before it, a
    /// page, or the same for the next chapter.
    @ViewBuilder
    private func pagedPosition(
        _ position: Int,
        chapter: Manga.Chapter,
        pages: [Page],
        previous: ReaderChapterBoundary<Manga.Chapter>,
        next: ReaderChapterBoundary<Manga.Chapter>
    ) -> some View {
        if position < 0 {
            neighborView(previous, isNext: false)
        } else if pages.indices.contains(position) {
            pageImage(
                for: pages[position],
                number: position + 1,
                pageID: FlatPage.id(chapterKey: chapter.key, position: position)
            )
        } else {
            neighborView(next, isNext: true)
        }
    }

    @ViewBuilder
    private func neighborView(_ boundary: ReaderChapterBoundary<Manga.Chapter>, isNext: Bool) -> some View {
        if boundary.isHandoff, isHandoffBusy, let chapter = boundary.candidate {
            // The route is preparing it: the pager rests on its loading page, as for a chapter of this reader.
            loadingChapterView(chapter: chapter, isNext: isNext)
        } else if let notice = ReaderBoundaryNotice.pages(for: boundary, isNext: isNext) {
            boundaryNoticeView(notice, chapter: boundary.candidate, isNext: isNext)
        } else if let chapter = boundary.chapter {
            loadingChapterView(chapter: chapter, isNext: isNext)
        }
    }

    // MARK: - Continuous Reader (Vertical/Webtoon)

    /// Handles every tap itself: a SwiftUI tap gesture around a UIKit view would also fire for
    /// taps the pages already handle.
    private var continuousReader: some View {
        GeometryReader { geometry in
            MangaContinuousReaderView(
                viewModel: viewModel,
                onToggleUI: toggleUI,
                onInitialLayout: reportInitialContinuousLayout,
                onImageVisibleLease: reportRendererImageLease,
                autoScrollSpeed: autoScrolls && !showUI ? preferences.autoScrollSpeed : 0,
                tapAction: { point in
                    showUI ? .menu : preferences.tapLayout.action(at: point, isRightToLeft: false)
                }
            )
            .padding(.horizontal, geometry.size.width * preferences.sidePadding)
        }
    }

    /// The continuous renderer applied the destination's first position.
    private func reportInitialContinuousLayout() {
        guard case .staged(let requestID, let visitID) = viewModel.presentationMode else { return }
        onPresentationReady(requestID, visitID)
    }

    // MARK: - Shared views

    private func boundaryNoticeView(_ notice: ReaderBoundaryNotice, chapter: Manga.Chapter?, isNext: Bool) -> some View {
        VStack(spacing: 16) {
            Image(systemName: notice.systemImage)
                .font(.system(size: 40))
                .foregroundColor(.white)
                .accessibilityHidden(true)
            Text(notice.text)
                .foregroundColor(.white)
                .font(.headline)
                .multilineTextAlignment(.center)
            if let chapter {
                Text(ReaderChapterTitle.text(title: chapter.title, number: chapter.chapterNumber))
                    .foregroundColor(.gray)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 400, maxHeight: .infinity, alignment: .center)
        .padding(40)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(notice.requestsGroupConsent || notice.requestsHandoff ? .isButton : [])
        .contentShape(Rectangle())
        .onTapGesture {
            if notice.requestsHandoff {
                // The tap on the notice the pager rests on is the paged edge itself, and a deliberate tap
                // asks again after a cancelled or failed attempt, which the latch would otherwise swallow.
                viewModel.releaseHandoffLatch()
                viewModel.requestHandoff(
                    direction: isNext ? .next : .previous,
                    position: isNext ? .start : .end,
                    trigger: .pagedEdge,
                    atLoadedEdge: false
                )
            } else if notice.requestsGroupConsent {
                viewModel.requestGroupSwitch(isNext ? .next : .previous, opensAtEnd: !isNext)
            } else {
                toggleUI()
            }
        }
    }

    private func loadingChapterView(chapter: Manga.Chapter, isNext: Bool) -> some View {
        VStack(spacing: 16) {
            ProgressView().tint(.white)
            Text(isNext ? "Loading Next Chapter..." : "Loading Previous Chapter...")
                .foregroundColor(.white)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(ReaderChapterTitle.text(title: chapter.title, number: chapter.chapterNumber))
                .foregroundColor(.gray)
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, minHeight: 400, maxHeight: .infinity, alignment: .center)
        .padding(40)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggleUI)
    }

    /// `number` is the page's place in its chapter, read out for image pages; text pages read
    /// their own text.
    @ViewBuilder
    private func pageImage(for page: Page, number: Int, pageID: String) -> some View {
        switch page.content {
        case .url(let urlString):
            MangaImage(
                urlStr: urlString,
                headers: page.headers,
                session: viewModel.imageSession,
                pageID: pageID,
                interaction: .pagedZoom(onTap: toggleUI),
                imageLabel: String(localized: "Page \(number)", comment: "Accessibility label of a manga page; number is its position in the chapter"),
                onVisibleLeaseAcquired: { key in reportInitialImage(key, position: number - 1) }
            )
        case .text(let text):
            Text(text)
                .foregroundColor(.white)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggleUI)
                .onAppear { reportInitialLayout(position: number - 1) }
        }
    }

    /// A destination built behind the visible reader reports that its first page is on screen.
    private func reportInitialLayout(position: Int) {
        guard case .staged(let requestID, let visitID) = viewModel.presentationMode,
              position == viewModel.pagedIndex else { return }
        onPresentationReady(requestID, visitID)
    }

    /// The first image holds a lease of this renderer now, which is when the route's own lease can go.
    private func reportInitialImage(_ key: ReaderPageImageKey, position: Int) {
        reportRendererImageLease(key)
        reportInitialLayout(position: position)
    }

    /// This renderer holds a visible lease on the image `key`; if it is the first image the route proved, the
    /// route's own lease can go once that image is ready.
    private func reportRendererImageLease(_ key: ReaderPageImageKey) {
        guard let requestID = viewModel.arrivalRequestID, key == viewModel.preparedImageKey else { return }
        onInitialImageVisibleLeaseAcquired(requestID, viewModel.routeVisitID)
    }

    private func toggleUI() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showUI.toggle()
        }
    }
}
// MARK: - Reader Settings

struct ReaderSettingsView: View {
    @Binding var viewer: Manga.Viewer
    let defaultViewer: Manga.Viewer
    @Binding var preloadCount: Int
    @Binding var mobileDataPreloadCount: Int
    @Binding var askBeforeSwitchingGroups: Bool

    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Reading Mode")) {
                    Picker("Mode", selection: $viewer) {
                        ForEach(Self.modes, id: \.self) { mode in
                            Text(Self.modeName(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                }

                ReaderDisplaySections()

                Section(
                    header: Text("Preloading"),
                    footer: Text(
                        "Pages to load ahead of the one you're reading. More pages use more data and memory, and turn without waiting. Mobile data covers cellular and personal hotspots; Low Data Mode always stops preloading.",
                        comment: "Reader settings footer under the two page preload pickers"
                    )
                ) {
                    Picker("Preload Images", selection: $preloadCount) {
                        ForEach(ImagePreloadCountPreference.allCases, id: \.self) { option in
                            Text(option.localizedTitle)
                                .tag(option.rawValue)
                        }
                    }
                    Picker(selection: $mobileDataPreloadCount) {
                        ForEach(ImagePreloadCountPreference.allCases, id: \.self) { option in
                            Text(option.localizedTitle)
                                .tag(option.rawValue)
                        }
                    } label: {
                        Text("On Mobile Data", comment: "Reader setting: pages preloaded ahead on cellular data or a hotspot")
                    }
                }

                Section {
                    Toggle(isOn: $askBeforeSwitchingGroups) {
                        Text("Ask before switching groups",
                             comment: "Reader setting, off by default: require confirmation before Next, Previous or Resume opens another translation group's upload")
                    }
                }

                Section(footer: Text(automaticModeDescription)) {}
            }
            .navigationTitle("Reader Settings")
            .navigationBarItems(
                trailing: Button("Done") { dismiss() }
            )
        }
    }

    /// What Automatic means for this series.
    private var automaticModeDescription: String {
        String(localized: "Automatic reads this series as \(Self.modeName(defaultViewer)). Change the default in Settings, under Reading and Watching.")
    }

    static let modes: [Manga.Viewer] = [.Default, .Rtl, .Ltr, .Vertical, .Webtoon]

    static func modeName(_ mode: Manga.Viewer) -> String {
        switch mode {
        case .Default: return String(localized: "Automatic", comment: "Reading mode: follow the series' default direction")
        case .Rtl: return String(localized: "Right to Left", comment: "Reading mode")
        case .Ltr: return String(localized: "Left to Right", comment: "Reading mode")
        case .Vertical: return String(localized: "Vertical", comment: "Reading mode")
        case .Webtoon: return String(localized: "Webtoon", comment: "Reading mode")
        }
    }
}

// MARK: - Reader HUD Components

private struct ReaderHeaderView: View {
    let title: String
    let chapterTitle: String
    let onDismiss: () -> Void
    let onSavePage: () -> Void
    let onSharePage: () -> Void
    /// Nil for a title that isn't in the Library.
    let onSetCover: (() -> Void)?
    /// Nil where there are no comments.
    let onComments: (() -> Void)?
    /// Nil in the paged modes.
    let autoScrolls: Binding<Bool>?

    var body: some View {
        // The app's top bar: back on the left, the chapter over the series, then the actions in one pill.
        HStack(spacing: 12) {
            ReaderBackButton(action: onDismiss)
            ReaderHeaderTitles(chapterTitle: chapterTitle, title: title)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                if let onComments {
                    Button(action: onComments) {
                        Image(systemName: "text.bubble")
                            .font(.body.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Comments")
                }
                Menu {
                    if let autoScrolls {
                        Toggle(isOn: autoScrolls) { Label("Auto-Scroll", systemImage: "arrow.down.to.line.compact") }
                        Divider()
                    }
                    Button(action: onSavePage) { Label("Save Page", systemImage: "square.and.arrow.down") }
                    Button(action: onSharePage) { Label("Share Page", systemImage: "square.and.arrow.up") }
                    if let onSetCover {
                        Button(action: onSetCover) { Label("Use as Cover", systemImage: "photo") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.bold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Page Options")
            }
            .foregroundColor(.white)
            .padding(.horizontal, 2)
            .nobuGlass(in: Capsule(), interactive: false)
            .environment(\.colorScheme, .dark)
        }
        .padding(.horizontal)
        // The header's container already keeps clear of the top safe area.
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(
            LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }
}

/// The round back button at the left of the reader's top bars.
struct ReaderBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.body.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .nobuGlass(in: Circle(), interactive: false)
                .contentShape(Circle())
                .environment(\.colorScheme, .dark)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close Reader")
    }
}

/// The chapter in bold over the series' title, as the reader's top bars show them.
struct ReaderHeaderTitles: View {
    let chapterTitle: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(chapterTitle)
                .font(.headline)
                .foregroundColor(.white)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(.white.opacity(0.75))
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.4), radius: 2)
    }
}

/// The footer's page slider: drag to a page and let go to open it. Right to left reading puts the
/// first page on the right.
private struct ReaderPageSlider: View {
    let index: Int
    let total: Int
    let isRightToLeft: Bool
    let onChange: (Int) -> Void

    /// The page under the thumb while dragging; `nil` follows the reader.
    @State private var dragged: Double?

    private var shown: Int { dragged.map { Int($0.rounded()) } ?? index }

    var body: some View {
        HStack(spacing: 10) {
            Slider(
                value: Binding(
                    get: { dragged ?? Double(index) },
                    set: { dragged = $0 }
                ),
                in: 0...Double(max(total - 1, 1)),
                step: 1
            ) { editing in
                if !editing, let dragged {
                    onChange(Int(dragged.rounded()))
                    self.dragged = nil
                }
            }
            .tint(.white)
            .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
            .accessibilityLabel(Text("Page"))
            .accessibilityValue(Text("\(shown + 1) of \(total)"))

            Text("\(shown + 1) / \(total)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundColor(.white)
                .frame(minWidth: 64, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
    }
}

private struct ReaderFooterView: View {
    let displayIndex: Int
    let displayTotal: Int
    let hasPrev: Bool
    let hasNext: Bool
    @Binding var overrideViewer: Manga.Viewer
    let safeAreaBottom: CGFloat
    let isRightToLeft: Bool

    let onPrevChapter: () -> Void
    let onNextChapter: () -> Void
    let onPrevPage: () -> Void
    let onNextPage: () -> Void
    /// Pages turn with a slider instead of the arrows (Reader Settings).
    let usesPageSlider: Bool
    let onGoToPage: (Int) -> Void
    let onSettings: () -> Void

    private var canGoBack: Bool { displayIndex > 0 }
    private var canGoForward: Bool { displayIndex < displayTotal - 1 }

    var body: some View {
        // A card: chapters and pages on top, the reading mode and settings under them.
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                chapterButton(
                    systemName: "backward.end.fill",
                    label: isRightToLeft ? String(localized: "Next Chapter") : String(localized: "Previous Chapter"),
                    isAvailable: isRightToLeft ? hasNext : hasPrev,
                    action: isRightToLeft ? onNextChapter : onPrevChapter
                )
                if usesPageSlider, displayTotal > 1 {
                    ReaderPageSlider(
                        index: displayIndex,
                        total: displayTotal,
                        isRightToLeft: isRightToLeft,
                        onChange: onGoToPage
                    )
                } else {
                    Spacer(minLength: 0)
                    pageButton(
                        systemName: "chevron.left",
                        label: isRightToLeft ? String(localized: "Next Page") : String(localized: "Previous Page"),
                        isEnabled: isRightToLeft ? canGoForward : canGoBack,
                        action: isRightToLeft ? onNextPage : onPrevPage
                    )
                    Text("\(displayTotal == 0 ? 0 : displayIndex + 1) / \(displayTotal)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(minWidth: 72, alignment: .center)
                        .accessibilityLabel(
                            "Page \(displayTotal == 0 ? 0 : displayIndex + 1) of \(displayTotal)"
                        )
                    pageButton(
                        systemName: "chevron.right",
                        label: isRightToLeft ? String(localized: "Previous Page") : String(localized: "Next Page"),
                        isEnabled: isRightToLeft ? canGoBack : canGoForward,
                        action: isRightToLeft ? onPrevPage : onNextPage
                    )
                    Spacer(minLength: 0)
                }
                chapterButton(
                    systemName: "forward.end.fill",
                    label: isRightToLeft ? String(localized: "Previous Chapter") : String(localized: "Next Chapter"),
                    isAvailable: isRightToLeft ? hasPrev : hasNext,
                    action: isRightToLeft ? onPrevChapter : onNextChapter
                )
            }

            HStack(spacing: 6) {
                Menu {
                    Picker("Reading Mode", selection: $overrideViewer) {
                        ForEach(ReaderSettingsView.modes, id: \.self) { mode in
                            Text(ReaderSettingsView.modeName(mode)).tag(mode)
                        }
                    }
                } label: {
                    toolLabel(ReaderSettingsView.modeName(overrideViewer), systemImage: "book")
                }
                .accessibilityLabel("Reading Mode")

                Button(action: onSettings) {
                    toolLabel(String(localized: "Settings"), systemImage: "gearshape")
                }
                .accessibilityLabel("Reader Settings")
            }
        }
        .padding(12)
        .background(Color(white: 0.11).opacity(0.94), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.08)))
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 12)
        .padding(.bottom, safeAreaBottom)
    }

    private func toolLabel(_ title: String, systemImage: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundColor(Color(white: 0.82))
        .frame(maxWidth: .infinity, minHeight: 46)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func chapterButton(
        systemName: String,
        label: String,
        isAvailable: Bool,
        action: @escaping () -> Void
    ) -> some View {
        if isAvailable {
            Button(action: action) {
                Image(systemName: systemName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .nobuGlass(in: Circle(), interactive: false)
                    .contentShape(Circle())
            }
            .accessibilityLabel(label)
        } else {
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }

    private func pageButton(
        systemName: String,
        label: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3.weight(.bold))
                .foregroundColor(isEnabled ? .white : .white.opacity(0.3))
        }
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}
