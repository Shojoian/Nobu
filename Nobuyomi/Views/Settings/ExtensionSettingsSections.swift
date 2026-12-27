import SwiftUI

/// Settings > Downloads: downloading and deleting by itself, and the space downloads take.
struct DownloadsSettingsView: View {
    @State private var preferences = DownloadPreferences.shared
    @AppStorage(DownloadActivity.enabledKey) private var showsLiveActivity = true
    @AppStorage(DownloadActivity.problemKey) private var liveActivityProblem: String?

    var body: some View {
        Form {
            Section {
                Toggle("Download New Chapters", isOn: $preferences.downloadsNew)
            } footer: {
                Text("New chapters and episodes of titles in your Library are downloaded when a check finds them. A title's own menu can turn this on or off for it alone.")
            }
            Section {
                Picker("Download Ahead While Reading", selection: $preferences.downloadAhead) {
                    Text("Off").tag(0)
                    ForEach([1, 2, 3, 5, 10], id: \.self) { Text("Next \($0)").tag($0) }
                }
            } footer: {
                Text("Finishing a chapter of a title in your Library downloads the next unread ones.")
            }
            Section {
                Stepper(value: $preferences.parallel, in: 1...4) {
                    LabeledContent("Downloads at Once", value: "\(preferences.parallel)")
                }
            } footer: {
                Text("Videos go on downloading while Kura is closed. Manga pages need it open, or just closed.")
            }
            Section {
                Toggle("Show on Lock Screen", isOn: $showsLiveActivity)
                    .onChange(of: showsLiveActivity) { DownloadActivity.shared.refresh() }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Download progress shows on the Lock Screen and in the Dynamic Island while chapters and episodes download.")
                    if showsLiveActivity, let liveActivityProblem {
                        Text(liveActivityProblem)
                            .foregroundStyle(.orange)
                    }
                }
            }
            Section {
                Toggle("Delete After Reading", isOn: $preferences.deletesAfterReading)
                if preferences.deletesAfterReading {
                    Toggle("Also Delete Bookmarked", isOn: $preferences.deletesBookmarked)
                }
            } footer: {
                Text("A finished chapter's or episode's download is deleted when you close the reader or player.")
            }
            ExtensionDownloadsStorageSection()
        }
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The space downloads take, and deleting them all.
struct ExtensionDownloadsStorageSection: View {
    @State private var downloads = ExtensionDownloads.shared
    @State private var confirming = false

    var body: some View {
        Section {
            LabeledContent(
                "Downloaded",
                value: ByteCountFormatter.string(fromByteCount: downloads.totalBytes, countStyle: .file)
            )
            Button("Delete All Downloads", role: .destructive) { confirming = true }
                .disabled(downloads.completed.isEmpty && downloads.queue.isEmpty)
        } header: {
            Text("Downloads")
        }
        .confirmationDialog("Delete every download?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete All Downloads", role: .destructive) { downloads.deleteEverything() }
        } message: {
            Text("Every downloaded chapter and episode is deleted and the queue is emptied.")
        }
    }
}

/// The client IDs trackers sign in with, which each person registers for free.
struct TrackerClientIDsSection: View {
    var body: some View {
        Section {
            ForEach(AppCredentials.Service.allCases, id: \.self) { ClientIDRow(service: $0) }
        } header: {
            Text("Client IDs")
        } footer: {
            Text("Trackers only let registered apps sign in. Kura has none of its own: tap a name, register an app there with the redirect address shown, and paste its client ID here. Then close and reopen Kura.")
        }
    }
}

private struct ClientIDRow: View {
    let service: AppCredentials.Service
    @State private var clientID = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let page = service.page {
                    Link(service.name, destination: page)
                } else {
                    Text(service.name)
                }
                Spacer()
                TextField("Client ID", text: $clientID)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: clientID) { newValue in
                        UserDefaults.standard.set(newValue, forKey: service.defaultsKey)
                    }
            }
            if let redirect = service.redirect {
                Text(redirect)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .onAppear { clientID = service.clientID }
    }
}

/// App lock and the screen cover in the app switcher.
struct AppLockSection: View {
    @State private var lock = AppLock.shared

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { lock.isEnabled },
                set: { newValue in Task { await lock.setEnabled(newValue) } }
            )) {
                Label("Require Face ID or Passcode", systemImage: "lock")
            }
            if lock.isEnabled {
                Picker("Lock", selection: $lock.delay) {
                    Text("Right Away").tag(0)
                    Text("After 1 Minute").tag(60)
                    Text("After 5 Minutes").tag(300)
                    Text("After 15 Minutes").tag(900)
                }
            }
            Toggle(isOn: $lock.hidesInSwitcher) {
                Label("Hide in App Switcher", systemImage: "rectangle.on.rectangle.slash")
            }
            if let failure = lock.failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("App Lock")
        }
    }
}
