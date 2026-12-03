import Combine
import SwiftUI
import WebKit

/// A web view that shares cookies with the extensions, both ways: what a person signs in to here, the
/// extension is signed in to as well.
final class SourceBrowserModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    @Published private(set) var title = ""
    @Published private(set) var url: URL?
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var failure: String?

    let webView: WKWebView
    /// Called when a page begins to show.
    var onCommit: (() -> Void)?
    /// Called with what a script posts, and the frame it ran in.
    var onMessage: ((Any, WKFrameInfo) -> Void)?
    private let message: String?
    private var start: URL?

    /// `script` runs in every page and its frames; `message` is the name it posts under.
    init(script: String? = nil, message: String? = nil) {
        self.message = message
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let script {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: message == nil)
            )
        }
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        if let message {
            // The controller would keep this object alive.
            configuration.userContentController.add(WeakMessageHandler(self), name: message)
        }
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = ExtensionStore.shared.userAgent
    }

    /// Opens `url` with the cookies extensions have for its site.
    func open(_ url: URL) async {
        start = url
        for cookie in await ExtensionStore.shared.hostCookies(for: url) {
            await webView.configuration.websiteDataStore.httpCookieStore.setCookie(cookie)
        }
        webView.load(URLRequest(url: url))
    }

    /// Gives the extensions the site's cookies.
    func shareCookies() {
        let pages = [start, webView.url].compactMap { $0 }
        Task {
            for page in pages {
                let cookies = await ExtensionStore.shared.webViewCookies(for: page)
                if !cookies.isEmpty { try? await ExtensionStore.shared.passCookiesToHost(cookies, for: page) }
            }
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive received: WKScriptMessage) {
        guard received.name == message else { return }
        onMessage?(received.body, received.frameInfo)
    }

    private func refresh() {
        title = webView.title ?? ""
        url = webView.url
        isLoading = webView.isLoading
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
        refresh()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        refresh()
        onCommit?()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refresh()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        refresh()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        refresh()
        // A navigation another one replaced isn't a failure.
        if (error as NSError).code != NSURLErrorCancelled { failure = error.localizedDescription }
    }

    /// Links meant for a new window open here; windows a page opens by itself don't open at all.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.navigationType == .linkActivated { webView.load(navigationAction.request) }
        return nil
    }
}

/// Passes messages on without keeping the one they go to.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?

    init(_ target: any WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ controller: WKUserContentController, didReceive received: WKScriptMessage) {
        target?.userContentController(controller, didReceive: received)
    }
}

struct SourceWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

/// The source's site inside the app.
struct SourceBrowser: View {
    let url: URL
    @StateObject private var model = SourceBrowserModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            SourceWebView(webView: model.webView)
                .ignoresSafeArea(edges: .bottom)
                .overlay {
                    if let failure = model.failure {
                        ContentUnavailableView("The page didn't load", systemImage: "wifi.exclamationmark", description: Text(failure))
                            .background(Color(.systemBackground))
                    }
                }
                .navigationTitle(model.title.isEmpty ? (url.host() ?? "") : model.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if model.isLoading { ProgressView() }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button { model.webView.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                            .disabled(!model.canGoBack)
                        Spacer()
                        Button { model.webView.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                            .disabled(!model.canGoForward)
                        Spacer()
                        Button { model.webView.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                        Spacer()
                        ShareLink(item: model.url ?? url)
                        Spacer()
                        Button { openURL(model.url ?? url) } label: { Label("Open in Safari", systemImage: "safari") }
                    }
                }
        }
        .task { await model.open(url) }
        .onDisappear { model.shareCookies() }
    }
}

/// An address to open in the in-app browser.
struct BrowserPage: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
