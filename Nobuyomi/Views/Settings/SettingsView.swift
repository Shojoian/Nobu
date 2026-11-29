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

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("General")) {
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .appearance)) {
                        Label("Appearance", systemImage: "paintpalette")
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .library)) {
                        Label("Library", systemImage: "books.vertical")
                    }
                    NavigationLink(destination: ReadingAndWatchingSettingsView()) {
                        Label("Reading and Watching", systemImage: "book.and.wrench")
                    }
                    Button {
                        showingLanguages = true
                    } label: {
                        Label("Languages and Subtitles", systemImage: "character.bubble")
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .privacy)) {
                        Label("Privacy", systemImage: "hand.raised")
                    }
                }

                Section(header: Text("Data")) {
                    NavigationLink(destination: DownloadsSettingsView()) {
                        Label("Downloads", systemImage: "arrow.down.circle")
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .storage)) {
                        Label("Storage", systemImage: "internaldrive")
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .network)) {
                        Label("Network", systemImage: "wifi")
                    }
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .trackers)) {
                        Label("Trackers", systemImage: "arrow.triangle.2.circlepath")
                    }
                    NavigationLink(destination: ExtensionBackupView(
                        olderBackups: AnyView(viewFactory.makeSettingsDestination(for: .backup))
                    )) {
                        Label("Backup & Restore", systemImage: "externaldrive.badge.timemachine")
                    }
                }

                Section(header: Text("Developer")) {
                    NavigationLink(destination: viewFactory.makeSettingsDestination(for: .debugLogs)) {
                        Label("Debug Logs", systemImage: "ladybug")
                    }
                }

                Section(header: Text("Community")) {
                    Link(destination: CommunityLink.newGitHubIssue) {
                        Label("Get Help or Report a Bug", systemImage: "questionmark.circle")
                    }
                }

                Section(header: Text("About")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(verbatim: "\(AppVersion.marketing) (\(AppVersion.build))")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingLanguages) {
                LanguageFilterView()
            }
        }
        .navigationViewStyle(.stack)
    }
}
