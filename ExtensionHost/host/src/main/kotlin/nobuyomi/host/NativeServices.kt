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

    /** Set by the native side when the app makes TLS connections for the host (see `net/NativeTls.kt`). */
    @JvmStatic
    @Volatile
    var hasTls = false
        private set

    /** Called by the native side after registering the natives. */
    @JvmStatic
    fun registered(webView: Boolean) {
        hasJavaScript = true
        hasWebView = webView
    }

    /** Called by the native side after registering the TLS natives. */
    @JvmStatic
    fun registeredTls() {
        hasTls = true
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

    // ---- TLS (Apple's Network framework) ----

    /**
     * Connects to [address]:[port] with TLS for [serverName], offering the [alpn] protocols (comma
     * separated). Returns "handle<TAB>version<TAB>cipher suite<TAB>agreed protocol<TAB>certificates"
     * (numbers, and base64 DER certificates separated by commas), or "!" and why it failed.
     */
    @JvmStatic
    external fun tlsOpen(address: String, port: Int, serverName: String, alpn: String, timeoutMillis: Int): String

    /** Reads up to [length] bytes: the count, -1 at the end, -2 when [timeoutMillis] (0: none) passed, -3 on an error. */
    @JvmStatic
    external fun tlsRead(handle: Long, buffer: ByteArray, offset: Int, length: Int, timeoutMillis: Int): Int

    /** Writes [length] bytes: 0, or -1 on an error. */
    @JvmStatic
    external fun tlsWrite(handle: Long, buffer: ByteArray, offset: Int, length: Int): Int

    /** Closes the connection; a read waiting on it returns. */
    @JvmStatic
    external fun tlsClose(handle: Long)

    /** The four TLS calls, so desktop tests can stand in for the app's (`tlsTest` in Main.kt). */
    interface TlsBackend {
        fun open(address: String, port: Int, serverName: String, alpn: String, timeoutMillis: Int): String
        fun read(handle: Long, buffer: ByteArray, offset: Int, length: Int, timeoutMillis: Int): Int
        fun write(handle: Long, buffer: ByteArray, offset: Int, length: Int): Int
        fun close(handle: Long)
    }

    @Volatile
    var tlsForTests: TlsBackend? = null

    /** Whether TLS connections can go through the app (or a test's stand-in). */
    val hasTlsBackend: Boolean get() = hasTls || tlsForTests != null

    fun openTls(address: String, port: Int, serverName: String, alpn: String, timeoutMillis: Int): String =
        tlsForTests?.open(address, port, serverName, alpn, timeoutMillis) ?: tlsOpen(address, port, serverName, alpn, timeoutMillis)

    fun readTls(handle: Long, buffer: ByteArray, offset: Int, length: Int, timeoutMillis: Int): Int =
        tlsForTests?.read(handle, buffer, offset, length, timeoutMillis) ?: tlsRead(handle, buffer, offset, length, timeoutMillis)

    fun writeTls(handle: Long, buffer: ByteArray, offset: Int, length: Int): Int =
        tlsForTests?.write(handle, buffer, offset, length) ?: tlsWrite(handle, buffer, offset, length)

    fun closeTls(handle: Long) {
        val test = tlsForTests
        if (test != null) test.close(handle) else tlsClose(handle)
    }

    /** Stands in for the app's web views in desktop tests. */
    @Volatile
    var webViewForTests: ((String, String) -> Unit)? = null

    fun sendToWebView(command: String, params: String) {
        val test = webViewForTests
        if (test != null) test(command, params) else webView(command, params)
    }
}
