package nobuyomi.host

/**
 * What the app offers the host: JavaScriptCore and WKWebView, as native methods registered by
 * `NobuHostServices.c` when the VM starts. On a desktop JVM nothing registers them, and the host
 * uses Rhino and has no WebView.
 */
object NativeServices {
    /** Set by the native side once the JavaScript natives are registered. */
    @JvmStatic
    @Volatile
    var hasJavaScript = false
        private set

    /** Set by the native side when the app can show web views. */
    @JvmStatic
    @Volatile
    var hasWebView = false
        private set

    /** Called by the native side after registering the natives. */
    @JvmStatic
    fun registered(webView: Boolean) {
        hasJavaScript = true
        hasWebView = webView
    }

    // ---- JavaScriptCore ----

    /** A new JavaScript context. Release it with [jsDestroy]. */
    @JvmStatic
    external fun jsCreate(): Long

    /**
     * Runs [script] in the context. The result's first character is its type: `u` undefined or null,
     * `b` a boolean, `n` a number, `s` a string, `j` anything else as JSON, `e` an exception.
     */
    @JvmStatic
    external fun jsEvaluate(context: Long, script: String, fileName: String): String

    @JvmStatic
    external fun jsDestroy(context: Long)

    /** Called by the native side when a script calls an object bound with QuickJs.set. Returns JSON. */
    @JvmStatic
    fun jsCall(binding: Int, method: String, arguments: String): String = app.cash.quickjs.JsBindings.call(binding, method, arguments)

    // ---- WKWebView ----

    /** Sends a web view command; returns at once. Events come back through HostApi "webViewEvent". */
    @JvmStatic
    external fun webView(command: String, params: String)

    /** Stands in for the app's web views in desktop tests. */
    @Volatile
    var webViewForTests: ((String, String) -> Unit)? = null

    fun sendToWebView(command: String, params: String) {
        val test = webViewForTests
        if (test != null) test(command, params) else webView(command, params)
    }
}
