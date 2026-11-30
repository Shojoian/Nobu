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

                appScope.viewFactory.makeDiscoverView()
                    .tabItem {
                        Label("Global", systemImage: "globe")
                    }
                    .tag(AppRootTab.discover)

                // What was read and watched last, ready to resume.
                ExtensionHistoryView(readerFactory: appScope.viewFactory.mediaDetailViewFactory?.readerViewFactory)
                    .tabItem {
                        Label("History", systemImage: "clock.arrow.circlepath")
                    }
                    .badge(updates.newCount)
                    .tag(AppRootTab.search)

                appScope.viewFactory.makeSettingsView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .badge(appUpdates.available == nil ? 0 : 1)
                    .tag(AppRootTab.settings)
            }
            .minimizingTabBarOnScroll()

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
