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

private struct MainTabContentView: View {
    let appScope: AppScope
    @ObservedObject var router: AppRouter
    @ObservedObject var messageCenter: AppMessageCenter
    @State private var extensionStore = ExtensionStore.shared
    @State private var updates = ExtensionUpdates.shared
    @State private var appUpdates = AppUpdateCheck.shared
    @Environment(\.openURL) private var openURL
    /// Tabs the person can hide (Settings > Appearance). Library, Browse and Settings always show.
    @AppStorage(AppTabVisibility.globalKey) private var showsGlobal = true
    @AppStorage(AppTabVisibility.historyKey) private var showsHistory = true

    var body: some View {
        ZStack {
            TabView(selection: $router.selectedTab) {
                // Titles saved with the heart.
                ExtensionLibraryView(readerFactory: appScope.viewFactory.mediaDetailViewFactory?.readerViewFactory)
                    .tabItem {
                        Label("Library", systemImage: "books.vertical.fill")
                    }
                    .tag(AppRootTab.library)

                // Browse is the installed extensions, read and watched in the app's own reader and player.
                ExtensionsView(readerFactory: appScope.viewFactory.mediaDetailViewFactory?.readerViewFactory)
                    .tabItem {
                        Label("Browse", systemImage: "puzzlepiece.extension")
                    }
                    .badge(extensionStore.availableUpdates.count)
                    .tag(AppRootTab.browse)

                // A hidden tab still opens when something sends the person there.
                if showsGlobal || router.selectedTab == .discover {
                    appScope.viewFactory.makeDiscoverView()
                        .tabItem {
                            Label("Global", systemImage: "globe")
                        }
                        .tag(AppRootTab.discover)
                }

                // What was read and watched last, ready to resume.
                if showsHistory || router.selectedTab == .search {
                    ExtensionHistoryView(readerFactory: appScope.viewFactory.mediaDetailViewFactory?.readerViewFactory)
                        .tabItem {
                            Label("History", systemImage: "clock.arrow.circlepath")
                        }
                        .badge(updates.newCount)
                        .tag(AppRootTab.search)
                }

                appScope.viewFactory.makeSettingsView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .badge(appUpdates.available == nil ? 0 : 1)
                    .tag(AppRootTab.settings)
            }
            .minimizingTabBarOnScroll()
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
                Text("Nobuyomi \(release.version) is out. Update it from the source in the app you installed it with, such as LiveContainer, AltStore or SideStore. You can turn these notices off in Settings.")
            }

            VStack {
                Spacer()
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
