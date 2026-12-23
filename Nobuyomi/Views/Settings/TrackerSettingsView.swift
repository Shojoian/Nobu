import SwiftUI

struct TrackerSettingsView: View {
    @StateObject private var viewModel: TrackerSettingsViewModel

    init(viewModel: TrackerSettingsViewModel) {
        self._viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        List {
            ForEach(viewModel.providers) { provider in
                Section(
                    header: Text(provider.name),
                    footer: Text(viewModel.footer(for: provider))
                ) {
                    providerContent(provider)

                    if let failure = viewModel.failure(for: provider.identifier) {
                        Label {
                            Text(failure.message)
                        } icon: {
                            Image(systemName: "exclamationmark.circle.fill")
                        }
                        .font(.footnote)
                        .foregroundStyle(.red)
                    }
                }
            }

            TrackerClientIDsSection()

            Section(
                header: Text("Preferences"),
                footer: Text("When updating or tracking a series, and when a saved title opens, mark the chapters or episodes your trackers say you finished as read in your local library.")
            ) {
                Toggle(
                    "Sync Trackers to Local Library",
                    isOn: $viewModel.syncTrackersToLocal
                )
            }
        }
        .navigationTitle("Trackers")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: viewModel.refreshAuthoritativeState)
        .onDisappear(perform: viewModel.cancelOwnedWork)
        .sheet(item: $viewModel.signInSheetProvider) { provider in
            TrackerTokenSignInSheet(provider: provider) { token in
                viewModel.signIn(providerID: provider.identifier, token: token)
            }
        }
    }

    @ViewBuilder
    private func providerContent(_ provider: TrackerProviderPresentation) -> some View {
        switch provider.credentialState {
        case .loading:
            HStack(spacing: 12) {
                ProgressView()
                Text("Checking saved credentials…")
                    .foregroundStyle(.secondary)
            }
        case .deferred:
            Label(
                "Saved credentials will be checked when protected data is available.",
                systemImage: "lock.fill"
            )
            .foregroundStyle(.secondary)
        case .unavailable:
            Label(
                "Saved credentials are currently unavailable.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.orange)
        case .ready where provider.isAuthenticated:
            Label {
                if let username = provider.username {
                    Text("Logged in as \(username)")
                } else {
                    Text("Logged in")
                }
            } icon: {
                Image(systemName: "person.crop.circle.fill")
                    .foregroundStyle(Color.nobuAccent)
            }

            Button(role: .destructive) {
                viewModel.logout(providerID: provider.identifier)
            } label: {
                operationLabel(provider, during: .logout, title: Text("Sign Out"))
            }
            .disabled(viewModel.isAuthenticationOperationActive)
        case .ready where provider.signInFields != nil:
            // Signs in with a form: a user name and password, a token, or the user's own app.
            Button {
                viewModel.presentTokenSignIn(providerID: provider.identifier)
            } label: {
                operationLabel(provider, during: .authentication, title: Text("Sign In to \(provider.name)"))
            }
            .disabled(viewModel.isAuthenticationOperationActive)
        case .ready:
            Button {
                viewModel.authenticate(providerID: provider.identifier)
            } label: {
                operationLabel(provider, during: .authentication, title: Text("Sign In with \(provider.name)"))
            }
            .disabled(viewModel.isAuthenticationOperationActive)

            if provider.tokenCreationURL != nil {
                Button("Use a Personal Access Token") {
                    viewModel.presentTokenSignIn(providerID: provider.identifier)
                }
                .disabled(viewModel.isAuthenticationOperationActive)
            }
        }
    }
}

extension TrackerSettingsView {
    /// A button's title, with a spinner beside it while that sign-in or sign-out runs.
    @ViewBuilder
    private func operationLabel(
        _ provider: TrackerProviderPresentation,
        during kind: TrackerSettingsOperationKind,
        title: Text
    ) -> some View {
        HStack(spacing: 12) {
            title
            Spacer(minLength: 0)
            if viewModel.operatingProviderID == provider.identifier, viewModel.operationKind == kind {
                ProgressView()
            }
        }
        .contentShape(Rectangle())
    }
}

struct TrackerSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        let dependencies = PreparedTrackingDependencies.unavailable()
        return NavigationView {
            TrackerSettingsView(
                viewModel: TrackerSettingsViewModel(
                    service: dependencies.settingsService,
                    settingsStore: dependencies.settingsStore,
                    messagePresenter: NoopTrackingMessagePresenter(),
                    presentationLogger: OSLogPresentationEventLogger()
                )
            )
        }
    }
}
