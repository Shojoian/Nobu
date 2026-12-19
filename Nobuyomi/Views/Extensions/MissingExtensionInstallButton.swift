import SwiftUI

/// Offers to install the extension a saved title needs when it isn't installed, as after a restore
/// on another device, instead of leaving only an error on the title's page.
struct MissingExtensionInstallButton: View {
    let source: ExtensionSource
    /// Runs once the extension is installed, to load the title again.
    let onInstalled: () -> Void

    @State private var store = ExtensionStore.shared
    @State private var match: ExtensionStore.RepoMatch?
    @State private var looking = true
    @State private var installing = false
    @State private var failure: String?
    @State private var trustMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if looking {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Looking for the extension in your repositories…")
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)
            } else if let match {
                Button {
                    install(match, trust: false)
                } label: {
                    if installing {
                        ProgressView()
                    } else {
                        Label("Install \(match.ext.name)", systemImage: "arrow.down.circle")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(installing)
            } else {
                Text("None of your repositories has this extension. Add the repository it came from in Browse, then try again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .task(id: source.id) {
            looking = true
            match = await store.repoExtension(providing: source)
            looking = false
        }
        .alert(
            "Install Without a Signature Check?",
            isPresented: Binding(get: { trustMessage != nil }, set: { if !$0 { trustMessage = nil } }),
            presenting: trustMessage
        ) { _ in
            Button("Trust and Install") { if let match { install(match, trust: true) } }
            Button("Cancel", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    private func install(_ match: ExtensionStore.RepoMatch, trust: Bool) {
        installing = true
        failure = nil
        Task {
            defer { installing = false }
            do {
                try await store.install(match.ext, from: match.repoURL, trust: trust)
                onInstalled()
            } catch where !trust && ExtensionStore.needsTrust(error) {
                trustMessage = error.localizedDescription
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}
