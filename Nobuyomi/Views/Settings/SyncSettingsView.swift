import SwiftUI
import UniformTypeIdentifiers

/// Sync between devices: where the shared file is kept, and syncing now.
struct SyncSettingsView: View {
    @State private var sync = LibrarySync.shared
    @State private var pickingFolder = false
    @State private var password = ""
    @State private var folderError: String?

    var body: some View {
        Form {
            Section {
                Picker("Sync With", selection: $sync.place) {
                    Text("Off").tag(SyncPlace.off)
                    Text("A Folder in Files").tag(SyncPlace.folder)
                    Text("WebDAV").tag(SyncPlace.webDAV)
                }
            } footer: {
                Text("Keeps your Library, categories, read marks, history and bookmarks the same on each device that syncs with the same place. Settings stay each device's own.")
            }

            switch sync.place {
            case .off:
                EmptyView()
            case .folder:
                Section {
                    Button {
                        pickingFolder = true
                    } label: {
                        LabeledContent("Folder", value: sync.folderName ?? String(localized: "Choose…"))
                    }
                } footer: {
                    Text("Pick the same folder on each device, such as one in iCloud Drive. Kura keeps one file there, Kura Sync.json.")
                }
            case .webDAV:
                Section {
                    TextField("Folder Address", text: $sync.webDAVAddress, prompt: Text(verbatim: "https://"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("User Name", text: $sync.webDAVUser)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(sync.hasWebDAVPassword ? "Password (saved)" : "Password", text: $password)
                        .onSubmit(savePassword)
                    Button("Save Password", action: savePassword)
                        .disabled(password.isEmpty)
                } footer: {
                    Text("The address of a folder on your WebDAV server. The password is kept in this device's Keychain.")
                }
            }

            if sync.place != .off {
                Section {
                    Toggle("Sync When Kura Opens", isOn: $sync.syncsOnOpen)
                    Button {
                        Task { await sync.sync() }
                    } label: {
                        HStack {
                            Text("Sync Now")
                            Spacer()
                            if sync.isSyncing { ProgressView() }
                        }
                    }
                    .disabled(!sync.isReady || sync.isSyncing)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let error = sync.lastError {
                            Text(error).foregroundStyle(.red)
                        } else if let last = sync.lastSync {
                            Text("Last synced \(last.formatted(.relative(presentation: .named))).")
                        }
                        Text("When a title changed on two devices between syncs, each keeps its own change. A title removed on one device leaves the others.")
                    }
                }
            }
        }
        .navigationTitle("Sync Between Devices")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { result in
            do {
                try sync.setFolder(try result.get())
            } catch {
                folderError = error.localizedDescription
            }
        }
        .alert("Couldn't use that folder", isPresented: Binding(get: { folderError != nil }, set: { if !$0 { folderError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(folderError ?? "")
        }
    }

    private func savePassword() {
        guard !password.isEmpty else { return }
        sync.setWebDAVPassword(password)
        password = ""
    }
}
