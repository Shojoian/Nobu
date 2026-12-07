import SwiftUI

/// Collects a token for trackers that sign in with tokens instead of OAuth, such as MangaBaka.
struct TrackerTokenSignInSheet: View {
    let provider: TrackerProviderPresentation
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var token = ""
    @State private var values: [String: String] = [:]

    private var trimmedToken: String {
        token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        guard let fields = provider.signInFields else { return !trimmedToken.isEmpty }
        return fields.allSatisfy { !(values[$0.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationView {
            if let fields = provider.signInFields {
                formSignIn(fields)
            } else {
                tokenSignIn
            }
        }
    }

    /// A form of the tracker's own fields; their values go to the tracker as JSON.
    private func formSignIn(_ fields: [TrackerSignInField]) -> some View {
        Form {
            Section(footer: Text(provider.signInNote ?? "")) {
                ForEach(fields) { field in
                    let binding = Binding(get: { values[field.key] ?? "" }, set: { values[field.key] = $0 })
                    if field.isSecret {
                        SecureField(field.label, text: binding)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                    } else {
                        TextField(field.label, text: binding)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                    }
                }
            }
            if let url = provider.tokenCreationURL {
                Section {
                    Link(provider.signInLinkTitle ?? url.host ?? "", destination: url)
                }
            }
        }
        .navigationTitle(provider.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Sign In", action: submit)
                .disabled(!canSubmit)
        }
    }

    private var tokenSignIn: some View {
        Form {
            Section(
                footer: Text("Nobuyomi keeps the token in the Keychain on this device. Revoke it on \(provider.name) when you no longer need it.")
            ) {
                SecureField("Personal Access Token", text: $token)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .onSubmit(submit)
            }

            if let url = provider.tokenCreationURL {
                Section(
                    footer: Text("Create a Personal Access Token in your \(provider.name) settings, then paste it here.")
                ) {
                    Link("Create a Token on \(provider.name)", destination: url)
                }
            }
        }
        .navigationTitle(provider.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
    }

    private func submit() {
        guard canSubmit else { return }
        if provider.signInFields != nil {
            let data = (try? JSONEncoder().encode(values)) ?? Data()
            onSubmit(String(decoding: data, as: UTF8.self))
        } else {
            onSubmit(trimmedToken)
        }
    }
}
