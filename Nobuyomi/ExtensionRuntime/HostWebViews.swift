import Foundation
import JavaScriptCore
import UIKit
import WebKit

/// Web views for extensions: Android's WebView, on WKWebView. The extension host sends commands
/// (HostWebView.kt) and gets events back through `webViewEvent`. The views are attached to the
/// app's window behind everything else, since WebKit suspends pages that aren't in a window.
final class HostWebViews: NSObject {
    static let shared = HostWebViews()

    private var views: [String: HostWebView] = [:]

    /// Lets the host use web views. Call before the runtime starts.
    nonisolated static func install() {
        nobu_set_web_handler(hostWebViewCommand)
    }

    fileprivate func run(_ command: String, _ data: Data) {
        guard let params = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = params["id"] as? String else { return }
        switch command {
        case "create":
            views[id] = HostWebView(id: id)
        case "destroy":
            views.removeValue(forKey: id)?.close()
        default:
            // An extension may load right after creating, or keep using a view the app dropped.
            let view = views[id] ?? HostWebView(id: id)
            views[id] = view
            view.run(command, params)
        }
    }
}

/// Called on Java threads: hands the command to the main thread, in order, and returns.
nonisolated private func hostWebViewCommand(_ command: UnsafePointer<CChar>?, _ params: UnsafePointer<CChar>?) {
    guard let command, let params else { return }
    let name = String(cString: command)
    let data = Data(bytes: params, count: strlen(params))
    DispatchQueue.main.async {
        MainActor.assumeIsolated { HostWebViews.shared.run(name, data) }
    }
}

/// One extension's web view.
private final class HostWebView: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private let id: String
    private let webView: WKWebView
    private var watching = false
    private var seenRequests: Set<String> = []
    /// The address the extension asked for; only later navigations are offered to it.
    private var requestedURL: String?

    init(id: String) {
        self.id = id
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isUserInteractionEnabled = false
        webView.accessibilityElementsHidden = true
        webView.alpha = 0.02
        Self.window?.insertSubview(webView, at: 0)
    }

    func close() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        webView.configuration.userContentController.removeAllUserScripts()
        webView.removeFromSuperview()
    }

    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    // MARK: - Commands

    func run(_ command: String, _ params: [String: Any]) {
        switch command {
        case "load":
            Task { await load(params) }
        case "evaluate":
            evaluate(params["script"] as? String ?? "", request: params["request"] as? String ?? "")
        case "stop":
            webView.stopLoading()
        case "reload":
            webView.reload()
        case "back":
            webView.goBack()
        case "forward":
            webView.goForward()
        default:
            break
        }
    }

    private func load(_ params: [String: Any]) async {
        if webView.superview == nil { Self.window?.insertSubview(webView, at: 0) }
        webView.customUserAgent = params["userAgent"] as? String
        installScripts(
            interfaces: params["interfaces"] as? [String: [String]] ?? [:],
            watching: params["watchRequests"] as? Bool ?? false
        )
        for cookie in (params["cookies"] as? [[String: Any]] ?? []).compactMap(Self.cookie(from:)) {
            await webView.configuration.websiteDataStore.httpCookieStore.setCookie(cookie)
        }
        let address = params["url"] as? String ?? "about:blank"
        requestedURL = address
        if let html = params["html"] as? String {
            webView.loadHTMLString(html, baseURL: URL(string: address))
            return
        }
        guard let url = URL(string: address) ?? URL(string: address.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") else {
            send("failed", ["url": address, "message": "Not an address"])
            return
        }
        var request = URLRequest(url: url)
        for (name, value) in params["headers"] as? [String: String] ?? [:] {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let body = (params["body"] as? String).flatMap({ Data(base64Encoded: $0) }) {
            request.httpMethod = "POST"
            request.httpBody = body
        }
        webView.load(request)
    }

    private func evaluate(_ script: String, request: String) {
        webView.evaluateJavaScript(script) { [weak self] value, _ in
            self?.send("result", ["request": request, "value": Self.json(value)])
        }
    }

    /// A value as Android's evaluateJavascript gives it: JSON text.
    private static func json(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "null" }
        if JSONSerialization.isValidJSONObject([value]),
           let data = try? JSONSerialization.data(withJSONObject: [value], options: [.fragmentsAllowed]),
           let text = String(bytes: data, encoding: .utf8) {
            return String(text.dropFirst().dropLast())
        }
        return "null"
    }

    // MARK: - Scripts

    private func installScripts(interfaces: [String: [String]], watching: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.removeAllScriptMessageHandlers()
        self.watching = watching
        seenRequests = []
        if !interfaces.isEmpty,
           let data = try? JSONSerialization.data(withJSONObject: interfaces),
           let json = String(bytes: data, encoding: .utf8) {
            // Interface calls return a value at once; a prompt is the one call that waits for the app.
            controller.addUserScript(WKUserScript(source: """
            (function () {
                var interfaces = \(json);
                Object.keys(interfaces).forEach(function (name) {
                    var target = window[name] = window[name] || {};
                    interfaces[name].forEach(function (method) {
                        target[method] = function () {
                            var answer = window.prompt('nobu-host:' + JSON.stringify({
                                interface: name, method: method, args: Array.prototype.slice.call(arguments)
                            }));
                            return answer ? JSON.parse(answer) : undefined;
                        };
                    });
                });
            })();
            """, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        if watching {
            controller.add(self, name: "nobuRequest")
            controller.addUserScript(WKUserScript(source: Self.watchScript, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
    }

    /// Reports the requests a page makes: fetch and XMLHttpRequest with their headers, the rest by address.
    private static let watchScript = """
    (function () {
        function report(address, method, headers) {
            try {
                window.webkit.messageHandlers.nobuRequest.postMessage({
                    url: new URL(address, document.baseURI).href, method: method || 'GET', headers: headers || {}
                });
            } catch (e) {}
        }
        var originalFetch = window.fetch;
        if (originalFetch) {
            window.fetch = function (input, options) {
                try {
                    var request = new Request(input, options);
                    var headers = {};
                    request.headers.forEach(function (value, name) { headers[name] = value; });
                    report(request.url, request.method, headers);
                } catch (e) {}
                return originalFetch.apply(this, arguments);
            };
        }
        var open = XMLHttpRequest.prototype.open;
        var send = XMLHttpRequest.prototype.send;
        var setHeader = XMLHttpRequest.prototype.setRequestHeader;
        XMLHttpRequest.prototype.open = function (method, address) {
            this.__nobu = { method: method, url: address, headers: {} };
            return open.apply(this, arguments);
        };
        XMLHttpRequest.prototype.setRequestHeader = function (name, value) {
            if (this.__nobu) this.__nobu.headers[name] = value;
            return setHeader.apply(this, arguments);
        };
        XMLHttpRequest.prototype.send = function () {
            if (this.__nobu) report(this.__nobu.url, this.__nobu.method, this.__nobu.headers);
            return send.apply(this, arguments);
        };
        try {
            new PerformanceObserver(function (list) {
                list.getEntries().forEach(function (entry) { report(entry.name, 'GET', {}); });
            }).observe({ type: 'resource', buffered: true });
        } catch (e) {}
    })();
    """

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let address = body["url"] as? String else { return }
        reportRequest(address, method: body["method"] as? String ?? "GET", headers: body["headers"] as? [String: String] ?? [:], mainFrame: false)
    }

    private func reportRequest(_ address: String, method: String, headers: [String: String], mainFrame: Bool) {
        // A fetch is seen twice: when it starts (with its headers) and as a finished resource.
        guard seenRequests.insert(method + " " + address).inserted else { return }
        send("request", ["url": address, "method": method, "headers": headers, "mainFrame": mainFrame])
    }

    // MARK: - Navigation

    func webView(
        _ webView: WKWebView,
        decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let mainFrame = action.targetFrame?.isMainFrame ?? true
        guard let address = action.request.url?.absoluteString else { return decisionHandler(.allow) }
        if watching {
            reportRequest(address, method: action.request.httpMethod ?? "GET", headers: action.request.allHTTPHeaderFields ?? [:], mainFrame: mainFrame)
        }
        let isRequested = address == requestedURL || address.hasPrefix("about:")
        requestedURL = mainFrame ? nil : requestedURL
        guard mainFrame, !isRequested, action.navigationType != .reload else { return decisionHandler(.allow) }
        ask("override", ["url": address, "method": action.request.httpMethod ?? "GET", "mainFrame": mainFrame,
                         "headers": action.request.allHTTPHeaderFields ?? [:]]) { answer in
            decisionHandler(answer == "true" ? .cancel : .allow)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
        send("started", ["url": webView.url?.absoluteString ?? ""])
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        Task {
            let url = webView.url
            var cookies: [[String: Any]] = []
            if let url { cookies = await ExtensionStore.shared.webViewCookies(for: url).map(ExtensionStore.json(for:)) }
            send("finished", ["url": url?.absoluteString ?? "", "title": webView.title ?? "", "cookies": cookies])
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        fail(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: Error) {
        fail(error)
    }

    private func fail(_ error: Error) {
        // A navigation replaced by another one isn't a failure.
        if (error as NSError).code == NSURLErrorCancelled { return }
        send("failed", ["url": webView.url?.absoluteString ?? "", "message": error.localizedDescription])
    }

    /// Opens what a page would open in a new window in the same one.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        webView.load(action.request)
        return nil
    }

    // MARK: - Dialogs

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (String?) -> Void
    ) {
        let marker = "nobu-host:"
        guard prompt.hasPrefix(marker),
              let call = try? JSONSerialization.jsonObject(with: Data(prompt.dropFirst(marker.count).utf8)) as? [String: Any] else {
            return completionHandler(nil)
        }
        ask("call", call) { answer in
            completionHandler(answer == "null" ? nil : answer)
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable () -> Void
    ) {
        completionHandler()
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        completionHandler(true)
    }

    // MARK: - Events

    private func send(_ type: String, _ data: [String: Any]) {
        ask(type, data) { _ in }
    }

    /// Sends an event and passes the host's JSON answer on.
    private func ask(_ type: String, _ data: [String: Any], then: @escaping @MainActor @Sendable (String) -> Void) {
        let payload = (try? JSONSerialization.data(withJSONObject: data)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "{}"
        ExtensionRuntime.shared.postEvent("webViewEvent", ["id": id, "type": type, "data": payload]) { answer in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { then(answer) }
            }
        }
    }

    private static func cookie(from json: [String: Any]) -> HTTPCookie? {
        guard let name = json["name"] as? String, let value = json["value"] as? String, let domain = json["domain"] as? String else { return nil }
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name, .value: value, .domain: domain, .path: json["path"] as? String ?? "/"
        ]
        if json["secure"] as? Bool == true { properties[.secure] = "TRUE" }
        if let expires = json["expiresAt"] as? NSNumber {
            properties[.expires] = Date(timeIntervalSince1970: expires.doubleValue / 1000)
        }
        return HTTPCookie(properties: properties)
    }
}
