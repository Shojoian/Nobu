import SwiftUI
import WebKit

/// Opens a page that showed a Cloudflare challenge in a web view. The check usually passes by itself;
/// sometimes it asks for a tap. Once Cloudflare sets its clearance cookie, the site's cookies go to the
/// extension host and the view closes, so the caller can retry.
struct CloudflareView: View {
    let url: URL
    let onSolved: () -> Void
    /// Closes the view when it was presented outside SwiftUI (`CloudflarePrompt`); otherwise it dismisses itself.
    var close: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var store = ExtensionStore.shared
    @State private var webView = WKWebView(frame: .zero, configuration: CloudflareView.configuration())
    @State private var status = String(localized: "Checking your browser…")

    var body: some View {
        NavigationStack {
            WebViewContainer(webView: webView)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(url.host() ?? "")
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .top) {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(.bar)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { leave() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { Task { await finish(requireClearance: false) } }
                    }
                }
        }
        .task {
            if let userAgent = store.userAgent { webView.customUserAgent = userAgent }
            await store.removeClearance(for: url)
            webView.load(URLRequest(url: url))
            // Cloudflare sets cf_clearance once the check passes; look for it every second.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if await finish(requireClearance: true) { return }
            }
        }
    }

    /// Hands the site's cookies to the host. Returns whether it closed the view.
    @discardableResult
    private func finish(requireClearance: Bool) async -> Bool {
        let cookies = await store.webViewCookies(for: url)
        if requireClearance && !cookies.contains(where: { $0.name == "cf_clearance" }) { return false }
        status = String(localized: "Passed. Loading…")
        do {
            try await store.passCookiesToHost(cookies, for: url)
        } catch {
            status = error.localizedDescription
            return false
        }
        onSolved()
        leave()
        return true
    }

    private func leave() {
        if let close { close() } else { dismiss() }
    }

    private static func configuration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        return configuration
    }
}

private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

/// "Verify in Browser" for an error that was a Cloudflare challenge; retries once it passes.
struct CloudflareChallengeButton: View {
    let url: URL
    let onSolved: () -> Void
    @State private var presented = false

    var body: some View {
        Button {
            presented = true
        } label: {
            Label("Verify in Browser", systemImage: "checkmark.shield")
        }
        .buttonStyle(.borderedProminent)
        .sheet(isPresented: $presented) {
            CloudflareView(url: url, onSolved: onSolved)
        }
    }

    /// The challenged page, if `error` is a Cloudflare challenge.
    static func url(from error: Error) -> URL? {
        if case let ExtensionRuntime.RuntimeError.cloudflare(url, _) = error { return url }
        return nil
    }
}
