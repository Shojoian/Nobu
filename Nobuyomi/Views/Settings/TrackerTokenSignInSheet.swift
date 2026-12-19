import SwiftUI

/// Collects a token for trackers that sign in with tokens instead of OAuth, such as MangaBaka.
struct TrackerTokenSignInSheet: View {
    let provider: TrackerProviderPresentation
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var token = ""
    @State private var values: [String: String] = [:]
    /// The field being typed in: the first one when the sheet opens, the next one on Return.
    @FocusState private var focusedField: String?

    private var trimmedToken: String {
        token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        guard let fields = provider.signInFields else { return !trimmedToken.isEmpty }
        return fields.allSatisfy { !(values[$0.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationStack {
            if let fields = provider.signInFields {
                formSignIn(fields)
            } else {
                tokenSignIn
            }
        }
        .onAppear {
            focusedField = provider.signInFields?.first?.key ?? Self.tokenFieldKey
        }
    }

    private static let tokenFieldKey = "token"

    /// A form of the tracker's own fields; their values go to the tracker as JSON.
    private func formSignIn(_ fields: [TrackerSignInField]) -> some View {
        Form {
            Section {
                ForEach(fields) { field in
                    fieldRow(field, isLast: field.key == fields.last?.key, next: next(after: field, in: fields))
                }
            } footer: {
                if let note = provider.signInNote, !note.isEmpty {
                    Text(note)
                }
            }
            if let url = provider.tokenCreationURL {
                Section {
                    Link(provider.signInLinkTitle ?? url.host ?? "", destination: url)
                }
            }
        }
        .sumiList()
        .navigationTitle(provider.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
    }

    /// One field of the form. Return moves to the next field, and signs in from the last one.
    @ViewBuilder
    private func fieldRow(_ field: TrackerSignInField, isLast: Bool, next: String?) -> some View {
        let binding = Binding(get: { values[field.key] ?? "" }, set: { values[field.key] = $0 })
        Group {
            if field.isSecret {
                SecureField(field.label, text: binding)
                    .textContentType(.password)
            } else {
                TextField(field.label, text: binding)
                    .textContentType(field.key == "username" ? .username : nil)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .focused($focusedField, equals: field.key)
        .submitLabel(isLast ? .go : .next)
        .onSubmit {
            if let next {
                focusedField = next
            } else {
                submit()
            }
        }
    }

    private func next(after field: TrackerSignInField, in fields: [TrackerSignInField]) -> String? {
        guard let index = fields.firstIndex(of: field), fields.indices.contains(index + 1) else { return nil }
        return fields[index + 1].key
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
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: Self.tokenFieldKey)
                    .submitLabel(.go)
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
        .sumiList()
        .navigationTitle(provider.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
    }

    private func submit() {
        guard canSubmit else { return }
        if provider.signInFields != nil {
            guard let data = try? JSONEncoder().encode(values),
                  let json = String(bytes: data, encoding: .utf8) else { return }
            onSubmit(json)
        } else {
            onSubmit(trimmedToken)
        }
    }
}
