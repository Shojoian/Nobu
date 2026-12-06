import SwiftUI

/// Settings > Network: what extensions look names up and connect with, and the browser they say they are.
struct ExtensionNetworkSection: View {
    @State private var extras = NetworkExtras.shared
    @State private var userAgent = NetworkExtras.shared.userAgent

    var body: some View {
        Section {
            Picker("Secure DNS", selection: $extras.dns) {
                ForEach(NetworkExtras.DNS.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .onChange(of: extras.dns) { _ in
                Task { await ExtensionStore.shared.applyNetwork() }
            }
            Toggle("iOS Networking", isOn: $extras.appleTls)
                .onChange(of: extras.appleTls) { _ in
                    Task { await ExtensionStore.shared.applyNetwork() }
                }
        } header: {
            Text("Extensions")
        } footer: {
            Text("Secure DNS looks up sites over HTTPS, for networks whose DNS blocks them. iOS Networking has iOS make extensions' secure connections, as Safari does, so fewer sites take them for bots. Both apply to extensions; videos and the in-app browser use the network's own.")
        }
        Section {
            TextField("WebKit's own", text: $userAgent, axis: .vertical)
                .font(.footnote.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .lineLimit(1...4)
            Button("Use This User Agent") { apply(userAgent) }
                .disabled(userAgent == extras.userAgent)
            if !extras.userAgent.isEmpty {
                Button("Reset", role: .destructive) { apply("") }
            }
        } header: {
            Text("User Agent")
        } footer: {
            Text("Another one can stop Cloudflare checks from passing.")
        }
    }

    private func apply(_ value: String) {
        extras.userAgent = value.trimmingCharacters(in: .whitespacesAndNewlines)
        userAgent = extras.userAgent
        Task { await ExtensionStore.shared.syncUserAgent() }
    }
}
