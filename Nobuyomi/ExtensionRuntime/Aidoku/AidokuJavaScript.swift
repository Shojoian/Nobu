import Foundation
import JavaScriptCore
import WebKit

/// aidoku-rs's `js` imports: JavaScript contexts (JavaScriptCore) and hidden web views (WebKit).
/// Answers are raw UTF-8 strings by reference, or aidoku-rs's `JsError` codes: -1 no result,
/// -2 not a context or web view, -3 not a string, -5 not a request, -6 a rule list that doesn't compile.
extension AidokuHost {
    nonisolated func javascript(_ name: String, _ int: (Int) -> Int32) -> Answer {
        switch name {
        case "context_create":
            return .int(Int64(store(.javascript(JSContext()))))
        case "context_eval", "context_eval_async", "context_get":
            guard case let .javascript(context)? = item(int(0)) else { return .int(-2) }
            guard let code = string(int(1), int(2)) else { return .int(-3) }
            let text: String? = switch name {
            case "context_get": Self.text(context.objectForKeyedSubscript(code), in: context)
            case "context_eval_async": Self.awaited(code, in: context)
            default: Self.text(context.evaluateScript(code), in: context)
            }
            return answer(text)
        case "webview_create":
            return .int(Int64(store(.webView(AidokuWebView(userAgent: userAgent)))))
        default:
            guard case let .webView(view)? = item(int(0)) else { return .int(-2) }
            return webView(name, view, int)
        }
    }

    private nonisolated func webView(_ name: String, _ view: AidokuWebView, _ int: (Int) -> Int32) -> Answer {
        switch name {
        case "webview_set_rule_list":
            guard let rules = string(int(1), int(2)) else { return .int(-3) }
            return .int(view.setRules(rules) ? 0 : -6)
        case "webview_load":
            guard let request = request(int(1)), let urlRequest = urlRequest(request) else { return .int(-5) }
            view.load(urlRequest)
            return .int(0)
        case "webview_load_html":
            guard let html = string(int(1), int(2)) else { return .int(-3) }
            view.load(html: html, base: string(int(3), int(4)).flatMap(URL.init(string:)))
            return .int(0)
        case "webview_wait_for_load":
            view.waitForLoad()
            return .int(0)
        case "webview_eval", "webview_eval_async":
            guard let code = string(int(1), int(2)) else { return .int(-3) }
            return answer(view.evaluate(code, waitsForPromise: name == "webview_eval_async"))
        case "webview_add_user_script":
            guard let code = string(int(1), int(2)) else { return .int(-3) }
            view.addScript(code, atEnd: int(3) != 0, mainFrameOnly: int(4) != 0)
            return .int(0)
        case "webview_get_cookies":
            var writer = PostcardWriter()
            writer.list(view.cookies()) { writer, cookie in
                writer.string(cookie.name)
                writer.string(cookie.value)
                writer.optional(cookie.expiresDate.map { Int64($0.timeIntervalSince1970) }) { $0.long($1) }
                writer.string(cookie.domain)
                writer.string(cookie.path)
                writer.bool(cookie.isSecure)
                writer.bool(cookie.isHTTPOnly)
            }
            return .int(Int64(store(.bytes(writer.bytes))))
        case "webview_delete_cookie":
            // A name length of -1 asks for every cookie to go.
            if int(2) == -1 {
                view.deleteCookies { _ in true }
            } else {
                let cookieName = string(int(1), int(2)) ?? ""
                let domain = string(int(5), int(6)) ?? ""
                view.deleteCookies { $0.name == cookieName && (domain.isEmpty || $0.domain == domain) }
            }
            return .int(0)
        default:
            return .int(-1)
        }
    }

    private nonisolated func answer(_ text: String?) -> Answer {
        guard let text else { return .int(-1) }
        return .int(Int64(store(text)))
    }

    /// A value as the string a source reads: nil for undefined, null or a thrown exception.
    nonisolated static func text(_ value: JSValue?, in context: JSContext) -> String? {
        defer { context.exception = nil }
        guard context.exception == nil, let value, !value.isUndefined, !value.isNull else { return nil }
        return value.toString()
    }

    /// Runs `code` as the body of an async function (as WebKit's `callAsyncJavaScript` does) and
    /// gives what it returns once its promise settles. JavaScriptCore runs a promise's callbacks
    /// before a call into it returns, so code that doesn't wait on timers settles at once.
    nonisolated static func awaited(_ code: String, in context: JSContext) -> String? {
        let promise = context.evaluateScript("(async () => {\n\(code)\n})()")
        guard context.exception == nil, let promise else {
            context.exception = nil
            return nil
        }
        var result: String?
        let resolve: @convention(block) (JSValue?) -> Void = { value in
            guard let value, !value.isUndefined, !value.isNull else { return }
            result = value.toString()
        }
        let reject: @convention(block) (JSValue?) -> Void = { _ in result = nil }
        promise.invokeMethod("then", withArguments: [JSValue(object: resolve, in: context) as Any, JSValue(object: reject, in: context) as Any])
        context.exception = nil
        return result
    }
}

/// A web view the source drives from its thread and nobody sees. WebKit runs on the main thread,
/// so each step is sent there and the source's thread waits for it, for at most `timeout`.
nonisolated final class AidokuWebView: NSObject, @unchecked Sendable {
    static let timeout: TimeInterval = 30

    private var view: WKWebView?
    private let loaded = DispatchSemaphore(value: 0)
    private var isLoading = false
    private let lock = NSLock()

    init(userAgent: String) {
        super.init()
        Self.onMain {
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: WKWebViewConfiguration())
            view.customUserAgent = userAgent
            view.navigationDelegate = self
            self.view = view
        }
    }

    deinit {
        // A web view goes away on the main thread, as WebKit requires.
        let last = AidokuBox<WKWebView>()
        last.value = view
        view = nil
        DispatchQueue.main.async { last.value = nil }
    }

    /// Runs `work` on the main thread and waits for it.
    private static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            DispatchQueue.main.sync { MainActor.assumeIsolated { work() } }
        }
    }

    /// Starts `work` on the main thread, which calls `done` with an answer, and waits for that answer.
    private static func waiting<Value>(_ work: @escaping @MainActor @Sendable (@escaping @Sendable (Value?) -> Void) -> Void) -> Value? {
        // The main thread can't wait for itself; sources never run there.
        guard !Thread.isMainThread else { return nil }
        let finished = DispatchSemaphore(value: 0)
        let box = AidokuBox<Value>()
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                work { value in
                    box.value = value
                    finished.signal()
                }
            }
        }
        guard finished.wait(timeout: .now() + timeout) == .success else { return nil }
        return box.value
    }

    private func startLoading() {
        lock.withLock { isLoading = true }
    }

    func load(_ request: URLRequest) {
        startLoading()
        Self.onMain { _ = self.view?.load(request) }
    }

    func load(html: String, base: URL?) {
        startLoading()
        Self.onMain { _ = self.view?.loadHTMLString(html, baseURL: base) }
    }

    /// Waits until the page that is loading has finished (or failed, or taken longer than `timeout`).
    func waitForLoad() {
        guard lock.withLock({ isLoading }) else { return }
        _ = loaded.wait(timeout: .now() + Self.timeout)
    }

    fileprivate func finishLoading() {
        let wasLoading = lock.withLock {
            defer { isLoading = false }
            return isLoading
        }
        if wasLoading { loaded.signal() }
    }

    func evaluate(_ code: String, waitsForPromise: Bool) -> String? {
        let answer: String?? = Self.waiting { done in
            guard let view = self.view else { return done(nil) }
            if waitsForPromise {
                view.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { result in
                    done((try? result.get()).map { "\($0)" })
                }
            } else {
                view.evaluateJavaScript(code) { value, _ in
                    done(value.map { "\($0)" })
                }
            }
        }
        return answer ?? nil
    }

    func addScript(_ code: String, atEnd: Bool, mainFrameOnly: Bool) {
        Self.onMain {
            let script = WKUserScript(source: code, injectionTime: atEnd ? .atDocumentEnd : .atDocumentStart, forMainFrameOnly: mainFrameOnly)
            self.view?.configuration.userContentController.addUserScript(script)
        }
    }

    func setRules(_ json: String) -> Bool {
        let compiled: Bool? = Self.waiting { done in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "kura.aidoku.\(UUID().uuidString)", encodedContentRuleList: json
            ) { list, _ in
                guard let list else { return done(false) }
                self.view?.configuration.userContentController.add(list)
                done(true)
            }
        }
        return compiled == true
    }

    func cookies() -> [HTTPCookie] {
        let found: AidokuBox<[HTTPCookie]>? = Self.waiting { done in
            guard let store = self.view?.configuration.websiteDataStore.httpCookieStore else { return done(nil) }
            store.getAllCookies { found in
                let box = AidokuBox<[HTTPCookie]>()
                box.value = found
                done(box)
            }
        }
        return found?.value ?? []
    }

    func deleteCookies(where matches: @escaping @Sendable (HTTPCookie) -> Bool) {
        let doomed = AidokuBox<[HTTPCookie]>()
        doomed.value = cookies().filter(matches)
        guard doomed.value?.isEmpty == false else { return }
        let _: Bool? = Self.waiting { done in
            guard let store = self.view?.configuration.websiteDataStore.httpCookieStore else { return done(nil) }
            let group = DispatchGroup()
            for cookie in doomed.value ?? [] {
                group.enter()
                store.delete(cookie) { group.leave() }
            }
            group.notify(queue: .main) { done(true) }
        }
    }
}

extension AidokuWebView: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoading() }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finishLoading() }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        finishLoading()
    }
}

/// One answer handed from the main thread to a waiting source thread.
nonisolated final class AidokuBox<Value>: @unchecked Sendable {
    var value: Value?
}
