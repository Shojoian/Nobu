import SwiftUI

struct MainTabView: View {
    let appScope: AppScope

    var body: some View {
        MainTabContentView(
            appScope: appScope,
            router: appScope.router,
            messageCenter: appScope.messageCenter
        )
        .environment(\.sourceCoverRequests, appScope.viewFactory.sourceCoverRequests)
    }
}

/// The app's tabs: Library, Updates, Browse, History and More, with Global between Browse and History
/// on iPad. On iOS 18 and later they become a sidebar on iPad; on iOS 26 the tab bar is Liquid Glass.
private struct MainTabContentView: View {
    let appScope: AppScope
    @ObservedObject var router: AppRouter
    @ObservedObject var messageCenter: AppMessageCenter
    @State private var extensionStore = ExtensionStore.shared
    @State private var updates = ExtensionUpdates.shared
    @State private var appUpdates = AppUpdateCheck.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Tabs the person can hide (Settings > Appearance). Library, Updates, Browse and More always show.
    @AppStorage(AppTabVisibility.globalKey) private var showsGlobal = true
    @AppStorage(AppTabVisibility.historyKey) private var showsHistory = true
    /// Global opened over the tabs, where it has no tab of its own.
    @State private var showingGlobal = false
    /// The last tab that was not Global, to go back to when Global opens over the tabs.
    @State private var lastTab: AppRootTab = .library

    /// Global has its own tab on a full-width iPad. On iPhone, and on iPad in a narrow Split View, it
    /// opens from Browse instead, so the tab bar keeps five tabs.
    private var globalHasTab: Bool { UIDevice.current.userInterfaceIdiom == .pad && sizeClass == .regular }

    private var showsGlobalTab: Bool {
        globalHasTab && (showsGlobal || router.selectedTab == .discover)
    }

    // A hidden tab still opens when something sends the person there.
    private var showsHistoryTab: Bool { showsHistory || router.selectedTab == .search }

    private var readerFactory: MediaDetailReaderViewFactory? {
        appScope.viewFactory.mediaDetailViewFactory?.readerViewFactory
    }

    var body: some View {
        ZStack {
            tabs
                .alert(
                    Text("A New Version Is Out"),
                    isPresented: Binding(
                        get: { appUpdates.unannounced != nil },
                        set: { if !$0 { appUpdates.markAnnounced() } }
                    ),
                    presenting: appUpdates.unannounced
                ) { release in
                    Button("See It on GitHub") {
                        openURL(release.page)
                    }
                    Button("OK", role: .cancel) {}
                } message: { release in
                    Text("Kura \(release.version) is out. Update it from the source in the app you installed it with, such as LiveContainer, AltStore or SideStore. You can turn these notices off in More.")
                }
                .sheet(isPresented: $showingGlobal) {
                    globalScreen
                        .presentationDragIndicator(.visible)
                }
                .onChange(of: router.selectedTab) { _, tab in
                    route(to: tab)
                }
                .onChange(of: globalHasTab) { _, _ in
                    route(to: router.selectedTab)
                }
                // A Library title picked in Spotlight opens in the Library.
                .onChange(of: LibrarySpotlight.shared.pendingTitleID) { _, id in
                    if id != nil { router.selectedTab = .library }
                }
                // A quick action from the Home Screen icon opens its tab.
                .onChange(of: QuickActions.shared.pending) { _, tab in openQuickAction(tab) }
                .onAppear { openQuickAction(QuickActions.shared.pending) }

            VStack {
                Spacer()
                LibraryUndoBanner()
                    .animation(.default, value: ExtensionLibrary.shared.recentlyRemoved?.id)
                SnackBarOverlay(
                    messageCenter: messageCenter,
                    categoryHistoryViewFactory: appScope.viewFactory.categoryHistoryViewFactory
                )
            }

            #if DEBUG
            if UITestLaunchConfiguration.current.repositoryDeepLinkEnabled {
                VStack {
                    Button("Redeliver Repository Deep Link") {
                        UITestLaunchFixtureCoordinator.shared
                            .redeliverRepositoryDeepLink(using: router)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("redeliver-repository-deep-link")
                    Spacer()
                }
                .padding(.top, 8)
            }
            #endif
        }
    }

    private func openQuickAction(_ tab: AppRootTab?) {
        guard let tab else { return }
        QuickActions.shared.pending = nil
        router.selectedTab = tab
    }

    /// Opens Global over the tabs when something sends the person there and it has no tab.
    private func route(to tab: AppRootTab) {
        if tab == .discover, !globalHasTab {
            showingGlobal = true
            router.selectedTab = lastTab
        } else if tab != .discover {
            lastTab = tab
        }
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $router.selectedTab) {
                Tab("Library", systemImage: "books.vertical.fill", value: AppRootTab.library) {
                    libraryScreen
                }
                Tab("Updates", systemImage: "bell", value: AppRootTab.updates) {
                    updatesScreen
                }
                .badge(updates.newCount)
                Tab("Browse", systemImage: "safari", value: AppRootTab.browse) {
                    browseScreen
                }
                .badge(extensionStore.availableUpdates.count)
                if showsGlobalTab {
                    Tab("Global", systemImage: "globe", value: AppRootTab.discover) {
                        globalScreen
                    }
                }
                if showsHistoryTab {
                    Tab("History", systemImage: "clock.arrow.circlepath", value: AppRootTab.search) {
                        historyScreen
                    }
                }
                Tab("More", systemImage: "ellipsis.circle", value: AppRootTab.settings) {
                    moreScreen
                }
                .badge(appUpdates.available == nil ? 0 : 1)
            }
            .tabViewStyle(.sidebarAdaptable)
            .minimizingTabBarOnScroll()
        } else {
            TabView(selection: $router.selectedTab) {
                libraryScreen
                    .tabItem { Label("Library", systemImage: "books.vertical.fill") }
                    .tag(AppRootTab.library)
                updatesScreen
                    .tabItem { Label("Updates", systemImage: "bell") }
                    .badge(updates.newCount)
                    .tag(AppRootTab.updates)
                browseScreen
                    .tabItem { Label("Browse", systemImage: "safari") }
                    .badge(extensionStore.availableUpdates.count)
                    .tag(AppRootTab.browse)
                if showsGlobalTab {
                    globalScreen
                        .tabItem { Label("Global", systemImage: "globe") }
                        .tag(AppRootTab.discover)
                }
                if showsHistoryTab {
                    historyScreen
                        .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                        .tag(AppRootTab.search)
                }
                moreScreen
                    .tabItem { Label("More", systemImage: "ellipsis.circle") }
                    .badge(appUpdates.available == nil ? 0 : 1)
                    .tag(AppRootTab.settings)
            }
        }
    }

    // MARK: - Screens

    /// Titles saved with the heart.
    private var libraryScreen: some View {
        ExtensionLibraryView(readerFactory: readerFactory)
    }

    /// New chapters and episodes of the titles in the Library.
    private var updatesScreen: some View {
        ExtensionHistoryView(readerFactory: readerFactory, fixedPage: .updates)
    }

    /// The installed extensions, read and watched in the app's own reader and player.
    private var browseScreen: some View {
        ExtensionsView(readerFactory: readerFactory, openGlobal: openGlobal)
    }

    /// Browse's Global button, where Global has no tab and the person hasn't hidden it.
    private var openGlobal: (() -> Void)? {
        guard !globalHasTab, showsGlobal else { return nil }
        return { showingGlobal = true }
    }

    /// Trending and seasonal titles across every source.
    private var globalScreen: some View {
        appScope.viewFactory.makeDiscoverView()
    }

    /// What was read and watched last, ready to resume.
    private var historyScreen: some View {
        ExtensionHistoryView(readerFactory: readerFactory, fixedPage: .history)
    }

    /// Downloads, settings, backups and the app's version.
    private var moreScreen: some View {
        appScope.viewFactory.makeSettingsView()
    }
}

/// The keys of the tabs the person can hide.
enum AppTabVisibility {
    static let globalKey = "nobu_tab_global"
    static let historyKey = "nobu_tab_history"
}

private extension View {
    /// On iOS 26 the tab bar shrinks while content scrolls down, leaving more room for covers.
    @ViewBuilder
    func minimizingTabBarOnScroll() -> some View {
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        Text("MainTabView requires a prepared runtime")
    }
}
