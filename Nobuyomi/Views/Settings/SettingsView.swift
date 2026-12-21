import SwiftUI

enum SettingsDestination: CaseIterable {
    case appearance
    case library
    case privacy
    case trackers
    case backup
    case storage
    case network
    case debugLogs
}

private enum CommunityLink {
    static let newGitHubIssue = URL(string: "https://github.com/Shojoian/Nobu/issues/new")!
}

struct SettingsView: View {
    let viewFactory: AppViewFactory
    @State private var showingLanguages = false
    @State private var showingRepos = false

    var body: some View {
        NavigationView {
            List {
                Section {
                    NobuTabHeader(Text("More"))
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)

                Section {
                    NavigationLink(destination: StatisticsView()) {
                        NobuSettingsLabel(title: "Statistics", systemImage: "chart.bar.fill", color: .purple)
                    }
                    Button {
                        showingRepos = true
                    } label: {
                        NobuSettingsLabel(title: "Extension Repositories", systemImage: "puzzlepiece.extension.fill", color: .orange)
                    }
                }

                Section(header: Text("General")) {
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .appearance)) {
                        NobuSettingsLabel(title: "Appearance", systemImage: "paintbrush.fill", color: .blue)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .library)) {
                        NobuSettingsLabel(title: "Library", systemImage: "books.vertical.fill", color: .orange)
                    }
                    NavigationLink(destination: ReadingAndWatchingSettingsView()) {
                        NobuSettingsLabel(title: "Reading and Watching", systemImage: "book.fill", color: .green)
                    }
                    Button {
                        showingLanguages = true
                    } label: {
                        NobuSettingsLabel(title: "Languages and Subtitles", systemImage: "character.bubble.fill", color: .teal)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .privacy)) {
                        NobuSettingsLabel(title: "Privacy", systemImage: "hand.raised.fill", color: .indigo)
                    }
                }

                Section(header: Text("Data")) {
                    NavigationLink(destination: DownloadsSettingsView()) {
                        NobuSettingsLabel(title: "Downloads", systemImage: "arrow.down.to.line", color: .green)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .storage)) {
                        NobuSettingsLabel(title: "Storage", systemImage: "internaldrive.fill", color: .gray)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .network)) {
                        NobuSettingsLabel(title: "Network", systemImage: "wifi", color: .blue)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .trackers)) {
                        NobuSettingsLabel(title: "Trackers", systemImage: "chart.line.uptrend.xyaxis", color: .pink)
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .backup)) {
                        NobuSettingsLabel(title: "Backup & Restore", systemImage: "archivebox.fill", color: .cyan)
                    }
                    NavigationLink(destination: SyncSettingsView()) {
                        NobuSettingsLabel(title: "Sync Between Devices", systemImage: "arrow.triangle.2.circlepath.icloud", color: .indigo)
                    }
                }

                Section(header: Text("Developer")) {
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .debugLogs)) {
                        NobuSettingsLabel(title: "Debug Logs", systemImage: "ladybug.fill", color: .red)
                    }
                }

                Section(header: Text("Community")) {
                    Link(destination: CommunityLink.newGitHubIssue) {
                        NobuSettingsLabel(title: "Get Help or Report a Bug", systemImage: "questionmark.bubble.fill", color: .purple)
                    }
                }

                Section(header: Text("About")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(verbatim: "\(AppVersion.marketing) (\(AppVersion.build))")
                            .foregroundStyle(.secondary)
                    }
                    AppUpdateRows()
                }
            }
            .listSectionSpacing(.compact)
            .nobuTabRoot(Text("More"))
            .sheet(isPresented: $showingLanguages) {
                LanguageFilterView()
            }
            .sheet(isPresented: $showingRepos) {
                ExtensionReposView()
            }
        }
        .navigationViewStyle(.stack)
    }
}
